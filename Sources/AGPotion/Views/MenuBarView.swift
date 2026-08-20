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
        VStack(alignment: .leading, spacing: 10) {
            // Header: Active Model & Plan
            headerSection

            Divider()
                .opacity(0.3)

            // Primary Quota: 5-Hour Limit
            fiveHourSection

            // Secondary Quota: Weekly Limit
            weeklySection

            Divider()
                .opacity(0.3)

            // Other Models: Claude & GPT
            claudeGptSection

            Divider()
                .opacity(0.3)

            // Footer: Timestamp & Controls
            footerSection

            Divider()
                .opacity(0.3)

            // App Actions: Launch at login, Quit
            actionsSection
        }
        .padding(12)
        .frame(width: 290)
    }

    // MARK: - Sections

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Model: \(quotaService.quota.activeModelName)")
                    .font(.system(size: 13, weight: .semibold))
                
                Spacer()

                if quotaService.quota.isAppRunning {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 7, height: 7)
                        .help("Antigravity is active")
                }
            }

            HStack {
                Text(quotaService.quota.planName)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)

                if quotaService.quota.creditOveragesEnabled {
                    Text("• Overages On")
                        .font(.system(size: 11))
                        .foregroundColor(.blue)
                }
            }
        }
    }

    private var fiveHourSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("5-Hour Limit Remaining")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text("\(quotaService.quota.geminiFiveHour.remainingPercent)%")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(colorForPercent(quotaService.quota.geminiFiveHour.remainingPercent))
            }

            ProgressView(value: quotaService.quota.geminiFiveHour.progressFraction)
                .progressViewStyle(LinearProgressViewStyle(tint: colorForPercent(quotaService.quota.geminiFiveHour.remainingPercent)))
                .scaleEffect(x: 1, y: 0.6, anchor: .center)

            Text("Resets in \(quotaService.quota.geminiFiveHour.resetDescription)")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    private var weeklySection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Weekly Limit Remaining")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text("\(quotaService.quota.geminiWeekly.remainingPercent)%")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(colorForPercent(quotaService.quota.geminiWeekly.remainingPercent))
            }

            ProgressView(value: quotaService.quota.geminiWeekly.progressFraction)
                .progressViewStyle(LinearProgressViewStyle(tint: colorForPercent(quotaService.quota.geminiWeekly.remainingPercent)))
                .scaleEffect(x: 1, y: 0.6, anchor: .center)

            Text("Resets in \(quotaService.quota.geminiWeekly.resetDescription)")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    private var claudeGptSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("Claude & GPT models")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text("\(quotaService.quota.claudeGptFiveHour.remainingPercent)% left")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
    }

    private var footerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Last updated: \(Self.dateFormatter.string(from: quotaService.quota.lastUpdated))")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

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
        }
    }

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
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

    private func colorForPercent(_ percent: Int) -> Color {
        if percent > 50 {
            return .green
        } else if percent > 20 {
            return .yellow
        } else {
            return .red
        }
    }
}
