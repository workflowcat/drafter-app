// The capture deck, round 5 "Stack" (23 November 2026; the user: the deck "must not wander", one column instead of a
// long strip, larger images, the actions on each shot). Rounds 4-4c ("Hand": a fan of cards above the caret, one bar
// under it) are in docs/rounds/2026-11-17-deck.md. Soft 2 look (7 December 2026, the S2Stack board): one paper panel on
// its ledge; the head: the screenshot chip, "Shots", the count, a round + for the next shot and the close x (drag the
// head to move the deck); one column, oldest at the top: the selected shot open on the selection tint (its number and
// time, round Mark up, Voice, Take again and Delete, the picture, its caption, Copy and Insert for this one), the others
// folded to 52 pt rows (number, a small picture, the caption, the time; on hover the same actions as round symbols);
// the foot: "All N, in order", Copy all, Insert all (ink, with ↵ while ↵ still inserts). Every action and key is the
// one round 5 had; Pin left the deck (the owner's cut, 7 December 2026: app/Pin.swift stays). The column scrolls up
// and down only past 70% of the screen (DeckRules.placeStack); a new shot scrolls it to the bottom. A click on a shot
// selects it; nothing is inserted by a click on a picture. A drag up or down reorders.
// The deck never takes the user's keys: its panel never becomes key, so their caret stays in their app. Rules: app/DeckRules.swift.
import AppKit

