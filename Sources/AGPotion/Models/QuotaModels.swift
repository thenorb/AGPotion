import Foundation

public struct QuotaBucket: Equatable, Codable {
    public var remainingPercent: Int
    public var resetDescription: String
    public var resetDate: Date?

    public init(remainingPercent: Int, resetDescription: String, resetDate: Date? = nil) {
        self.remainingPercent = remainingPercent
        self.resetDescription = resetDescription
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
    public var geminiFiveHour: QuotaBucket
    public var geminiWeekly: QuotaBucket
    public var claudeGptFiveHour: QuotaBucket
    public var claudeGptWeekly: QuotaBucket
    public var creditOveragesEnabled: Bool
    public var lastUpdated: Date

    public init(
        planName: String = "Google AI Pro",
        activeModelName: String = "Gemini 3.7 Flash",
        isAppRunning: Bool = true,
        geminiFiveHour: QuotaBucket = QuotaBucket(remainingPercent: 92, resetDescription: "21 min"),
        geminiWeekly: QuotaBucket = QuotaBucket(remainingPercent: 96, resetDescription: "3 days, 23 hours"),
        claudeGptFiveHour: QuotaBucket = QuotaBucket(remainingPercent: 100, resetDescription: "5 hours"),
        claudeGptWeekly: QuotaBucket = QuotaBucket(remainingPercent: 100, resetDescription: "7 days"),
        creditOveragesEnabled: Bool = false,
        lastUpdated: Date = Date()
    ) {
        self.planName = planName
        self.activeModelName = activeModelName
        self.isAppRunning = isAppRunning
        self.geminiFiveHour = geminiFiveHour
        self.geminiWeekly = geminiWeekly
        self.claudeGptFiveHour = claudeGptFiveHour
        self.claudeGptWeekly = claudeGptWeekly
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

    public var secondaryActiveBucket: QuotaBucket {
        isClaudeOrGPT ? claudeGptWeekly : geminiWeekly
    }

    public var primaryFamilyName: String {
        isClaudeOrGPT ? "Claude & GPT" : "Gemini"
    }

    public var secondaryFamilyName: String {
        isClaudeOrGPT ? "Gemini" : "Claude & GPT"
    }

    public var otherFamilyFiveHourBucket: QuotaBucket {
        isClaudeOrGPT ? geminiFiveHour : claudeGptFiveHour
    }

    public var otherFamilyWeeklyBucket: QuotaBucket {
        isClaudeOrGPT ? geminiWeekly : claudeGptWeekly
    }
}
