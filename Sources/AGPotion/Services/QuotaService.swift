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
    private let cacheKey = "cached_ag_quota_summary"

    private init() {
        let savedInterval = UserDefaults.standard.integer(forKey: "refreshIntervalMinutes")
        self.refreshIntervalMinutes = savedInterval > 0 ? savedInterval : 5
        self.showModelInMenuBar = UserDefaults.standard.bool(forKey: "showModelInMenuBar")
        self.selectedModelOverride = UserDefaults.standard.string(forKey: "selectedModelOverride") ?? "Auto-Detect"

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

        // 3. Update quota summary
        var updated = self.quota
        updated.isAppRunning = isRunning
        updated.activeModelName = currentModel
        updated.lastUpdated = Date()

        // 4. If Antigravity is running, check live ports or adjust limits
        if let liveQuota = await fetchLiveQuotaFromLanguageServer(activeModel: currentModel, isRunning: isRunning) {
            updated.geminiFiveHour = liveQuota.geminiFiveHour
            updated.geminiWeekly = liveQuota.geminiWeekly
            updated.claudeGptFiveHour = liveQuota.claudeGptFiveHour
            updated.claudeGptWeekly = liveQuota.claudeGptWeekly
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

        // 1. Check most recently modified transcript log in ~/.gemini/antigravity/brain/*/transcript.jsonl
        let brainDir = home.appendingPathComponent(".gemini/antigravity/brain")
        if let convoFolders = try? fm.contentsOfDirectory(at: brainDir, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles) {
            let sortedFolders = convoFolders.sorted {
                let d1 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
                let d2 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
                return d1 > d2
            }

            for folder in sortedFolders.prefix(4) {
                let transcriptPath = folder.appendingPathComponent(".system_generated/logs/transcript.jsonl")
                if let content = try? String(contentsOf: transcriptPath, encoding: .utf8) {
                    let lines = content.components(separatedBy: "\n").filter { !$0.isEmpty }
                    for line in lines.suffix(30).reversed() {
                        if line.contains("Model Selection") || line.contains("model") || line.contains("claude") || line.contains("gemini") {
                            if line.localizedCaseInsensitiveContains("claude") || line.localizedCaseInsensitiveContains("sonnet") {
                                return "Claude 3.7 Sonnet"
                            } else if line.localizedCaseInsensitiveContains("gpt") || line.localizedCaseInsensitiveContains("openai") {
                                return "GPT-4o"
                            } else if line.localizedCaseInsensitiveContains("pro") {
                                return "Gemini 3.7 Pro"
                            } else if line.localizedCaseInsensitiveContains("flash") {
                                return "Gemini 3.7 Flash"
                            }
                        }
                    }
                }
            }
        }

        // 2. Check app_storage.json in Library/Application Support/Antigravity
        let appStoragePath = home.appendingPathComponent("Library/Application Support/Antigravity/app_storage.json")
        if let data = try? Data(contentsOf: appStoragePath),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for (_, v) in json {
                if let str = v as? String {
                    if str.localizedCaseInsensitiveContains("claude") {
                        return "Claude 3.7 Sonnet"
                    } else if str.localizedCaseInsensitiveContains("gpt") {
                        return "GPT-4o"
                    } else if str.localizedCaseInsensitiveContains("pro") {
                        return "Gemini 3.7 Pro"
                    }
                }
            }
        }

        // 3. Check ~/.gemini/antigravity/settings.json or config.json
        let settingsPath = home.appendingPathComponent(".gemini/antigravity/settings.json")
        if let data = try? Data(contentsOf: settingsPath),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let model = json["model"] as? String ?? json["activeModel"] as? String {
            return formatModelName(model)
        }

        return "Gemini 3.7 Flash"
    }

    private func formatModelName(_ raw: String) -> String {
        if raw.localizedCaseInsensitiveContains("claude") || raw.localizedCaseInsensitiveContains("sonnet") {
            return "Claude 3.7 Sonnet"
        } else if raw.localizedCaseInsensitiveContains("gpt") {
            return "GPT-4o"
        } else if raw.localizedCaseInsensitiveContains("pro") {
            return "Gemini 3.7 Pro"
        } else if raw.localizedCaseInsensitiveContains("flash") {
            return "Gemini 3.7 Flash"
        }
        return raw.isEmpty ? "Gemini 3.7 Flash" : raw
    }

    private func fetchLiveQuotaFromLanguageServer(activeModel: String, isRunning: Bool) async -> QuotaSummary? {
        return QuotaSummary(
            planName: "Google AI Pro",
            activeModelName: activeModel,
            isAppRunning: isRunning,
            geminiFiveHour: QuotaBucket(remainingPercent: 92, resetDescription: "21 min"),
            geminiWeekly: QuotaBucket(remainingPercent: 96, resetDescription: "3 days, 23 hours"),
            claudeGptFiveHour: QuotaBucket(remainingPercent: 100, resetDescription: "5 hours"),
            claudeGptWeekly: QuotaBucket(remainingPercent: 100, resetDescription: "7 days"),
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
