// PREVIEW_ONLY=recordings (8 December 2026): the Recordings page with made-up recordings only (built in memory, no
// folder read, no engine), the empty page with the character, a narrow window with main's rail, and the click check:
// a row takes clicks over its own drawn row, no taller than a Journal row.
import AppKit
import SwiftUI

enum RecordingsPreview {
    /// Made-up recordings over a few days (generic names, no real folder: the ids are never opened here).
    static func sample(now: Double) -> [CallDoc] {
        func doc(_ n: Int, call: Bool, back: Double, secs: Double, title: String, people: [String] = [], app: String = "",
                 file: String = "", inPerson: Bool = false, live: Bool = false) -> CallDoc {
            var d = CallDoc(id: "/made-up/recording-\(n)")
            d.call = call; d.started = Date(timeIntervalSince1970: now - back); d.secs = secs; d.title = title
            d.people = people; d.app = app; d.file = file; d.inPerson = inPerson; d.live = live
            return d
        }
        let h = 3600.0, day = 24 * h
        return [
            doc(1, call: false, back: 0.2 * h, secs: 140, title: "Site walk, made-up", live: true),
            doc(2, call: true, back: 2 * h, secs: 754, title: "Design review: recording window", people: ["Ana Example"], app: "Zoom"),
            doc(3, call: false, back: 4.5 * h, secs: 95, title: "Idea: a calmer home screen"),
            doc(4, call: true, back: day + 1 * h, secs: 3725, title: "Weekly sync", people: ["Ana Example", "Sava Example", "Mila Synthetic"], app: "Meet"),
            doc(5, call: true, back: day + 5 * h, secs: 1320, title: "Supplier call", app: "Telegram"),
            doc(6, call: false, back: 3 * day, secs: 2410, title: "Workshop notes", inPerson: true),
            doc(7, call: false, back: 3 * day + 2 * h, secs: 610, title: "Interview, transcribed", file: "interview-example.m4a"),
            doc(8, call: true, back: 9 * day, secs: 0, title: "", app: "Teams"),
            doc(9, call: true, back: 40 * day, secs: 1880, title: "Kick-off with Example Studio", people: ["Ana Example"], app: "Zoom"),
        ]
    }

    static func run(_ folder: String, dark: Bool) throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let cal = TapeBuild.cal
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 15, minute: 20))!.timeIntervalSince1970
        let model = WindowModel(); model.preview = true; model.now = now
        let scheme: ColorScheme = dark ? .dark : .light
        func shot(_ name: String, w: CGFloat, h: CGFloat, wait: Double = 0.35) throws {
            let host = NSHostingView(rootView: WindowView(titlebar: true).environmentObject(model).environment(\.colorScheme, scheme))
            let window = PreviewKeyWindow(contentRect: NSRect(x: 0, y: 0, width: w, height: h), styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host; host.frame = NSRect(x: 0, y: 0, width: w, height: h)
            model.width = WindowLookRules.pageWidth(window: w); model.sidebar = WindowLookRules.side(window: w) == .full
            model.page = .recordings
            RunLoop.current.run(until: Date().addingTimeInterval(wait))
            try UIShots.save(host, folder + "/" + name + ".png")
            window.contentView = nil
        }
        model.docs = sample(now: now)
        try shot("recordings", w: 1280, h: 1000)
        try shot("recordings-1040", w: 1040, h: 760)
        try shot("recordings-narrow", w: 640, h: 620)
        model.docs = []
        try shot("recordings-empty", w: 1280, h: 1000)
        try clickCheck(dark: dark)
    }

    /// A recording row's click area is its drawn row at the Journal row's height, never larger.
    static func clickCheck(dark: Bool) throws {
        let row = RecordingsPageRules.line(RecordingInput(id: "x", call: true, started: 0, secs: 60, title: "Made-up", app: "Zoom"))
        let h = NSHostingView(rootView: RecordingRow(row: row) {}.frame(width: 900).environment(\.colorScheme, dark ? .dark : .light))
        h.layoutSubtreeIfNeeded()
        let size = h.fittingSize
        print("recordings targets: row \(Int(size.width))x\(Int(size.height.rounded())) (Journal row \(Int(StreamRow.height)) high)")
        if size.height.rounded() > StreamRow.height {
            throw NSError(domain: "Preview", code: 5, userInfo: [NSLocalizedDescriptionKey: "a recording row is taller than a Journal row: \(size.height)"])
        }
    }
}
