import CryptoKit
import Foundation

struct UsageLogCache: Sendable {
    typealias States = [String: UsageLogScanner.FileState]
    let legacyURL: URL
    var directory: URL { legacyURL.appendingPathExtension("files") }
    private var indexURL: URL { directory.appending(path: "index.json") }

    private struct Index: Codable {
        let version: Int
        let files: [String]
    }

    private struct Entry: Codable {
        let path: String
        let state: UsageLogScanner.FileState
    }

    var needsMigration: Bool { index == nil }

    private var index: Index? {
        guard let data = try? Data(contentsOf: indexURL),
              let index = try? JSONDecoder().decode(Index.self, from: data), index.version == 2 else { return nil }
        return index
    }

    func load() -> States {
        guard let index else {
            return autoreleasepool {
                guard let data = try? Data(contentsOf: legacyURL) else { return [:] }
                return (try? JSONDecoder().decode(States.self, from: data)) ?? [:]
            }
        }
        var states: States = [:]
        for name in index.files where name == (name as NSString).lastPathComponent {
            autoreleasepool {
                guard let data = try? Data(contentsOf: directory.appending(path: name)),
                      let entry = try? JSONDecoder().decode(Entry.self, from: data) else { return }
                states[entry.path] = entry.state
            }
        }
        return states
    }

    func save(_ states: States, changed: Set<String>) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let prior = index
        let pending = prior == nil ? Set(states.keys).union(changed) : changed
        for path in pending.sorted() {
            let url = fileURL(for: path)
            if let state = states[path] {
                try autoreleasepool {
                    try JSONEncoder().encode(Entry(path: path, state: state)).write(to: url, options: .atomic)
                }
            } else if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        }
        let names = states.keys.map { fileURL(for: $0).lastPathComponent }.sorted()
        if prior?.files != names {
            try JSONEncoder().encode(Index(version: 2, files: names)).write(to: indexURL, options: .atomic)
        }
    }

    func fileURL(for path: String) -> URL {
        let name = SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appending(path: name + ".json")
    }
}
