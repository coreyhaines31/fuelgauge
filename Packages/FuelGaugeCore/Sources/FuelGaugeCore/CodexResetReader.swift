import Darwin
import Foundation

/// Asks the installed Codex CLI for account data without reading its credentials or redeeming credits.
public struct CodexResetReader: Sendable {
    public enum Failure: Error, Equatable, Sendable {
        case missingCLI, unsupportedCLI, unavailable, timedOut, invalidResponse

        public var message: String {
            switch self {
            case .missingCLI: "Codex CLI wasn't found. Install Codex, then refresh."
            case .unsupportedCLI: "No compatible Codex CLI was found. Update Codex, then refresh."
            case .unavailable: "Couldn't read your Codex account. Open Codex and check that you're signed in."
            case .timedOut: "Codex didn't answer in time. Try refreshing again."
            case .invalidResponse: "Codex returned an unreadable response. Update Codex or check usage online."
            }
        }
    }

    public var executable: URL? {
        get { executables.first }
        set { executables = newValue.map { [$0] } ?? [] }
    }
    private var executables: [URL]
    public var timeout: TimeInterval
    /// Set for the run, on top of Fuel Gauge's own environment: another account's `CODEX_HOME`.
    public var environment: [String: String]

    public init(executables: [URL] = Self.findExecutables(), timeout: TimeInterval = 15,
                environment: [String: String] = [:]) {
        self.executables = executables
        self.timeout = timeout
        self.environment = environment
    }

    public init(executable: URL?, timeout: TimeInterval = 15, environment: [String: String] = [:]) {
        self.init(executables: executable.map { [$0] } ?? [], timeout: timeout, environment: environment)
    }

    /// Asks as one account.
    public init(account: Account) {
        self.init(environment: account.environment)
    }

    public init(account: Account, executable: URL?) {
        self.init(executable: executable, environment: account.environment)
    }

    public static func findExecutable() -> URL? { findExecutables().first }

    public static func findExecutables() -> [URL] {
        let home = URL.homeDirectory
        var directories = (ProcessInfo.processInfo.environment["PATH"] ?? "")
            .split(separator: ":").map(String.init)
        directories += ["/opt/homebrew/bin", "/usr/local/bin", home.appending(path: ".local/bin").path]
        let node = home.appending(path: ".nvm/versions/node")
        let versions = (try? FileManager.default.contentsOfDirectory(atPath: node.path)) ?? []
        directories += versions.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            .map { node.appending(path: "\($0)/bin").path }
        var seen: Set<String> = []
        return directories.map { URL(filePath: $0).appending(path: "codex") }.filter {
            FileManager.default.isExecutableFile(atPath: $0.path)
                && seen.insert($0.resolvingSymlinksInPath().path).inserted
        }
    }

    /// Blocking, bounded IO: call from a background task.
    public func read() -> ResetCredits? {
        (try? readStatus().get())?.resetCredits
    }

    public func readStatus(account: String? = nil) -> Result<CodexAccountStatus, Failure> {
        guard !executables.isEmpty else { return .failure(.missingCLI) }
        let deadline = Date().addingTimeInterval(timeout)
        var failure = Failure.unsupportedCLI
        for executable in executables {
            guard Date() < deadline else { return .failure(.timedOut) }
            do {
                return .success(try read(executable, deadline: deadline, account: account))
            } catch let error as Failure {
                if error != .unsupportedCLI || failure == .unsupportedCLI { failure = error }
            } catch {
                failure = .unavailable
            }
        }
        return .failure(failure)
    }

    private func read(_ executable: URL, deadline: Date, account: String?) throws -> CodexAccountStatus {
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        // A CLI that exits during the handshake must not terminate Fuel Gauge with SIGPIPE.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        process.executableURL = executable
        process.arguments = ["app-server", "--stdio"]
        // npm launchers need node beside codex even when launched from a GUI app.
        var environment = ProcessInfo.processInfo.environment.merging(self.environment) { $1 }
        environment["PATH"] = executable.deletingLastPathComponent().path + ":"
            + (environment["PATH"] ?? "/usr/bin:/bin")
        process.environment = environment
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { throw Failure.unsupportedCLI }
        defer {
            try? input.fileHandleForWriting.close()
            if process.isRunning {
                process.terminate()
                let deadline = Date().addingTimeInterval(0.5)
                while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.01) }
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
            process.waitUntilExit()
            try? output.fileHandleForReading.close()
        }
        let initialize: [String: Any] = [
            "method": "initialize", "id": 1,
            "params": ["clientInfo": ["name": "fuelgauge", "version": "0.1.0"]]
        ]
        guard send(initialize, to: input.fileHandleForWriting) else { throw Failure.unsupportedCLI }
        return try receive(output.fileHandleForReading, input: input.fileHandleForWriting,
                           deadline: deadline, account: account)
    }

    private func send(_ message: [String: Any], to handle: FileHandle) -> Bool {
        do {
            var data = try JSONSerialization.data(withJSONObject: message, options: .withoutEscapingSlashes)
            data.append(0x0A)
            try handle.write(contentsOf: data)
            return true
        } catch { return false }
    }

    private func receive(_ output: FileHandle, input: FileHandle, deadline: Date,
                         account: String?) throws -> CodexAccountStatus {
        var pending = Data()
        var initialized = false
        while Date() < deadline {
            var descriptor = pollfd(fd: output.fileDescriptor, events: Int16(POLLIN), revents: 0)
            guard poll(&descriptor, 1, 100) > 0 else { continue }
            let chunk = output.availableData
            guard !chunk.isEmpty else { throw initialized ? Failure.unavailable : Failure.unsupportedCLI }
            guard pending.count + chunk.count <= 1_048_576 else { throw Failure.invalidResponse }
            pending.append(chunk)
            while let newline = pending.firstIndex(of: 0x0A) {
                let line = Data(pending[..<newline])
                pending.removeSubrange(...newline)
                guard let message = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                      let identifier = message["id"] as? Int else { continue }
                if message["error"] != nil { throw initialized ? Failure.unavailable : Failure.unsupportedCLI }
                if identifier == 1 && !initialized {
                    initialized = true
                    guard send(["method": "initialized", "params": [:]], to: input),
                          send(["method": "account/rateLimits/read", "id": 2], to: input)
                    else { throw Failure.unavailable }
                } else if identifier == 2, initialized, let result = message["result"] as? [String: Any],
                          let data = try? JSONSerialization.data(withJSONObject: result) {
                    return try Self.status(data, account: account)
                }
            }
        }
        throw Failure.timedOut
    }

    private static func status(_ data: Data, account: String?) throws -> CodexAccountStatus {
        guard let status = try? CodexAccountStatus.decode(data, account: account),
              !status.readings.isEmpty || status.resetCredits != nil else { throw Failure.invalidResponse }
        return status
    }
}
