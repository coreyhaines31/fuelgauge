import Foundation

/// The words for a forecast, shared by the menu bar panel, alerts, the `fuelgauge` command, and the Claude
/// Code status line, so they never disagree.
public enum ForecastText {
    /// "Makes it to reset", "Runs out around 3:40p, 1h 20m before reset", and so on.
    public static func headline(_ forecast: Forecast, now: Date = Date()) -> String {
        switch forecast.verdict {
        case .learning:
            "Learning your pace"
        case .stale:
            "Waiting for a reliable reading"
        case .limitReached:
            "Out until \(time(forecast.resetsAt, now: now))"
        case .reset:
            "Reset. Fresh window"
        case .makesIt(let projected):
            if projected >= 99.5 {
                "Makes it to reset, just"
            } else if projected < 1 {
                "Makes it to reset"
            } else {
                "Makes it to reset, about \(percent(projected)) by then"
            }
        case .runsOut(let at, _, _):
            "Runs out around \(time(at, now: now)), \(duration(forecast.resetsAt.timeIntervalSince(at))) early"
        case .tooEarly(let at):
            "Too early to call. Your \(forecast.basis == .schedule ? "usual" : "recent") pace would use it up "
                + "around \(roughTime(at, now: now))"
        }
    }

    /// One line for the top of the panel and the command: the limit that matters most, or that all is well.
    public static func summary(_ forecasts: [Forecast], now: Date = Date()) -> String {
        let active = forecasts.filter { $0.verdict != .reset }
        if let out = active.first(where: { $0.verdict == .limitReached }) {
            let until = time(out.resetsAt, now: now)
            return "\(out.limitPhrase) is out until \(until)"
        }
        let short = active.compactMap { forecast -> (Forecast, Date)? in
            guard case .runsOut(let at, _, _) = forecast.verdict else { return nil }
            return (forecast, at)
        }.sorted { $0.1 < $1.1 }
        if let (first, at) = short.first {
            let name = first.owner
            let today = Calendar.current.isDate(at, inSameDayAs: now)
            let when = today ? "today at \(time(at, now: now))" : time(at, now: now)
            let more = short.count > 1 ? " · \(short.count - 1) more running short" : ""
            return "\(name) runs out \(when)\(more)"
        }
        if active.isEmpty { return "No readings yet" }
        if active.allSatisfy({ $0.verdict == .learning }) { return "Learning your pace" }
        if active.contains(where: { $0.verdict == .stale }) { return "Some tools need fresh readings" }
        if active.contains(where: { $0.verdict == .learning }) { return "Some tools are still learning" }
        if active.contains(where: { if case .tooEarly = $0.verdict { true } else { false } }) {
            return active.count == 1 ? "Too early to call" : "Some limits are too early to call"
        }
        return "Everything makes it to reset"
    }

    /// "Forecast in about 2h 15m" while a forecast is learning.
    public static func learning(_ forecast: Forecast, now: Date = Date()) -> String {
        guard let remaining = ForecastEngine.forecastIn(forecast, now: now) else {
            return "Forecast after the next reading while you work"
        }
        return remaining < 60 ? "Forecast at the next reading" : "Forecast in about \(duration(remaining))"
    }

    /// "23% used · resets 5:00p (in 3h 7m)".
    public static func usage(_ forecast: Forecast, now: Date = Date()) -> String {
        if forecast.verdict == .reset { return "Was \(percent(forecast.usedPercent)) before the reset" }
        let resets = forecast.resetsAt
        let line = "\(percent(forecast.usedPercent)) used · resets \(time(resets, now: now)) "
            + "(in \(duration(resets.timeIntervalSince(now))))"
        return asOf(forecast, now: now).map { "\(line) · \($0)" } ?? line
    }

    /// Readings older than this get "as of 2:20p", so an old number doesn't pass for a current one. Claude Code
    /// rewrites an unchanged reading only every 10 minutes, so anything under 15 is still current.
    static let staleAfter: TimeInterval = 15 * 60

    /// "as of 2:20p" when the latest reading is old (Grok Bot can keep one for a day), else nil.
    public static func asOf(_ forecast: Forecast, now: Date = Date()) -> String? {
        guard now.timeIntervalSince(forecast.lastReadingAt) > staleAfter else { return nil }
        return "as of \(time(forecast.lastReadingAt, now: now))"
    }

