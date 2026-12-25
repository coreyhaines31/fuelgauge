import Foundation
@testable import FuelGaugeCore
import Testing

struct ClaudeUsageTests {
    private func sample() throws -> Data {
        let url = try #require(Bundle.module.url(forResource: "Samples/claude-get-usage", withExtension: "json"))
        return try Data(contentsOf: url)
    }

    @Test func readsFableAllowanceAndItsShareOfTheWeek() throws {
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        let usage = try #require(ClaudeUsage.decode(try sample(), at: now))
        let fable = try #require(usage.model(named: "fable"))
        #expect(fable.name == "Fable")
        #expect(fable.usedPercent == 36)
        #expect(fable.usedPercentOfWeekly == 18)
        #expect(fable.allowancePercentOfWeekly == 50)
        #expect(fable.resetsAt == Date(timeIntervalSince1970: 1_795_208_400))
        let reading = try #require(usage.readings().first { $0.limit == "seven_day_model_fable" })
        #expect(reading.windowMinutes == 10080)
        #expect(reading.at == now)
    }

    @Test func readsTheWholeWeekFromTheSample() throws {
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        let usage = try #require(ClaudeUsage.decode(try sample(), at: now))
        // 20:59:59.939604Z, a second before Fable's 21:00 reset.
        let resetsAt = Date(timeIntervalSince1970: 1_795_208_399)
        #expect(usage.weekly == ClaudeUsage.Window(usedPercent: 62, resetsAt: resetsAt))
        #expect(usage.fiveHour == nil)
        let readings = usage.readings(account: "work_1a2b3c")
        #expect(readings.map(\.limit) == ["seven_day", "seven_day_model_fable"])
        let week = try #require(readings.first)
        #expect(week.windowMinutes == 10080)
        #expect(week.usedPercent == 62)
        #expect(week.at == now)
        #expect(week.account == "work_1a2b3c")
    }

