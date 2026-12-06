import Foundation
import FuelGaugeCore

if CommandLine.arguments.contains("--usage") {
    let cache = FileManager.default.temporaryDirectory.appending(path: "fuelgauge-usage-check.json")
    var scanner = UsageLogScanner(cacheURL: cache)
    let start = Date()
    let events = scanner.scan(enabled: [.claude, .codex])
    print("Usage scan: \(events.count) events in \(String(format: "%.2f", Date().timeIntervalSince(start)))s")
    for provider in [Provider.claude, .codex] {
        let summary = UsageSummary(UsageHistory.select(events, interval: UsagePeriod.month.interval(now: Date()),
                                                       provider: provider))
        print("\(provider.name): \(summary.tokens.total) tokens, \(summary.costLabel), \(summary.sessions) sessions")
    }
    let unknown = Set(events.filter { UsagePricing.cost(model: $0.model, tokens: $0.tokens) == nil }.map(\.model))
    print("Unpriced models: \(unknown.sorted().joined(separator: ", "))")
    for warning in scanner.warnings { print(warning) }
    exit(0)
}

let start = Date()
var codex = CodexLogReader()
let codexReadings = codex.poll()
print("Codex: \(codexReadings.count) readings in \(String(format: "%.2f", Date().timeIntervalSince(start)))s")
for (key, readings) in Dictionary(grouping: codexReadings, by: \.key).sorted(by: { $0.key < $1.key }) {
    guard let last = readings.max(by: { $0.at < $1.at }) else { continue }
    print("  \(key.id): \(readings.count) readings, now \(last.usedPercent)%, resets \(last.resetsAt)")
}
for reading in GrokBotReader().read() {
    print("Grok Bot: \(reading.usedPercent)% at \(reading.at), resets \(reading.resetsAt)")
}
print("Claude status line: \(ClaudeSettings().state)")

print("\nForecasts:")
for forecast in ForecastEngine.forecasts(from: codexReadings + GrokBotReader().read()) {
    print("  \(forecast.key.provider.name) \(forecast.windowName): \(ForecastText.headline(forecast))")
    print("    \(ForecastText.usage(forecast))")
    if let pace = ForecastText.pace(forecast) { print("    \(pace)") }
    if let range = ForecastText.range(forecast) { print("    \(range)") }
}

if CommandLine.arguments.contains("--cursor") {
    for reading in await CursorReader().read() {
        print("Cursor: \(reading.usedPercent)% of the \(reading.limit) plan, resets \(reading.resetsAt)")
    }
}

if CommandLine.arguments.contains("--resets") {
    if let credits = CodexResetReader().read() {
        print("Codex: \(credits.summary())")
        if let expiry = credits.nextExpiration { print("  Next expiration: \(expiry)") }
    } else {
        print("Codex reset availability unknown")
    }
}

if CommandLine.arguments.contains("--claude-usage") {
    let start = Date()
    if let usage = ClaudeUsageReader().read() {
        print("Claude usage in \(String(format: "%.1f", Date().timeIntervalSince(start)))s")
        for model in usage.models {
            let share = model.usedPercentOfWeekly.map { ", \($0)% of the week" } ?? ""
            print("  \(model.name): \(model.usedPercent)% used\(share), resets \(model.resetsAt)")
        }
        if usage.models.isEmpty { print("  No per-model allowances") }
    } else {
        print("Claude usage unavailable")
    }
}
