// PREVIEW_ONLY=unhappy (Soft 2 hand-over step 18): every empty page and every error state with made-up words, drawn by
// the app's own views: the window's pages with nothing in them, searches that find nothing, the sheets, the picker and
// Pick parts. No folder is read, no engine is asked, nothing is saved.
import AppKit
import SwiftUI

enum UnhappyPreview {
    /// While this preview draws the errors: permissions missing and the engine down (a preview otherwise has both ready).
    nonisolated(unsafe) static var missing = false

    static func run(_ folder: String, dark: Bool) throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let cal = TapeBuild.cal
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 12, minute: 45))!.timeIntervalSince1970
        let scheme: ColorScheme = dark ? .dark : .light
        func shot<V: View>(_ name: String, _ view: V, w: CGFloat, h: CGFloat, wait: Double = 0.35, then: (() -> Void)? = nil) throws {
            let host = NSHostingView(rootView: view.environment(\.colorScheme, scheme))
            let window = PreviewKeyWindow(contentRect: NSRect(x: 0, y: 0, width: w, height: h), styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host; host.frame = NSRect(x: 0, y: 0, width: w, height: h)
            RunLoop.current.run(until: Date().addingTimeInterval(wait))
            if let then { then(); RunLoop.current.run(until: Date().addingTimeInterval(wait)) }
            try UIShots.save(host, folder + "/" + name + ".png")
            window.contentView = nil
        }
        func model(_ rows: Bool = false) -> WindowModel {
            let m = WindowModel(); m.preview = true; m.now = now
            if rows { UIShots.sampleTape(m, now: now, days: 5, perDay: 4) }
            m.rebuildTape()
            let until = Date().addingTimeInterval(20)
            while rows && Date() < until && (m.rows.isEmpty || m.lines.isEmpty) { RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }
            return m
        }
        func page(_ name: String, _ m: WindowModel, _ p: WindowModel.Page, then: (() -> Void)? = nil) throws {
            m.width = WindowLookRules.pageWidth(window: 1100); m.sidebar = WindowLookRules.side(window: 1100) == .full; m.page = p
            try shot(name, WindowView(titlebar: true).environmentObject(m), w: 1100, h: 720, then: then)
        }
        try emptyPages({ try page($0, $1, $2, then: $3) }, { model($0) })
        try sheets({ try shot($0, $1, w: $2, h: $3) }, { model($0) }, now: now)
        try pickers(folder, now: now)
        try notch(folder)
        try errors({ try page($0, $1, $2, then: $3) }, { try shot($0, $1, w: $2, h: $3) }, { model($0) })
        print("unhappy previews: " + folder)
    }

    typealias Page = (String, WindowModel, WindowModel.Page, (() -> Void)?) throws -> Void

    private static func emptyPages(_ page: Page, _ model: (Bool) -> WindowModel) throws {
        let none = model(false)
        let kept = none.stream.zoom
        defer { none.stream.zoom = kept }
        none.stream.zoom = .detailed
        try page("journal-empty", none, .tape, nil)
        none.stream.zoom = .days; try page("journal-empty-days", none, .tape, nil)
        none.stream.zoom = .detailed
        try page("recordings-empty", none, .recordings, nil)
        try page("links-empty", none, .links, nil)
        NamesStore.shared.preview = true; DictStore.shared.preview = true
        NamesStore.shared.use([]); DictStore.shared.use([:], waiting: [])
        try page("names-empty", none, .names, nil)
        try page("words-empty", none, .dictionary, nil)
        let some = model(true); some.stream.zoom = .detailed
        try page("journal-no-match", some, .tape) { some.query = "crane invoice"; some.flushSearch() }
        some.query = ""; some.flushSearch()
        NamesStore.shared.use(NamesPreview.sample()); NamesStore.shared.query = "crane"
        try page("names-no-match", some, .names, nil); NamesStore.shared.query = ""
        DictStore.shared.use(DictPreview.file, waiting: DictPreview.waiting); DictStore.shared.query = "crane"
        try page("words-no-match", some, .dictionary, nil); DictStore.shared.query = ""
    }

    private static func sheets(_ shot: (String, AnyView, CGFloat, CGFloat) throws -> Void, _ model: (Bool) -> WindowModel, now: Double) throws {
        let m = model(false); m.width = 1000
        try shot("settings-no-match", AnyView(SettingsView(search: "crane").environmentObject(m).foregroundStyle(S2Ink.ink).tint(S2Ink.main)
            .padding(.top, 20).background(S2Ink.paper)), 900, 520)
        NamesStore.shared.use([])
        try shot("tidy-names-empty", AnyView(NamesTidyView()), 860, 620)
        for tab in 0..<3 { try shot("tidy-topics-empty-\(tab)", AnyView(TopicTidyView(tab: tab).environmentObject(m)), 860, 620) }
        NamesStore.shared.use(NamesPreview.sample())
        try shot("workspace-empty", AnyView(EntityWorkspaceView(entry: NamesPreview.sample()[0]).environmentObject(m)), 880, 640)
    }

    /// Something did not work: the words stand where the app says them, the calm character beside them.
    private static func errors(_ page: Page, _ shot: (String, AnyView, CGFloat, CGFloat) throws -> Void, _ model: (Bool) -> WindowModel) throws {
        let some = model(true); some.stream.zoom = .detailed
        for (name, text) in [("failed", "Could not save"), ("done", "Copied")] {
            try page("journal-notice-" + name, some, .tape) { some.notice(text, undo: false) }
        }
        some.stream.notice = nil
        NamesStore.shared.use(NamesPreview.sample()); NamesStore.shared.notice = "Not saved: the disk is full"
        try page("names-not-saved", some, .names, nil); NamesStore.shared.notice = ""
        DictStore.shared.use(DictPreview.file, waiting: DictPreview.waiting); DictStore.shared.notice = "Not saved: Lantern is in the dictionary already"
        try page("words-not-saved", some, .dictionary, nil); DictStore.shared.notice = ""
        var call = CallDoc(id: "unhappy-call", started: Date(timeIntervalSince1970: some.now - 3600), app: "Zoom")
        call.title = "Design review"; call.call = true; call.secs = 754; call.meSecs = 754; call.themSecs = 750; call.hasAudio = true; call.read = true
        some.warnings[call.id] = ["Your microphone gives only silence (muted or taken by another app?)"]
        some.openDoc(call); try page("recording-no-words", some, .doc, nil)
        try page("recording-no-audio", some, .doc) { some.status = "This recording has no audio to play" }
        try page("recording-combining", some, .doc) { some.status = "Combining 3 into one recording…" }
        try page("recordings-could-not-combine", some, .recordings) { some.status = "Could not combine: the disk is full" }
        try page("journal-status", some, .tape) { some.status = "Could not save the details: the disk is full" }
        some.stream.notice = nil; some.quietStatus("")
        missing = true; defer { missing = false }
        try page("settings-permissions", some, .settings, nil)
        try page("engine-failed", some, .screen, nil)
        let info = Engine.shared.info; defer { Engine.shared.info = info }
        Engine.shared.info = "engine failed: the model did not load"
        try shot("welcome-engine-failed", AnyView(WelcomeView(done: {}, preview: true, previewStep: 1)), 620, 760)
        let r = RecordLive.shared
        r.preview = true; r.active = true; r.call = true; r.seconds = 95; r.title = "Design review"; r.me = 0.62; r.them = 0
        r.pane = .words; r.warning = "Not hearing the other side yet"
        try shot("record-window-warning", AnyView(RecordView(m: r)), RecordWindow.size.width, RecordWindow.size.height)
        r.warning = nil; r.pane = .notes; r.notes = "Ask Ana about the second floor plan"
        r.notesUnsaved = DiskRules.notSaved("Your notes", full: true, waiting: true, they: true)
        try shot("record-window-notes-unsaved", AnyView(RecordView(m: r)), RecordWindow.size.width, RecordWindow.size.height)
        r.notesUnsaved = nil; r.notes = ""
        r.warning = DiskRules.low(12)
        try shot("record-window-disk", AnyView(RecordView(m: r)), RecordWindow.size.width, RecordWindow.size.height)
        r.warning = nil
    }

    /// The notch's messages (with a housing and on a plain display) and the corner's short lines.
    private static func notch(_ folder: String) throws {
        let comp = ComposerStrip.shared
        Pill.shared.forced = .composer
        for (where_, notch, bar) in [("notch", CGFloat(185), CGFloat(38)), ("display", CGFloat(0), CGFloat(24))] {
            func strip(_ name: String) throws { try UIShots.save(comp.view, folder + "/strip-" + name + "-" + where_ + ".png") }
            func start() { comp.previewStart(notch: notch, bar: bar); comp.view.previewTime = 0.9 }
            start(); comp.listening(); comp.note(MicSilenceRules.deadLine); try strip("no-mic")
            start(); comp.listening(); comp.note(MicSilenceRules.quietLine); try strip("quiet-room")
            start(); comp.copied("No text field: ⌘V to paste"); try strip("no-field")
            for (n, t) in [("failed", "Could not save to the journal"), ("nothing", "No recent voice note"), ("fine", "Offers off in Slack"),
                           ("failed-long", "Could not start the recording: the microphone is taken by another app. Close it there and try again.")] {
                start(); comp.flash(t); try strip(n)
            }
            start()
            comp.recording(call: true, seconds: 95, title: "", outline: [], event: "Design review", shots: 0, warning: "Not hearing the other side yet")
            try strip("record-warning")
            comp.recording(call: true, seconds: 1935, title: "", outline: [], event: "Design review", shots: 0, warning: DiskRules.low(12))
            try strip("disk-low")
            for (n, t) in [("disk-stopped", DiskRules.stopped(full: true, clock: "14:32")), ("disk-reading", DiskRules.stopped(full: true, clock: "14:32") + " Call 32 min: transcribing both sides…"),
                           ("disk-no-start", DiskRules.cannotStart(full: true)), ("disk-unread", DiskRules.unread), ("disk-unfinished", DiskRules.unfinished)] {
                start(); comp.show(t, seconds: 0, lines: 3); try strip(n)
            }
            comp.flash("Could not save to the journal"); try strip("failed-after-call")   // not a voice note's strip: the wide notch
            comp.hide(after: 0)
        }
        for (n, t) in [("failed", "Could not put it in"), ("changed", "Text has changed"), ("fine", "Added: Lantern"), ("disk-low", DiskRules.low(40)), ("disk-dictation", DiskRules.dictation(kept: 12, row: true)), ("notes-clipboard", DiskRules.notSaved("Your notes", full: true, waiting: false, they: true))] {
            let v = S2ToastView(); v.text = t
            v.frame = NSRect(origin: .zero, size: v.fit(most: 900))
            try UIShots.save(v, folder + "/toast-" + n + ".png")
        }
    }

    private static func pickers(_ folder: String, now: Double) throws {
        try Quick.shared.previewUnhappy(folder)
        try PickPanel.shared.previewUnhappy(folder)
    }
}
