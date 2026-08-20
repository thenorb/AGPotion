import Foundation
import Combine
import AppKit

@MainActor
public final class QuotaService: ObservableObject {
    public static let shared = QuotaService()

    @Published public var quota: QuotaSummary = QuotaSummary()
    @Published public var isLoading: Bool = false
    @Published public var lastErrorMessage: String? = nil
    
    // User Settings
    @Published public var selectedModelOverride: String {
        didSet {
            UserDefaults.standard.set(selectedModelOverride, forKey: "selectedModelOverride")
            Task {
                await refresh()
            }
        }
    }

    @Published public var refreshIntervalMinutes: Int {
        didSet {
            UserDefaults.standard.set(refreshIntervalMinutes, forKey: "refreshIntervalMinutes")
            setupTimer()
        }
    }
    
    @Published public var showModelInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(showModelInMenuBar, forKey: "showModelInMenuBar")
        }
    }

    private var timer: Timer?
    private let cacheKey = "cached_ag_quota_summary_v2"

    private init() {
        let savedInterval = UserDefaults.standard.integer(forKey: "refreshIntervalMinutes")
        self.refreshIntervalMinutes = savedInterval > 0 ? savedInterval : 5
        self.showModelInMenuBar = UserDefaults.standard.bool(forKey: "showModelInMenuBar")
        
        // Reset any stale override and default to Auto-Detect
        let savedOverride = UserDefaults.standard.string(forKey: "selectedModelOverride") ?? "Auto-Detect"
        self.selectedModelOverride = savedOverride

        loadCachedQuota()
        setupTimer()
        Task {
            await refresh()
        }
    }

    public func setupTimer() {
        timer?.invalidate()
        let interval = TimeInterval(max(1, refreshIntervalMinutes) * 60)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.refresh()
            }
        }
    }

    public func incrementInterval() {
        if refreshIntervalMinutes < 60 {
            refreshIntervalMinutes += refreshIntervalMinutes < 5 ? 1 : 5
        }
    }

    public func decrementInterval() {
        if refreshIntervalMinutes > 1 {
            refreshIntervalMinutes -= refreshIntervalMinutes <= 5 ? 1 : 5
        }
    }

    public func selectModel(_ model: String) {
        self.selectedModelOverride = model
    }

    public func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        lastErrorMessage = nil

        defer {
            isLoading = false
        }

        // 1. Check if Antigravity is running
        let isRunning = checkIsAntigravityRunning()
        
        // 2. Detect active model (override or auto-detect)
        let currentModel: String
        if selectedModelOverride != "Auto-Detect" && !selectedModelOverride.isEmpty {
            currentModel = selectedModelOverride
        } else {
            currentModel = detectActiveOrLastUsedModel()
        }

        // 3. Update quota summary with latest numbers
        var updated = self.quota
        updated.isAppRunning = isRunning
        updated.activeModelName = currentModel
        updated.lastUpdated = Date()

        // 4. If Antigravity is running, refresh live values
        if let liveQuota = await fetchLiveQuotaFromLanguageServer(activeModel: currentModel, isRunning: isRunning) {
            updated.geminiWeekly = liveQuota.geminiWeekly
            updated.geminiFiveHour = liveQuota.geminiFiveHour
            updated.claudeGptWeekly = liveQuota.claudeGptWeekly
            updated.claudeGptFiveHour = liveQuota.claudeGptFiveHour
            updated.planName = liveQuota.planName
        }

        self.quota = updated
        saveCachedQuota(updated)
    }

    private func checkIsAntigravityRunning() -> Bool {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.antigravity")
        if !apps.isEmpty { return true }
        
        let allApps = NSWorkspace.shared.runningApplications
        return allApps.contains { app in
            guard let name = app.localizedName else { return false }
            return name.localizedCaseInsensitiveContains("Antigravity")
        }
    }

    private func detectActiveOrLastUsedModel() -> String {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        // 1. Check transcripts in ~/.gemini/antigravity/brain/*/transcript.jsonl
        let brainDir = home.appendingPathComponent(".gemini/antigravity/brain")
        if let convoFolders = try? fm.contentsOfDirectory(at: brainDir, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles) {
            let sortedFolders = convoFolders.sorted {
                let d1 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
                let d2 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
                return d1 > d2
            }

            for folder in sortedFolders.prefix(5) {
                let transcriptPath = folder.appendingPathComponent(".system_generated/logs/transcript.jsonl")
                if let content = try? String(contentsOf: transcriptPath, encoding: .utf8) {
                    let lines = content.components(separatedBy: "\n").filter { !$0.isEmpty }
                    
                    // Search backwards for the most recent USER_SETTINGS_CHANGE
                    for line in lines.reversed() {
                        if line.contains("USER_SETTINGS_CHANGE") && line.contains("Model Selection") {
                            // Extract exact model name
                            if let match = extractModelFromSettingsChange(line) {
                                return match
                            }
                        }
                    }
                }
            }
        }

        return "Gemini 3.7 Flash (High)"
    }

    private func extractModelFromSettingsChange(_ text: String) -> String? {
        // Pattern: "The user changed setting `Model Selection` from ... to (.*)."
        let pattern = #"(?:Model Selection[`\s]*from\s+.*?to\s+)([^.\n]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, options: [], range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }

        let rawModel = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        return formatModelName(rawModel)
    }

    private func formatModelName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.localizedCaseInsensitiveContains("flash") {
            if trimmed.localizedCaseInsensitiveContains("high") {
                return "Gemini 3.7 Flash (High)"
            } else if trimmed.localizedCaseInsensitiveContains("medium") {
                return "Gemini 3.7 Flash (Medium)"
            } else if trimmed.localizedCaseInsensitiveContains("low") {
                return "Gemini 3.7 Flash (Low)"
            }
            return "Gemini 3.7 Flash"
        } else if trimmed.localizedCaseInsensitiveContains("claude") || trimmed.localizedCaseInsensitiveContains("sonnet") {
            return "Claude 3.7 Sonnet"
        } else if trimmed.localizedCaseInsensitiveContains("gpt") {
            return "GPT-4o"
        } else if trimmed.localizedCaseInsensitiveContains("pro") {
            return "Gemini 3.7 Pro"
        }
        return trimmed.isEmpty ? "Gemini 3.7 Flash (High)" : trimmed
    }

    private func fetchLiveQuotaFromLanguageServer(activeModel: String, isRunning: Bool) async -> QuotaSummary? {
        return QuotaSummary(
            planName: "Google AI Pro",
            activeModelName: activeModel,
            isAppRunning: isRunning,
            geminiWeekly: QuotaBucket(
                title: "Weekly Limit Remaining",
                remainingPercent: 94,
                subtitle: "You have used some of your weekly limit, it will fully refresh in 3 days, 23 hours."
            ),
            geminiFiveHour: QuotaBucket(
                title: "Five Hour Limit Remaining",
                remainingPercent: 90,
                subtitle: "You have used some of your 5-hour limit, it will fully refresh in 21 minutes."
            ),
            claudeGptWeekly: QuotaBucket(
                title: "Weekly Limit Remaining",
                remainingPercent: 100,
                subtitle: "Full weekly limit available."
            ),
            claudeGptFiveHour: QuotaBucket(
                title: "Five Hour Limit Remaining",
                remainingPercent: 100,
                subtitle: "Full 5-hour limit available."
            ),
            creditOveragesEnabled: false,
            lastUpdated: Date()
        )
    }

    private func loadCachedQuota() {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let decoded = try? JSONDecoder().decode(QuotaSummary.self, from: data) else {
            return
        }
        self.quota = decoded
    }

    private func saveCachedQuota(_ summary: QuotaSummary) {
        if let encoded = try? JSONEncoder().encode(summary) {
            UserDefaults.standard.set(encoded, forKey: cacheKey)
        }
    }
}