    /// "Using 6% an hour. You can use up to 9% an hour and still make it." Close to the reset, when more is left
    /// than an hour could use, it says how much is left instead.
    public static func pace(_ forecast: Forecast, now: Date = Date()) -> String? {
        switch forecast.verdict {
        case .learning:
            let needed = duration(ForecastEngine.minimumCoverage(windowMinutes: forecast.windowMinutes))
            return "A forecast needs \(needed) of readings while you work."
        case .stale:
            return "Open the tool and use it to refresh its limits."
        case .limitReached, .reset:
            return nil
        case .makesIt, .runsOut, .tooEarly:
            if forecast.basis == .schedule {
                return "Based on your usual hours and recent activity. "
                    + "\(percent(max(0, 100 - forecast.usedPercent))) left until reset."
            }
            guard let rate = forecast.ratePerHour, let budget = forecast.budgetPerHour else { return nil }
            let left = max(0, 100 - forecast.usedPercent)
            let using: String
            if rate < 0.05 {
                let lookback = ForecastEngine.lookback(windowMinutes: forecast.windowMinutes)
                let stretch = lookback == 3600 ? "hour" : lookback == 86400 ? "day" : duration(lookback)
                using = "Not used in the last \(stretch)."
            } else {
                using = "Using \(rate: rate) an hour."
            }
            if budget >= left {
                let untilReset = duration(forecast.resetsAt.timeIntervalSince(now))
                return "\(using) \(percent(left)) left for the \(untilReset) until the reset."
            }
            if budget < 0.1 {
                return "\(using) Only \(percent(left)) left until the reset."
            }
            return "\(using) You can use up to \(rate: budget) an hour and still make it."
        }
    }

    public static func sessionScenario(_ forecast: Forecast, now: Date = Date()) -> String? {
        guard !forecast.isShort, let at = forecast.sessionRunsOutAt else { return nil }
        return "If you keep this session's pace: out around \(time(at, now: now))."
    }

    public static func context(_ forecast: Forecast, now: Date = Date()) -> String? {
        if forecast.verdict == .stale { return "Open the tool and use it to refresh its limits." }
        if let session = sessionScenario(forecast, now: now) { return session }
        return forecast.basis == .schedule ? "Based on your usual hours and recent activity." : nil
    }

    /// The range behind a run-out time: "Between 2:50p and 4:30p at your recent pace."
    public static func range(_ forecast: Forecast, now: Date = Date()) -> String? {
        guard case .runsOut(_, let earliest, let latest) = forecast.verdict else { return nil }
        guard let latest else {
            return "As early as \(time(earliest, now: now)), or not before reset if you slow down."
        }
        guard latest.timeIntervalSince(earliest) >= 10 * 60 else { return nil }
        return "Between \(time(earliest, now: now)) and \(time(latest, now: now)) at your recent pace."
    }

    /// One short segment for the Claude Code status line: "5h 23% ok", "wk 81% out ~Thu 2p".
    public static func strip(_ forecast: Forecast, now: Date = Date()) -> String {
        let label = forecast.modelName?.lowercased() ?? shortName(forecast.windowMinutes)
        let used = percent(forecast.usedPercent)
        switch forecast.verdict {
        case .learning: return "\(label) \(used) learning"
        case .stale: return "\(label) \(used) stale"
        case .limitReached: return "\(label) out til \(time(forecast.resetsAt, now: now))"
        case .reset: return "\(label) reset"
        case .makesIt: return "\(label) \(used) ok"
        case .tooEarly: return "\(label) \(used) early"
        case .runsOut(let at, _, _): return "\(label) \(used) out ~\(time(at, now: now))"
        }
    }

    public static func shortName(_ windowMinutes: Int?) -> String {
        switch windowMinutes {
        case nil: "mo"
        case 10080: "wk"
        case 1440: "day"
        case let minutes? where minutes % 60 == 0: "\(minutes / 60)h"
        case let minutes?: "\(minutes)m"
        }
    }

    public static func percent(_ value: Double) -> String {
        value > 0 && value < 1 ? "<1%" : "\(Int(value.rounded()))%"
    }

    /// "3:40p" today, "Fri 9a" within a week, "Oct 24" after that.
    public static func time(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let clock = "\(hour % 12 == 0 ? 12 : hour % 12)" + (minute == 0 ? "" : String(format: ":%02d", minute))
            + (hour < 12 ? "a" : "p")
        if calendar.isDate(date, inSameDayAs: now) { return clock }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: date).day ?? 0
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        if days < 7 {
            formatter.dateFormat = "EEE"
            return "\(formatter.string(from: date)) \(clock)"
        }
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }

    /// The time within the next day, else only the day ("Fri", "Oct 24"), for an estimate too loose for a clock time.
    static func roughTime(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let text = time(date, now: now, calendar: calendar)
        guard date.timeIntervalSince(now) >= 86400, text.hasSuffix("a") || text.hasSuffix("p") else { return text }
        return String(text.prefix { $0 != " " })
    }

    /// "45m", "3h 7m", "2d 16h".
    public static func duration(_ seconds: TimeInterval) -> String {
        let minutes = max(0, Int((seconds / 60).rounded()))
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 { return minutes % 60 == 0 ? "\(hours)h" : "\(hours)h \(minutes % 60)m" }
        return hours % 24 == 0 ? "\(hours / 24)d" : "\(hours / 24)d \(hours % 24)h"
    }
}

extension String.StringInterpolation {
    /// "6%" or "0.4%" for a pace in percentage points per hour.
    mutating func appendInterpolation(rate: Double) {
        appendLiteral(rate >= 10 || rate == 0 ? "\(Int(rate.rounded()))%" : String(format: "%.1f%%", rate))
    }
}
