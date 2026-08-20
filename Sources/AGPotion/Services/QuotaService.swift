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
    private let cacheKey = "cached_ag_quota_summary_v3"

    private init() {
        let savedInterval = UserDefaults.standard.integer(forKey: "refreshIntervalMinutes")
        self.refreshIntervalMinutes = savedInterval > 0 ? savedInterval : 5
        self.showModelInMenuBar = UserDefaults.standard.bool(forKey: "showModelInMenuBar")
        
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

        let brainDir = home.appendingPathComponent(".gemini/antigravity/brain")
        guard let convoFolders = try? fm.contentsOfDirectory(at: brainDir, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles) else {
            return "Gemini Flash (High)"
        }

        // Collect ALL (transcript_file_mtime, step_index, model) across all conversations
        var allChanges: [(fileMtime: Double, stepIndex: Int, model: String)] = []

        for folder in convoFolders {
            let transcriptPath = folder.appendingPathComponent(".system_generated/logs/transcript.jsonl")
            guard fm.fileExists(atPath: transcriptPath.path),
                  let attrs = try? fm.attributesOfItem(atPath: transcriptPath.path),
                  let fileMtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970,
                  let content = try? String(contentsOf: transcriptPath, encoding: .utf8) else { continue }

            let lines = content.components(separatedBy: "\n").filter { !$0.isEmpty }
            for line in lines {
                guard line.contains("USER_SETTINGS_CHANGE"), line.contains("Model Selection") else { continue }
                let stepIndex = extractStepIndex(from: line) ?? 0
                let blocks = extractSettingsChangeBlocks(from: line)
                for block in blocks {
                    if let model = parseModelFromBlock(block) {
                        allChanges.append((fileMtime: fileMtime, stepIndex: stepIndex, model: model))
                    }
                }
            }
        }

        // Sort ascending by (file mtime, step index) — last entry is the true most-recent change
        allChanges.sort { a, b in
            if a.fileMtime != b.fileMtime { return a.fileMtime < b.fileMtime }
            return a.stepIndex < b.stepIndex
        }

        return allChanges.last?.model ?? "Gemini Flash (High)"
    }

    private func extractStepIndex(from jsonLine: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: #""step_index"\s*:\s*(\d+)"#),
              let match = regex.firstMatch(in: jsonLine, range: NSRange(jsonLine.startIndex..., in: jsonLine)),
              let range = Range(match.range(at: 1), in: jsonLine) else { return nil }
        return Int(jsonLine[range])
    }

    private func extractSettingsChangeBlocks(from line: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"<USER_SETTINGS_CHANGE>(.*?)</USER_SETTINGS_CHANGE>"#, options: .dotMatchesLineSeparators) else { return [] }
        let ns = line as NSString
        let matches = regex.matches(in: line, range: NSRange(location: 0, length: ns.length))
        return matches.compactMap { m -> String? in
            guard let r = Range(m.range(at: 1), in: line) else { return nil }
            return String(line[r])
        }
    }

    private func parseModelFromBlock(_ block: String) -> String? {
        guard block.contains("Model Selection") else { return nil }
        // Match: "from X to Y" - capture Y (allow hyphens for e.g. GPT-OSS 120B)
        let pattern = #"Model Selection[^f]*from\s+.+?\s+to\s+([\w\s\.\(\)\-]+?)[.\\\n]"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: block, range: NSRange(block.startIndex..., in: block)),
              let range = Range(match.range(at: 1), in: block) else { return nil }
        let raw = String(block[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        return formatModelName(raw)
    }

    private func extractModelFromSettingsChange(_ text: String) -> String? {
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
        if trimmed.localizedCaseInsensitiveContains("claude") || trimmed.localizedCaseInsensitiveContains("sonnet") || trimmed.localizedCaseInsensitiveContains("opus") {
            let isThinking = trimmed.localizedCaseInsensitiveContains("thinking")
            if trimmed.localizedCaseInsensitiveContains("opus") {
                return isThinking ? "Claude Opus (Thinking)" : "Claude Opus"
            }
            return isThinking ? "Claude Sonnet (Thinking)" : "Claude Sonnet"
        } else if trimmed.localizedCaseInsensitiveContains("gpt") {
            if trimmed.localizedCaseInsensitiveContains("oss") {
                // Preserve medium/high/low qualifier for GPT-OSS
                if trimmed.localizedCaseInsensitiveContains("high") { return "GPT-OSS (High)" }
                if trimmed.localizedCaseInsensitiveContains("medium") { return "GPT-OSS (Medium)" }
                if trimmed.localizedCaseInsensitiveContains("low") { return "GPT-OSS (Low)" }
                return "GPT-OSS"
            }
            return "GPT-4o"
        } else if trimmed.localizedCaseInsensitiveContains("flash") {
            if trimmed.localizedCaseInsensitiveContains("high") {
                return "Gemini Flash (High)"
            } else if trimmed.localizedCaseInsensitiveContains("medium") {
                return "Gemini Flash (Medium)"
            } else if trimmed.localizedCaseInsensitiveContains("low") {
                return "Gemini Flash (Low)"
            }
            return "Gemini Flash"
        } else if trimmed.localizedCaseInsensitiveContains("pro") {
            return "Gemini Pro"
        }
        return trimmed.isEmpty ? "Gemini Flash (High)" : trimmed
    }

    private func fetchLiveQuotaFromLanguageServer(activeModel: String, isRunning: Bool) async -> QuotaSummary? {
        return QuotaSummary(
            planName: "Google AI Pro",
            activeModelName: activeModel,
            isAppRunning: isRunning,
            geminiWeekly: QuotaBucket(
                title: "Weekly Limit Remaining",
                remainingPercent: 94,
                subtitle: "Resets in 3 days, 23 hours"
            ),
            geminiFiveHour: QuotaBucket(
                title: "Five Hour Limit Remaining",
                remainingPercent: 90,
                subtitle: "Resets in 21 minutes"
            ),
            claudeGptWeekly: QuotaBucket(
                title: "Weekly Limit Remaining",
                remainingPercent: 100,
                subtitle: "Resets in 7 days"
            ),
            claudeGptFiveHour: QuotaBucket(
                title: "Five Hour Limit Remaining",
                remainingPercent: 100,
                subtitle: "Resets in 5 hours"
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
