import Foundation

/// Claude's plan usage from the structured answer Claude Code gives its `get_usage` control request: the weekly
/// and 5-hour limits, so they don't wait for a status line reply, and per-model weekly allowances like Fable's,
/// which the status line doesn't carry. Claude Code calls the request experimental, so anything unexpected reads
/// as "nothing known" rather than as zero.
public struct ClaudeUsage: Codable, Sendable, Equatable {
    /// One plan-wide window, like the week.
    public struct Window: Codable, Sendable, Equatable {
        public let usedPercent: Double
        public let resetsAt: Date

        public init(usedPercent: Double, resetsAt: Date) {
            self.usedPercent = usedPercent
            self.resetsAt = resetsAt
        }
    }

    public struct ModelAllowance: Codable, Sendable, Equatable {
        /// The server's label, like "Fable".
        public let name: String
        public let usedPercent: Double
        public let resetsAt: Date
        /// How much of the weekly limit this model's use took, when the server says. A reset for this model
        /// gives that much back.
        public let usedPercentOfWeekly: Double?
        /// The most of the weekly limit this model can take.
        public let allowancePercentOfWeekly: Double?

        public init(name: String, usedPercent: Double, resetsAt: Date, usedPercentOfWeekly: Double? = nil,
                    allowancePercentOfWeekly: Double? = nil) {
            self.name = name
            self.usedPercent = usedPercent
            self.resetsAt = resetsAt
            self.usedPercentOfWeekly = usedPercentOfWeekly
            self.allowancePercentOfWeekly = allowancePercentOfWeekly
        }

        public var limit: String { ModelLimit.limit(forModel: name) }
    }

    /// Empty when Claude answered and listed no per-model allowance for this account.
    public let models: [ModelAllowance]
    /// The whole week, as Claude's usage page shows it. Nil when the answer wasn't fresh from Anthropic.
    public let weekly: Window?
    /// The 5-hour window. Nil when the plan has none, nothing was used in it, or the answer wasn't fresh.
    public let fiveHour: Window?
    public let checkedAt: Date

    public init(models: [ModelAllowance], weekly: Window? = nil, fiveHour: Window? = nil, checkedAt: Date) {
        self.models = models
        self.weekly = weekly
        self.fiveHour = fiveHour
        self.checkedAt = checkedAt
    }

    /// Where the app keeps the last answer, so the `fuelgauge` command can show it too.
    public static var defaultURL: URL { Brand.supportFolder.appending(path: "claude-usage.json") }

    /// Each account's last answer: `claude-usage.json` for the default one, `claude-usage-<slug>.json` otherwise.
    public static func url(for account: Account?, in folder: URL = Brand.supportFolder) -> URL {
        account?.supportFile("claude-usage", extension: "json", in: folder)
            ?? folder.appending(path: "claude-usage.json")
    }

