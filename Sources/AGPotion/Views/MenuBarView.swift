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
            // Header: Active Model & Plan & Switcher
            headerSection

            Divider()
                .opacity(0.3)

            // Primary Quota: 5-Hour Limit for Current Model Family
            primaryFiveHourSection

            // Secondary Quota: Weekly Limit for Current Model Family
            primaryWeeklySection

            Divider()
                .opacity(0.3)

            // Other Model Family Quotas
            secondaryFamilySection

            Divider()
                .opacity(0.3)

            // Footer: Timestamp & Controls
            footerSection

            Divider()
                .opacity(0.3)

            // App Actions: Launch at login, Model in Menu Bar, Quit
            actionsSection
        }
        .padding(12)
        .frame(width: 295)
    }

    // MARK: - Sections

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Menu {
                    Button("Auto-Detect from Antigravity") {
                        quotaService.selectModel("Auto-Detect")
                    }
                    Divider()
                    Button("Claude 3.7 Sonnet") {
                        quotaService.selectModel("Claude 3.7 Sonnet")
                    }
                    Button("Gemini 3.7 Flash") {
                        quotaService.selectModel("Gemini 3.7 Flash")
                    }
                    Button("Gemini 3.7 Pro") {
                        quotaService.selectModel("Gemini 3.7 Pro")
                    }
                    Button("GPT-4o") {
                        quotaService.selectModel("GPT-4o")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("Model: \(quotaService.quota.activeModelName)")
                            .font(.system(size: 13, weight: .semibold))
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
                        .frame(width: 7, height: 7)
                        .help("Antigravity is active")
                }
            }

            HStack {
                Text(quotaService.quota.planName)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)

                if quotaService.selectedModelOverride != "Auto-Detect" {
                    Text("• Manual")
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                }

                if quotaService.quota.creditOveragesEnabled {
                    Text("• Overages On")
                        .font(.system(size: 11))
                        .foregroundColor(.blue)
                }
            }
        }
    }

    private var primaryFiveHourSection: some View {
        let bucket = quotaService.quota.primaryActiveBucket
        let family = quotaService.quota.primaryFamilyName
        
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("\(family) 5-Hour Limit")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text("\(bucket.remainingPercent)%")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(colorForPercent(bucket.remainingPercent))
            }

            ProgressView(value: bucket.progressFraction)
                .progressViewStyle(LinearProgressViewStyle(tint: colorForPercent(bucket.remainingPercent)))
                .scaleEffect(x: 1, y: 0.6, anchor: .center)

            Text("Resets in \(bucket.resetDescription)")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    private var primaryWeeklySection: some View {
        let bucket = quotaService.quota.secondaryActiveBucket
        let family = quotaService.quota.primaryFamilyName

        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("\(family) Weekly Limit")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text("\(bucket.remainingPercent)%")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(colorForPercent(bucket.remainingPercent))
            }

            ProgressView(value: bucket.progressFraction)
                .progressViewStyle(LinearProgressViewStyle(tint: colorForPercent(bucket.remainingPercent)))
                .scaleEffect(x: 1, y: 0.6, anchor: .center)

            Text("Resets in \(bucket.resetDescription)")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    private var secondaryFamilySection: some View {
        let otherFamily = quotaService.quota.secondaryFamilyName
        let fiveHour = quotaService.quota.otherFamilyFiveHourBucket
        let weekly = quotaService.quota.otherFamilyWeeklyBucket

        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(otherFamily) models")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text("\(fiveHour.remainingPercent)% 5h • \(weekly.remainingPercent)% wk")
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
        IconRenderer.swiftUIColorForThreshold(percent)
    }
}
