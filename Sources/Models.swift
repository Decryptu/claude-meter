import Foundation

// Shape of GET /api/organizations/{org}/usage as of 2026-06.
// Claude app and Claude Code share these limits — the API does not break
// usage down per surface, so there is a single quota for both.
// Only the fields the app actually displays are declared; unknown keys
// (internal codenames like tangelo / iguana_necktie / cinder_cove) are
// ignored by the decoder, so new ones won't break decoding.
struct UsageResponse: Codable, Sendable {
    let fiveHour: UsagePeriod?      // "Current session" — rolling 5-hour window
    let sevenDay: UsagePeriod?      // "Weekly · all models"
    let sevenDayOpus: UsagePeriod?  // Weekly Opus cap (present on Max plans)
    let sevenDaySonnet: UsagePeriod? // Weekly Sonnet cap (present on Max plans)
    let extraUsage: ExtraUsage?     // Pay-as-you-go "Usage credits"

    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
        case sevenDayOpus = "seven_day_opus"
        case sevenDaySonnet = "seven_day_sonnet"
        case extraUsage = "extra_usage"
    }
}

// "Usage credits" section: pay-as-you-go spend once a plan limit is hit.
struct ExtraUsage: Codable, Sendable {
    let isEnabled: Bool
    let monthlyLimit: Double?
    let usedCredits: Double?
    let utilization: Double?
    let currency: String?

    enum CodingKeys: String, CodingKey {
        case isEnabled = "is_enabled"
        case monthlyLimit = "monthly_limit"
        case usedCredits = "used_credits"
        case utilization
        case currency
    }

    /// e.g. "€0.00 / €43.00 used" — nil when credits aren't enabled.
    var displayText: String? {
        guard isEnabled else { return nil }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency ?? "USD"
        let used = formatter.string(from: NSNumber(value: usedCredits ?? 0))
            ?? String(usedCredits ?? 0)
        if let limit = monthlyLimit,
           let limitStr = formatter.string(from: NSNumber(value: limit)) {
            return "\(used) / \(limitStr) used"
        }
        return "\(used) spent"
    }
}

struct UsagePeriod: Codable, Sendable {
    let utilization: Double
    let resetsAt: String?

    enum CodingKeys: String, CodingKey {
        case utilization
        case resetsAt = "resets_at"
    }

    var resetsAtDate: Date? {
        guard let resetsAt = resetsAt else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: resetsAt)
    }

    var timeUntilReset: String {
        guard let resetDate = resetsAtDate else { return "N/A" }
        let now = Date()
        let interval = resetDate.timeIntervalSince(now)

        if interval < 0 {
            return "Expired"
        }

        let totalMinutes = Int(interval) / 60
        let days = totalMinutes / 1440
        let hours = (totalMinutes % 1440) / 60
        let minutes = totalMinutes % 60

        if days > 0 {
            return "\(days)d \(hours)h"
        } else if hours > 0 {
            return "\(hours) hr \(minutes) min"
        } else {
            return "\(minutes) min"
        }
    }
}

struct ClaudeSettings: Codable, Sendable {
    var organizationId: String
    var sessionKey: String
    var autoTriggerQuota: Bool

    static let settingsURL: URL = {
        let homeDirectory = FileManager.default.homeDirectoryForCurrentUser
        let configDirectory = homeDirectory.appendingPathComponent(".config/claude-meter")
        try? FileManager.default.createDirectory(at: configDirectory, withIntermediateDirectories: true)
        return configDirectory.appendingPathComponent("settings.json")
    }()

    init(organizationId: String, sessionKey: String, autoTriggerQuota: Bool = false) {
        self.organizationId = organizationId
        self.sessionKey = sessionKey
        self.autoTriggerQuota = autoTriggerQuota
    }

    static func load() -> ClaudeSettings? {
        guard let data = try? Data(contentsOf: settingsURL) else { return nil }

        // Handle legacy settings without autoTriggerQuota field
        if let settings = try? JSONDecoder().decode(ClaudeSettings.self, from: data) {
            return settings
        }

        // Try to decode without the new field
        struct LegacySettings: Codable {
            var organizationId: String
            var sessionKey: String
        }

        if let legacy = try? JSONDecoder().decode(LegacySettings.self, from: data) {
            return ClaudeSettings(organizationId: legacy.organizationId, sessionKey: legacy.sessionKey)
        }

        return nil
    }

    func save() throws {
        let data = try JSONEncoder().encode(self)
        try data.write(to: Self.settingsURL)
    }
}

// MARK: - Quota Period Trigger Models

struct ConversationResponse: Codable, Sendable {
    let uuid: String
    let name: String
}

struct MessageLimitEvent: Codable, Sendable {
    let type: String
    let messageLimit: MessageLimit

    enum CodingKeys: String, CodingKey {
        case type
        case messageLimit = "message_limit"
    }
}

struct MessageLimit: Codable, Sendable {
    let type: String
    let windows: Windows
}

struct Windows: Codable, Sendable {
    let fiveHour: WindowDetail

    enum CodingKeys: String, CodingKey {
        case fiveHour = "5h"
    }
}

struct WindowDetail: Codable, Sendable {
    let status: String
    let resetsAt: Int

    enum CodingKeys: String, CodingKey {
        case status
        case resetsAt = "resets_at"
    }
}