    public static func load(from url: URL = defaultURL) -> ClaudeUsage? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(ClaudeUsage.self, from: $0) }
    }

    public func save(to url: URL = defaultURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }

    public func model(named name: String) -> ModelAllowance? {
        models.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// One reading per window and allowance, for the store, so each one gets a forecast like any other limit.
    /// The week and 5-hour window use the status line's limit names, so both sources feed one forecast and the
    /// store keeps whichever reading is newer.
    public func readings(account: String? = nil) -> [Reading] {
        let plan = [("seven_day", 10080, weekly), ("five_hour", 300, fiveHour)]
        let windows = plan.compactMap { limit, minutes, window in
            window.map {
                Reading(provider: .claude, limit: limit, windowMinutes: minutes, usedPercent: $0.usedPercent,
                        resetsAt: $0.resetsAt, at: checkedAt, account: account)
            }
        }
        return windows + models.map {
            Reading(provider: .claude, limit: $0.limit, windowMinutes: 10080, usedPercent: $0.usedPercent,
                    resetsAt: $0.resetsAt, at: checkedAt, account: account)
        }
    }

    /// Reads the `get_usage` response object. Nil when it has no plan limits (an API key, or no Claude plan).
    public static func decode(_ data: Data, at now: Date = Date()) -> ClaudeUsage? {
        guard let response = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let limits = response["rate_limits"] as? [String: Any] else { return nil }
        // Claude Code spreads Anthropic's usage body into `rate_limits`. When that fetch fails it answers from a
        // copy saved up to an hour earlier and drops the `limits` rows, and this answer is stamped now, so it
        // could hide a newer status line reading. Only a fresh body lists the plan-wide `weekly_all` row.
        let rows = limits["limits"] as? [Any] ?? []
        let fresh = rows.contains { ($0 as? [String: Any])?["kind"] as? String == "weekly_all" }
        return ClaudeUsage(models: allowances(in: limits), weekly: fresh ? window(limits["seven_day"]) : nil,
                           fiveHour: fresh ? window(limits["five_hour"]) : nil, checkedAt: now)
    }

    /// `{"utilization": 62, "resets_at": "…"}`. A window with nothing used yet may have no reset time.
    private static func window(_ value: Any?) -> Window? {
        guard let window = value as? [String: Any], let used = percent(window["utilization"]),
              let resetsAt = date(window["resets_at"]) else { return nil }
        return Window(usedPercent: used, resetsAt: resetsAt)
    }

    private static func allowances(in limits: [String: Any]) -> [ModelAllowance] {
        guard let rows = limits["limits"] as? [Any] else { return fallback(limits["model_scoped"]) }
        var shares: [Int: [String: Any]] = [:]
        for case let share as [String: Any] in limits["weekly_scoped_shares"] as? [Any] ?? [] {
            if let index = (share["limit_index"] as? NSNumber)?.intValue { shares[index] = share }
        }
        return rows.enumerated().compactMap { index, item in
            guard let row = item as? [String: Any], row["kind"] as? String == "weekly_scoped",
                  let scope = row["scope"] as? [String: Any], let model = scope["model"] as? [String: Any],
                  let name = cleanName(model["display_name"]),
                  let used = percent(row["percent"]), let resetsAt = date(row["resets_at"]) else { return nil }
            let share = shares[index]
            return ModelAllowance(name: name, usedPercent: used, resetsAt: resetsAt,
                                  usedPercentOfWeekly: percent(share?["used_percent_of_weekly"]),
                                  allowancePercentOfWeekly: percent(share?["allowance_percent_of_weekly"]))
        }
    }

    /// Claude Code's own projection of the same rows, for a reply without `limits`.
    private static func fallback(_ value: Any?) -> [ModelAllowance] {
        (value as? [Any] ?? []).compactMap { item in
            guard let row = item as? [String: Any], let name = cleanName(row["display_name"]),
                  let used = percent(row["utilization"]), let resetsAt = date(row["resets_at"]) else { return nil }
            return ModelAllowance(name: name, usedPercent: used, resetsAt: resetsAt)
        }
    }

    private static func cleanName(_ value: Any?) -> String? {
        guard let name = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty, name.count <= 40 else { return nil }
        return name
    }

    private static func percent(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let percent = number.doubleValue
        return percent.isFinite && percent >= 0 && percent <= 1000 ? percent : nil
    }

    /// ISO 8601 with any number of fractional digits ("2026-11-17T20:59:59.939604+00:00"), or epoch seconds.
    static func date(_ value: Any?) -> Date? {
        if let seconds = value as? NSNumber, CFGetTypeID(seconds) != CFBooleanGetTypeID() {
            return Date(timeIntervalSince1970: seconds.doubleValue)
        }
        guard var text = value as? String else { return nil }
        if let range = text.range(of: #"\.\d+"#, options: .regularExpression) { text.removeSubrange(range) }
        return try? Date(text, strategy: .iso8601)
    }
}

/// Limits scoped to one model, like Claude's Fable allowance, are stored as `seven_day_model_<name>`.
public enum ModelLimit {
    static let prefix = "seven_day_model_"

    public static func limit(forModel name: String) -> String {
        let slug = name.lowercased().map { $0.isASCII && ($0.isLetter || $0.isNumber) ? String($0) : "_" }.joined()
        return prefix + String(slug.prefix(24))
    }

    /// "Fable" for `seven_day_model_fable`; nil for other limits.
    public static func modelName(of limit: String) -> String? {
        guard limit.hasPrefix(prefix), limit.count > prefix.count else { return nil }
        return limit.dropFirst(prefix.count).split(separator: "_").map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }
}
