// swiftc -parse-as-library app/LaunchHandoverRules.swift tests/launch_handover_rules.swift -o app/build/launch-handover-rules-test && app/build/launch-handover-rules-test
// Which copy of the app stays when one is started outside its launchd job. Made-up labels and paths; nothing is started.
import Foundation

@main struct LaunchHandoverChecks {
    static var failures = 0, checks = 0
    static func check(_ ok: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        if !ok() { failures += 1; print("FAIL: " + message) }
    }
    static let exe = "/Users/ana/Applications/Example.app/Contents/MacOS/Example"
    static var kicks: [[String]] = [], looked = 0
    static func decide(_ args: [String] = [exe], service: String?, owners: [String], code: Int32?) -> LaunchHandoverRules.Decision {
        kicks = []; looked = 0
        return LaunchHandoverRules.decide(arguments: args, service: service, owners: { looked += 1; return owners }, uid: 501) { kicks.append($0); return code }
    }
    static func main() {
        // the job's own copy
        check(decide(service: "com.example.app", owners: ["com.example.app"], code: 0) == .stay && kicks.isEmpty, "the job's copy stays and asks nothing")
        // a stray copy, the job loaded: Finder and `open` give an application.* name, a shell none or "0"
        for s in ["application.com.example.app.123.456", "0", "", nil] as [String?] {
            check(decide(service: s, owners: ["com.example.app"], code: 0) == .quit("com.example.app"), "a stray copy (\(s ?? "no name")) hands over")
            check(kicks == [["kickstart", "gui/501/com.example.app"]], "one launchctl call, without -k")
        }
        // no agent: people who just open the app
        check(decide(service: "application.com.example.app.1.2", owners: [], code: 0) == .stay && kicks.isEmpty, "no agent: stays, launchctl is not run")
        // launchctl failing: not loaded (113), any other code, not run or too slow
        for c in [113, 37, 1, -9, nil] as [Int32?] {
            check(decide(service: nil, owners: ["com.example.app"], code: c) == .stay && kicks.count == 1, "launchctl \(c.map(String.init) ?? "did not end"): stays, asked once")
        }
        // previews, tests and benches
        for a in ["--ui-preview", "--type", "--shot", "--stream-bench"] {
            check(decide([exe, a], service: nil, owners: ["com.example.app"], code: 0) == .stay && kicks.isEmpty && looked == 0, "\(a): stays, reads and runs nothing")
        }
        // no loop: whoever launchd starts stays, also with two agents for one app
        let two = ["com.example.app", "com.example.other"]
        guard case .quit(let label) = decide(service: nil, owners: two, code: 0) else { check(false, "two agents: a stray copy hands over"); return end() }
        check(decide(service: label, owners: two, code: 0) == .stay && kicks.isEmpty, "the copy it started does not hand over again")
        check(decide(service: "com.example.other", owners: two, code: 0) == .stay && kicks.isEmpty, "nor does the other agent's copy")
        // which agents own this program
        let plists: [[String: Any]] = [
            ["Label": "a", "ProgramArguments": [exe]], ["Label": "b", "Program": exe], ["Label": "c", "ProgramArguments": ["/bin/zsh", exe]],
            ["Label": "d", "ProgramArguments": [exe + "-old"]], ["ProgramArguments": [exe]], ["Label": "", "Program": exe], [:]]
        check(LaunchHandoverRules.owners(plists, exe: exe) == ["a", "b"], "only agents that start this very program, with a label")
        end()
    }
    static func end() {
        print(failures == 0 ? "launch handover rules: \(checks) checks passed" : "\(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
