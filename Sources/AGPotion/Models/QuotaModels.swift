import Foundation

public struct QuotaBucket: Equatable, Codable {
    public var title: String
    public var remainingPercent: Int
    public var subtitle: String
    public var resetDate: Date?

    public init(
        title: String = "Limit Remaining",
        remainingPercent: Int,
        subtitle: String = "",
        resetDate: Date? = nil
    ) {
        self.title = title
        self.remainingPercent = remainingPercent
        self.subtitle = subtitle
        self.resetDate = resetDate
    }

    public var progressFraction: Double {
        return Double(max(0, min(100, remainingPercent))) / 100.0
    }
}

public struct QuotaSummary: Equatable, Codable {
    public var planName: String
    public var activeModelName: String
    public var isAppRunning: Bool
    public var geminiWeekly: QuotaBucket
    public var geminiFiveHour: QuotaBucket
    public var claudeGptWeekly: QuotaBucket
    public var claudeGptFiveHour: QuotaBucket
    public var creditOveragesEnabled: Bool
    public var lastUpdated: Date

    public init(
        planName: String = "Google AI Pro",
        activeModelName: String = "Gemini 3.7 Flash (High)",
        isAppRunning: Bool = true,
        geminiWeekly: QuotaBucket = QuotaBucket(
            title: "Weekly Limit Remaining",
            remainingPercent: 94,
            subtitle: "You have used some of your weekly limit, it will fully refresh in 3 days, 23 hours."
        ),
        geminiFiveHour: QuotaBucket = QuotaBucket(
            title: "Five Hour Limit Remaining",
            remainingPercent: 90,
            subtitle: "You have used some of your 5-hour limit, it will fully refresh in 21 minutes."
        ),
        claudeGptWeekly: QuotaBucket = QuotaBucket(
            title: "Weekly Limit Remaining",
            remainingPercent: 100,
            subtitle: "Full weekly limit available."
        ),
        claudeGptFiveHour: QuotaBucket = QuotaBucket(
            title: "Five Hour Limit Remaining",
            remainingPercent: 100,
            subtitle: "Full 5-hour limit available."
        ),
        creditOveragesEnabled: Bool = false,
        lastUpdated: Date = Date()
    ) {
        self.planName = planName
        self.activeModelName = activeModelName
        self.isAppRunning = isAppRunning
        self.geminiWeekly = geminiWeekly
        self.geminiFiveHour = geminiFiveHour
        self.claudeGptWeekly = claudeGptWeekly
        self.claudeGptFiveHour = claudeGptFiveHour
        self.creditOveragesEnabled = creditOveragesEnabled
        self.lastUpdated = lastUpdated
    }

    public var isClaudeOrGPT: Bool {
        let name = activeModelName.lowercased()
        return name.contains("claude") || name.contains("gpt") || name.contains("openai") || name.contains("anthropic")
    }

    public var primaryActiveBucket: QuotaBucket {
        isClaudeOrGPT ? claudeGptFiveHour : geminiFiveHour
    }
}
