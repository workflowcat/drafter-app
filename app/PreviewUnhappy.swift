// PREVIEW_ONLY=unhappy (Soft 2 hand-over step 18): every empty page and every error state with made-up words, drawn by
// the app's own views: the window's pages with nothing in them, searches that find nothing, the sheets, the picker and
// Pick parts. No folder is read, no engine is asked, nothing is saved.
import AppKit
import SwiftUI

enum UnhappyPreview {
    /// While this preview draws, Settings shows its permissions as missing (a preview otherwise shows them all ready).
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

    private static func pickers(_ folder: String, now: Double) throws {
        try Quick.shared.previewUnhappy(folder)
        try PickPanel.shared.previewUnhappy(folder)
    }
}
