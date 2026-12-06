import Foundation
@testable import FuelGaugeCore
import Testing

struct CodexResetReaderTests {
    private func withServer(_ script: String, check: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let executable = folder.appending(path: "codex")
        try Data(("#!/bin/bash\n" + script).utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        try check(executable)
    }

    @Test func handshakeAndCount() throws {
        try withServer(#"""
        read -r initialize
        [[ "$initialize" == *'initialize'* ]] || exit 1
        printf '%s\n' '{"id":1,"result":{}}'
        read -r initialized
        read -r request
        [[ "$request" == *'account/rateLimits/read'* ]] || exit 1
        printf '%s\n' '{"method":"notification"}'
        printf '%s' '{"id":2,"result":{"rateLimitResetCredits":'
        printf '%s\n' '{"availableCount":2,"credits":null}}}'
        read -r finish
        """#) { executable in
            #expect(CodexResetReader(executable: executable).read()?.availableCount == 2)
        }
    }

    @Test func timeout() throws {
        try withServer("read -r initialize\nread -r wait") { executable in
            let start = Date()
            #expect(CodexResetReader(executable: executable, timeout: 0.2).read() == nil)
            #expect(Date().timeIntervalSince(start) < 3)
        }
    }

    @Test func earlyExit() throws {
        try withServer("exit 0") { executable in
            #expect(CodexResetReader(executable: executable, timeout: 1).read() == nil)
        }
    }

    @Test func errorsAndMissingExecutable() throws {
        #expect(CodexResetReader(executable: URL(filePath: "/nonexistent/codex")).read() == nil)
        try withServer(#"""
        read -r initialize
        printf '%s\n' '{"id":1,"error":{"message":"unsupported"}}'
        read -r finish
        """#) { executable in
            #expect(CodexResetReader(executable: executable).read() == nil)
        }
    }

    @Test func fallsBackFromAnOldCLIUsingTheChosenAccount() throws {
        try withServer("exit 2") { old in
            try withServer(#"""
            [[ "$CODEX_HOME" == '/tmp/fuelgauge-test-work' ]] || exit 1
            read -r initialize
            printf '%s\n' '{"id":1,"result":{}}'
            read -r initialized
            read -r request
            printf '%s' '{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":61,'
            printf '%s' '"windowDurationMins":10080,"resetsAt":1796933577}},'
            printf '%s\n' '"rateLimitResetCredits":{"availableCount":2}}}'
            read -r finish
            """#) { compatible in
                let reader = CodexResetReader(executables: [old, compatible], timeout: 3,
                                              environment: ["CODEX_HOME": "/tmp/fuelgauge-test-work"])
                let status = try reader.readStatus(account: "work").get()
                #expect(status.resetCredits?.availableCount == 2)
                #expect(status.readings.first?.usedPercent == 61)
                #expect(status.readings.first?.account == "work")
            }
        }
    }

    @Test func boundsTheWholeFallbackSequenceByOneTimeout() throws {
        try withServer("read -r initialize\nread -r wait") { first in
            try withServer("read -r initialize\nread -r wait") { second in
                let start = Date()
                let result = CodexResetReader(executables: [first, second], timeout: 0.2).readStatus()
                guard case .failure(let failure) = result else {
                    Issue.record("Expected a timeout")
                    return
                }
                #expect(failure == .timedOut)
                #expect(Date().timeIntervalSince(start) < 3)
            }
        }
    }

    @Test func oldFallbacksDoNotHideAnAccountError() throws {
        try withServer(#"""
        read -r initialize
        printf '%s\n' '{"id":1,"result":{}}'
        read -r initialized
        read -r request
        printf '%s\n' '{"id":2,"error":{"message":"not signed in"}}'
        read -r finish
        """#) { compatible in
            try withServer("exit 2") { old in
                let result = CodexResetReader(executables: [compatible, old], timeout: 3).readStatus()
                guard case .failure(let failure) = result else {
                    Issue.record("Expected an account error")
                    return
                }
                #expect(failure == .unavailable)
            }
        }
    }

    @Test func reportsWhyNoRefreshWasPossible() {
        guard case .failure(let failure) = CodexResetReader(executables: []).readStatus() else {
            Issue.record("Expected a missing CLI error")
            return
        }
        #expect(failure == .missingCLI)
    }
}
