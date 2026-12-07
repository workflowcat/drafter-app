// PREVIEW_ONLY=main (Soft 2 step 15): the main window's shell (sidebar, page head, paper ground) and its pages so far,
// Shortcuts (board S2Snippets), Help, Words (S2Words), Links & Files (S2Links), Screen and Settings, with made-up records only; the shell on the Journal and Names pages; the
// usual 1040 x 760 window and a narrow one with main's rail. It fails when a control takes clicks over a larger area
// than main's (`WindowLookRules.noLarger`). Main's look renders from origin/main with PREVIEW_ONLY=window.
import AppKit
import SwiftUI

enum MainWindowPreview {
    static func run(_ folder: String, dark: Bool) throws {
        try targetCheck(dark: dark)
        try lightsCheck()
        let cal = TapeBuild.cal
        let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: 12, minute: 45))!.timeIntervalSince1970
        Entities.previewStore = UIShots.sampleEntities()
        defer { Entities.previewStore = nil }
        TapeBuild.tagCache = [:]
        let model = WindowModel(); model.preview = true; model.now = now
        // made-up numbers for Settings' meters (the live ones come from data/app.log, never read here); the settings
        // are the defaults of the scratch home look-preview.sh gives the app (no real config)
        model.stats = [LogStats.suggest: .init(shown: 8400, taken: 410), LogStats.rework: .init(shown: 5, taken: 4),
                       LogStats.typo: .init(shown: 380, taken: 130), LogStats.fixWord: .init(shown: 680, taken: 28),
                       LogStats.layout: .init(shown: 18, taken: 18), "takes": .init(shown: 7, taken: 0)]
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
        // the next pages: Help, Words (made-up words, a word to learn chosen, then a word), Links & Files (made-up rows)
        try shot("main-help", w: 1280, h: 1000, page: .help)
        let dict = DictStore.shared; dict.preview = true; dict.use(DictPreview.file, waiting: DictPreview.waiting)
        dict.chosen = dict.rows.first?.id
        try shot("main-words", w: 1280, h: 1000, page: .dictionary)
        dict.chosen = dict.rows.first { $0.group != .learn }?.id
        try shot("main-words-word", w: 1280, h: 1000, page: .dictionary)
        try shot("main-links", w: 1280, h: 1000, page: .links, wait: 0.6)
        try shot("main-links-1040", w: 1040, h: 760, page: .links, wait: 0.6)
        // Screen (the made-up snapshot), Settings and Settings with Advanced open on Soft 2 paper (made-up calendars)
        try shot("main-screen", w: 1280, h: 1000, page: .screen)
        try shot("main-settings", w: 1280, h: 1000, page: .settings)
        let open = NSHostingView(rootView: SettingsView(advanced: true).environmentObject(model).foregroundStyle(S2Ink.ink).tint(S2Ink.main)
            .padding(.top, 20).background(S2Ink.paper).environment(\.colorScheme, scheme))
        let openWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 3200), styleMask: [.borderless], backing: .buffered, defer: false)
        openWindow.contentView = open; open.frame = NSRect(x: 0, y: 0, width: 1000, height: 3200)
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        try UIShots.save(open, folder + "/main-settings-advanced.png")
        openWindow.contentView = nil
        // Names (a name chosen, then a merge on its way), the Tidy names and Tidy topics sheets, a name's workspace,
        // a recording's page (the made-up call with made-up people and project): all made-up records
        let names = NamesStore.shared
        try shot("main-names", w: 1280, h: 1000, page: .names)
        names.merging = names.rows.dropFirst(2).first.map { NameRules.str(names.entries[$0], "id") }
        try shot("main-names-merge", w: 1280, h: 1000, page: .names)
        try shot("main-names-1040", w: 1040, h: 760, page: .names)
        names.merging = nil
        var twin = NamesPreview.sample()[0]; twin["id"] = "p1b"; twin["uk"] = ""; twin["forms"] = [String](); twin["phones"] = [String]()
        twin["context"] = ["lines": 3, "chats": 0, "chat_ids": [String](), "apps": [String: Int](), "last_seen": "2026-09-01"]
        names.use(NamesPreview.sample() + [twin])
        func sheet<V: View>(_ name: String, _ v: V, w: CGFloat, h: CGFloat, wait: Double = 0.4) throws {
            let host = NSHostingView(rootView: v.environmentObject(model).foregroundStyle(S2Ink.ink).tint(S2Ink.main).environment(\.colorScheme, scheme))
            let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: w, height: h), styleMask: [.borderless], backing: .buffered, defer: false)
            win.contentView = host; host.frame = NSRect(x: 0, y: 0, width: w, height: h)
            RunLoop.current.run(until: Date().addingTimeInterval(wait))
            try UIShots.save(host, folder + "/" + name + ".png")
            win.contentView = nil
        }
        try sheet("main-tidy-names", NamesTidyView(), w: 860, h: 620)
        try sheet("main-tidy-topics", TopicTidyView(), w: 860, h: 620)
        names.use(NamesPreview.sample())
        let person: NameRules.Entry = [
            "id": "p:ana", "kind": "person", "uk": "Ана", "latin": "Ana Example", "short": ["Ana"], "forms": ["Ани", "Ані"],
            "heard": [String](), "phones": ["+380 00 000 00 07"], "emails": ["ana@example.test"], "links": [String](),
            "sources": ["sample"], "context": ["lines": 40, "chats": 3, "last_seen": "2026-11-14"], "weight": 49.0, "hidden": false, "card": false]
        try sheet("main-workspace", EntityWorkspaceView(entry: person), w: 880, h: 640, wait: 0.6)
        var call = model.docs[0]
        call.app = "Example Call"; call.place = "Room 4"; call.project = "Bramblix"; call.calendar = "Work"
        if call.people.isEmpty { call.people = ["Ana Example", "Orest Viter"] }
        model.openDoc(call)
        try shot("main-recording", w: 1280, h: 1000, page: .doc, wait: 0.6)
        try shot("main-recording-1040", w: 1040, h: 760, page: .doc, wait: 0.6)
        // a narrow window: main's rail in Soft 2 colours, the page keeps main's room
        try shot("main-narrow", w: 640, h: 620, page: .shortcuts)
        print("main window: the same NSWindow as main (opens 1040x760, smallest \(Int(JournalLayout.minWindow.w))x\(Int(JournalLayout.minWindow.h)), system frame and shadow); full sidebar from \(Int(WindowLookRules.fullColumn + WindowLookRules.pad + WindowLookRules.mainLeastPage)) pt wide")
    }

    /// The placer on a real titled window (never shown): the lights move into the sidebar, come back when AppKit moves
    /// one (as a title-bar layout does), go back to AppKit's places beside the compact rail.
    static func lightsCheck() throws {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 760), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden
        var side = true
        let placer = WindowLightsPlacer(w) { side }
        func frames() -> [CGRect] {
            [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { k in
                w.standardWindowButton(k).map { WindowLookRules.topLeft($0.frame, barH: $0.superview?.frame.height ?? 0) } }
        }
        let barH = w.standardWindowButton(.closeButton)?.superview?.frame.height ?? 0
        let want = WindowLookRules.lightFrames(mac: placer.mac, titlebarH: barH, sidebar: true, fullScreen: false)
        var lines: [String] = [], bad: [String] = []
        func check(_ ok: Bool, _ what: String) { lines.append((ok ? "ok " : "FAIL ") + what); if !ok { bad.append(what) } }
        check(frames() == want && WindowLookRules.lightsFit(frames(), titlebarH: barH), "placed in the sidebar: \(frames().map { "\(Int($0.minX)),\(Int($0.minY))" })")
        // AppKit lays the title bar out again: a light back at its own place
        if let b = w.standardWindowButton(.closeButton) { b.setFrameOrigin(WindowLookRules.appKit(placer.mac[0], barH: barH).origin) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        check(frames() == want, "moved back by AppKit: placed again")
        side = false; placer.place()
        check(frames() == placer.mac, "compact rail: AppKit's places")
        side = true; w.setContentSize(NSSize(width: 900, height: 700))
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        check(frames() == want, "after a resize: in the sidebar")
        print("main lights: " + lines.joined(separator: "; "))
        if !bad.isEmpty { throw NSError(domain: "Preview", code: 7, userInfo: [NSLocalizedDescriptionKey: "window lights: \(bad)"]) }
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
        var excepted: [String] = []
        func compare(_ what: String, _ new: CGSize, _ main: CGSize, exception: String? = nil, row: CGSize? = nil) {
            let line = "\(what) \(Int(new.width.rounded()))x\(Int(new.height.rounded())) (main \(Int(main.width.rounded()))x\(Int(main.height.rounded())))"
            seen.append(line)
            if !WindowLookRules.allowed(new, main: main, exception: exception, row: row) { bigger.append(line) }
            else if !WindowLookRules.noLarger(new, than: main), let e = exception { excepted.append(what + ": " + (WindowLookRules.exceptions[e] ?? e)) }
        }
        let m = WindowModel(); m.preview = true
        // the places: main's rail button was a fixed 54 x 42 frame (WindowRail before Soft 2)
        for place in WindowRail.top + WindowRail.foot {
            let row = size(S2PlaceRow(place: place, on: place.page == .shortcuts) {}.frame(width: WindowLookRules.sidebarW - 2 * WindowLookRules.sideH))
            compare("\(place.short) place", WindowLookRules.placeHit(row: row).size, WindowLookRules.mainPlace, exception: "place", row: row)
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
        // the pages' search field (Words, Links), empty, with words and loading, against main's
        for (t, loading) in [("", false), ("lark", false), ("lark", true)] {
            var q = t
            let b = Binding(get: { q }, set: { q = $0 })
            compare("search field '\(t)'\(loading ? " loading" : "")", size(S2PageSearchField(placeholder: "Search links and files", text: b, loading: loading).frame(width: PageLayout.searchWidth)),
                    size(PageSearchField(placeholder: "Search links and files", text: b, loading: loading).frame(width: PageLayout.searchWidth)))
        }
        compare("Add word pill", size(S2PagePill(title: "Add word", glyph: "plus") {}), size(PagePillButton(title: "Add word", glyph: "plus") {}))
        // Screen's Refresh pill, Settings' search field and Connect a model's fields, against main's
        compare("Refresh pill", size(S2PagePill(title: "Refresh", glyph: "refresh") {}), size(PagePillButton(title: "Refresh", glyph: "refresh") {}))
        for t in ["", "typo"] {
            var q = t
            let b = Binding(get: { q }, set: { q = $0 })
            compare("settings search '\(t)'", size(S2PageSearchField(placeholder: "Search settings", text: b).frame(width: PageLayout.searchWidth)),
                    size(PageSearchField(placeholder: "Search settings", text: b).frame(width: PageLayout.searchWidth)))
        }
        for ph in ["Fast model", "Careful model", "Base URL", "Model name"] {
            var t = ""
            let b = Binding(get: { t }, set: { t = $0 })
            compare("\(ph) field", size(S2PageField(placeholder: ph, text: b, mono: true).frame(width: 300)), size(PageField(placeholder: ph, text: b, mono: true).frame(width: 300)))
        }
        compare("Save pill", size(S2PagePill(title: "Save", glyph: "check", primary: true) {}), size(PagePillButton(title: "Save", glyph: "check", primary: true) {}))
        // the Journal (Soft 2 Journal step one): Time | Topics against main's small segmented control with the same words;
        // each Try chip (main's frame and words on a well pill) against main's chip
        var topic = false
        let tb = Binding(get: { topic }, set: { topic = $0 })
        let native = size(SwiftUI.Picker("", selection: tb) { Text("Time").tag(false); Text("Topics").tag(true) }
            .pickerStyle(.segmented).labelsHidden().fixedSize().controlSize(.small))
        for on in [0, 1] { compare("Time | Topics (\(on == 0 ? "Time" : "Topics") on)", size(S2Segments(words: ["Time", "Topics"], on: on) { _ in }), native) }
        for h in StreamRules.hints {
            compare("Try \(h)", size(Button(h) {}.buttonStyle(.plain).foregroundStyle(S2Ink.g1).padding(.horizontal, 7).frame(height: 20)
                                        .background(Capsule(style: .continuous).fill(S2Ink.well)).font(NativeFont.text(12))),
                    size(Button(h) {}.buttonStyle(.plain).foregroundStyle(UIInk.muted).padding(.horizontal, 7).frame(height: 20)
                            .background(RoundedRectangle(cornerRadius: 4).fill(UIInk.soft)).font(NativeFont.text(12))))
        }
        print("main targets: " + seen.joined(separator: "; "))
        print("main targets: \(seen.count) checked against main, \(bigger.isEmpty ? "none larger" : "LARGER: \(bigger)")\(excepted.isEmpty ? "" : "; named exception, \(excepted.count): " + Set(excepted.map { $0.components(separatedBy: ": ").dropFirst().joined() }).joined())")
        if !bigger.isEmpty { throw NSError(domain: "Preview", code: 6, userInfo: [NSLocalizedDescriptionKey: "main window controls larger than main's: \(bigger)"]) }
        // the kept Soft 2 colours follow the appearance each draw is made in: light, dark, light again, for every token
        // (S2Ink's dynamic colours, the per-theme table behind Soft2.color)
        var wrong: [String] = []
        func drawn(_ c: NSColor, dark: Bool) -> [CGFloat] {
            var v: [CGFloat] = []
            NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                let x = c.usingColorSpace(.sRGB)!; v = [x.redComponent, x.greenComponent, x.blueComponent, x.alphaComponent]
            }
            return v
        }
        for t in S2Token.allCases {
            let c = S2Ink.ns(t)
            for dark in [false, true, false, true] {
                let want = t.rgba(dark: dark), got = drawn(c, dark: dark)
                if zip([want.r, want.g, want.b, want.a].map { CGFloat($0) }, got).contains(where: { abs($0 - $1) > 0.002 }) { wrong.append("\(t.rawValue) \(dark ? "dark" : "light")") }
                let sw = NSColor(Soft2.color(t, dark: dark)).usingColorSpace(.sRGB)!
                if abs(sw.redComponent - CGFloat(want.r)) > 0.002 || abs(sw.blueComponent - CGFloat(want.b)) > 0.002 { wrong.append("\(t.rawValue) Soft2.color \(dark ? "dark" : "light")") }
            }
        }
        print("soft 2 colours: \(S2Token.allCases.count) tokens drawn light, dark, light, dark: \(wrong.isEmpty ? "all right" : "WRONG: \(wrong)")")
        if !wrong.isEmpty { throw NSError(domain: "Preview", code: 8, userInfo: [NSLocalizedDescriptionKey: "Soft 2 colours wrong after a theme switch: \(wrong)"]) }
        _ = m
    }
}
