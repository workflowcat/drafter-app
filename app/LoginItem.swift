// Native macOS login item via SMAppService (macOS 13+). Replaces manual LaunchAgent setup for app launch.
import Foundation
import ServiceManagement

enum LoginItem {
    static var enabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static var requiresApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    /// Registers or unregisters Drafter as a login item. Returns nil on success, or a short status/error message.
    @discardableResult
    static func set(_ on: Bool) -> String? {
        do {
            if on {
                try SMAppService.mainApp.register()
                if requiresApproval { return "Allow Drafter in System Settings > General > Login Items." }
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
