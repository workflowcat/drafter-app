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
    static var startedByAgent: Bool { !agents.isEmpty }
    /// The labels of those agents.
    private static var agents: [String] {
        guard let exe = Bundle.main.executablePath else { return [] }
        let dir = NSHomeDirectory() + "/Library/LaunchAgents"
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".plist") }.sorted()
        return LaunchHandoverRules.owners(names.compactMap { NSDictionary(contentsOfFile: dir + "/" + $0) as? [String: Any] }, exe: exe)
    }

    /// At launch, before anything in data/ is opened: true when launchd took the start and this copy must quit
    /// (LaunchHandoverRules). Said in the system log only: the app's own log is in data/.
    static func handedOver() -> Bool {
        let d = LaunchHandoverRules.decide(arguments: CommandLine.arguments, service: ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"],
                                           owners: { agents }, uid: getuid()) { args in
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/launchctl"); p.arguments = args
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return nil }
            let end = Date().addingTimeInterval(LaunchHandoverRules.wait)
            while p.isRunning, Date() < end { usleep(20_000) }
            if p.isRunning { p.terminate(); return nil }
            return p.terminationStatus
        }
        guard case .quit(let label) = d else { return false }
        NSLog("Drafter: started outside its launch agent, handed over to %@", label)
        return true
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
