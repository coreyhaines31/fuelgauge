import Foundation
@testable import FuelGaugeCore
import Testing

struct UsageLogRootTests {
    @Test func cachedUsageSurvivesWhenASymlinkedSourceBecomesUnavailable() throws {
        let base = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: base) }
        let real = base.appending(path: "real")
        let alias = base.appending(path: "alias")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: real)
        let source = real.appending(path: "session.jsonl")
        let record = #"""
        {"type":"event_msg","timestamp":"2026-10-30T12:00:00Z","payload":{"type":"token_count","info":{
        "total_token_usage":{"input_tokens":10,"output_tokens":2}}}}
        """#.replacingOccurrences(of: "\n", with: "") + "\n"
        try Data(record.utf8).write(to: source)
        let roots = [UsageLogScanner.Root(provider: .codex, url: alias)]
        let cache = base.appending(path: "cache.json")
        let now = try Date("2026-10-30T14:00:00Z", strategy: .iso8601)
        var scanner = UsageLogScanner(roots: roots, cacheURL: cache)
        #expect(UsageSummary(scanner.scan(enabled: [.codex], now: now)).tokens.total == 12)
        try FileManager.default.removeItem(at: source)
        scanner = UsageLogScanner(roots: roots, cacheURL: cache)
        #expect(UsageSummary(scanner.scan(enabled: [.codex], now: now)).tokens.total == 12)
    }
}
