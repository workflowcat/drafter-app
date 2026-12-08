// The Recordings page (owner, 8 December 2026): every call and long note, newest first, grouped by day. Pure: it takes
// what WindowModel.readDocs already read (CallDoc), never reads a file, never calls a model.
// Test: tests/recordings_page_rules.swift.
import Foundation

/// The parts of a recording the page shows (from CallDoc).
struct RecordingInput: Equatable {
    var id: String
    var call = false
    var started: Double = 0      // unix s
    var secs: Double = 0
    var title = ""
    var people: [String] = []
    var app = ""
    var file = ""                // a transcribed file's name
    var inPerson = false
    var live = false
}

/// One row: its kind chip, title, date and time, length and who or which app.
struct RecordingLine: Equatable, Identifiable {
    let id: String
    let kind: String             // "call" or "spoken" (a long note), the Journal's chip kinds
    let title: String
    let when: String             // "8 Dec 14:05"
    let length: String           // "12:04", "recording" while live, "" when unknown
    let who: String              // people, else the app, the file, "In person" or "Long note"
}

/// One day: its heading (the Journal's day words) and its recordings, newest first.
struct RecordingDay: Equatable, Identifiable {
    let id: String               // the day, "2026-12-08"
    let title: String
    let rows: [RecordingLine]
}

enum RecordingsPageRules {
    /// The page's days, newest first; inside a day the newest recording first. Ties keep a fixed order (by id).
    static func days(_ docs: [RecordingInput], now: Date, cal: Calendar = .current) -> [RecordingDay] {
        let sorted = docs.sorted { $0.started != $1.started ? $0.started > $1.started : $0.id > $1.id }
        var out: [RecordingDay] = []
        let key = StreamZoomRules.formatter("yyyy-MM-dd", cal: cal, locale: "en_GB")
        for d in sorted {
            let at = Date(timeIntervalSince1970: d.started)
            let k = key.string(from: at)
            let row = line(d, cal: cal)
            if let last = out.last, last.id == k {
                out[out.count - 1] = RecordingDay(id: k, title: last.title, rows: last.rows + [row])
            } else {
                out.append(RecordingDay(id: k, title: StreamRules.dayTitle(at, now: now, cal: cal), rows: [row]))
            }
        }
        return out
    }

    static func line(_ d: RecordingInput, cal: Calendar = .current) -> RecordingLine {
        let title = d.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let when = StreamZoomRules.formatter("d MMM HH:mm", cal: cal, locale: "en_GB").string(from: Date(timeIntervalSince1970: d.started))
        let length = d.live ? "recording" : d.secs >= 1 ? PlayerRules.clock(d.secs.rounded()) : ""
        return RecordingLine(id: d.id, kind: d.call ? "call" : "spoken", title: title.isEmpty ? (d.call ? "Call" : "Note") : title,
                             when: when, length: length, who: who(d))
    }

    /// Who or which app: up to two people ("Ana Example, Sava +2"), else the call app, the transcribed file, "In person"
    /// for meeting notes with no call app, "Long note" for a note.
    static func who(_ d: RecordingInput) -> String {
        let people = d.people.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if !people.isEmpty {
            let head = people.prefix(2).joined(separator: ", ")
            return people.count > 2 ? head + " +\(people.count - 2)" : head
        }
        let app = d.app.trimmingCharacters(in: .whitespaces)
        if !app.isEmpty { return app }
        if !d.file.isEmpty { return d.file }
        if d.inPerson { return "In person" }
        return d.call ? "" : "Long note"
    }
}
