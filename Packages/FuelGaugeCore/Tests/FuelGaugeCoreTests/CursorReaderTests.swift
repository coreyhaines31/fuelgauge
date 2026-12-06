import Foundation
@testable import FuelGaugeCore
import Testing

@Suite struct CursorReaderTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func readsTheMonthlyPlan() throws {
        let json = #"""
        {"billingCycleStart":"2026-10-01T00:00:00.000Z","billingCycleEnd":"2026-11-01T00:00:00.000Z",
         "membershipType":"premium","isUnlimited":false,
         "individualUsage":{"plan":{"enabled":true,"used":1154,"limit":4615,"remaining":3461,
           "autoPercentUsed":20,"apiPercentUsed":5,"totalPercentUsed":25},"onDemand":{"enabled":false,"used":0}}}
        """#
        let readings = CursorReader.readings(from: Data(json.utf8), at: now)
        #expect(readings.count == 1)
        #expect(readings.first?.usedPercent == 25)
        #expect(readings.first?.windowMinutes == nil)
        #expect(readings.first?.resetsAt == (try? Date("2026-11-01T00:00:00Z", strategy: .iso8601)))
    }

    // Current plans (The X Subscription): the included-usage period is one week.
    @Test func readsTheWeeklyPoolOnCurrentPlans() throws {
        let json = #"""
        {"billingCycleStart":"1796274316371","billingCycleEnd":"1796879116371",
         "planUsage":{"remainingBonus":false,"autoPercentUsed":32.9,"totalPercentUsed":32.9},
         "spendLimitUsage":{"pooledUsed":0,"limitType":"team"},"displayThreshold":200,"enabled":true}
        """#
        let reading = try #require(CursorReader.readings(fromPeriod: Data(json.utf8), at: now)?.first)
        #expect(reading.limit == "weekly")
        #expect(reading.windowMinutes == 10080)
        #expect(WindowName.of(windowMinutes: reading.windowMinutes) == "Weekly")
        #expect(reading.usedPercent == 32.9)
        #expect(reading.resetsAt == Date(timeIntervalSince1970: 1_796_879_116.371))
    }

    // Legacy plans (Pro, Pro+, Ultra, Teams): the period is the monthly billing cycle.
    @Test func readsTheMonthlyPoolOnLegacyPlans() throws {
        let json = #"""
        {"billingCycleStart":"1793491200000","billingCycleEnd":"1796083200000",
         "planUsage":{"totalPercentUsed":61.5},"enabled":true}
        """#
        let reading = try #require(CursorReader.readings(fromPeriod: Data(json.utf8), at: now)?.first)
        #expect(reading.limit == "monthly")
        #expect(reading.windowMinutes == nil)
        #expect(WindowName.of(windowMinutes: reading.windowMinutes) == "Monthly")
        #expect(reading.usedPercent == 61.5)
        #expect(reading.resetsAt == Date(timeIntervalSince1970: 1_796_083_200))
    }

    @Test func acceptsNumericTimesAndWorksOutThePercent() throws {
        let json = #"""
        {"billingCycleStart":1796274316371,"billingCycleEnd":1796879116371,
         "planUsage":{"used":500,"limit":2000},"enabled":true}
        """#
        let reading = try #require(CursorReader.readings(fromPeriod: Data(json.utf8), at: now)?.first)
        #expect(reading.limit == "weekly")
        #expect(reading.usedPercent == 25)
    }

    @Test func nothingWhenIncludedUsageIsOff() {
        let json = #"{"billingCycleStart":"1796274316371","billingCycleEnd":"1796879116371","enabled":false}"#
        #expect(CursorReader.readings(fromPeriod: Data(json.utf8), at: now)?.isEmpty == true)
    }

    @Test func fallsBackWhenThePeriodCantBeRead() {
        #expect(CursorReader.readings(fromPeriod: Data(#"{"enabled":true}"#.utf8), at: now) == nil)
        let noUsage = #"{"billingCycleStart":"1796274316371","billingCycleEnd":"1796879116371","enabled":true}"#
        #expect(CursorReader.readings(fromPeriod: Data(noUsage.utf8), at: now) == nil)
        #expect(CursorReader.readings(fromPeriod: Data("not json".utf8), at: now) == nil)
    }

    @Test func aPlanChangeDropsTheOldLimit() {
        let monthly = Reading(provider: .cursor, limit: "monthly", windowMinutes: nil, usedPercent: 0,
                              resetsAt: now.addingTimeInterval(20 * 86400), at: now.addingTimeInterval(-3600))
        let weekly = Reading(provider: .cursor, limit: "weekly", windowMinutes: 10080, usedPercent: 33,
                             resetsAt: now.addingTimeInterval(5 * 86400), at: now.addingTimeInterval(-60))
        let grok = Reading(provider: .grokBot, limit: "weekly", windowMinutes: 10080, usedPercent: 33,
                           resetsAt: now.addingTimeInterval(5 * 86400), at: now.addingTimeInterval(-7200))
        #expect(CursorReader.currentLimit([monthly, weekly, grok]) == [weekly, grok])
        let forecasts = ForecastEngine.forecasts(from: [monthly, weekly, grok], now: now)
        #expect(forecasts.filter { $0.key.provider == .cursor }.map(\.key.limit) == ["weekly"])
    }

    @Test func nothingForUnlimitedPlans() {
        let json = #"{"billingCycleEnd":"2026-11-01T00:00:00.000Z","isUnlimited":true}"#
        #expect(CursorReader.readings(from: Data(json.utf8), at: now).isEmpty)
    }

    @Test func findsTheUserInTheToken() {
        // {"sub":"github|user_01ABC"} as a JWT payload.
        let payload = Data(#"{"sub":"github|user_01ABC"}"#.utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
        #expect(CursorReader.userID(fromJWT: "header.\(payload).signature") == "user_01ABC")
    }
}
