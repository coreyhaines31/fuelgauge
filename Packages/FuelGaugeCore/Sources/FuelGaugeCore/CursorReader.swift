import Foundation
import SQLite3

/// Reads Cursor's plan usage: weekly on Cursor's current plans, monthly on legacy plans. Unlike the other tools,
/// Cursor keeps no usage on disk, so this asks cursor.com, signed in with the token the Cursor app already stores.
/// It's the one reader that goes online, so it's off until the person turns it on.
public struct CursorReader: Sendable {
    public let databaseURL: URL

    public init(databaseURL: URL = Self.defaultDatabase) {
        self.databaseURL = databaseURL
    }

    public static var defaultDatabase: URL {
        URL.applicationSupportDirectory.appending(path: "Cursor/User/globalStorage/state.vscdb")
    }

    public var isInstalled: Bool {
        FileManager.default.fileExists(atPath: databaseURL.path)
    }

    public func read(now: Date = Date()) async -> [Reading] {
        guard let token = accessToken(), let user = Self.userID(fromJWT: token) else { return [] }
        let cookie = "WorkosCursorSessionToken=\(user)%3A%3A\(token)"
        // The included-usage period, the one Cursor's own app shows. usage-summary only knows the monthly billing
        // cycle, which is wrong on current plans, so it's used only if the period endpoint is gone or unreadable.
        // A passing failure reads nothing, rather than a monthly 0% that would replace the weekly card.
        let period = await Self.fetch(Self.periodURL, cookie: cookie, post: true)
        if let data = period.data {
            if let readings = Self.readings(fromPeriod: data, at: now) { return readings }
        } else if period.status != 404 {
            return []
        }
        guard let data = await Self.fetch(Self.summaryURL, cookie: cookie, post: false).data else { return [] }
        return Self.readings(from: data, at: now)
    }

    private static let periodURL = "https://cursor.com/api/dashboard/get-current-period-usage"
    private static let summaryURL = "https://cursor.com/api/usage-summary"

    /// The body of a 200 reply, and the status code when there was one.
    private static func fetch(_ address: String, cookie: String, post: Bool) async -> (data: Data?, status: Int?) {
        guard let url = URL(string: address) else { return (nil, nil) }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue(cookie, forHTTPHeaderField: "Cookie")
        if post {
            request.httpMethod = "POST"
            request.httpBody = Data("{}".utf8)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("https://cursor.com", forHTTPHeaderField: "Origin")
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { return (nil, nil) }
        let status = (response as? HTTPURLResponse)?.statusCode
        return (status == 200 ? data : nil, status)
    }

    /// Readings from the current included-usage period. Current plans refresh weekly and legacy plans
    /// monthly; the period's own length says which. Nil when the answer can't be read, so the caller
    /// can fall back; empty when included usage is turned off.
    static func readings(fromPeriod data: Data, at now: Date) -> [Reading]? {
        guard let period = try? JSONDecoder().decode(Period.self, from: data),
              let start = period.billingCycleStart, let end = period.billingCycleEnd, end > start else { return nil }
        guard period.enabled != false else { return [] }
        guard let usage = period.planUsage,
              let percent = usage.totalPercentUsed
                ?? usage.limit.flatMap({ $0 > 0 ? (usage.used ?? 0) / $0 * 100 : nil })
        else { return nil }
        let resetsAt = Date(timeIntervalSince1970: end / 1000)
        let weekly = (end - start) / 1000 <= 8 * 86400
        return [Reading(
            provider: .cursor, limit: weekly ? "weekly" : "monthly", windowMinutes: weekly ? 10080 : nil,
            usedPercent: min(max(percent, 0), 100), resetsAt: resetsAt, at: now
        )]
    }

    /// Cursor has one plan limit at a time. After a plan change, or the switch from monthly to weekly readings,
    /// the old limit's readings stay on disk until they age out; keep only the limit Cursor reported last.
    public static func currentLimit(_ readings: [Reading]) -> [Reading] {
        guard let latest = readings.filter({ $0.provider == .cursor }).max(by: { $0.at < $1.at }) else {
            return readings
        }
        return readings.filter { $0.provider != .cursor || $0.limit == latest.limit }
    }

    static func readings(from data: Data, at now: Date) -> [Reading] {
        guard let summary = try? JSONDecoder().decode(Summary.self, from: data),
              !summary.isUnlimited, let plan = summary.individualUsage?.plan, plan.enabled,
              let resetsAt = parseDate(summary.billingCycleEnd) else { return [] }
        // Cursor's own percent, else used over limit.
        let percent = plan.totalPercentUsed ?? plan.limit.flatMap { $0 > 0 ? plan.used / $0 * 100 : nil } ?? 0
        return [Reading(
            provider: .cursor, limit: "monthly", windowMinutes: nil,
            usedPercent: min(max(percent, 0), 100), resetsAt: resetsAt, at: now
        )]
    }

    /// The token from Cursor's settings database, opened read-only so Cursor is never disturbed.
    private func accessToken() -> String? {
        var database: OpaquePointer?
        let uri = "file:\(databaseURL.path)?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &database, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            sqlite3_close(database)
            return nil
        }
        defer { sqlite3_close(database) }
        var statement: OpaquePointer?
        let query = "SELECT value FROM ItemTable WHERE key = 'cursorAuth/accessToken'"
        guard sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else { return nil }
        let token = String(cString: text).trimmingCharacters(in: CharacterSet(charactersIn: "\"\n "))
        return token.isEmpty ? nil : token
    }

