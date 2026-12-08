// swiftc -parse-as-library app/StreamRules.swift app/StreamZoomRules.swift app/RecordingsPageRules.swift tests/recordings_page_rules.swift -o app/build/recordings-page-rules-test && app/build/recordings-page-rules-test
// The Recordings page (owner, 8 December 2026): made-up recordings only, a fixed calendar and clock.
import Foundation

@main struct RecordingsPageChecks {
    static var failures = 0, checks = 0
    static func check(_ ok: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        if !ok() { failures += 1; print("FAIL: " + message) }
    }
    static func main() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Lisbon")!
        func at(_ day: Int, _ h: Int, _ m: Int) -> Double {
            cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!.timeIntervalSince1970
        }
        let now = Date(timeIntervalSince1970: at(8, 18, 0))
        let docs = [
            RecordingInput(id: "/r/a", call: true, started: at(8, 9, 30), secs: 754, title: "Design review", people: ["Ana Example"], app: "Zoom"),
            RecordingInput(id: "/r/b", call: false, started: at(8, 14, 5), secs: 95, title: "", people: [], app: ""),
            RecordingInput(id: "/r/c", call: true, started: at(7, 11, 0), secs: 3725, title: "Weekly sync",
                           people: ["Ana Example", "Sava Example", "Mila Synthetic", " "], app: "Meet"),
            RecordingInput(id: "/r/d", call: true, started: at(1, 10, 0), secs: 0, title: "  ", app: "Teams"),
            RecordingInput(id: "/r/e", call: false, started: at(8, 17, 50), secs: 12, title: "Site walk", live: true),
            RecordingInput(id: "/r/f", call: false, started: at(7, 11, 0), secs: 30, title: "Same minute", file: "interview.m4a"),
        ]
        let days = RecordingsPageRules.days(docs, now: now, cal: cal)
        check(days.map(\.title) == ["Today", "Yesterday", "Tuesday 1 December"], "grouped by day, newest day first: \(days.map(\.title))")
        check(days[0].rows.map(\.id) == ["/r/e", "/r/b", "/r/a"], "newest recording first inside a day")
        check(days[1].rows.map(\.id) == ["/r/f", "/r/c"], "a tie in time keeps a fixed order")
        check(days.flatMap(\.rows).count == docs.count, "every recording is listed once")
        let a = days[0].rows[2]
        check(a.kind == "call" && a.title == "Design review" && a.when == "8 Dec 09:30" && a.length == "12:34" && a.who == "Ana Example",
              "a call: title, date and time, length, who: \(a)")
        let b = days[0].rows[1]
        check(b.kind == "spoken" && b.title == "Note" && b.length == "1:35" && b.who == "Long note", "a long note with no title: \(b)")
        check(days[0].rows[0].length == "recording", "a live recording says so instead of a length")
        let c = days[1].rows[1]
        check(c.who == "Ana Example, Sava Example +1" && c.length == "1:02:05", "two people, then how many more; hours: \(c)")
        let d = days[2].rows[0]
        check(d.title == "Call" && d.length == "" && d.who == "Teams", "a blank title and no length: \(d)")
        check(days[1].rows[0].who == "interview.m4a", "a transcribed file names the file")
        check(RecordingsPageRules.who(RecordingInput(id: "x", call: false, inPerson: true)) == "In person", "meeting notes in person")
        check(RecordingsPageRules.days([], now: now, cal: cal).isEmpty, "no recordings: no days (the page shows its empty state)")
        print("recordings page rules: \(checks) checks, \(failures) failures")
        if failures > 0 { exit(1) }
    }
}
