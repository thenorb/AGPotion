import Foundation
import ServiceManagement

public final class LaunchAtLogin: ObservableObject {
    public static let shared = LaunchAtLogin()

    @Published public var isEnabled: Bool {
        didSet {
            updateStatus(enabled: isEnabled)
        }
    }

    private init() {
        if #available(macOS 13.0, *) {
            self.isEnabled = SMAppService.mainApp.status == .enabled
        } else {
            self.isEnabled = false
        }
    }

    private func updateStatus(enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    if SMAppService.mainApp.status != .enabled {
                        try SMAppService.mainApp.register()
                    }
                } else {
                    if SMAppService.mainApp.status == .enabled {
                        try SMAppService.mainApp.unregister()
                    }
                }
            } catch {
                print("Failed to toggle Launch at Login: \(error.localizedDescription)")
            }
        }
    }
}
