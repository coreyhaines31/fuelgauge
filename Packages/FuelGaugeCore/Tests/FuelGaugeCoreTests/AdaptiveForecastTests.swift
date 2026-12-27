import Foundation
@testable import FuelGaugeCore
import Testing

@Suite struct AdaptiveForecastTests {
    @Test func doesNotProjectFridayWorkThroughAQuietWeekend() throws {
        let now = ForecastSamples.start.addingTimeInterval((25 * 24 + 17) * 3600)
        let data = ForecastSamples.weekdays(until: now)
        let old = try #require(ForecastEngine.forecast(for: data, now: now, method: .recent))
        #expect(old.isShort)
        let forecast = try #require(ForecastEngine.forecast(for: data, now: now, method: .adaptive, calendar: .utc))
        #expect(forecast.basis == .schedule)
        guard case .makesIt(let used) = forecast.verdict else { Issue.record("Expected to last the weekend"); return }
        #expect(used < 95)
        let sunday = forecast.projection.filter {
            Calendar.utc.component(.weekday, from: $0.at) == 1
        }
        #expect((sunday.last!.usedPercent - sunday.first!.usedPercent) < 0.01)
    }

    @Test func warnsWhenTheCurrentSessionWouldExhaustAnOtherwiseSufficientBudget() throws {
        let now = ForecastSamples.start.addingTimeInterval((28 * 24 + 10) * 3600)
        let data = ForecastSamples.weekdays(until: now, mondayRate: 5)
        let forecast = try #require(ForecastEngine.forecast(for: data, now: now, method: .adaptive, calendar: .utc))
        let session = try #require(forecast.sessionRunsOutAt)
        #expect(abs(session.timeIntervalSince(now) - 5 * 3600) < 1)
        #expect(forecast.basis == .schedule)
    }

    @Test func staleAndConflictingReadingsCannotClaimThatLimitsWillLast() throws {
        let now = ForecastSamples.start.addingTimeInterval((25 * 24 + 17) * 3600)
        let data = ForecastSamples.weekdays(until: now)
        let stale = try #require(ForecastEngine.forecast(for: data, now: now.addingTimeInterval(7 * 3600),
                                                       method: .adaptive))
        #expect(stale.verdict == .stale)
        var lower = data.last!
        lower.at = now.addingTimeInterval(60)
        lower.usedPercent -= 5
        let conflict = try #require(ForecastEngine.forecast(for: data + [lower], now: lower.at, method: .adaptive))
        #expect(conflict.verdict == .stale)
        #expect(!ForecastText.summary([stale, conflict], now: now).contains("makes it"))
        let planner = AlertPlanner(settings: .init(alertWhenShort: true, thresholds: [50]))
        #expect(planner.plan([conflict], state: .init(), now: lower.at).0.isEmpty)
    }

    @Test func futureHistoryCannotChangeTheForecast() throws {
        let now = ForecastSamples.start.addingTimeInterval((25 * 24 + 17) * 3600)
        let past = ForecastSamples.weekdays(until: now)
        let future = ForecastSamples.weekdays(until: now.addingTimeInterval(3 * 86400), mondayRate: 20)
        let expected = ForecastEngine.forecast(for: past, now: now, method: .adaptive, calendar: .utc)
        #expect(expected == ForecastEngine.forecast(for: future, now: now, method: .adaptive, calendar: .utc))
    }

    @Test func defaultForecastsAndJSONExplainTheirBasisAndConditionalSessionRisk() throws {
        let now = ForecastSamples.start.addingTimeInterval((28 * 24 + 10) * 3600)
        let data = ForecastSamples.weekdays(until: now, mondayRate: 5)
        let forecast = try #require(ForecastEngine.forecast(for: data, now: now, calendar: .utc))
        #expect(forecast.basis == .schedule)
        let json = try #require(String(data: ForecastJSON.encode([forecast], now: now), encoding: .utf8))
        #expect(json.contains("\"forecast_basis\" : \"schedule\""))
        #expect(json.contains("\"session_runs_out_at\""))
        #expect(ForecastText.context(forecast, now: now)?.contains("If you keep") == true)
        #expect(ForecastText.pace(forecast, now: now)?.contains("usual hours") == true)
    }

    /// A heavy usual week right after a reset: the pattern alone would run out on Friday, but nothing is used yet.
    @Test func aRunOutFromPastWeeksIsNotAWarningUntilTenPercentIsUsed() throws {
        func forecast(hoursIntoWeek: Double) throws -> (Forecast, Date) {
            let now = ForecastSamples.start.addingTimeInterval((21 * 24 + hoursIntoWeek) * 3600)
            let data = ForecastSamples.weekdays(until: now).map { reading in
                var heavy = reading
                heavy.usedPercent = min(100, reading.usedPercent * 2)
                return heavy
            }
            return (try #require(ForecastEngine.forecast(for: data, now: now, calendar: .utc)), now)
        }
        let (fresh, now) = try forecast(hoursIntoWeek: 1)
        #expect(fresh.usedPercent == 0)
        #expect(fresh.basis == .schedule)
        guard case .tooEarly(let at) = fresh.verdict else { Issue.record("got \(fresh.verdict)"); return }
        #expect(Calendar.utc.component(.weekday, from: at) == 6)
        #expect(!fresh.isShort)
        #expect(ForecastText.headline(fresh, now: now).hasPrefix("Too early to call. Your usual pace"))
        #expect(ForecastText.summary([fresh], now: now) == "Too early to call")
        let json = ForecastJSON(fresh, now: now)
        #expect(json.verdict == "too_early")
        #expect(json.runsOutAt == nil)

        // Monday, busy from 9:00 at 3.5 points an hour: 9.6% at 11:45, 10.5% at noon.
        #expect(try !forecast(hoursIntoWeek: 11.75).0.isShort)
        #expect(try forecast(hoursIntoWeek: 12).0.isShort)
    }

    @Test func aCorrectionDoesNotInferAZeroAtTheScheduledWindowStart() throws {
        let now = ForecastSamples.start.addingTimeInterval(4 * 3600)
        let readings = [(0.0, 80.0), (3.5, 2), (3.75, 2), (4.0, 2)].map { hour, used in
            Reading(provider: .claude, limit: "five_hour", windowMinutes: 300, usedPercent: used,
                    resetsAt: ForecastSamples.start.addingTimeInterval(5 * 3600),
                    at: ForecastSamples.start.addingTimeInterval(hour * 3600))
        }
        let forecast = try #require(ForecastEngine.forecast(for: readings, now: now, method: .adaptive))
        #expect(forecast.ratePerHour == 0)
        #expect(forecast.history.count == 2)
    }
}