    @Test func readsTheFiveHourWindowWhenTheAnswerHasOne() throws {
        let json = #"""
        {"rate_limits":{"five_hour":{"utilization":23,"resets_at":"2026-12-25T02:00:00Z"},
          "seven_day":{"utilization":97,"resets_at":"2026-12-29T21:00:00.5+00:00"},
          "limits":[{"kind":"weekly_all","percent":97,"resets_at":"2026-12-29T21:00:00Z"}]}}
        """#
        let usage = try #require(ClaudeUsage.decode(Data(json.utf8), at: Date(timeIntervalSince1970: 1_798_150_000)))
        let readings = usage.readings()
        #expect(readings.map(\.limit) == ["seven_day", "five_hour"])
        #expect(readings.map(\.windowMinutes) == [10080, 300])
        #expect(readings.map(\.usedPercent) == [97, 23])
        #expect(readings.map(\.resetsAt) == [Date(timeIntervalSince1970: 1_798_578_000),
                                             Date(timeIntervalSince1970: 1_798_164_000)])
    }

    /// When its fetch fails, Claude Code answers from a copy saved up to an hour earlier, without the `limits`
    /// rows, or from response headers with only the model row. Neither is fresh enough to stamp as now.
    @Test func ignoresTheWeekInAnAnswerThatIsNotFresh() throws {
        let saved = #"{"rate_limits":{"five_hour":{"utilization":5,"resets_at":"2026-12-25T02:00:00Z"},"#
            + #""seven_day":{"utilization":90,"resets_at":"2026-12-29T21:00:00Z"}}}"#
        let usage = try #require(ClaudeUsage.decode(Data(saved.utf8)))
        #expect(usage.weekly == nil && usage.fiveHour == nil)
        #expect(usage.readings().isEmpty)

        let headers = #"""
        {"rate_limits":{"seven_day":{"utilization":90,"resets_at":"2026-12-29T21:00:00Z"},
          "limits":[{"kind":"weekly_scoped","percent":4,"resets_at":"2026-12-29T21:00:00Z",
                     "scope":{"model":{"display_name":"Fable"}}}]}}
        """#
        let seeded = try #require(ClaudeUsage.decode(Data(headers.utf8)))
        #expect(seeded.weekly == nil)
        #expect(seeded.readings().map(\.limit) == ["seven_day_model_fable"])
    }

    /// A status line reading taken after the hourly check stays the latest week; an older check doesn't replace it.
    @Test func olderCheckDoesNotReplaceNewerStatusLineReading() throws {
        let store = ReadingStore(folder: temporaryFolder())
        let statusLine = Data(#"{"rate_limits":{"seven_day":{"used_percentage":97,"resets_at":1798578000}}}"#.utf8)
        let lineAt = Date(timeIntervalSince1970: 1_798_150_000)
        try store.append(ClaudeStatusLine.readings(from: statusLine, at: lineAt), now: lineAt)
        let json = #"{"rate_limits":{"seven_day":{"utilization":95,"resets_at":"2026-12-29T21:00:00Z"},"#
            + #""limits":[{"kind":"weekly_all","percent":95,"resets_at":"2026-12-29T21:00:00Z"}]}}"#
        let older = try #require(ClaudeUsage.decode(Data(json.utf8), at: lineAt.addingTimeInterval(-600)))
        #expect(try store.append(older.readings(), now: lineAt).isEmpty)
        let newer = try #require(ClaudeUsage.decode(Data(json.utf8), at: lineAt.addingTimeInterval(600)))
        try store.append(newer.readings(), now: lineAt.addingTimeInterval(600))
        let week = store.load(since: .distantPast).filter { $0.limit == "seven_day" }
        #expect(week.map(\.usedPercent) == [97, 95])
    }

    /// Answers saved before the week was read still load.
    @Test func loadsAnAnswerSavedWithoutTheWeek() throws {
        let url = temporaryFolder().appending(path: "claude-usage.json")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"models":[],"checkedAt":0}"#.utf8).write(to: url)
        let usage = try #require(ClaudeUsage.load(from: url))
        #expect(usage.weekly == nil && usage.models.isEmpty)
    }

    @Test func savesAndLoads() throws {
        let url = temporaryFolder().appending(path: "claude-usage.json")
        let usage = try #require(ClaudeUsage.decode(try sample(), at: Date(timeIntervalSince1970: 1_795_000_000)))
        try usage.save(to: url)
        #expect(ClaudeUsage.load(from: url) == usage)
        #expect(ClaudeUsage.load(from: url.appending(path: "missing")) == nil)
    }

    @Test func noPlanLimitsIsNil() {
        #expect(ClaudeUsage.decode(Data(#"{"rate_limits":null}"#.utf8)) == nil)
        #expect(ClaudeUsage.decode(Data("[]".utf8)) == nil)
        #expect(ClaudeUsage.decode(Data("not json".utf8)) == nil)
    }

    @Test func noModelRowsIsEmptyNotZero() throws {
        let json = #"{"rate_limits":{"limits":[{"kind":"weekly_all","percent":10,"#
            + #""resets_at":"2026-11-20T21:00:00Z"}]}}"#
        let usage = try #require(ClaudeUsage.decode(Data(json.utf8)))
        #expect(usage.models.isEmpty)
        #expect(usage.readings().isEmpty)
    }

    @Test func malformedRowsAreSkipped() throws {
        let json = #"""
        {"rate_limits":{"limits":[
          {"kind":"weekly_scoped","percent":"36","resets_at":"2026-11-20T21:00:00Z",
           "scope":{"model":{"display_name":"A"}}},
          {"kind":"weekly_scoped","percent":true,"resets_at":"2026-11-20T21:00:00Z",
           "scope":{"model":{"display_name":"B"}}},
          {"kind":"weekly_scoped","percent":12,"resets_at":"soon","scope":{"model":{"display_name":"C"}}},
          {"kind":"weekly_scoped","percent":12,"resets_at":"2026-11-20T21:00:00Z",
           "scope":{"model":{"display_name":" "}}},
          {"kind":"weekly_scoped","percent":12,"resets_at":1795208400,"scope":{"model":{"display_name":"Fable"}}}
        ],"weekly_scoped_shares":[{"limit_index":0,"used_percent_of_weekly":99}]}}
        """#
        let usage = try #require(ClaudeUsage.decode(Data(json.utf8)))
        #expect(usage.models.map(\.name) == ["Fable"])
        // The share belongs to row 0, which was skipped, so Fable has none.
        #expect(usage.models.first?.usedPercentOfWeekly == nil)
    }

    @Test func fallsBackToModelScopedRows() throws {
        let json = #"{"rate_limits":{"model_scoped":[{"display_name":"Fable","utilization":40,"#
            + #""resets_at":"2026-11-20T21:00:00Z"}]}}"#
        let usage = try #require(ClaudeUsage.decode(Data(json.utf8)))
        #expect(usage.models.first?.usedPercent == 40)
        #expect(usage.models.first?.usedPercentOfWeekly == nil)
    }

    @Test func modelLimitNames() {
        #expect(ModelLimit.limit(forModel: "Fable") == "seven_day_model_fable")
        #expect(ModelLimit.limit(forModel: "Big Model") == "seven_day_model_big_model")
        #expect(ModelLimit.modelName(of: "seven_day_model_fable") == "Fable")
        #expect(ModelLimit.modelName(of: "seven_day_model_big_model") == "Big Model")
        #expect(ModelLimit.modelName(of: "seven_day") == nil)
        #expect(ModelLimit.limit(forModel: String(repeating: "x", count: 60)).count <= 40)
    }
}
