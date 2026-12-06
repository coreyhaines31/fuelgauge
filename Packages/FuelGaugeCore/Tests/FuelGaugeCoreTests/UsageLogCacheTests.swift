import Foundation
@testable import FuelGaugeCore
import Testing

struct UsageLogCacheTests {
    private func withCache(_ check: (UsageLogCache) throws -> Void) throws {
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try check(UsageLogCache(legacyURL: folder.appending(path: "cache.json")))
    }

    private func state(offset: UInt64 = 10) -> UsageLogScanner.FileState {
        .init(identity: 1, modified: Date(timeIntervalSince1970: 100), size: offset, offset: offset,
              parser: UsageLogParser(session: "fixture"))
    }

    @Test func migratesEveryLegacyEntryBeforeSwitchingToTheNewCache() throws {
        try withCache { cache in
            let original = ["first": state(), "missing-log": state(offset: 20)]
            try JSONEncoder().encode(original).write(to: cache.legacyURL)
            #expect(cache.needsMigration)
            let loaded = cache.load()
            try cache.save(loaded, changed: ["first"])
            #expect(!cache.needsMigration)
            try FileManager.default.removeItem(at: cache.legacyURL)
            #expect(cache.load()["missing-log"]?.offset == 20)
            #expect(cache.load().count == 2)
        }
    }

    @Test func changingOneSessionDoesNotRewriteAnother() throws {
        try withCache { cache in
            var states = ["first": state(), "second": state()]
            try cache.save(states, changed: Set(states.keys))
            let second = cache.fileURL(for: "second")
            let date = Date(timeIntervalSince1970: 100)
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: second.path)
            states["first"] = state(offset: 30)
            try cache.save(states, changed: ["first"])
            #expect(cache.load()["first"]?.offset == 30)
            let attributes = try FileManager.default.attributesOfItem(atPath: second.path)
            #expect(attributes[.modificationDate] as? Date == date)
        }
    }

    @Test func failedMigrationKeepsTheLegacyCacheReadable() throws {
        try withCache { cache in
            let states = ["first": state()]
            try JSONEncoder().encode(states).write(to: cache.legacyURL)
            try Data("blocked".utf8).write(to: cache.directory)
            #expect(throws: (any Error).self) { try cache.save(states, changed: ["first"]) }
            #expect(cache.needsMigration)
            #expect(cache.load()["first"]?.offset == 10)
        }
    }

    @Test func removedAccountsDoNotReappearFromTheirCacheFiles() throws {
        try withCache { cache in
            try cache.save(["first": state(), "removed": state()], changed: ["first", "removed"])
            try cache.save(["first": state()], changed: ["removed"])
            #expect(cache.load().keys.sorted() == ["first"])
            #expect(!FileManager.default.fileExists(atPath: cache.fileURL(for: "removed").path))
        }
    }

    @Test func oneCorruptSessionDoesNotEraseOtherSavedHistory() throws {
        try withCache { cache in
            try cache.save(["first": state(), "second": state()], changed: ["first", "second"])
            try Data("broken".utf8).write(to: cache.fileURL(for: "first"))
            #expect(cache.load().keys.sorted() == ["second"])
        }
    }
}
