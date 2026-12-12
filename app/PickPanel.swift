// Pick parts, the panel (15 November 2026). One long text as pieces; the user picks the ones the user needs and keeps them as a
// new clip (Return), puts them in where the user was (⌘Return), or keeps the rest instead (⌥Return). The source is never
// changed. Rules and the key state machine: app/PickRules.swift. Saving: History.keepPick.
//
// The panel takes the keys itself: Drafter comes to the front while it is open (its own bundle is a skipped app, so
// no ghost text, chips or autocorrect act on what the user types here), and their app comes back when it closes. Insert goes
// through Capture.put, the Quick panel's way (never a skipped app, a password field or under secure input).
// Soft 2 (build step 11, board S2Parts): a paper panel on its ledge, the levels as a segmented well, picked rows as
// tinted pills, Copy (↵) the main button with Insert (⌘↵) beside it. Keys, picks and output are unchanged
// (tests/pick_output_vs_main.sh); no control is larger than before (PickLookRules, `PREVIEW_ONLY=pick`). The window is
// main's 640x470 card: its drop and ledge are painted by a GroundPanel behind it that never takes the mouse, so a
// click just outside the card goes to the app below and Pick closes, as before.
import AppKit
import Carbon

final class PickPanel {
    static let shared = PickPanel()

    /// Open on a text. `sourceId`: PickRules.sourceId(kind:text:) of the item it came from (QuickItem.id for a row
    /// without a picture). `sourceApp`: the app that item came from (the new clip keeps it). `mine`: the text is the user's
    /// own writing (a draft, a sent line, a voice take). `things`: a finder for the "things" level (nil: the
    /// detector, FoundRules.pickThings, with dates read against `written`, when the text was written).
    static func open(text: String, sourceId: String, sourceApp: String, mine: Bool = false, written: Date = Date(), things: PickThings? = nil) {
        shared.open(text: text, sourceId: sourceId, sourceApp: sourceApp, mine: mine, things: things ?? FoundRules.pickThings(written: written))
    }
    /// Open on what is on the clipboard now (the global chord).
    static func openClipboard() {
        guard let s = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else {
            Pill.shared.flash("No text on the clipboard"); return
        }
        open(text: s, sourceId: PickRules.sourceId(kind: "copied", text: s), sourceApp: NSWorkspace.shared.frontmostApplication?.localizedName ?? "")
    }

    // MARK: the doors (one line each where the lead wires them; docs/rounds/2026-11-15-pick.md)

    // The global chord is the setting `pickKey` (⌃⌥P by default, KeyMap "pick"), read in Quick.tap.
    /// A Quick panel or switcher row (text rows only; a link, file or picture has nothing to pick).
    static func open(_ it: QuickItem) {
        guard it.clip == .text, !it.image else { Pill.shared.flash("Only a text has parts to pick"); return }
        open(text: it.text, sourceId: it.id, sourceApp: it.app, mine: it.kind != .copied, written: Date(timeIntervalSince1970: it.at))
    }
    /// A journal item: the user's change if the user made one, else the stored text; the id is the stored text's.
    static func open(_ it: TapeItem) {
        guard it.doc == nil, (it.entry?.clip ?? .text) == .text, !it.current.isEmpty else { Pill.shared.flash("Only a text has parts to pick"); return }
        open(text: it.current, sourceId: PickRules.sourceId(kind: it.quick?.rawValue ?? "copied", text: it.text), sourceApp: it.app, mine: it.kind != .copied,
             written: Date(timeIntervalSince1970: it.at))
    }
    /// After a copy (History.watchClipboard): a long text gets a quiet "Pick parts" button in the strip.
    static func offerAfterCopy(_ text: String) {
        guard PickRules.worthPicking(text) else { return }
        let n = PickRules.split(text, .sentences).count
        Pill.shared.flash("Copied · \(n) sentences", button: StripButton("Pick parts", key: "⌃⌥P", style: .quiet) { openClipboard() })
    }

    var state = PickState(text: "")
    private(set) var isOpen = false
    var note = ""                         // a word in the status line for a moment ("Nothing picked")
    private var noteWork: DispatchWorkItem?
    private var sourceId = "", sourceApp = "", mine = false
    private var origin: NSRunningApplication?
    var preview = false
    let panel: PickWindow
    let view = PickView()
    /// The card's soft drop and ledge, behind the window, never taking the mouse.
    let ground = GroundPanel(reach: .all(PickView.pad)) { S2Draw.panel($0) }

    init() {
        panel = PickWindow(contentRect: NSRect(origin: .zero, size: PickView.size), styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false   // the ground panel paints the drop
        panel.level = .floating; panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        view.frame = NSRect(origin: .zero, size: PickView.size)
        view.model = self
        panel.contentView = view   // Soft 2: the paper card (no glass); its drop and ledge are the ground's
        ground.attach(to: panel)
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            self?.close("away", back: false)
        }
    }

