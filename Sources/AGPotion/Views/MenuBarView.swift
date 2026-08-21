import SwiftUI

public struct MenuBarView: View {
    @ObservedObject var quotaService: QuotaService = .shared
    @ObservedObject var launchAtLogin: LaunchAtLogin = .shared

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .short
        df.timeStyle = .short
        return df
    }()

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Section 1: Gemini Models
            geminiSection

            Divider()
                .opacity(0.35)

            // Section 2: Claude and GPT models
            claudeGptSection

            Divider()
                .opacity(0.35)

            // Section 3: Model Selector & App Controls
            controlsSection
        }
        .padding(14)
        .frame(width: 310)
    }

    // MARK: - Gemini Models Section

    private var geminiSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Gemini Models")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                
                Spacer()

                if !quotaService.quota.isClaudeOrGPT {
                    Text("Active")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.green.opacity(0.18))
                        .foregroundColor(.green)
                        .cornerRadius(4)
                }
            }

            // Weekly Limit Row
            quotaRow(
                title: "Weekly Limit Remaining",
                percent: quotaService.quota.geminiWeekly.remainingPercent,
                subtitle: quotaService.quota.geminiWeekly.subtitle
            )

            // Five Hour Limit Row
            quotaRow(
                title: "Five Hour Limit Remaining",
                percent: quotaService.quota.geminiFiveHour.remainingPercent,
                subtitle: quotaService.quota.geminiFiveHour.subtitle
            )
        }
    }

    // MARK: - Claude and GPT models Section

    private var claudeGptSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Claude and GPT models")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)

                Spacer()

                if quotaService.quota.isClaudeOrGPT {
                    Text("Active")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.blue.opacity(0.18))
                        .foregroundColor(.blue)
                        .cornerRadius(4)
                }
            }

            // Weekly Limit Row
            quotaRow(
                title: "Weekly Limit Remaining",
                percent: quotaService.quota.claudeGptWeekly.remainingPercent,
                subtitle: nil
            )

            // Five Hour Limit Row
            quotaRow(
                title: "Five Hour Limit Remaining",
                percent: quotaService.quota.claudeGptFiveHour.remainingPercent,
                subtitle: nil
            )
        }
    }

    // MARK: - Quota Row Helper

    private func quotaRow(title: String, percent: Int, subtitle: String?) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundColor(.primary)

                if let sub = subtitle, !sub.isEmpty {
                    Text(sub)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer()

            HStack(spacing: 6) {
                Text("\(percent)%")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.primary)

                CircularProgressView(
                    progress: Double(percent) / 100.0,
                    color: IconRenderer.swiftUIColorForThreshold(percent),
                    lineWidth: 2.5,
                    size: 16.0
                )
            }
            .padding(.top, 1)
        }
    }

    // MARK: - Controls Section

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Model Selector Menu
            HStack {
                Menu {
                    Button("Auto-Detect from Antigravity") {
                        quotaService.selectModel("Auto-Detect")
                    }
                    Divider()
                    Button("Gemini 3.7 Flash (High)") {
                        quotaService.selectModel("Gemini 3.7 Flash (High)")
                    }
                    Button("Gemini 3.7 Flash (Medium)") {
                        quotaService.selectModel("Gemini 3.7 Flash (Medium)")
                    }
                    Button("Gemini 3.7 Pro") {
                        quotaService.selectModel("Gemini 3.7 Pro")
                    }
                    Button("Claude 3.7 Sonnet") {
                        quotaService.selectModel("Claude 3.7 Sonnet")
                    }
                    Button("GPT-4o") {
                        quotaService.selectModel("GPT-4o")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("Model: \(quotaService.quota.activeModelName)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9))
                            .foregroundColor(.secondary)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                if quotaService.quota.isAppRunning {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 6, height: 6)
                        .help("Antigravity is active")
                }
            }

            Text("Last updated: \(Self.dateFormatter.string(from: quotaService.quota.lastUpdated))")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            if let errorMsg = quotaService.lastErrorMessage {
                Text("⚠ \(errorMsg)")
                    .font(.system(size: 10))
                    .foregroundColor(.orange)
            }

            // Refresh Row
            HStack {
                Button(action: {
                    Task {
                        await quotaService.refresh()
                    }
                }) {
                    HStack(spacing: 6) {
                        if quotaService.isLoading {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11))
                        }
                        Text("Refresh Usage")
                            .font(.system(size: 12))
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Text("⌘R")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            // Interval Stepper Row
            HStack {
                Text("Refresh Every: \(quotaService.refreshIntervalMinutes) min")
                    .font(.system(size: 12))

                Spacer()

                HStack(spacing: 4) {
                    Button(action: { quotaService.decrementInterval() }) {
                        Text("−")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 22, height: 18)
                            .background(Color.secondary.opacity(0.15))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)

                    Button(action: { quotaService.incrementInterval() }) {
                        Text("+")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 22, height: 18)
                            .background(Color.secondary.opacity(0.15))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()
                .opacity(0.25)

            // Preferences
            Toggle("Show Model in Menu Bar", isOn: $quotaService.showModelInMenuBar)
                .font(.system(size: 12))
                .toggleStyle(.checkbox)

            Toggle("Launch at Login", isOn: $launchAtLogin.isEnabled)
                .font(.system(size: 12))
                .toggleStyle(.checkbox)

            HStack {
                Button(action: {
                    NSApplication.shared.terminate(nil)
                }) {
                    Text("Quit AGPotion")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)

                Spacer()

                Text("⌘Q")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .padding(.top, 2)
        }
    }
}