final class HandView: NSView {
    weak var model: CaptureNote?
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }

    // MARK: geometry (flipped view points)

    static let pad = DeckRules.stackPad, corner: CGFloat = S2Radius.panel, tool: CGFloat = 26
    /// The deck's ground: its face again and the 6 pt ledge under it, painted by a panel behind the deck's window
    /// (app/GroundPanel.swift), so a click on the ledge reaches the app below, as main's had no ledge.
    static func ground(_ face: NSRect) {
        S2Draw.ledged(face, radius: corner, face: S2Draw.c(.paper), ledge: DeckRules.stackLedge, ledgeColor: S2Draw.c(.depth))
    }
    static let groundReach = GroundRules.Reach.under(DeckRules.stackLedge)
    /// A folded shot's row, the space between shots, the open card's inner pad, its picture's most width.
    static let rowH: CGFloat = 52, gap: CGFloat = 8, cardPad: CGFloat = 12, small: CGFloat = 24
    static var imageW: CGFloat { DeckRules.stackW - 2 * cardPad }
    static let titleType = S2Type(size: 18, line: 24, weight: 800), countType = S2Type(size: 13, line: 18, weight: 800, tabular: true)
    static let rowType = S2Type(size: 14, line: 20, weight: 600), captionType = S2Type(size: 15, line: 21, weight: 700)
    /// The most the panel may be high before the list scrolls (CaptureNote sets it from the screen when it places it).
    var maxH: CGFloat = .greatestFiniteMagnitude
    private var count: Int { model?.pics.count ?? 0 }
    private var selected: Int? { model?.selectedIndex }
    private var width: CGFloat { DeckRules.stackW + 2 * Self.pad }
    var headRect: NSRect { NSRect(x: Self.pad, y: Self.pad, width: DeckRules.stackW, height: DeckRules.stackHeadH) }
    var closeRect: NSRect { NSRect(x: headRect.maxX - 24, y: headRect.midY - 12, width: 24, height: 24) }
    /// The next shot: a round + left of the close x (28 pt, under round 5's 36 x 30 button).
    var nextRect: NSRect { NSRect(x: closeRect.minX - 8 - 28, y: headRect.midY - 14, width: 28, height: 28) }
    var listTop: CGFloat { headRect.maxY + 8 }
    private func open(_ i: Int) -> Bool { i == selected }
    /// The caption lines of shot `i` (and a take's words so far, faint).
    private func caption(_ i: Int) -> [(String, Bool)] {
        guard let m = model, m.pics.indices.contains(i) else { return [] }
        let p = m.pics[i]
        var out = DeckRules.label(p.caption, width: 30, lines: 2).map { ($0, false) }
        if m.listeningFor == p.id, talking {
            let live = m.heardLive.trimmingCharacters(in: .whitespaces)
            if !live.isEmpty { out += DeckRules.labelTail(live, width: 30).map { ($0.line, true) } }
        }
        return Array(out.suffix(3))
    }
    /// The open card's picture: the column's picture size, narrowed to the card's inside.
    private func imageSize(_ i: Int) -> CGSize {
        guard let m = model, m.pics.indices.contains(i) else { return CGSize(width: Self.imageW, height: 150) }
        let s = DeckRules.stackImage(pixels: CGSize(width: m.pics[i].shot.width, height: m.pics[i].shot.height))
        let k = min(1, Self.imageW / max(1, s.width))
        return CGSize(width: (s.width * k).rounded(), height: max(24, (s.height * k).rounded()))
    }
    private func captionH(_ i: Int) -> CGFloat { max(40, CGFloat(max(1, caption(i).count)) * Self.captionType.line + 12) }
    private func itemHeight(_ i: Int) -> CGFloat {
        guard open(i) else { return Self.rowH }
        let p = Self.cardPad
        return p + Self.tool + 10 + imageSize(i).height + 10 + captionH(i) + 10 + Self.tool + p
    }
    /// Where each shot sits in the list (deck order: oldest at the top, newest at the bottom).
    private func offsets() -> [CGFloat] {
        var y: CGFloat = 0, out: [CGFloat] = []
        for i in 0..<count { out.append(y); y += itemHeight(i) + Self.gap }
        return out
    }
    /// The open card stands 6 pt on its ledge: the list keeps room for it under the last shot.
    var contentH: CGFloat { count == 0 ? 0 : offsets().last! + itemHeight(count - 1) + 6 }
    var listH: CGFloat { max(0, min(contentH, maxH - DeckRules.stackChrome)) }
    var listRect: NSRect { NSRect(x: 0, y: listTop, width: width, height: listH) }
    var footY: CGFloat { listRect.maxY + 10 }
    var scrollY: CGFloat = 0
    private var scrolls: Bool { contentH > listH + 0.5 }
    /// Shot `i`'s box in the view (it can be scrolled out of the list).
    func box(_ i: Int) -> NSRect {
        let o = offsets()
        return NSRect(x: Self.pad, y: listTop + (o.indices.contains(i) ? o[i] : 0) - scrollY, width: DeckRules.stackW, height: itemHeight(i))
    }
    /// The open card's parts: its head row, picture, caption field and the row of Copy and Insert.
    private func cardParts(_ b: NSRect, _ i: Int) -> (head: NSRect, image: NSRect, caption: NSRect, acts: NSRect) {
        let p = Self.cardPad, im = imageSize(i)
        let head = NSRect(x: b.minX + p, y: b.minY + p, width: b.width - 2 * p, height: Self.tool)
        let image = NSRect(x: b.minX + p + ((Self.imageW - im.width) / 2).rounded(), y: head.maxY + 10, width: im.width, height: im.height)
        let cap = NSRect(x: b.minX + p, y: image.maxY + 10, width: b.width - 2 * p, height: captionH(i))
        let acts = NSRect(x: b.minX + p, y: cap.maxY + 10, width: b.width - 2 * p, height: Self.tool)
        return (head, image, cap, acts)
    }

    @discardableResult
    func fit(room: CGFloat = 0) -> NSSize {
        scrollY = DeckRules.clampScroll(scrollY, content: contentH, room: listH)
        // the card alone, main's height: its 6 pt ledge is the ground panel's (CaptureNote.ground), under the window
        let s = NSSize(width: width, height: (footY + DeckRules.stackFootH + Self.pad).rounded(.up))
        frame = NSRect(origin: .zero, size: s)
        return s
    }

    // MARK: buttons

    private var listening: Bool { talking && model?.listeningFor != nil }
    private var talking: Bool { previewTalking || (Talk.shared.state == .listening && Talk.shared.toNote) }
    private func listens(_ i: Int) -> Bool {
        guard let m = model, m.pics.indices.contains(i) else { return false }
        return talking && m.listeningFor == m.pics[i].id
    }
    /// ↵ still inserts all (until the user types in their app): Insert all shows a ↵ key cap. `previewReturn`: the renders.
    var previewReturn = false
    var returnHint: Bool { previewReturn || model?.returnHint == true }
    private var captureKey: String { Capture.keys.first ?? "" }
    /// A pill button's width: its symbol, its word, a small key cap.
    private static func pillW(_ word: String, glyph: Bool, key: String = "", type: S2Type = .button) -> CGFloat {
        (glyph ? 26 : 14) + S2Draw.width(word, type) + (key.isEmpty ? (glyph ? 9 : 14) : 8 + S2Draw.miniCapWidth(key, h: 18) + 6)
    }
    /// The deck's own buttons: the next shot in the head, Copy all and Insert all at the foot's right.
    func footButtons() -> [(DeckRules.FootAct, NSRect)] {
        let y = footY, h = DeckRules.stackFootH, right = Self.pad + DeckRules.stackW
        let ia = Self.pillW(DeckRules.FootAct.insertAll.word(count: count), glyph: false, key: returnHint ? "↵" : "", type: .buttonMain)
        let ca = Self.pillW(DeckRules.FootAct.copyAll.word(count: count), glyph: false, type: .buttonMain)
        return [(.next, nextRect),
                (.copyAll, NSRect(x: right - ia - 8 - ca, y: y, width: ca, height: h)),
                (.insertAll, NSRect(x: right - ia, y: y, width: ia, height: h))]
    }
    /// Shot `i`'s own buttons. Open: Mark up, Voice, Take again, Delete as round symbols in its head; Copy (main) and
    /// Insert (ink) under its caption. Folded: the same six as 24 pt round symbols at the row's right.
    func shotButtons(_ i: Int) -> [(DeckRules.ShotAct, NSRect)] {
        let b = box(i)
        var out: [(DeckRules.ShotAct, NSRect)] = []
        if open(i) {
            let parts = cardParts(b, i), t = Self.tool
            var tx = parts.head.maxX - t
            for a in Self.cardTools.reversed() { out.append((a, NSRect(x: tx, y: parts.head.minY, width: t, height: t))); tx -= t + 6 }
            let cw = Self.pillW(DeckRules.ShotAct.copy.word(), glyph: true), iw = Self.pillW(DeckRules.ShotAct.insert.word(), glyph: true)
            out.append((.copy, NSRect(x: parts.acts.minX, y: parts.acts.minY, width: cw, height: t)))
            out.append((.insert, NSRect(x: parts.acts.minX + cw + 8, y: parts.acts.minY, width: iw, height: t)))
        } else {
            let s = Self.small, n = CGFloat(Self.rowActs.count)
            var x = b.maxX - 10 - n * s - (n - 1) * 3
            for a in Self.rowActs { out.append((a, NSRect(x: x, y: (b.midY - s / 2).rounded(), width: s, height: s))); x += s + 3 }
        }
        return out
    }
    static let cardTools: [DeckRules.ShotAct] = [.markup, .voice, .retake, .delete]
    static let rowActs: [DeckRules.ShotAct] = [.insert, .copy, .voice, .markup, .retake, .delete]
    private func enabled(_ a: DeckRules.ShotAct) -> Bool {
        guard let m = model else { return false }
        switch a { case .insert: return DeckRules.mayInsert(busy: m.inserting, count: m.pics.count); case .retake: return !m.collecting; default: return true }
    }
    private func enabled(_ f: DeckRules.FootAct) -> Bool {
        guard let m = model else { return false }
        switch f { case .insertAll: return DeckRules.mayInsert(busy: m.inserting, count: m.pics.count); case .next: return !m.collecting; case .copyAll: return !m.pics.isEmpty }
    }

    // MARK: state

    var hovered: Int?
    var hoverAct: (Int, DeckRules.ShotAct)?
    var hoverFoot: DeckRules.FootAct?
    var hoverClose = false
    /// The renders: draw the listening shot's take as live.
    var previewTalking = false
    /// A shot held by the mouse: its index, where it was pressed, how far it went up or down, whether it reorders.
    var held: (i: Int, from: NSPoint, dy: CGFloat, moved: Bool)?
    /// A button held down: its key, when, where it was pressed and the shot it belongs to (nil: a foot or head button).
    private var pressed: (key: String, at: Date, from: NSPoint, shot: Int?)?
    private var dragDeck: NSPoint?

    func reset() {
        hovered = nil; hoverAct = nil; hoverFoot = nil; hoverClose = false; held = nil; pressed = nil; dragDeck = nil; scrollY = 0
    }
    func stopMotion() {}
    /// The deck's shots changed (added, taken out, moved, selected): the panel fits again.
    func cardsChanged() {
        held = nil; hovered = nil; hoverAct = nil
        model?.refit()
        fit(); needsDisplay = true
        // hover again from where the mouse is now: the shots under it moved
        if let w = window { let p = convert(w.mouseLocationOutsideOfEventStream, from: nil); if bounds.contains(p) { hover(p) } }
    }
    /// Shot `i` shows its buttons and takes clicks on them (DeckRules.showsButtons: one rule for both).
    private func showsButtons(_ i: Int) -> Bool { DeckRules.showsButtons(i, selected: selected, hovered: hovered, holding: held != nil) }
    /// A new shot: the list scrolls to the bottom, where it is.
    func flyIn(_ id: UUID) { scrollY = .greatestFiniteMagnitude; fit(); needsDisplay = true }

    // MARK: the mouse

    func shot(at p: NSPoint) -> Int? {
        guard listRect.contains(p) else { return nil }
        return (0..<count).first { box($0).contains(p) }
    }
    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseMoved(with e: NSEvent) { hover(convert(e.locationInWindow, from: nil)) }
    override func mouseExited(with e: NSEvent) { hover(nil) }
    /// A shot's button under the mouse: the open card's always, a folded row's while the mouse is on it.
    private func actAt(_ p: NSPoint) -> (Int, DeckRules.ShotAct)? {
        guard let i = shot(at: p), showsButtons(i) else { return nil }
        return shotButtons(i).first { $0.1.contains(p) }.map { (i, $0.0) }
    }
    private func hover(_ p: NSPoint?) {
        guard held == nil, dragDeck == nil else { return }
        hoverClose = p.map { closeRect.contains($0) } ?? false
        hoverFoot = p.flatMap { q in footButtons().first { $0.1.contains(q) }?.0 }
        hovered = p.flatMap { shot(at: $0) }
        hoverAct = p.flatMap { actAt($0) }
        if let q = p, headRect.contains(q), !hoverClose, hoverFoot == nil { NSCursor.openHand.set() } else { NSCursor.arrow.set() }
        needsDisplay = true
    }
    override func scrollWheel(with e: NSEvent) {
        guard scrolls else { return }
        scrollY = DeckRules.clampScroll(scrollY - e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 1 : 8), content: contentH, room: listH)
        hover(convert(e.locationInWindow, from: nil))
    }

    override func mouseDown(with e: NSEvent) {
        guard let m = model else { return }
        let p = convert(e.locationInWindow, from: nil)
        if closeRect.contains(p) { m.dismiss(); return }
        if let f = footButtons().first(where: { $0.1.contains(p) })?.0 {
            if enabled(f) { pressed = ("foot\(f.rawValue)", Date(), p, nil); needsDisplay = true }
            return
        }
        if let (i, a) = actAt(p) {
            if enabled(a) { pressed = ("shot\(i).\(a.rawValue)", Date(), p, i); needsDisplay = true }
            return
        }
        if headRect.contains(p) { dragDeck = NSEvent.mouseLocation; NSCursor.closedHand.set(); return }
        if let i = shot(at: p) { held = (i, p, 0, false) }
    }
    override func mouseDragged(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if let pr = pressed {
            // a press that moves: a shot's button becomes that shot's reorder drag, any other is cancelled (DeckRules.pressMove)
            switch DeckRules.pressMove(dx: p.x - pr.from.x, dy: p.y - pr.from.y, onShot: pr.shot != nil, count: count) {
            case .stay: break
            case .cancel: pressed = nil
            case .reorder: pressed = nil; held = (pr.shot!, pr.from, p.y - pr.from.y, true); hoverAct = nil
            }
            needsDisplay = true; return
        }
        if let d = dragDeck {
            let now = NSEvent.mouseLocation
            model?.drag(by: now.x - d.x, now.y - d.y); dragDeck = now
            return
        }
        guard var h = held, count > 1 else { return }
        let dx = p.x - h.from.x, dy = p.y - h.from.y
        if !h.moved, DeckRules.reordersInColumn(dx: dx, dy: dy) { h.moved = true }
        h.dy = dy; held = h
        if h.moved { needsDisplay = true }
    }
    /// Where a held shot lands: the shot whose middle is nearest its middle now.
    private func dropAt(_ h: (i: Int, from: NSPoint, dy: CGFloat, moved: Bool)) -> Int {
        let mid = box(h.i).midY + h.dy
        return (0..<count).min { abs(box($0).midY - mid) < abs(box($1).midY - mid) } ?? h.i
    }
    override func mouseUp(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if let pr = pressed {
            // a button acts on mouse up inside it, after showing pressed for at least 80 ms
            let foot = footButtons().first { "foot\($0.0.rawValue)" == pr.key }
            let shotHit = actAt(p).flatMap { "shot\($0.0).\($0.1.rawValue)" == pr.key ? $0 : nil }
            let inside = foot?.1.contains(p) == true || shotHit != nil
            let wait = max(0, DeckRules.pressSeconds - Date().timeIntervalSince(pr.at))
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                guard let self else { return }
                self.pressed = nil; self.needsDisplay = true
                guard inside else { return }
                if let f = foot?.0 { self.press(f) } else if let (i, a) = shotHit { self.press(a, on: i) }
            }
            return
        }
        if dragDeck != nil { dragDeck = nil; NSCursor.openHand.set(); model?.dragEnded(); return }
        guard let h = held, let m = model else { held = nil; return }
        held = nil
        if !h.moved { m.select(h.i); return }
        let to = dropAt(h)
        if to != h.i { m.move(h.i, to: to) } else { needsDisplay = true }
    }
    func press(_ f: DeckRules.FootAct) {
        guard let m = model, enabled(f) else { return }
        switch f { case .next: m.addAnother(); case .copyAll: m.copyAll(); case .insertAll: m.putAll() }
        needsDisplay = true
    }
    func press(_ a: DeckRules.ShotAct, on i: Int) {
        guard let m = model, m.pics.indices.contains(i), enabled(a) else { return }
        switch a {
        case .insert: m.putOne(i)
        case .copy: m.copyOne(i)
        case .delete: m.dropOne(i)
        case .voice:
            let on = m.listeningFor.flatMap { id in m.pics.firstIndex { $0.id == id } }
            m.micTap(on ?? i)
        case .markup: m.markup(i)
        case .retake: m.retake(i)
        }
        needsDisplay = true
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityLabel() -> String? {
        "Screenshot deck, \(count) pictures, picture \((selected ?? 0) + 1) selected. Buttons on each picture: " +
            DeckRules.ShotAct.allCases.map { $0.word(listening: listening) }.joined(separator: ", ") +
            ". Next shot in the head. At the foot: " + [DeckRules.FootAct.copyAll, .insertAll].map { $0.word(count: count) }.joined(separator: ", ")
    }

    // MARK: drawing (Soft 2 tokens: app/Soft2Draw.swift)

    private static let clock: DateFormatter = { let f = DateFormatter(); f.dateFormat = "H:mm"; return f }()
    private func c(_ t: S2Token) -> NSColor { S2Draw.c(t) }

    override func draw(_ dirty: NSRect) {
        guard let m = model else { return }
        S2Draw.ledged(bounds, radius: Self.corner, face: c(.paper))
        drawHead()
        NSGraphicsContext.saveGraphicsState()
        NSRect(x: 0, y: listRect.minY - 4, width: width, height: listRect.height + 8).clip()
        for i in 0..<count where held?.i != i || held?.moved != true { drawShot(i, at: box(i)) }
        if let h = held, h.moved, m.pics.indices.contains(h.i) {
            let to = box(dropAt(h))
            c(.main).setFill()
            NSBezierPath(roundedRect: NSRect(x: Self.pad + 8, y: (h.dy < 0 ? to.minY - 6 : to.maxY + 2).rounded(), width: DeckRules.stackW - 16, height: 3),
                         xRadius: 1.5, yRadius: 1.5).fill()
            drawShot(h.i, at: box(h.i).offsetBy(dx: 0, dy: h.dy), lifted: true)
        }
        NSGraphicsContext.restoreGraphicsState()
        if scrolls { drawScroller() }
        drawFoot()
        drawTip()
    }

    /// The head: the screenshot chip, "Shots" and the count (or "Taking the next one…"), the round + and the close x.
    private func drawHead() {
        let h = headRect, mid = h.midY
        S2Draw.chip(.screen, center: NSPoint(x: h.minX + 2 + 13, y: mid), side: 26)
        var x = h.minX + 2 + 26 + 10
        if model?.collecting == true {
            S2Draw.line("Taking the next one…", Self.rowType, c(.g1), x: x, mid: mid, width: nextRect.minX - 8 - x)
        } else {
            x += S2Draw.line("Shots", Self.titleType, c(.ink), x: x, mid: mid) + 8
            let n = "\(count)", cw = max(28, S2Draw.width(n, Self.countType) + 16)
            let cr = NSRect(x: x, y: mid - 12, width: cw, height: 24)
            S2Draw.ledged(cr, radius: 12, face: c(.well), ledge: 0)
            S2Draw.line(n, Self.countType, c(.g1), x: cr.minX + (cw - S2Draw.width(n, Self.countType)) / 2, mid: cr.midY)
        }
        let nr = nextRect, over = hoverFoot == .next, down = pressed?.key == "foot\(DeckRules.FootAct.next.rawValue)", on = enabled(.next)
        S2Draw.ledged(nr.offsetBy(dx: 0, dy: down ? 1 : 0), radius: 14, face: c(over ? .well : .paper), ledge: down ? 1 : 2, ledgeColor: c(.depth))
        let ring = NSBezierPath(ovalIn: nr.offsetBy(dx: 0, dy: down ? 1 : 0).insetBy(dx: 0.75, dy: 0.75)); ring.lineWidth = 1.5; c(.line).setStroke(); ring.stroke()
        S2Draw.symbol("plus", in: nr.offsetBy(dx: 0, dy: down ? 1 : 0), size: 13, color: c(on ? .ink : .g2), weight: .bold)
        let cr = closeRect
        if hoverClose { c(.well).setFill(); NSBezierPath(ovalIn: cr).fill() }
        S2Draw.symbol("xmark", in: cr, size: 11, color: c(hoverClose ? .ink : .g2), weight: .bold)
    }

    /// One shot: open on the selection tint, or folded to a row; a take listening for it rings it in the voice colour.
    private func drawShot(_ i: Int, at b: NSRect, lifted: Bool = false) {
        guard let m = model, m.pics.indices.contains(i) else { return }
        if lifted {
            NSGraphicsContext.saveGraphicsState()
            let sh = NSShadow(); sh.shadowColor = c(.drop); sh.shadowBlurRadius = 14; sh.shadowOffset = NSSize(width: 0, height: -8); sh.set()
            c(.paper).setFill(); NSBezierPath(roundedRect: b, xRadius: open(i) ? 22 : 20, yRadius: open(i) ? 22 : 20).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        if open(i) { drawCard(i, b) } else { drawRow(i, b) }
        if listens(i) {
            let rr = NSBezierPath(roundedRect: b.insetBy(dx: -2, dy: -2), xRadius: 24, yRadius: 24)
            rr.lineWidth = 2; c(.cVoice).setStroke(); rr.stroke()
        }
        _ = m
    }
    /// The number chip (`.s2-nchip`): ink round, its number on it.
    private func number(_ i: Int, center p: NSPoint) {
        let r = NSRect(x: p.x - 12, y: p.y - 12, width: 24, height: 24)
        c(.solid).setFill(); NSBezierPath(ovalIn: r).fill()
        let n = "\(i + 1)", t = Self.countType
        S2Draw.line(n, t, c(.onSolid), x: r.minX + (24 - S2Draw.width(n, t)) / 2, mid: r.midY)
    }
    private func picture(_ i: Int, in r: NSRect, radius: CGFloat, fill: Bool) {
        guard let m = model, m.pics.indices.contains(i), let th = m.pics[i].thumb else { return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).addClip()
        let s = th.size, k = fill ? max(r.width / max(1, s.width), r.height / max(1, s.height)) : min(r.width / max(1, s.width), r.height / max(1, s.height))
        let d = NSRect(x: r.midX - s.width * k / 2, y: r.midY - s.height * k / 2, width: s.width * k, height: s.height * k)
        th.draw(in: d, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        NSGraphicsContext.restoreGraphicsState()
        let e = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius); e.lineWidth = 1; c(.line).setStroke(); e.stroke()
    }
    /// A folded shot (`.s2p-strow`): number, a small picture, the caption (or "No caption"), the time; on hover its
    /// actions as round symbols over the caption's end and the time.
    private func drawRow(_ i: Int, _ b: NSRect) {
        guard let m = model else { return }
        let over = hovered == i && held == nil
        S2Draw.ledged(NSRect(x: b.minX, y: b.minY, width: b.width, height: b.height - 3), radius: 20,
                      face: c(over ? .host : .host2), ledge: 3, ledgeColor: c(.depth))
        let mid = (b.minY + (b.height - 3) / 2).rounded()
        number(i, center: NSPoint(x: b.minX + 8 + 12, y: mid))
        picture(i, in: NSRect(x: b.minX + 40, y: mid - 19, width: 58, height: 38), radius: 8, fill: true)
        let tx = b.minX + 40 + 58 + 10
        let actsX = showsButtons(i) ? (shotButtons(i).first?.1.minX ?? b.maxX) - 6 : b.maxX - 12
        if !showsButtons(i) {
            let t = m.pics[i].at.map { Self.clock.string(from: $0) } ?? ""
            let tw = t.isEmpty ? 0 : S2Draw.width(t, .time)
            S2Draw.line(t, .time, c(.g2), x: b.maxX - 14 - tw, mid: mid)
            let cap = m.pics[i].caption.trimmingCharacters(in: .whitespacesAndNewlines)
            S2Draw.line(cap.isEmpty ? "No caption" : cap, Self.rowType, c(cap.isEmpty ? .g2 : .ink), x: tx, mid: mid, width: max(0, b.maxX - 14 - tw - 10 - tx))
        } else {
            let cap = m.pics[i].caption.trimmingCharacters(in: .whitespacesAndNewlines)
            if actsX - tx > 30 { S2Draw.line(cap, Self.rowType, c(.ink), x: tx, mid: mid, width: actsX - tx) }
            drawButtons(i)
        }
    }
    /// The open shot (`.s2p-card-sel`): on the selection tint and its ledge; number, time and round tools; the picture;
    /// its caption in a paper field (a take's level and words while it listens); Copy and Insert, "this one".
    private func drawCard(_ i: Int, _ b: NSRect) {
        guard let m = model else { return }
        let parts = cardParts(b, i)
        S2Draw.ledged(b, radius: 22, face: c(.selT), ledge: 6, ledgeColor: c(.selS))
        number(i, center: NSPoint(x: parts.head.minX + 12, y: parts.head.midY))
        S2Draw.line(m.pics[i].at.map { Self.clock.string(from: $0) } ?? "", .time, c(.g2), x: parts.head.minX + 32, mid: parts.head.midY)
        c(.paper).setFill(); NSBezierPath(roundedRect: parts.image.insetBy(dx: -4, dy: -4), xRadius: 14, yRadius: 14).fill()
        picture(i, in: parts.image, radius: 10, fill: false)
        // the caption field
        let cf = parts.caption
        S2Draw.ledged(cf, radius: 18, face: c(.paper), ledge: 0)
        let lines = caption(i)
        var tx = cf.minX + 14
        if listens(i) {
            S2Draw.symbol("mic.fill", in: NSRect(x: tx - 2, y: cf.midY - 9, width: 18, height: 18), size: 13, color: c(.cVoice))
            tx += 20
            for (k, v) in DeckRules.bars(m.levels, n: 4).enumerated() {
                let h = max(3, v * 16)
                c(v > 0.05 ? .cVoice : .g2).setFill()
                NSBezierPath(roundedRect: NSRect(x: tx + CGFloat(k) * 5, y: cf.midY - h / 2, width: 3, height: h), xRadius: 1.5, yRadius: 1.5).fill()
            }
            tx += 28
        }
        if lines.isEmpty {
            S2Draw.line(listens(i) ? "Listening…" : "Say a caption with the mic", .base, c(.g2), x: tx, mid: cf.midY, width: cf.maxX - 14 - tx)
        } else {
            let top = cf.midY - CGFloat(lines.count) * Self.captionType.line / 2
            for (k, (l, faint)) in lines.enumerated() {
                S2Draw.line(l, Self.captionType, c(faint ? .g2 : .ink), x: tx, mid: top + (CGFloat(k) + 0.5) * Self.captionType.line, width: cf.maxX - 14 - tx)
            }
        }
        if showsButtons(i) { drawButtons(i) }
        if count > 1, let last = shotButtons(i).last?.1 {
            let w = S2Draw.width("this one", .small)
            if parts.acts.maxX - w > last.maxX + 8 { S2Draw.line("this one", .small, c(.g2), x: parts.acts.maxX - w, mid: parts.acts.midY) }
        }
    }
    private func symbolName(_ a: DeckRules.ShotAct, live: Bool) -> String {
        switch a {
        case .insert: return "arrow.turn.down.right"; case .copy: return "doc.on.doc"; case .delete: return "trash"
        case .voice: return live ? "stop.fill" : "mic"; case .markup: return "pencil"; case .retake: return "arrow.counterclockwise"
        }
    }
    private func drawButtons(_ i: Int) {
        let down = pressed?.key
        for (a, r0) in shotButtons(i) {
            let over = hoverAct.map { $0.0 == i && $0.1 == a } ?? false, d = down == "shot\(i).\(a.rawValue)", on = enabled(a)
            let r = r0.offsetBy(dx: 0, dy: d ? 1 : 0)
            if open(i), a == .copy || a == .insert {
                // Copy is the main button, Insert sits beside it in ink (.s2-main, .s2-inkbtn)
                let main = a == .copy
                S2Draw.ledged(r, radius: r.height / 2, face: c(main ? .main : .solid), ledge: d ? 1 : 3, ledgeColor: c(main ? .mainLedge : .solidLedge))
                if over && !d { c(.onMain).withAlphaComponent(0.12).setFill(); NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill() }
                let fg = c(main ? .onMain : .onSolid).withAlphaComponent(on ? 1 : 0.5)
                S2Draw.symbol(symbolName(a, live: false), in: NSRect(x: r.minX + 8, y: r.minY, width: 14, height: r.height), size: 11, color: fg, weight: .bold)
                S2Draw.line(a.word(), .button, fg, x: r.minX + 26, mid: r.midY)
                continue
            }
            let live = a == .voice && listens(i)
            S2Draw.ledged(r, radius: r.height / 2, face: c(live ? .cVoice : over ? .well : .paper), ledge: d ? 0 : 2, ledgeColor: c(.depth))
            let fg: NSColor = live ? c(.onChip) : !on ? c(.g2).withAlphaComponent(0.5) : a == .delete && over ? c(.cVoice) : c(over ? .ink : .g1)
            S2Draw.symbol(symbolName(a, live: live), in: r, size: r.width > 25 ? 12 : 11, color: fg, weight: .semibold)
        }
    }
    private func drawScroller() {
        let r = listRect, th = max(24, r.height * r.height / max(1, contentH))
        let ty = r.minY + (r.height - th) * scrollY / max(1, contentH - r.height)
        c(.g2).withAlphaComponent(0.5).setFill(); NSBezierPath(roundedRect: NSRect(x: width - 6, y: ty, width: 3, height: th), xRadius: 1.5, yRadius: 1.5).fill()
    }
    /// The foot (`.s2p-dfoot`): a 2 pt line, "All N, in order", Copy all (main) and Insert all (ink, ↵ while ↵ inserts).
    private func drawFoot() {
        c(.line).setFill(); NSRect(x: 0, y: footY - 6, width: width, height: 2).fill()
        let buttons = footButtons().filter { $0.0 != .next }
        let mid = footY + DeckRules.stackFootH / 2
        if let first = buttons.first?.1 {
            let room = first.minX - 8 - (Self.pad + 4)
            let long = count > 1 ? "All \(count), in order" : "1 shot", short = count > 1 ? "All \(count)" : ""
            let s = S2Draw.width(long, .small) <= room ? long : short
            S2Draw.line(s, .small, c(.g2), x: Self.pad + 4, mid: mid, width: room)
        }
        for (f, r0) in buttons {
            let over = hoverFoot == f, d = pressed?.key == "foot\(f.rawValue)", on = enabled(f), main = f == .copyAll
            let r = r0.offsetBy(dx: 0, dy: d ? 1 : 0)
            S2Draw.ledged(r, radius: r.height / 2, face: c(main ? .main : .solid), ledge: d ? 1 : 4, ledgeColor: c(main ? .mainLedge : .solidLedge))
            if over && !d { c(.onMain).withAlphaComponent(0.12).setFill(); NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill() }
            let fg = c(main ? .onMain : .onSolid).withAlphaComponent(on ? 1 : 0.5)
            S2Draw.line(f.word(count: count), .buttonMain, fg, x: r.minX + 14, mid: r.midY)
            if f == .insertAll, returnHint {
                S2Draw.miniCap("↵", x: r.maxX - 6 - S2Draw.miniCapWidth("↵", h: 18), mid: r.midY, h: 18, .onInk)
            }
        }
    }
    /// The tip for what the mouse is on: a symbol button's word, the next shot and its key, Insert all, the close x.
    private func drawTip() {
        guard pressed == nil, held == nil, dragDeck == nil else { return }
        if let (i, a) = hoverAct, let r = shotButtons(i).first(where: { $0.0 == a })?.1, !(open(i) && (a == .copy || a == .insert)) {
            S2Draw.tip(a == .voice && listens(i) ? "Stop the caption" : a.tip, over: r, bar: r, bounds: bounds)
        } else if hoverFoot == .next {
            S2Draw.tip("Take the next shot", key: captureKey, over: nextRect, bar: nextRect, bounds: bounds)
        } else if hoverFoot == .insertAll, let r = footButtons().last?.1 {
            S2Draw.tip(count > 1 ? "Insert all \(count) shots into your field" : "Insert the shot into your field", key: returnHint ? "↵" : "", over: r, bar: r, bounds: bounds)
        } else if hoverClose {
            S2Draw.tip("Close · the shots stay in the journal", over: closeRect, bar: closeRect, bounds: bounds)
        }
    }
}

/// A hovered card shown large (about 480 pt wide) above the deck, with its caption and a take's words so far. Never
/// takes the mouse or the keys.
final class HandPreview {
    let panel: CapturePanel
    let view = HandPreviewView()
    private(set) var card: Int?

    init() {
        panel = CapturePanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: [.nonactivatingPanel, .borderless],
                             backing: .buffered, defer: true)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        panel.ignoresMouseEvents = true; panel.hidesOnDeactivate = false; panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = view
    }

    /// Card `i` large, its bottom just above the deck, its middle over the hovered card, whole on the screen.
    func show(card i: Int, over r: NSRect, in hand: HandView) {
        guard let m = hand.model, m.pics.indices.contains(i), let w = hand.window else { return }
        card = i
        view.model = m; view.card = i
        let size = view.fit()
        let at = w.convertToScreen(hand.convert(r, to: nil))
        let deck = w.frame
        let scr = (NSScreen.screens.first { $0.frame.intersects(deck) } ?? NSScreen.main)?.visibleFrame ?? deck
        var x = at.midX - size.width / 2, y = deck.maxY - 4
        if y + size.height > scr.maxY - 8 { y = deck.minY - size.height + 4 }   // no room above: under the deck
        x = min(max(x, scr.minX + 8), scr.maxX - 8 - size.width)
        y = min(max(y, scr.minY + 8), scr.maxY - 8 - size.height)
        panel.setFrame(NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
    }
    func hide() { card = nil; panel.orderOut(nil) }
    func refresh() { if card != nil { let f = panel.frame; let s = view.fit(); if s != f.size { panel.setFrame(NSRect(origin: f.origin, size: s), display: true) }; view.needsDisplay = true } }
}

final class HandPreviewView: NSView {
    weak var model: CaptureNote?
    var card = 0
    override var isFlipped: Bool { true }
    static let pad: CGFloat = 14, capLH: CGFloat = 18
    static var capFont: NSFont { Native.text(13) }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }

    private var pic: CaptureNote.Pic? { model.flatMap { $0.pics.indices.contains(card) ? $0.pics[card] : nil } }
    private var imageSize: NSSize {
        guard let p = pic else { return NSSize(width: DeckRules.previewW, height: 300) }
        // the picture within previewW x 340, its shape kept
        let w = CGFloat(max(1, p.shot.width)), h = CGFloat(max(1, p.shot.height))
        let k = min(DeckRules.previewW / w, 340 / h)
        return NSSize(width: max(220, (w * k).rounded()), height: max(120, (h * k).rounded()))
    }
    private var lines: [(String, Bool)] {
        guard let m = model, let p = pic else { return [] }
        let live = m.listeningFor == p.id ? m.heardLive.trimmingCharacters(in: .whitespaces) : ""
        let chars = max(20, Int(imageSize.width / (13 * 0.52)))
        var out = DeckRules.label(p.caption, width: chars, lines: 3).map { ($0, false) }
        if !live.isEmpty { out += DeckRules.labelTail(live, width: chars).map { ($0.line, true) } }
        return Array(out.suffix(4))
    }
    @discardableResult
    func fit() -> NSSize {
        let s = imageSize, l = lines.count
        let sz = NSSize(width: s.width + 2 * Self.pad, height: s.height + 2 * Self.pad + (l > 0 ? CGFloat(l) * Self.capLH + 8 : 0))
        frame = NSRect(origin: .zero, size: sz)
        return sz
    }
    override func draw(_ dirty: NSRect) {
        guard let p = pic else { return }
        let s = imageSize, body = bounds.insetBy(dx: 4, dy: 4)
        let bg = NSBezierPath(roundedRect: body, xRadius: 12, yRadius: 12)
        NSGraphicsContext.saveGraphicsState(); Native.floatShadow().set(); Native.card.setFill(); bg.fill(); NSGraphicsContext.restoreGraphicsState()
        bg.lineWidth = 0.5; Native.rule.setStroke(); bg.stroke()
        let ir = NSRect(x: Self.pad, y: Self.pad, width: s.width, height: s.height)
        if let th = p.thumb {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: ir, xRadius: 8, yRadius: 8).addClip()
            _ = TapeDraw.picture(th, in: ir)
            NSGraphicsContext.restoreGraphicsState()
        }
        for (k, (l, faint)) in lines.enumerated() {
            TapeDraw.line(l, NSRect(x: ir.minX, y: ir.maxY + 8 + CGFloat(k) * Self.capLH, width: ir.width, height: Self.capLH + 2),
                          TapeDraw.at(Self.capFont, faint ? Native.muted : Native.ink))
        }
    }
}