    /// The user ID Cursor's session cookie pairs with the token: the last part of the JWT's `sub`.
    static func userID(fromJWT token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sub = claims["sub"] as? String else { return nil }
        return sub.split(separator: "|").last.map(String.init)
    }

    private static func parseDate(_ text: String?) -> Date? {
        guard let text else { return nil }
        if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return date
        }
        return try? Date(text, strategy: .iso8601)
    }

    private struct Summary: Decodable {
        let billingCycleEnd: String?
        let isUnlimited: Bool
        let individualUsage: Usage?

        enum CodingKeys: String, CodingKey {
            case billingCycleEnd, isUnlimited, individualUsage
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            billingCycleEnd = try container.decodeIfPresent(String.self, forKey: .billingCycleEnd)
            isUnlimited = try container.decodeIfPresent(Bool.self, forKey: .isUnlimited) ?? false
            individualUsage = try container.decodeIfPresent(Usage.self, forKey: .individualUsage)
        }
    }

    private struct Period: Decodable {
        let billingCycleStart: Double?
        let billingCycleEnd: Double?
        let enabled: Bool?
        let planUsage: PlanUsage?

        enum CodingKeys: String, CodingKey {
            case billingCycleStart, billingCycleEnd, enabled, planUsage
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            billingCycleStart = Self.milliseconds(container, .billingCycleStart)
            billingCycleEnd = Self.milliseconds(container, .billingCycleEnd)
            enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled)
            planUsage = try container.decodeIfPresent(PlanUsage.self, forKey: .planUsage)
        }

        /// Cursor sends 64-bit times as strings of milliseconds; accept a plain number too.
        private static func milliseconds(_ container: KeyedDecodingContainer<CodingKeys>,
                                         _ key: CodingKeys) -> Double? {
            if let text = try? container.decodeIfPresent(String.self, forKey: key) { return Double(text) }
            return try? container.decodeIfPresent(Double.self, forKey: key)
        }
    }

    private struct PlanUsage: Decodable {
        let totalPercentUsed: Double?
        let used: Double?
        let limit: Double?
    }

    private struct Usage: Decodable {
        let plan: Plan?
    }

    private struct Plan: Decodable {
        let enabled: Bool
        let used: Double
        let limit: Double?
        let totalPercentUsed: Double?
    }
}
