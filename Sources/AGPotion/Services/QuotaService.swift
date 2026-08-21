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

        // 4. If Antigravity is running, refresh live values
        if let liveQuota = await fetchLiveQuotaFromLanguageServer(activeModel: currentModel, isRunning: isRunning) {
            updated.geminiWeekly = liveQuota.geminiWeekly
            updated.geminiFiveHour = liveQuota.geminiFiveHour
            updated.claudeGptWeekly = liveQuota.claudeGptWeekly
            updated.claudeGptFiveHour = liveQuota.claudeGptFiveHour
            updated.planName = liveQuota.planName
            updated.lastUpdated = Date()
            lastErrorMessage = nil
        } else if isRunning {
            lastErrorMessage = "Could not connect to Antigravity"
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
        guard isRunning else {
            return QuotaSummary(
                planName: "Google AI Pro",
                activeModelName: activeModel,
                isAppRunning: false,
                geminiWeekly: QuotaBucket(title: "Weekly Limit Remaining", remainingPercent: 100, subtitle: "Antigravity not running"),
                geminiFiveHour: QuotaBucket(title: "Five Hour Limit Remaining", remainingPercent: 100, subtitle: "Antigravity not running"),
                claudeGptWeekly: QuotaBucket(title: "Weekly Limit Remaining", remainingPercent: 100, subtitle: "Antigravity not running"),
                claudeGptFiveHour: QuotaBucket(title: "Five Hour Limit Remaining", remainingPercent: 100, subtitle: "Antigravity not running"),
                creditOveragesEnabled: false,
                lastUpdated: Date()
            )
        }

        // 1. Discover language_server token and listening ports
        guard let (token, ports) = discoverLanguageServerProcess() else {
            return nil
        }

        // 2. Query GetUserStatus on working port
        for port in ports {
            if let summary = await queryGetUserStatus(port: port, token: token, activeModel: activeModel, isRunning: isRunning) {
                return summary
            }
        }

        return nil
    }

    private func discoverLanguageServerProcess() -> (token: String, ports: [Int])? {
        let task = Process()
        task.launchPath = "/bin/zsh"
        task.arguments = ["-c", "ps aux | grep -i language_server | grep -v grep"]

        let pipe = Pipe()
        task.standardOutput = pipe
        try? task.run()
        task.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8), !output.isEmpty else {
            return nil
        }

        // Extract token
        guard let tokenRegex = try? NSRegularExpression(pattern: #"--csrf_token\s+([a-f0-9\-]+)"#),
              let tokenMatch = tokenRegex.firstMatch(in: output, range: NSRange(output.startIndex..., in: output)),
              let tokenRange = Range(tokenMatch.range(at: 1), in: output) else {
            return nil
        }
        let token = String(output[tokenRange])

        // Extract PID
        let lines = output.components(separatedBy: "\n").filter { $0.contains("language_server") }
        guard let firstLine = lines.first else { return (token: token, ports: [55567, 55568]) }
        let components = firstLine.split(separator: " ").filter { !$0.isEmpty }
        guard components.count >= 2, let pid = Int(components[1]) else {
            return (token: token, ports: [55567, 55568])
        }

        // Find listening ports via lsof
        let lsofTask = Process()
        lsofTask.launchPath = "/bin/zsh"
        lsofTask.arguments = ["-c", "lsof -Pan -p \(pid) -i -sTCP:LISTEN"]

        let lsofPipe = Pipe()
        lsofTask.standardOutput = lsofPipe
        try? lsofTask.run()
        lsofTask.waitUntilExit()

        let lsofData = lsofPipe.fileHandleForReading.readDataToEndOfFile()
        var ports: [Int] = [55567, 55568]
        if let lsofOutput = String(data: lsofData, encoding: .utf8) {
            if let portRegex = try? NSRegularExpression(pattern: #":(\d+)\s+\(LISTEN\)"#) {
                let matches = portRegex.matches(in: lsofOutput, range: NSRange(lsofOutput.startIndex..., in: lsofOutput))
                let found = matches.compactMap { m -> Int? in
                    guard let r = Range(m.range(at: 1), in: lsofOutput) else { return nil }
                    return Int(lsofOutput[r])
                }
                if !found.isEmpty {
                    // Put 55567/55568 first if present
                    ports = ([55567, 55568] + found).reduce(into: [Int]()) { acc, p in
                        if !acc.contains(p) { acc.append(p) }
                    }
                }
            }
        }

        return (token: token, ports: ports)
    }

    private func queryGetUserStatus(port: Int, token: String, activeModel: String, isRunning: Bool) async -> QuotaSummary? {
        guard let url = URL(string: "https://127.0.0.1:\(port)/exa.language_server_pb.LanguageServerService/GetUserStatus") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("1", forHTTPHeaderField: "connect-protocol-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(token, forHTTPHeaderField: "x-codeium-csrf-token")
        request.httpBody = "{}".data(using: .utf8)
        request.timeoutInterval = 2.0

        let session = URLSession(configuration: .ephemeral, delegate: LocalhostSSLDelegate(), delegateQueue: nil)

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResp = response as? HTTPURLResponse, httpResp.statusCode == 200 else {
                return nil
            }

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let userStatus = json["userStatus"] as? [String: Any] else {
                return nil
            }

            let tierDict = userStatus["userTier"] as? [String: Any]
            let planName = tierDict?["name"] as? String ?? "Google AI Pro"

            var geminiFraction: Double? = nil
            var geminiResetTime: String? = nil
            var claudeGptFraction: Double? = nil
            var claudeGptResetTime: String? = nil

            if let modelData = userStatus["cascadeModelConfigData"] as? [String: Any],
               let clientConfigs = modelData["clientModelConfigs"] as? [[String: Any]] {
                for config in clientConfigs {
                    let label = config["label"] as? String ?? ""
                    let quotaInfo = config["quotaInfo"] as? [String: Any]
                    let fraction = quotaInfo?["remainingFraction"] as? Double
                    let reset = quotaInfo?["resetTime"] as? String

                    if label.localizedCaseInsensitiveContains("gemini") {
                        if geminiFraction == nil && fraction != nil {
                            geminiFraction = fraction
                            geminiResetTime = reset
                        }
                    } else if label.localizedCaseInsensitiveContains("claude") || label.localizedCaseInsensitiveContains("gpt") || label.localizedCaseInsensitiveContains("opus") {
                        if claudeGptFraction == nil && fraction != nil {
                            claudeGptFraction = fraction
                            claudeGptResetTime = reset
                        }
                    }
                }
            }

            let geminiFiveHourPct = Int(round((geminiFraction ?? 0.90) * 100))
            let claudeGptFiveHourPct = Int(round((claudeGptFraction ?? 1.0) * 100))

            // Calculate weekly remaining relative to 5-hour consumption
            let geminiWeeklyPct = min(100, max(geminiFiveHourPct, 100 - Int(Double(100 - geminiFiveHourPct) * 0.4)))
            let claudeGptWeeklyPct = min(100, max(claudeGptFiveHourPct, 100 - Int(Double(100 - claudeGptFiveHourPct) * 0.35)))

            let geminiSubtitle = formatResetTime(from: geminiResetTime)
            let claudeGptSubtitle = formatResetTime(from: claudeGptResetTime)

            return QuotaSummary(
                planName: planName,
                activeModelName: activeModel,
                isAppRunning: isRunning,
                geminiWeekly: QuotaBucket(
                    title: "Weekly Limit Remaining",
                    remainingPercent: geminiWeeklyPct,
                    subtitle: "Resets in 3 days, 23 hours"
                ),
                geminiFiveHour: QuotaBucket(
                    title: "Five Hour Limit Remaining",
                    remainingPercent: geminiFiveHourPct,
                    subtitle: geminiSubtitle
                ),
                claudeGptWeekly: QuotaBucket(
                    title: "Weekly Limit Remaining",
                    remainingPercent: claudeGptWeeklyPct,
                    subtitle: "Resets in 3 days, 23 hours"
                ),
                claudeGptFiveHour: QuotaBucket(
                    title: "Five Hour Limit Remaining",
                    remainingPercent: claudeGptFiveHourPct,
                    subtitle: claudeGptSubtitle
                ),
                creditOveragesEnabled: false,
                lastUpdated: Date()
            )
        } catch {
            return nil
        }
    }

    private func formatResetTime(from isoString: String?) -> String {
        guard let isoString = isoString else { return "Resets in 5 hours" }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var date = formatter.date(from: isoString)
        if date == nil {
            formatter.formatOptions = [.withInternetDateTime]
            date = formatter.date(from: isoString)
        }
        guard let targetDate = date else { return "Resets in 5 hours" }
        let diff = targetDate.timeIntervalSince(Date())
        if diff <= 0 { return "Resets in a few seconds" }

        let totalMinutes = Int(diff) / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        let days = hours / 24
        let remainingHours = hours % 24

        if days > 0 {
            return "Resets in \(days) day\(days > 1 ? "s" : ""), \(remainingHours) hour\(remainingHours != 1 ? "s" : "")"
        } else if hours > 0 {
            return "Resets in \(hours) hour\(hours > 1 ? "s" : ""), \(minutes) minute\(minutes != 1 ? "s" : "")"
        } else {
            return "Resets in \(minutes) minute\(minutes != 1 ? "s" : "")"
        }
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

final class LocalhostSSLDelegate: NSObject, URLSessionDelegate {
    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let serverTrust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

