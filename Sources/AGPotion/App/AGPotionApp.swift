import SwiftUI
import AppKit

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Run as accessory app (menu bar only, no dock icon)
        NSApp.setActivationPolicy(.accessory)

        // Register global key event monitor for ⌘R and ⌘Q when menu is active
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.modifierFlags.contains(.command) {
                if event.charactersIgnoringModifiers == "r" {
                    Task { @MainActor in
                        await QuotaService.shared.refresh()
                    }
                    return nil
                } else if event.charactersIgnoringModifiers == "q" {
                    NSApplication.shared.terminate(nil)
                    return nil
                }
            }
            return event
        }
    }
}

@main
struct AGPotionApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var quotaService = QuotaService.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
        } label: {
            menuBarLabel
        }
        .menuBarExtraStyle(.window)
    }

    private var menuBarLabel: some View {
        let percent = quotaService.quota.primaryActiveBucket.remainingPercent
        let modelShort = shortModelName(quotaService.quota.activeModelName)
        let badgeImage = IconRenderer.renderMenuBarBadge(
            percent: percent,
            modelShort: modelShort,
            showModel: quotaService.showModelInMenuBar
        )
        
        return Image(nsImage: badgeImage)
    }

    private func shortModelName(_ full: String) -> String {
        if full.localizedCaseInsensitiveContains("flash") {
            return "Flash"
        } else if full.localizedCaseInsensitiveContains("pro") {
            return "Pro"
        } else if full.localizedCaseInsensitiveContains("claude") {
            return "Claude"
        } else if full.localizedCaseInsensitiveContains("gpt") {
            return "GPT"
        }
        return full.components(separatedBy: " ").last ?? full
    }
}
