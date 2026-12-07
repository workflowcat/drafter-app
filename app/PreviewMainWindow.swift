// PREVIEW_ONLY=main (Soft 2 step 15): the main window's shell (sidebar, page head, paper ground) and its first page,
// Shortcuts (board S2Snippets), with made-up records only; the shell on the Journal, Names and Settings pages; the
// usual 1040 x 760 window and a narrow one with main's rail. It fails when a control takes clicks over a larger area
// than main's (`WindowLookRules.noLarger`). Main's look renders from origin/main with PREVIEW_ONLY=window.
import AppKit
import SwiftUI

enum MainWindowPreview {
    static func run(_ folder: String, dark: Bool) throws {
        try targetCheck(dark: dark)
        let cal = TapeBuild.cal
        let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: 12, minute: 45))!.timeIntervalSince1970
        Entities.previewStore = UIShots.sampleEntities()
        defer { Entities.previewStore = nil }
        TapeBuild.tagCache = [:]
        let model = WindowModel(); model.preview = true; model.now = now
        UIShots.sampleTape(model, now: now, days: 60, perDay: 5)
        model.docs = try UIShots.sampleDocs()
        model.rebuildTape()
        NamesStore.shared.preview = true; NamesStore.shared.use(NamesPreview.sample())
        let scheme: ColorScheme = dark ? .dark : .light
        func shot(_ name: String, w: CGFloat, h: CGFloat, page: WindowModel.Page, wait: Double = 0.35) throws {
            let host = NSHostingView(rootView: WindowView(titlebar: true).environmentObject(model).environment(\.colorScheme, scheme))
            let window = PreviewKeyWindow(contentRect: NSRect(x: 0, y: 0, width: w, height: h), styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host; host.frame = NSRect(x: 0, y: 0, width: w, height: h)
            model.width = WindowLookRules.pageWidth(window: w); model.sidebar = WindowLookRules.side(window: w) == .full
            model.page = page
            RunLoop.current.run(until: Date().addingTimeInterval(wait))
            try UIShots.save(host, folder + "/" + name + ".png")
            window.contentView = nil
        }
        // the page, at main-before's size and at the window's own
        try shot("main-shortcuts", w: 1280, h: 1000, page: .shortcuts)
        try shot("main-shortcuts-1040", w: 1040, h: 760, page: .shortcuts)
        // the shell round the other pages (their insides move over in later steps)
        try shot("main-journal", w: 1280, h: 1000, page: .tape)
        try shot("main-names", w: 1280, h: 1000, page: .names)
        try shot("main-settings", w: 1280, h: 1000, page: .settings)
        // a narrow window: main's rail in Soft 2 colours, the page keeps main's room
        try shot("main-narrow", w: 640, h: 620, page: .shortcuts)
        print("main window: the same NSWindow as main (opens 1040x760, smallest \(Int(JournalLayout.minWindow.w))x\(Int(JournalLayout.minWindow.h)), system frame and shadow); full sidebar from \(Int(WindowLookRules.fullColumn + WindowLookRules.pad + WindowLookRules.mainLeastPage)) pt wide")
    }

    /// Every control the shell and the Shortcuts page draw, against main's: the size it takes clicks over, measured
    /// through the views themselves (their fitting size) or, for a place, through the rect code its button uses.
    static func targetCheck(dark: Bool) throws {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        func size<V: View>(_ v: V) -> CGSize {
            let h = NSHostingView(rootView: v.environment(\.colorScheme, dark ? .dark : .light)); h.appearance = appearance
            h.layoutSubtreeIfNeeded(); return h.fittingSize
        }
        var seen: [String] = [], bigger: [String] = []
        func compare(_ what: String, _ new: CGSize, _ main: CGSize) {
            let line = "\(what) \(Int(new.width.rounded()))x\(Int(new.height.rounded())) (main \(Int(main.width.rounded()))x\(Int(main.height.rounded())))"
            seen.append(line); if !WindowLookRules.noLarger(new, than: main) { bigger.append(line) }
        }
        let m = WindowModel(); m.preview = true
        // the places: main's rail button was a fixed 54 x 42 frame (WindowRail before Soft 2)
        for place in WindowRail.top + WindowRail.foot {
            let row = size(S2PlaceRow(place: place, on: place.page == .shortcuts) {}.frame(width: WindowLookRules.sidebarW - 2 * WindowLookRules.sideH))
            compare("\(place.short) place", WindowLookRules.placeHit(row: row).size, WindowLookRules.mainPlace)
            compare("\(place.short) rail button", size(S2RailButton(place: place, on: false) {}), WindowLookRules.mainPlace)
        }
        // the page's pills, words and fields, each against main's same control with the same words
        for (t, g, primary, on) in [("Add", "plus", true, true), ("Add", "plus", true, false), ("Done", "check", false, true), ("Done", "check", false, false)] {
            compare("\(t) pill\(on ? "" : " (off)")", size(S2PagePill(title: t, glyph: g, primary: primary, enabled: on) {}),
                    size(PagePillButton(title: t, glyph: g, primary: primary, enabled: on) {}))
        }
        compare("Hide", size(S2PageWord(title: "Hide") {}),
                size(Button("Hide") {}.buttonStyle(.plain).font(NativeFont.text(12)).padding(.horizontal, 4)))
        compare("Drop", size(S2PageWord(title: "Drop", pad: 6) {}),
                size(Button("Drop") {}.buttonStyle(.plain).font(NativeFont.text(12)).padding(.horizontal, 6)))
        compare("Undo", size(S2PageWord(title: "Undo", size: 11, strong: true, pad: 0) {}),
                size(Button("Undo") {}.buttonStyle(.plain).font(NativeFont.text(11, .medium))))
        for (ph, mono, w) in [("Shortcut", true, CGFloat(130)), ("Replace with", false, CGFloat(400)), ("Shortcut", true, CGFloat(120))] {
            var t = ""
            let b = Binding(get: { t }, set: { t = $0 })
            compare("\(ph) field", size(S2PageField(placeholder: ph, text: b, mono: mono).frame(width: w)),
                    size(PageField(placeholder: ph, text: b, mono: mono).frame(width: w)))
        }
        print("main targets: " + seen.joined(separator: "; "))
        print("main targets: \(seen.count) checked against main, \(bigger.isEmpty ? "none larger" : "LARGER: \(bigger)")")
        if !bigger.isEmpty { throw NSError(domain: "Preview", code: 6, userInfo: [NSLocalizedDescriptionKey: "main window controls larger than main's: \(bigger)"]) }
        _ = m
    }
}
