import Foundation

/// The shape of `fuelgauge status --json`: stable snake_case keys for scripts and agents.
public struct ForecastJSON: Encodable {
    public let tool: String
    /// The account's slug and name; left out for the default account of a tool with only one account.
    public let account: String?
    public let accountName: String?
    public let window: String
    /// The limit's own name, like `seven_day` or `seven_day_model_fable`.
    public let limit: String
    /// The model a limit is scoped to, like "Fable"; nil for plan-wide limits.
    public let model: String?
    public let usedPercent: Double
    public let resetsAt: Date
    public let verdict: String
    public let runsOutAt: Date?
    public let runsOutEarliest: Date?
    public let runsOutLatest: Date?
    public let projectedPercentAtReset: Double?
    public let ratePerHour: Double?
    public let budgetPerHour: Double?
    public let lastReadingAt: Date
    public let summary: String
    public let forecastBasis: String
    public let sessionRunsOutAt: Date?

    public init(_ forecast: Forecast, now: Date = Date()) {
        forecastBasis = forecast.basis.rawValue
        sessionRunsOutAt = forecast.sessionRunsOutAt
        tool = forecast.key.provider.rawValue
        account = forecast.key.account
        accountName = forecast.accountName
        window = WindowName.of(windowMinutes: forecast.windowMinutes).lowercased()
        limit = forecast.key.limit
        model = forecast.modelName
        usedPercent = forecast.usedPercent
        resetsAt = forecast.resetsAt
        ratePerHour = forecast.ratePerHour
        budgetPerHour = forecast.budgetPerHour
        lastReadingAt = forecast.lastReadingAt
        summary = ForecastText.headline(forecast, now: now)
        switch forecast.verdict {
        case .stale:
            verdict = "stale"
            projectedPercentAtReset = nil
        case .learning:
            verdict = "learning"
            projectedPercentAtReset = nil
        case .limitReached:
            verdict = "out"
            projectedPercentAtReset = 100
        case .reset:
            verdict = "reset"
            projectedPercentAtReset = nil
        case .makesIt(let projected):
            verdict = "makes_it"
            projectedPercentAtReset = projected
        case .tooEarly:
            // The run-out time stays in `summary` only: scripts read `runs_out_at` as a warning.
            verdict = "too_early"
            projectedPercentAtReset = nil
        case .runsOut(let at, let earliest, let latest):
            verdict = "runs_out"
            projectedPercentAtReset = 100
            (runsOutAt, runsOutEarliest, runsOutLatest) = (at, earliest, latest)
            return
        }
        (runsOutAt, runsOutEarliest, runsOutLatest) = (nil, nil, nil)
    }

    public static func encode(_ forecasts: [Forecast], now: Date = Date()) throws -> Data {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(forecasts.map { ForecastJSON($0, now: now) })
    }
}
