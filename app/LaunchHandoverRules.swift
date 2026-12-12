// A copy started outside its launchd job hands the start over and quits (owner, 12 December 2026). Seen on 8 December: macOS
// killed the job's first start after a build, the app was opened by hand inside launchd's 20 s wait, that copy took
// data/app.lock, and the job's own retry quit as the second copy with exit 0, so launchd left the job empty. Now the one
// copy that stays is the job's, which launchd brings back after a crash. Pure: the caller passes what it read and runs
// launchctl. No data/ here, and the caller must decide before it opens data/app.lock.
import Foundation

enum LaunchHandoverRules {
    enum Decision: Equatable {
        case stay                 // run as today
        case quit(String)         // launchd took the start: this job's copy runs instead
    }

    /// How long launchctl may take. Past it this copy stays; if the job's copy starts too, data/app.lock keeps one.
    static let wait = 5.0

    /// The labels of the launch agents that start `exe` themselves (scripts/install-login.sh, any label).
    static func owners(_ plists: [[String: Any]], exe: String) -> [String] {
        plists.compactMap { d in
            guard d["Program"] as? String == exe || (d["ProgramArguments"] as? [String])?.first == exe,
                  let label = d["Label"] as? String, !label.isEmpty else { return nil }
            return label
        }
    }

    /// `launchctl` arguments: start the job if it is not running. Never -k: a running copy is left alone.
    static func command(_ label: String, uid: UInt32) -> [String] { ["kickstart", "gui/\(uid)/\(label)"] }

    /// `arguments`: the process's own, program first; any more than that is a preview, test or bench run, which looks at
    /// nothing. `service`: XPC_SERVICE_NAME, which launchd sets to the label for a job's own copy; a copy that is any
    /// owner's job never hands over, so two copies cannot pass the start back and forth. `kick`: runs launchctl and gives
    /// its exit code, nil when it did not run or did not end in time; only 0 lets this copy quit.
    static func decide(arguments: [String], service: String?, owners: () -> [String], uid: UInt32,
                       kick: ([String]) -> Int32?) -> Decision {
        guard arguments.count == 1 else { return .stay }
        let labels = owners()
        guard let label = labels.first else { return .stay }
        if let service, labels.contains(service) { return .stay }
        return kick(command(label, uid: uid)) == 0 ? .quit(label) : .stay
    }
}
