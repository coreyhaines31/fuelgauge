import Foundation

public struct CodexAccountStatus: Sendable {
    public let readings: [Reading]
    public let resetCredits: ResetCredits?
    public let checkedAt: Date

    public static func decode(_ data: Data, account: String? = nil, now: Date = Date()) throws -> Self {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let response = try decoder.decode(Response.self, from: data)
        let buckets: [(String, Bucket)]
        if let limits = response.rateLimitsByLimitId, !limits.isEmpty {
            buckets = limits.sorted { $0.key < $1.key }
        } else if let limits = response.rateLimits {
            buckets = [(limits.limitId ?? "codex", limits)]
        } else {
            buckets = []
        }
        let readings = buckets.flatMap { name, bucket in
            [bucket.primary, bucket.secondary].compactMap { window -> Reading? in
                guard let window, let minutes = window.windowDurationMins, minutes > 0,
                      let reset = window.resetsAt, reset.isFinite, reset > 0,
                      window.usedPercent.isFinite, (0...100).contains(window.usedPercent) else { return nil }
                return Reading(provider: .codex, limit: "\(bucket.limitId ?? name)-\(minutes)",
                               windowMinutes: minutes, usedPercent: window.usedPercent,
                               resetsAt: Date(timeIntervalSince1970: reset), at: now, account: account)
            }
        }
        let credits = response.rateLimitResetCredits.flatMap { $0.availableCount >= 0 ? $0 : nil }
        return Self(readings: readings, resetCredits: credits, checkedAt: now)
    }

    private struct Response: Decodable {
        let rateLimits: Bucket?
        let rateLimitsByLimitId: [String: Bucket]?
        let rateLimitResetCredits: ResetCredits?
    }

    private struct Bucket: Decodable {
        let limitId: String?
        let primary: Window?
        let secondary: Window?
    }

    private struct Window: Decodable {
        let usedPercent: Double
        let windowDurationMins: Int?
        let resetsAt: Double?
    }
}