    func open(text: String, sourceId: String, sourceApp: String, mine: Bool, things: PickThings?) {
        if IsSecureEventInputEnabled() { Pill.shared.flash("Pick parts is off while secure input is on"); return }
        let t0 = Date()
        if isOpen { close("again", back: false) }
        self.sourceId = sourceId; self.sourceApp = sourceApp; self.mine = mine
        origin = PutBack.remember()
        state = PickState(text: text, things: things)
        note = ""; view.top = 0
        place()
        isOpen = true
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view)
        view.needsDisplay = true
        log("pick: open, \(text.count) chars, \(state.pieces.count) \(PickRules.levelId(state.level)), \(Int(Date().timeIntervalSince(t0) * 1000)) ms")
    }

    /// back: the user's app comes to the front again.
    func close(_ why: String, back: Bool = true) {
        guard isOpen else { return }
        isOpen = false
        panel.orderOut(nil)
        if back, origin != nil { PutBack.raise(origin, "pick") }   // only over Drafter itself (PutRules)
        log("pick: closed (\(why))")
    }

    /// The screen with the mouse, centred, in its upper third.
    private func place() {
        let mouse = NSEvent.mouseLocation
        let s = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let vis = s?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = PickView.size
        let y = min(max(vis.maxY - vis.height / 3 - size.height / 2, vis.minY + 8), vis.maxY - size.height - 8)
        panel.setFrame(GroundRules.interactive(card: NSRect(x: vis.midX - size.width / 2, y: y, width: size.width, height: size.height)), display: false)
    }

    // MARK: keys and actions

    func key(_ k: PickKey) {
        switch state.key(k) {
        case .none: return
        case .redraw: break
        case .nothing(let w): say(w)
        case .close: close("esc")
        case .save(let s): keep(s, rest: false)
        case .saveRest(let s): keep(s, rest: true)
        case .insert(let s): insert(s)
        }
        view.needsDisplay = true
    }
    func say(_ w: String) {
        note = w; noteWork?.cancel()
        let job = DispatchWorkItem { [weak self] in self?.note = ""; self?.view.needsDisplay = true }
        noteWork = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: job)
    }

    /// The pick (or the rest) as a new clip and on the clipboard; the note beside the strip undoes both.
    private func keep(_ text: String, rest: Bool) {
        let ranges = state.picked.sorted().map { state.pieces[$0].range }
        let rec = PickRecord(text: text, from: sourceId, picked: ranges, at: Date().timeIntervalSince1970, level: state.level, rest: rest, mine: mine)
        guard !preview else { say(rest ? "The rest kept" : "Kept"); return }
        let before = NSPasteboard.general.string(forType: .string)
        History.keepPick(rec, app: sourceApp)
        History.copy(text)
        close(rest ? "kept the rest" : "kept")
        log("pick: kept \(rest ? "the rest" : "\(ranges.count) \(PickRules.levelId(state.level))"), \(text.count) chars")
        let app = sourceApp
        Pill.shared.flash(rest ? "The rest is a new clip · on the clipboard" : "Your pick is a new clip · on the clipboard",
                          button: StripButton("Undo", key: "", style: .primary) {
            History.keepPick(rec, app: app, remove: true)
            if NSPasteboard.general.string(forType: .string) == text, let before { History.copy(before) }
            log("pick: undo keep")
        })
    }

    /// Into the app the user came from; nothing is kept.
    private func insert(_ text: String) {
        guard !preview else { say("In the field"); return }
        guard let o = origin, !o.isTerminated else {
            close("insert, no app", back: false); History.copy(text); Pill.shared.flash("On the clipboard · ⌘V to paste"); return
        }
        close("insert")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            let how = Capture.put(text: text, origin: o)
            log("pick: insert \(text.count) chars, \(how)")
        }
    }

    // MARK: preview (made-up texts only)

    /// PREVIEW_ONLY=unhappy: a filter that holds nothing, a text with no such parts.
    func previewUnhappy(_ folder: String) throws {
        preview = true
        defer { preview = false; isOpen = false }
        func shot(_ name: String) throws { view.needsDisplay = true; try UIShots.save(view, folder + "/pick-" + name + ".png") }
        isOpen = true; note = ""; view.top = 0
        state = PickState(text: Self.prose, level: .sentences, things: { _ in [] })
        for k: PickKey in [.char("/"), .char("c"), .char("r"), .char("a"), .char("n"), .char("e")] { _ = state.key(k) }
        try shot("filter-empty")
        state = PickState(text: "A made-up line with no links.", level: .things, things: { _ in [] }); try shot("no-parts")
    }

    func preview(_ folder: String) throws {
        preview = true
        defer { preview = false; isOpen = false }
        let dark = Native.dark ? "-dark" : ""
        func shot(_ name: String) throws {
            view.needsDisplay = true
            // the card with its ground round it, as the two panels stack on screen
            guard let rep = GroundProof.bitmap(view, reach: ground.reach, paint: { S2Draw.panel($0) }),
                  let d = rep.representation(using: .png, properties: [:]) else { throw NSError(domain: "Pick", code: 1) }
            try d.write(to: URL(fileURLWithPath: folder + "/pick-\(name)\(dark).png"))
            try targetCheck(name)
        }
        func load(_ t: String, _ l: PickLevel? = nil) { state = PickState(text: t, level: l, things: FoundRules.pickThings(written: Date(timeIntervalSince1970: 1_794_729_600))); note = ""; view.top = 0; isOpen = true }

        try frameCheck()
        load(Self.prose, .sentences)
        state.picked = [1, 4, 7]; state.cursor = 4
        try shot("sentences")
        load(Self.list)
        state.picked = [1, 2, 5]; state.cursor = 5
        try shot("items")
        load(Self.mixed, .things)
        state.picked = [0, 3]; state.cursor = 3
        try shot("things")
        load(Self.mixed, .lines)
        for k: PickKey in [.char("/"), .char("r"), .char("e"), .char("n"), .char("t")] { _ = state.key(k) }
        _ = state.key(.down); _ = state.key(.shiftDown)
        try shot("filter")
        load(Self.prose, .paragraphs)
        _ = state.key(.enter)
        if case .nothing(let w) = state.key(.enter) { note = w }
        try shot("nothing")
        // a long list: the last row in view runs under the foot (it takes no clicks there)
        load(Self.long, .sentences)
        state.picked = [2]; state.cursor = 0
        try shot("long")
    }

    /// Every head and foot control drawn in the last shot against main's (none wider or taller), and clicks through
    /// the view's real hit code: at the centre of each of main's controls and 1 pt outside each of its edges, the
    /// answer is main's (rows inside the list); in the foot, no point reaches a row. Fails the preview run otherwise.
    private func targetCheck(_ name: String) throws {
        func z(_ s: CGSize) -> String { "\(Int(s.width.rounded()))x\(Int(s.height.rounded()))" }
        let t = view.targets
        let bigger = t.filter { !PickLookRules.noLarger($0.now, than: $0.main) }
        print("pick targets (\(name)): " + t.map { "\($0.name) \(z($0.now)) (main \(z($0.main)))" }.joined(separator: "; "))
        var points: [NSPoint] = []
        for h in view.mainHits {
            let r = h.r
            points += [NSPoint(x: r.midX, y: r.midY), NSPoint(x: r.minX - 1, y: r.midY), NSPoint(x: r.maxX + 1, y: r.midY),
                       NSPoint(x: r.midX, y: r.minY - 1), NSPoint(x: r.midX, y: r.maxY + 1)]
        }
        let differ = points.filter { view.hit($0) != view.mainHit($0, clipped: true) }
        // the foot, every 4 pt: main reached a row running under it in the gaps; now nothing there is a row
        var foot = 0, mainRow = 0, nowRow = 0
        for y in stride(from: PickView.H - PickView.footH + 1, to: PickView.H, by: 4) {
            for x in stride(from: CGFloat(1), to: PickView.W, by: 4) {
                let p = NSPoint(x: x, y: y); foot += 1
                if case .piece = view.mainHit(p, clipped: false) { mainRow += 1 }
                if case .piece = view.hit(p) { nowRow += 1 }
            }
        }
        print("pick clicks (\(name)): \(points.count) points at main's controls and 1 pt outside: \(differ.isEmpty ? "all as main" : "\(differ.count) differ \(differ.prefix(4))"); foot \(foot) points: main reached a row at \(mainRow), now \(nowRow)")
        if !bigger.isEmpty { throw NSError(domain: "Pick", code: 2, userInfo: [NSLocalizedDescriptionKey: "pick controls larger than main's: \(bigger.map(\.name))"]) }
        if !differ.isEmpty || nowRow > 0 { throw NSError(domain: "Pick", code: 3, userInfo: [NSLocalizedDescriptionKey: "pick clicks differ from main's"]) }
    }
    /// The panels: the key window is main's 640x470 card; the ground behind it never takes the mouse or the keys.
    private func frameCheck() throws {
        let ok = panel.frame.size == PickView.size && view.frame.size == PickView.size && ground.panel.ignoresMouseEvents
            && !ground.panel.canBecomeKey && !ground.panel.canBecomeMain && (panel.childWindows ?? []).contains(ground.panel)
            && GroundRules.frame(owner: panel.frame, ground.reach).contains(panel.frame)
        print("pick panels: window \(Int(panel.frame.width))x\(Int(panel.frame.height)) (main 640x470), ground behind it takes no mouse and no keys: \(ok)")
        if !ok { throw NSError(domain: "Pick", code: 4, userInfo: [NSLocalizedDescriptionKey: "pick panels: window or ground wrong"]) }
    }

    static let prose = """
    We moved the studio meeting to Thursday. Olena books the big room on the second floor. The heating there works again, so bring nothing warm.

    The budget for the winter fair grew by 2.5 percent, e.g. for the stands and the lights. Taras asks whether we still need the second van. If not, he cancels it by Monday.

    For the drawings, use the shared folder at https://example.com/fair/drawings. Iryna will check them on Wednesday. Questions go to the fair chat, not to email.
    """
    static let long = (1...24).map { "Step \($0) of the made-up checklist goes here, with a few more words so that some of the steps wrap onto a second line in the panel." }.joined(separator: " ")
    static let list = """
    Packing for the fair:
    - two folding tables
    - extension cords, the long ones
    - price cards in Ukrainian and English
    - the blue tablecloth
    1. call the venue about parking
    2. print 40 flyers
    - [ ] spare batteries for the card reader
    """
    static let mixed = """
    Rent for December: 18 500 грн, due 2026-12-05.
    Deposit back from the old place: $400 on 20 листопада.
    Contract scan: https://example.com/docs/lease-2026.pdf
    Landlord: owner@example.org, after 18:00 only.
    Next rent review on March 1, 2027.
    Rent calculator: https://example.com/calc?city=kyiv
    """
}

