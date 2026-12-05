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

    /// A launch agent in ~/Library/LaunchAgents already starts this app (scripts/install-login.sh, any label).
    static var startedByAgent: Bool {
        guard let exe = Bundle.main.executablePath else { return false }
        let dir = NSHomeDirectory() + "/Library/LaunchAgents"
        for name in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where name.hasSuffix(".plist") {
            guard let d = NSDictionary(contentsOfFile: dir + "/" + name) else { continue }
            if d["Program"] as? String == exe || (d["ProgramArguments"] as? [String])?.first == exe { return true }
        }
        return false
    }

    /// Registers or unregisters Drafter as a login item. Returns nil on success, or a short status/error message.
    @discardableResult
    static func set(_ on: Bool) -> String? {
        // an install started by its own launch agent already opens at login: a second launcher would start it twice
        if on, startedByAgent {
            return "Drafter already opens at login on this Mac."
        }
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
