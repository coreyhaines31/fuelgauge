import Foundation
@testable import FuelGaugeCore
import Testing

struct CodexAccountStatusTests {
    @Test func readsLiveWindowsAndResetCreditsTogether() throws {
        let json = #"""
        {"rateLimits":{"limitId":"codex","primary":{"usedPercent":74,"windowDurationMins":10080,
        "resetsAt":1796933577},"secondary":null},"rateLimitResetCredits":{"availableCount":2,"credits":null}}
        """#
        let now = Date()
        let status = try CodexAccountStatus.decode(Data(json.utf8), account: "work", now: now)
        #expect(status.resetCredits?.availableCount == 2)
        #expect(status.readings.count == 1)
        #expect(status.readings.first?.key == LimitKey(provider: .codex, limit: "codex-10080", account: "work"))
        #expect(status.readings.first?.usedPercent == 74)
        #expect(status.readings.first?.at == now)
        #expect(status.checkedAt == now)
    }

    @Test func usesAllBucketsWithoutDuplicatingTheLegacyBucket() throws {
        let json = #"""
        {"rateLimits":{"limitId":"codex","primary":{"usedPercent":10,"windowDurationMins":300,
        "resetsAt":1796933577}},"rateLimitsByLimitId":{
        "codex":{"primary":{"usedPercent":10,"windowDurationMins":300,"resetsAt":1796933577}},
        "review":{"primary":{"usedPercent":25,"windowDurationMins":10080,"resetsAt":1796933577}}}}
        """#
        let status = try CodexAccountStatus.decode(Data(json.utf8))
        #expect(status.readings.map(\.limit) == ["codex-300", "review-10080"])
        #expect(status.resetCredits == nil)
    }

    @Test func keepsValidUsageWhenResetCreditsAreNotReported() throws {
        let json = #"""
        {"rateLimits":{"primary":{"usedPercent":40,"windowDurationMins":300,"resetsAt":1796933577}},
        "rateLimitResetCredits":null}
        """#
        let status = try CodexAccountStatus.decode(Data(json.utf8))
        #expect(status.readings.first?.usedPercent == 40)
        #expect(status.resetCredits == nil)
    }

    @Test func rejectsInvalidWindowsWithoutInventingZeroUsage() throws {
        let json = #"""
        {"rateLimits":{"primary":{"usedPercent":-1,"windowDurationMins":300,"resetsAt":1796933577},
        "secondary":{"usedPercent":101,"windowDurationMins":0,"resetsAt":1796933577}},
        "rateLimitResetCredits":{"availableCount":-1}}
        """#
        let status = try CodexAccountStatus.decode(Data(json.utf8))
        #expect(status.readings.isEmpty)
        #expect(status.resetCredits == nil)
    }
}