/// What a click in Pick parts acts on.
enum PickHit: Equatable { case level(PickLevel), key(PickKey), piece(Int), none }

/// A panel that takes the keys (the Quick panel's never does: it works through the event tap).
final class PickWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: drawing

final class PickView: NSView {
    weak var model: PickPanel?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }

    static let W: CGFloat = 640, H: CGFloat = 470
    static let headH: CGFloat = 44, footH: CGFloat = 76, gutter: CGFloat = 44, side: CGFloat = 16
    /// The card's size, the window's and the view's (main's); the ground panel reaches `pad` round it for the drop.
    static var size: NSSize { NSSize(width: W, height: H) }
    static let pad: CGFloat = 56
    static var listY: CGFloat { headH + 1 }
    static var listH: CGFloat { H - listY - footH }
    static var textX: CGFloat { gutter }
    static var textW: CGFloat { W - gutter - side - 28 }
    /// The pieces' text: the same font and line height as before, so a piece wraps to the same lines and its row keeps
    /// its height (rows are click areas).
    static var font: NSFont { Native.text(14) }
    static let lh: CGFloat = 20, pad0: CGFloat = 7
    static let levelType = S2Type(size: 13, line: 18, weight: 700), levelOff = S2Type(size: 13, line: 18, weight: 600)
    static let footType = S2Type(size: 12.5, line: 18, weight: 700)

    var top = 0
    private var rowRects: [(piece: Int, r: NSRect)] = []
    private var levelRects: [(PickLevel, NSRect)] = []
    private var actionRects: [(PickKey, NSRect)] = []
    /// Preview only: every control drawn at the last draw against main's size for it, main's rects with their action,
    /// and main's rows as main kept them (unclipped), for the click checks.
    private(set) var targets: [(name: String, now: CGSize, main: CGSize)] = []
    private(set) var mainHits: [(r: NSRect, hit: PickHit)] = []
    private(set) var mainRows: [(piece: Int, r: NSRect)] = []

    /// Lines a piece may take: sentences and items 3, paragraphs 4, lines and things 2.
    private func maxLines(_ l: PickLevel) -> Int { l == .paragraphs ? 4 : (l == .lines || l == .things) ? 2 : 3 }
    private func display(_ s: PickState, _ p: PickPiece) -> String {
        let t = (s.text as NSString).substring(with: p.range)
        return s.level == .paragraphs ? t.replacingOccurrences(of: "\n", with: " ") : t
    }
    private func rowH(_ s: PickState, _ i: Int) -> CGFloat {
        let n = TapeDraw.lines(display(s, s.pieces[i]), width: Self.textW, font: Self.font, lh: Self.lh, max: maxLines(s.level))
        return CGFloat(n) * Self.lh + Self.pad0 * 2
    }
    /// The first row in view: the cursor row stays whole in view, and the view moves only when it has to.
    private func fitTop(_ s: PickState, _ shown: [Int]) -> Int {
        guard !shown.isEmpty else { return 0 }
        let cur = min(s.cursor, shown.count - 1)
        var t = max(0, min(top, cur))
        func span(_ a: Int, _ b: Int) -> CGFloat { (a...b).reduce(0) { $0 + rowH(s, shown[$1]) } }
        while t < cur, span(t, cur) > Self.listH { t += 1 }
        while t > 0 {
            var h = rowH(s, shown[t - 1]), i = t
            while i < shown.count, h <= Self.listH { h += rowH(s, shown[i]); i += 1 }
            if h <= Self.listH { t -= 1 } else { break }
        }
        return t
    }

    override func draw(_ dirty: NSRect) {
        guard let m = model else { return }
        let card = NSRect(x: 0, y: 0, width: Self.W, height: Self.H)
        NSGraphicsContext.saveGraphicsState()
        let shape = NSBezierPath(roundedRect: card, xRadius: S2Radius.panel, yRadius: S2Radius.panel)
        shape.addClip()
        S2Draw.c(.paper).setFill(); card.fill()
        drawCard(m)
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawCard(_ m: PickPanel) {
        let s = m.state, W = Self.W, L = PickLookRules.self
        let checking = m.preview   // the click-target data is only gathered for the preview's checks
        targets = []; mainHits = []
        func c(_ t: S2Token) -> NSColor { S2Draw.c(t) }

        // head: the filter at the left, the five levels at the right as a segmented well (digits 1-5 as today); each
        // level inside main's rect for it
        let midH = Self.headH / 2
        levelRects = []
        let mainLv = L.mainLevelRects(widths: PickLevel.allCases.map { Self.mainLevelW($0, on: $0 == s.level) }, W: W, side: Self.side, headH: Self.headH)
        var cells: [(PickLevel, NSRect, Bool)] = []
        for (l, main) in zip(PickLevel.allCases, mainLv) {
            let on = l == s.level, digit = "\(l.rawValue)"
            let content = S2Draw.miniCapWidth(digit, h: 16) + 5 + S2Draw.width(l.word, on ? Self.levelType : Self.levelOff)
            let r = L.inside(main, width: content + 14, height: 24)
            cells.append((l, r, on)); levelRects.append((l, r))
            if checking { targets.append(("level " + l.word, r.size, main.size)); mainHits.append((main, .level(l))) }
        }
        let lx = (cells.first?.1.minX ?? W - Self.side) - 3
        if let first = cells.first?.1, let last = cells.last?.1 {
            let well = NSRect(x: first.minX - 3, y: first.minY - 3, width: last.maxX - first.minX + 6, height: first.height + 6)
            c(.well).setFill(); NSBezierPath(roundedRect: well, xRadius: well.height / 2, yRadius: well.height / 2).fill()
        }
        for (l, r, on) in cells {
            let face = r.insetBy(dx: 0, dy: 1)
            if on { S2Draw.ledged(face, radius: face.height / 2, face: c(.paper), ledge: 2, ledgeColor: c(.depth)) }
            let digit = "\(l.rawValue)", cw = S2Draw.miniCapWidth(digit, h: 16)
            let content = cw + 5 + S2Draw.width(l.word, on ? Self.levelType : Self.levelOff)
            let x0 = r.minX + L.pad(content: content, in: r.width)
            S2Draw.miniCap(digit, x: x0, mid: face.midY, h: 16)
            S2Draw.line(l.word, on ? Self.levelType : Self.levelOff, c(on ? .ink : .g2), x: x0 + cw + 5, mid: face.midY, width: r.maxX - x0 - cw - 5)
        }
        // the filter: a keyboard hint while idle (the glyph, the / cap, "Filter"; it takes no clicks, as on main); a
        // field on the well once typing starts
        let fx = Self.side
        if s.filtering || !s.query.isEmpty {
            let field = NSRect(x: fx, y: midH - 14, width: max(60, lx - 12 - fx), height: 28)
            c(.well).setFill(); NSBezierPath(roundedRect: field, xRadius: 14, yRadius: 14).fill()
            S2Draw.symbol("line.3.horizontal.decrease", in: NSRect(x: field.minX + 8, y: field.minY + 6, width: 16, height: 16), size: 12, color: c(s.filtering ? .ink : .g2))
            let qx = field.minX + 30, qw = field.maxX - 8 - qx
            let qa = S2Draw.attrs(.base, c(.ink), cut: .byTruncatingHead)
            TapeDraw.line(s.query, NSRect(x: qx, y: TapeDraw.lineTop(Soft2.nsFont(.base), mid: midH), width: qw, height: 22), qa)
            if s.filtering {
                let ww = s.query.isEmpty ? 0 : min(qw, TapeDraw.width(s.query, qa) + 1)
                S2Draw.caret(x: qx + ww, mid: midH, size: 14)
            }
        } else {
            S2Draw.symbol("magnifyingglass", in: NSRect(x: fx, y: midH - 8, width: 16, height: 16), size: 12, color: c(.g2))
            let cw = S2Draw.miniCap("/", x: fx + 24, mid: midH, h: 17)
            S2Draw.line("Filter", .small, c(.g2), x: fx + 24 + cw + 7, mid: midH, width: max(0, lx - 12 - (fx + 24 + cw + 7)))
        }

        // the pieces: each row is its click area (as before); a picked row a tinted pill on its ledge, the row the keys
        // act on a soft pill (never an outline)
        let shown = s.shown
        top = fitTop(s, shown)
        let y0 = Self.listY
        NSGraphicsContext.saveGraphicsState()
        NSRect(x: 0, y: y0, width: W, height: Self.listH).clip()
        rowRects = []
        if shown.isEmpty {
            let tx = s.pieces.isEmpty ? "No \(s.level.noun(2)) in this text" : "Nothing holds “\(s.query)”"
            S2UnhappyDraw.mark(.idle, in: NSRect(x: Self.textX, y: y0 + 14, width: UnhappyRules.foundSize, height: UnhappyRules.foundSize), calm: false)
            S2Draw.line(tx, .base, c(.ink), x: Self.textX + UnhappyRules.foundSize + 16, mid: y0 + 14 + UnhappyRules.foundSize / 2, width: Self.textW - UnhappyRules.foundSize - 16)
        }
        var y = y0, vi = top
        let q = PickRules.fold(s.query)
        let listRect = NSRect(x: 0, y: y0, width: W, height: Self.listH)
        if checking { mainRows = [] }
        while vi < shown.count, y < y0 + Self.listH {
            let i = shown[vi], p = s.pieces[i], h = rowH(s, i)
            let r = NSRect(x: 0, y: y, width: W, height: h)
            let picked = s.picked.contains(i), cur = vi == min(s.cursor, shown.count - 1)
            let pill = L.rowPill(r)
            if picked {
                S2Draw.ledged(NSRect(x: pill.minX, y: pill.minY, width: pill.width, height: pill.height - 3), radius: min(16, pill.height / 2),
                              face: c(.selT), ledge: cur ? 3 : 2, ledgeColor: c(.selS))
            } else if cur {
                c(.well).setFill(); NSBezierPath(roundedRect: pill, xRadius: min(16, pill.height / 2), yRadius: min(16, pill.height / 2)).fill()
            }
            // the tick box: an empty box, or a filled one with a tick (never colour alone)
            let box = NSRect(x: Self.side + 2, y: y + Self.pad0 + (Self.lh - 18) / 2, width: 18, height: 18)
            let bp = NSBezierPath(roundedRect: box.insetBy(dx: 0.75, dy: 0.75), xRadius: 5, yRadius: 5)
            if picked {
                c(.tick).setFill(); bp.fill()
                S2Draw.symbol("checkmark", in: box, size: 10, color: c(.onTick), weight: .heavy)
            } else {
                c(cur ? .g1 : .disc).setStroke(); bp.lineWidth = 1.5; bp.stroke()
            }
            let text = display(s, p)
            let tw = Self.textW - (s.level == .things ? 48 : 0)
            drawText(text, query: q, x: Self.textX, y: y + Self.pad0, width: tw, lines: maxLines(s.level), color: c(.ink))
            if s.level == .things {
                if let g = Self.thingGlyph[p.kind] ?? Self.foundGlyph(p.kind) {
                    TapeDraw.glyph(g, NSRect(x: W - Self.side - 16, y: y + Self.pad0 + (Self.lh - 16) / 2, width: 16, height: 16), color: c(.g2))
                } else {   // no symbol for this kind yet (amount): its word
                    S2Draw.line(p.kind, .small, c(.g2), x: W - Self.side - S2Draw.width(p.kind, .small), mid: y + Self.pad0 + Self.lh / 2)
                }
            }
            if let hit = L.rowHit(r, list: listRect) { rowRects.append((i, hit)) }   // never under the foot
            if checking { mainRows.append((i, r)) }
            y += h; vi += 1
        }
        // a thin bar at the right when the list runs past the view
        let total = shown.reduce(CGFloat(0)) { $0 + rowH(s, $1) }
        if total > Self.listH {
            let before = shown.prefix(top).reduce(CGFloat(0)) { $0 + rowH(s, $1) }
            let th = max(24, Self.listH * Self.listH / total), ty = y0 + (Self.listH - th) * min(1, before / max(1, total - Self.listH))
            c(.disc).setFill(); NSBezierPath(roundedRect: NSRect(x: W - 6, y: ty, width: 3, height: th), xRadius: 1.5, yRadius: 1.5).fill()
        }
        NSGraphicsContext.restoreGraphicsState()

        // the foot on the host band: the count and the result's first line, then the buttons in today's order
        let fy = Self.H - Self.footH
        c(.host).setFill(); NSRect(x: 0, y: fy, width: W, height: Self.footH).fill()
        let st = s.status
        S2Draw.line(m.note.isEmpty ? st.count : m.note, .small, c(m.note.isEmpty ? .g2 : .ink), x: Self.side, mid: fy + 19, width: W / 2 - Self.side)
        if !st.first.isEmpty {
            S2Draw.symbol("doc.on.doc", in: NSRect(x: W / 2, y: fy + 11, width: 14, height: 14), size: 11, color: c(.g2))
            S2Draw.line(st.first, .small, c(.ink), x: W / 2 + 20, mid: fy + 19, width: W / 2 - 20 - Self.side)
        }
        actionRects = []
        let ky = fy + 38
        let mainAc = L.mainActionRects(widths: L.foot.map { Self.mainActionW($0.key, cap: $0.cap) }, side: Self.side, top: ky)
        for (f, main) in zip(L.foot, mainAc) {
            let r = footButton(f.word, cap: f.cap, style: f.style, in: main, dim: f.key == .enter && s.picked.isEmpty)
            actionRects.append((f.key, r))
            if checking { targets.append((f.word, r.size, main.size)); mainHits.append((main, .key(f.key))) }
        }
        // list marks kept or dropped (M), right of the foot, when the text has list marks: a tick when kept
        if s.pieces.contains(where: { $0.body != $0.range }) {
            let main = L.mainMarksRect(width: Self.mainMarksW, W: W, side: Self.side, top: ky)
            let cw = S2Draw.miniCapWidth(L.marksCap, h: 17), ww = S2Draw.width(L.marksWord, Self.footType)
            let content = cw + 5 + ww + 4 + 10
            let r = L.inside(main, width: content + 8, height: 24)
            c(.well).setFill(); NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12).fill()
            let x0 = r.minX + L.pad(content: content, in: r.width, least: 2)
            S2Draw.miniCap(L.marksCap, x: x0, mid: r.midY, h: 17)
            S2Draw.line(L.marksWord, Self.footType, c(s.marks ? .ink : .g2), x: x0 + cw + 5, mid: r.midY, width: ww + 1)
            if s.marks { S2Draw.symbol("checkmark", in: NSRect(x: x0 + cw + 5 + ww + 4, y: r.minY + 7, width: 10, height: 10), size: 9, color: c(.tick), weight: .heavy) }
            actionRects.append((.char("m"), r))
            if checking { targets.append(("Marks", r.size, main.size)); mainHits.append((main, .key(.char("m")))) }
        }
    }

    // MARK: main's measured widths (its fonts; invariant, measured once)

    private static var widths: [String: CGFloat] = [:]
    private static func measured(_ key: String, _ make: () -> CGFloat) -> CGFloat {
        if let w = widths[key] { return w }
        let w = make(); widths[key] = w; return w
    }
    static func mainLevelW(_ l: PickLevel, on: Bool) -> CGFloat {
        measured("level\(l.rawValue)\(on)") { PickLookRules.mainLevel(wordW: TapeDraw.width(l.word, TapeDraw.at(Native.text(13, on ? .medium : .regular), Native.ink))).width }
    }
    static func mainActionW(_ k: PickKey, cap: String) -> CGFloat {
        measured("action" + cap) { PickLookRules.mainAction(capW: Panel.capWidth(cap), wordW: TapeDraw.width(PickLookRules.mainWord(k), TapeDraw.at(Panel.font, Native.ink))).width }
    }
    static var mainMarksW: CGFloat {
        measured("marks") { PickLookRules.mainMarks(wordW: TapeDraw.width(PickLookRules.marksWord, TapeDraw.at(Native.text(13), Native.ink))).width }
    }

    /// A foot button inside main's rect for its action: a pill on its ledge with the word and its key, centred, never
    /// larger than main's. Main's areas are small (a 24 pt cap and the word), so the key is written in the key-cap type
    /// inside the pill rather than on a cap of its own.
    private func footButton(_ word: String, cap: String, style: PickLookRules.Style, in main: NSRect, dim: Bool) -> NSRect {
        let ww = S2Draw.width(word, Self.footType), kw = S2Draw.width(cap, .keyCap)
        let content = ww + 5 + kw
        let r = PickLookRules.inside(main, width: content + 20, height: 24)
        let face: S2Token = style == .main ? .main : style == .ink ? .solid : .well
        let fg: S2Token = style == .main ? .onMain : style == .ink ? .onSolid : .ink
        let ledge: S2Ledge = style == .main ? .main : style == .ink ? .ink : .plain
        let faceR = NSRect(x: r.minX, y: r.minY, width: r.width, height: r.height - 3)
        NSGraphicsContext.saveGraphicsState()
        if dim { NSGraphicsContext.current?.cgContext.setAlpha(0.55) }
        S2Draw.ledged(faceR, radius: faceR.height / 2, face: S2Draw.c(face), ledge: 3, ledgeColor: S2Draw.c(ledge.color))
        let x0 = r.minX + PickLookRules.pad(content: content, in: r.width, least: 3)
        S2Draw.line(word, Self.footType, S2Draw.c(fg), x: x0, mid: faceR.midY, width: ww + 1)
        S2Draw.line(cap, .keyCap, S2Draw.c(fg).withAlphaComponent(0.7), x: x0 + ww + 5, mid: faceR.midY, width: kw + 1)
        NSGraphicsContext.restoreGraphicsState()
        return r
    }

    /// A thing the detector found: the glyph the cards and the reader use for its kind ("amount" is money).
    static func foundGlyph(_ kind: String) -> String? {
        let g = JournalMeta.foundGlyph(kind == "amount" ? "money" : kind)
        return g == "hash" ? nil : g
    }
    static let thingGlyph = ["link": "globe", "date": "calendar", "email": "mail", "person": "user", "project": "folder", "file": "file", "place": "map"]

    /// Wrapped text with the filter's matches on a soft accent tint.
    private func drawText(_ s: String, query: String, x: CGFloat, y: CGFloat, width w: CGFloat, lines n: Int, color: NSColor) {
        let a = TapeDraw.at(Self.font, color, lh: Self.lh, cut: .byWordWrapping)
        let str = NSMutableAttributedString(string: s, attributes: a)
        if !query.isEmpty {
            let folded = PickRules.fold(s) as NSString
            if folded.length == (s as NSString).length {           // folding kept the length: ranges line up
                var at = 0
                while at < folded.length {
                    let r = folded.range(of: query, range: NSRange(location: at, length: folded.length - at))
                    if r.location == NSNotFound || r.length == 0 { break }
                    str.addAttribute(.backgroundColor, value: S2Draw.c(.selT), range: r)
                    at = r.location + r.length
                }
            }
        }
        let lift = ((Self.lh - (Self.font.ascender - Self.font.descender + Self.font.leading)) / 2).rounded()
        str.draw(with: NSRect(x: x, y: y - lift, width: w, height: Self.lh * CGFloat(n)), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    // MARK: input

    override func keyDown(with e: NSEvent) {
        guard let m = model else { return }
        let f = e.modifierFlags
        guard let k = PickKeyMap.map(code: Int(e.keyCode), chars: e.characters ?? "", cmd: f.contains(.command), shift: f.contains(.shift),
                                     alt: f.contains(.option), filtering: m.state.filtering) else { return }
        m.key(k)
    }

    private var down: Int?, dragged = false
    private func piece(at p: NSPoint) -> Int? { rowRects.first { $0.r.contains(p) }?.piece }
    /// A point in the card (the view is the card).
    private func inCard(_ e: NSEvent) -> NSPoint { convert(e.locationInWindow, from: nil) }

    /// What a click at `p` (card coordinates) acts on: a level, a foot action, a piece, or nothing (main's order).
    func hit(_ p: NSPoint) -> PickHit {
        if let l = levelRects.first(where: { $0.1.contains(p) })?.0 { return .level(l) }
        if let k = actionRects.first(where: { $0.1.contains(p) })?.0 { return .key(k) }
        if let i = piece(at: p) { return .piece(i) }
        return .none
    }
    /// Main's answer for the same point (preview only): its controls, then its rows (`clipped`: as fixed now, rows
    /// only inside the list; else as main kept them, running under the foot).
    func mainHit(_ p: NSPoint, clipped: Bool) -> PickHit {
        if let h = mainHits.first(where: { $0.r.contains(p) })?.hit { return h }
        let list = NSRect(x: 0, y: Self.listY, width: Self.W, height: Self.listH)
        if let i = mainRows.first(where: { (clipped ? $0.r.intersection(list) : $0.r).contains(p) })?.piece { return .piece(i) }
        return .none
    }

    override func mouseDown(with e: NSEvent) {
        guard let m = model else { return }
        let p = inCard(e)
        switch hit(p) {
        case .level(let l): m.state.setLevel(l); needsDisplay = true; return
        case .key(let k): m.key(k); return
        case .piece(let i): down = i
        case .none: down = nil
        }
        dragged = false
    }
    override func mouseDragged(with e: NSEvent) {
        guard let m = model, let a = down, let b = piece(at: inCard(e)) else { return }
        if b == a && !dragged { return }
        m.state.drag(from: a, to: b, start: !dragged)
        dragged = true; needsDisplay = true
    }
    override func mouseUp(with e: NSEvent) {
        guard let m = model, let a = down else { return }
        if !dragged { m.state.click(a); needsDisplay = true }
        down = nil; dragged = false
    }
    override func scrollWheel(with e: NSEvent) {
        guard let m = model else { return }
        let n = m.state.shown.count
        guard n > 0, abs(e.scrollingDeltaY) > 2 else { return }
        m.state.cursor = max(0, min(n - 1, m.state.cursor + (e.scrollingDeltaY < 0 ? 1 : -1)))
        needsDisplay = true
    }
}
