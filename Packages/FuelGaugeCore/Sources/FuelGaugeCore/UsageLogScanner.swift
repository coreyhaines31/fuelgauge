import Foundation

public struct UsageLogScanner: Sendable {
    public struct Root: Sendable, Equatable {
        public let provider: Provider
        public let url: URL
        /// The account the logs belong to; nil for the default one.
        public let account: String?

        public init(provider: Provider, url: URL, account: String? = nil) {
            self.provider = provider
            if let resolved = realpath(url.path, nil) {
                defer { free(resolved) }
                self.url = URL(filePath: String(cString: resolved))
            } else {
                self.url = url
            }
            self.account = account
        }

        /// Where an account's tool writes its session logs.
        public static func of(_ account: Account) -> [Root] {
            switch account.provider {
            case .claude:
                let projects = account.folder.appending(path: "projects")
                return [Root(provider: .claude, url: projects, account: account.slug)]
            case .codex:
                return ["sessions", "archived_sessions"].map {
                    Root(provider: .codex, url: account.folder.appending(path: $0), account: account.slug)
                }
            default:
                return []
            }
        }
    }

    struct FileState: Codable, Sendable {
        var identity: UInt64
        var modified: Date
        var size: UInt64
        var offset: UInt64 = 0
        var parser: UsageLogParser
        var events: [String: UsageEvent] = [:]
        var oversizedRecordAt: Date?
    }

    private var files: [String: FileState] = [:]
    public private(set) var roots: [Root]
    private let cacheURL: URL?
    /// Something changed since the cache was last written.
    private var dirty: Set<String> = []
    private var savedAt: Date?
    /// Writing the cache re-encodes every tracked file, so changes are batched. A crash only costs a re-read.
    static let saveInterval: TimeInterval = 600
    public private(set) var warnings: [String] = []

    public init(roots: [Root] = Self.defaultRoots, cacheURL: URL? = nil) {
        self.roots = roots
        self.cacheURL = cacheURL
        if let cacheURL {
            let cache = UsageLogCache(legacyURL: cacheURL)
            files = cache.load()
            if cache.needsMigration { dirty = Set(files.keys) }
        }
    }

    public static var defaultRoots: [Root] {
        let environment = ProcessInfo.processInfo.environment
        let claude = environment["CLAUDE_CONFIG_DIR"].map { URL(filePath: $0) }
            ?? URL.homeDirectory.appending(path: ".claude")
        let codex = CodexLogReader.defaultRoot
        return [Root(provider: .claude, url: claude.appending(path: "projects")),
                Root(provider: .codex, url: codex),
                Root(provider: .codex, url: codex.deletingLastPathComponent().appending(path: "archived_sessions"))]
    }

    /// Changes which folders are read, as accounts come and go. Files outside them are forgotten on the next scan.
    public mutating func setRoots(_ roots: [Root]) {
        self.roots = roots
    }

    public mutating func scan(enabled: [Provider], now: Date = Date()) -> [UsageEvent] {
        warnings = []
        let removed = files.keys.filter { path in !roots.contains { path.hasPrefix($0.url.path + "/") } }
        for path in removed {
            files[path] = nil
            dirty.insert(path)
        }
        let cutoff = Calendar.current.date(byAdding: .day, value: -61, to: now)!
        for root in roots where enabled.contains(root.provider) {
            scan(root, cutoff: cutoff, now: now)
        }
        for path in Array(files.keys) {
            guard files[path]?.events.values.contains(where: { $0.at < cutoff }) == true else { continue }
            let recent = files[path]?.events.filter { $0.value.at >= cutoff } ?? [:]
            files[path]?.events = recent
            dirty.insert(path)
        }
        if files.contains(where: { path, state in
            state.oversizedRecordAt.map { $0 >= cutoff } == true && roots.contains {
                enabled.contains($0.provider) && path.hasPrefix($0.url.path + "/")
            }
        }) {
            warnings.append("Some unusually large history records were skipped. Usage may be incomplete.")
        }
        if let cacheURL, !dirty.isEmpty, savedAt.map({ now.timeIntervalSince($0) >= Self.saveInterval }) ?? true {
            do {
                try UsageLogCache(legacyURL: cacheURL).save(files, changed: dirty)
                dirty = []
                savedAt = now
            } catch { warnings.append("Usage history could not be saved; it will be rebuilt on restart.") }
        }
        return UsageHistory.deduplicate(files.values.flatMap { $0.events.values }.filter {
            enabled.contains($0.provider) && $0.at >= cutoff && $0.at <= now
        })
    }

    private mutating func scan(_ root: Root, cutoff: Date, now: Date) {
        guard FileManager.default.fileExists(atPath: root.url.path) else { return }
        var discoveryFailed = false
        let enumerator = FileManager.default.enumerator(
            at: root.url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles],
            errorHandler: { _, _ in discoveryFailed = true; return true }
        )
        guard let enumerator else {
            warnings.append("Could not read \(root.provider.name) history.")
            return
        }
        for case let url as URL in enumerator where url.pathExtension == "jsonl" {
            do { try scanFile(url, root: root, cutoff: cutoff, now: now) } catch {
                warnings.append("Some \(root.provider.name) history could not be read. Showing saved usage.")
            }
        }
        if discoveryFailed { warnings.append("Some \(root.provider.name) history folders could not be read.") }
        warnings = Array(Set(warnings)).sorted()
    }

    private mutating func scanFile(_ url: URL, root: Root, cutoff: Date, now: Date) throws {
        let provider = root.provider
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let modified = attributes[.modificationDate] as? Date,
              let size = attributes[.size] as? UInt64,
              let identity = attributes[.systemFileNumber] as? UInt64 else { return }
        if files[url.path] == nil && modified < cutoff { return }
        var state = files[url.path] ?? FileState(identity: identity, modified: .distantPast, size: 0,
                                                parser: UsageLogParser(session: url.lastPathComponent))
        if state.identity != identity || size < state.size || (size == state.size && modified != state.modified) {
            state = FileState(identity: identity, modified: .distantPast, size: 0,
                              parser: UsageLogParser(session: url.lastPathComponent))
        }
        guard size != state.size || modified != state.modified else { return }
        let result = try JSONLineReader.read(url, from: state.offset) { line in
            guard Self.isUsageLine(line, provider: provider) else { return }
            if var event = autoreleasepool(invoking: { state.parser.parse(line, provider: provider) }),
               event.at >= cutoff {
                event.account = root.account
                if let prior = state.events[event.id], prior.tokens.total > event.tokens.total { return }
                state.events[event.id] = event
            }
        }
        state.offset = result.offset
        if result.skipped > 0 { state.oversizedRecordAt = now }
        state.modified = modified
        state.size = size
        files[url.path] = state
        dirty.insert(url.path)
    }

    private static let claudeMarkers = [Data("\"usage\"".utf8)]
    private static let codexMarkers = ["\"token_count\"", "\"turn_context\"", "\"session_meta\""].map { Data($0.utf8) }

    private static func isUsageLine(_ line: Data.SubSequence, provider: Provider) -> Bool {
        let markers = provider == .claude ? claudeMarkers : codexMarkers
        return markers.contains { line.range(of: $0) != nil }
    }

}
