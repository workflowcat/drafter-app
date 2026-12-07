// The picker's drawing in the Soft 2 look (build step 6, 7 December 2026; the boards VSoft2Quick and VSoft2Quick-alt).
// One window for ⌃⌥V and ⌘⇧V (app/Quick.swift). The full form is one paper panel (radius 32, a hard 8 pt ledge and a
// soft drop): the search field on the well with the query large and the voice-coloured caret, the kinds pill (⌘1-⌘4
// show there as its dots and word), the list at the left (a kind chip, one line, how long ago; the chosen row lifted,
// tilted and tinted on its ledge), the chosen row's whole content in the pane at the right (its words large, a
// picture, files, a table, code or an address, its written forms ← → and its own keys as hints), and the foot with how
// many were found (or what just happened), Copy (the main button, ⌘C) and Insert beside it in ink (↵). The quick form
// (⌘⇧V held) is the list alone with the held chord's hints. Which buttons and hints show: QuickRules.buttons (pure,
// tested). Drawing only, flipped; no state but the icon caches. Parts: app/Soft2Draw.swift.
import AppKit
import UniformTypeIdentifiers

final class QuickView: NSView {
    weak var model: Quick?
    override var isFlipped: Bool { true }

    // MARK: sizes (points; the card's own coordinates, the panel adds `pad` round it for the ledge and the drop)

    static let pad: CGFloat = 56
    static let W = CGFloat(QuickRules.panelMaxW)                 // .s2-panel, on a screen with room (QuickRules.panelFit)
    static let quickW: CGFloat = S2Space.quickListW              // the held form: the list's own width
    static let headH: CGFloat = 16 + S2Space.quickFieldMinH + 8  // .s2-search
    static let rowH: CGFloat = S2Space.rowMinH + 1               // .s2-row and the list's 1 pt gap
    static let listTop: CGFloat = 10, listBottom: CGFloat = 12
    static let fullRows = QuickRules.panelMaxRows
    static let footH: CGFloat = 18 + S2Space.bigMinH + 4 + 14    // .s2-qfoot: the big buttons and their ledge
    static let quickTop: CGFloat = 14, quickFootH: CGFloat = 86
    static let listX: CGFloat = 22                               // .s2-qlist padding 0 14 12 22
    /// The card fitted to the screen (Quick.place sets `m.fit`): its width, the list column, the rows.
    static func width(_ m: Quick) -> CGFloat { CGFloat(m.fit.width) }
    static func listW(_ m: Quick) -> CGFloat { min(width(m), CGFloat(m.fit.listW)) - listX - 14 }
    static func paneX(_ m: Quick) -> CGFloat { CGFloat(m.fit.listW) + 6 }   // .s2-qedit margin 10 16 14 6
    static func bodyH(_ m: Quick) -> CGFloat { listTop + CGFloat(m.fit.rows) * rowH + listBottom }
    /// The full card's height on a screen with room.
    static var H: CGFloat { CGFloat(QuickRules.panelH(QuickRules.panelFit(visibleW: 1e5, visibleH: 1e5))) }
    static var fullFrame: NSSize { NSSize(width: W + 2 * pad, height: H + 2 * pad) }
    static func cardSize(_ m: Quick) -> NSSize {
        if m.look == .full { return NSSize(width: width(m), height: CGFloat(QuickRules.panelH(m.fit))) }
        return NSSize(width: min(quickW, width(m)), height: quickTop + CGFloat(max(1, m.shown.count)) * rowH + 8 + quickFootH)
    }
    static func frameSize(_ m: Quick) -> NSSize { let c = cardSize(m); return NSSize(width: c.width + 2 * pad, height: c.height + 2 * pad) }
    static let pictureH: CGFloat = 220
    /// The most of a chosen text the pane lays out (it shows far less; the rest only costs time).
    static let paneChars = 2000
    static let meta = S2Type(size: 13.5, line: 18, weight: 600), metaBold = S2Type(size: 13.5, line: 18, weight: 800)

    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    /// Whole rows in view at the last draw (the preview prints it).
    var drawnRows = 0

    private func listY(_ m: Quick) -> CGFloat { m.look == .full ? Self.headH + Self.listTop : Self.quickTop }
    private func capacity(_ m: Quick) -> Int { m.look == .full ? m.fit.rows : max(1, m.shown.count) }

    /// The first row in view: the chosen row stays in view, and the view moves only when it has to, so nothing jumps
    /// when the list changes; no empty tail at the end of the list.
    func fitTop(_ m: Quick) -> Int {
        let n = m.shown.count, cap = capacity(m)
        guard n > cap else { return 0 }
        var top = max(0, min(m.top, n - cap))
        if m.sel < top { top = m.sel }
        if m.sel >= top + cap { top = m.sel - cap + 1 }
        return top
    }

    // MARK: the card

    override func draw(_ dirty: NSRect) {
        guard let m = model else { return }
        let size = Self.cardSize(m)
        let card = NSRect(x: Self.pad, y: Self.pad, width: size.width, height: size.height)
        S2Draw.panel(card)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: card, xRadius: S2Radius.panel, yRadius: S2Radius.panel).addClip()
        let t = NSAffineTransform(); t.translateX(by: Self.pad, yBy: Self.pad); t.concat()
        let full = m.look == .full
        if full { drawHead(m); drawPane(m) }
        drawList(m)
        drawFoot(m, y: size.height - (full ? Self.footH : Self.quickFootH), size: size)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// The kinds a filter's dots show (⌘1 all, ⌘2 copied, ⌘3 typed, ⌘4 voice).
    static func kindDots(_ k: QuickKind?) -> [S2Kind] {
        switch k {
        case nil: return [.voice, .text, .clip, .screen, .link]
        case .copied?: return [.clip, .screen, .link]
        case .typed?: return [.text]
        case .voice?: return [.voice]
        }
    }
    private static func kindsWidth(_ m: Quick) -> CGFloat {
        let n = CGFloat(kindDots(m.kind).count)
        return 12 + (n * 14 - (n - 1) * 4) + 10 + S2Draw.width(QuickRules.kindWord(m.kind), .button) + 10 + 16 + 14
    }

    /// The search field (`.s2-field`): the glyph, the query large with the caret; the kinds pill (`.s2-kinds`) at its right.
    private func drawHead(_ m: Quick) {
        let kw = Self.kindsWidth(m), kx = Self.width(m) - 16 - kw
        let field = NSRect(x: 16, y: 16, width: kx - 14 - 16, height: S2Space.quickFieldMinH)
        S2Draw.ledged(field, radius: field.height / 2, face: S2Draw.c(.well))
        S2Draw.symbol("magnifyingglass", in: NSRect(x: field.minX + 16, y: field.midY - 11, width: 22, height: 22), size: 18, color: S2Draw.c(.g1))
        let qx = field.minX + 16 + 22 + 12, qw = field.maxX - 22 - qx
        // cut at the head, so the end being typed stays in view
        let tw = m.query.isEmpty ? 0 : S2Draw.line(m.query, .query, S2Draw.c(.ink), x: qx, mid: field.midY, width: qw - 6, cut: .byTruncatingHead)
        if m.mode == .list { S2Draw.caret(x: qx + tw + (m.query.isEmpty ? 0 : 2), mid: field.midY + 1, size: S2Type.query.size) }
        // the kinds pill: the filter's dots stacked, its word, the chevron
        let kr = NSRect(x: kx, y: (field.midY - 23 - 1.5).rounded(), width: kw, height: 46)
        S2Draw.ledged(kr, radius: 23, face: S2Draw.c(.well), ledge: S2Ledge.plain.rest, ledgeColor: S2Draw.c(.depth))
        var x = kr.minX + 12
        for k in Self.kindDots(m.kind) {
            S2Draw.c(.well).setFill(); NSBezierPath(ovalIn: NSRect(x: x - 2, y: kr.midY - 9, width: 18, height: 18)).fill()
            S2Draw.c(k.fill).setFill(); NSBezierPath(ovalIn: NSRect(x: x, y: kr.midY - 7, width: 14, height: 14)).fill()
            x += 10
        }
        x += 4 + 10
        x += S2Draw.line(QuickRules.kindWord(m.kind), .button, S2Draw.c(.ink), x: x, mid: kr.midY) + 10
        S2Draw.symbol("chevron.down", in: NSRect(x: x, y: kr.midY - 8, width: 16, height: 16), size: 10, color: S2Draw.c(.ink), weight: .bold)
    }

    private func drawList(_ m: Quick) {
        let y0 = listY(m), cap = capacity(m), lw = Self.listW(m)
        drawnRows = 0
        if m.shown.isEmpty {
            let none = m.items.isEmpty ? "Nothing copied, typed or said yet" : "Nothing matches"
            let mid = y0 + 96, tw = min(lw, S2Draw.width(none, .row))
            S2Draw.symbol(m.items.isEmpty ? "doc.on.clipboard" : "magnifyingglass", in: NSRect(x: Self.listX + (lw - 24) / 2, y: mid - 40, width: 24, height: 24),
                          size: 20, color: S2Draw.c(.disc))
            S2Draw.line(none, .row, S2Draw.c(.g2), x: Self.listX + (lw - tw) / 2, mid: mid, width: lw)
            return
        }
        m.top = fitTop(m)
        let end = min(m.shown.count, m.top + cap)
        var chosen: (QuickItem, NSRect)?
        for i in m.top..<end {
            let r = NSRect(x: Self.listX, y: y0 + CGFloat(i - m.top) * Self.rowH, width: lw, height: S2Space.rowMinH)
            let it = m.items[m.shown[i]]
            if i == m.sel { chosen = (it, r) } else { drawRow(m, it, r, on: false) }
            drawnRows += 1
        }
        if m.shown.count > cap {   // where the view is when the list runs longer
            let n = CGFloat(m.shown.count), vis = CGFloat(cap), room = vis * Self.rowH
            let th = max(18, room * vis / n), ty = y0 + (room - th) * CGFloat(m.top) / max(1, n - vis)
            S2Draw.c(.line2).setFill()
            NSBezierPath(roundedRect: NSRect(x: Self.listX + lw + 5, y: ty, width: 4, height: th), xRadius: 2, yRadius: 2).fill()
        }
        // the chosen row last, so its lift sits over its neighbours
        if let (it, r) = chosen { S2Draw.lifted(r) { drawRow(m, it, r, on: true) } }
    }

    // MARK: a row

    /// The row's chip: voice, text, or for a copy what it is (QuickRules.chipKind).
    static func chip(_ it: QuickItem) -> S2Kind { S2Kind(rawValue: QuickRules.chipKind(it.kind, clip: it.clip, image: it.image)) ?? .clip }

    /// One line for a row: the written form shown, else a link's, file's, picture's, table's or code's main part and
    /// the rest that tells it apart (a link's title, a file's size and folder, code's first line, a table's first
    /// cells; drawn quieter after it, as TapeDraw.clipLine did before Soft 2), else the text's lines joined.
    static func words(_ it: QuickItem, form: FormatVariant?) -> (main: String, rest: String) {
        if let f = form { return (flat(f.text), "") }
        if let p = TapeDraw.clipParts(it.clip, text: it.text, title: it.title, bytes: it.bytes, ocr: it.ocr, shape: it.shape,
                                      note: it.note, look: it.look, picture: !it.picture.isEmpty) {
            return (String(p.main.prefix(300)), String(p.rest.prefix(300)))
        }
        return (flat(it.text), "")
    }

    /// `.s2-row`: the chip, one line, how long ago at the right (the held form's chosen row: its written form and place).
    private func drawRow(_ m: Quick, _ it: QuickItem, _ r: NSRect, on: Bool) {
        let pad = S2Space.rowPad
        S2Draw.chip(Self.chip(it), center: NSPoint(x: r.minX + pad.leading + S2Space.chip / 2, y: r.midY))
        let tx = r.minX + pad.leading + S2Space.chip + S2Space.rowGap
        var right = r.maxX - pad.trailing
        let form = on ? m.shownForm(it) : nil
        let fs = on && m.look == .quick ? m.forms(it).forms : []
        let time = fs.isEmpty ? QuickRules.ago(it.at, now: m.now) : "\(form?.name ?? m.firstFormName(it)) \(m.formIx + 1)/\(fs.count + 1)"
        let tw = S2Draw.width(time, .time)
        S2Draw.line(time, .time, S2Draw.c(.g2), x: right - tw, mid: r.midY)
        right -= tw + 10
        if it.pinned {   // pins made before Soft 2 still lead the list
            S2Draw.symbol("pin.fill", in: NSRect(x: right - 12, y: r.midY - 6, width: 12, height: 12), size: 10, color: S2Draw.c(.g2))
            right -= 18
        }
        let w = Self.words(it, form: form), parts = !w.rest.isEmpty
        let mw = S2Draw.line(w.main, on ? .rowChosen : .row, S2Draw.c(it.image && it.picture.isEmpty ? .g2 : .ink),
                             x: tx, mid: r.midY, width: right - tx, cut: it.single || parts ? .byTruncatingMiddle : .byTruncatingTail)
        if parts, right - (tx + mw + 10) > 40 {
            S2Draw.line(w.rest, .row, S2Draw.c(.g2), x: tx + mw + 10, mid: r.midY, width: right - (tx + mw + 10))
        }
    }

    /// The whole text on one line (its lines joined), so a list shows more than its first item.
    static func flat(_ s: String) -> String {
        s.prefix(600).split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    // MARK: the pane (`.s2-qedit`): the chosen row whole

    private func drawPane(_ m: Quick) {
        guard let it = m.current else { return }
        let x = Self.paneX(m), y = Self.headH + 10, w = Self.width(m) - x - 16, body = Self.bodyH(m)
        let room = body - 10 - 14 - 20 - 18
        let inner = pane(m, it, x: x + 24, y: y + 20, width: w - 48, room: room, draw: false)
        let r = NSRect(x: x, y: y, width: w, height: min(body - 10 - 14, inner + 20 + 18))
        S2Draw.ledged(r, radius: S2Radius.pane, face: S2Draw.c(.host))
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: r, xRadius: S2Radius.pane, yRadius: S2Radius.pane).addClip()
        pane(m, it, x: x + 24, y: y + 20, width: w - 48, room: room, draw: true)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// The pane's keys after Copy and Insert (the written forms have their own row).
    private func hints(_ m: Quick) -> [QuickRules.PickerButton] {
        buttons(m).dropFirst().flatMap { $0 }.filter { $0.id != "form" }
    }
    /// Hints laid in lines across `w`: the height they take.
    @discardableResult
    private func drawHints(_ hs: [QuickRules.PickerButton], x x0: CGFloat, y: CGFloat, width w: CGFloat, draw: Bool) -> CGFloat {
        var x = x0, mid = y + 13
        for h in hs {
            let hw = S2Draw.hintWidth(h.key, h.word)
            if x > x0, x + hw > x0 + w { x = x0; mid += 32 }
            if draw { S2Draw.hint(h.key, h.word, x: x, mid: mid) }
            x += hw + 18
        }
        return mid + 13 - y
    }

    /// The pane's content: where it came from, the content whole, the written forms, the row's own keys. Returns the height.
    @discardableResult
    private func pane(_ m: Quick, _ it: QuickItem, x: CGFloat, y y0: CGFloat, width w: CGFloat, room: CGFloat, draw: Bool) -> CGFloat {
        var y = y0
        if draw {   // `.s2-meta`: the small chip, "Copied from Mail", a dot, how long ago
            S2Draw.chip(Self.chip(it), center: NSPoint(x: x + S2Space.chipSmall / 2, y: y + 12), side: S2Space.chipSmall)
            var mx = x + S2Space.chipSmall + 10
            let verb = it.kind == .voice ? "Said in" : it.kind == .typed ? "Typed in" : "Copied from"
            if it.app.isEmpty { mx += S2Draw.line(verb == "Copied from" ? "Copied" : verb == "Said in" ? "Said" : "Typed", Self.meta, S2Draw.c(.g2), x: mx, mid: y + 12) }
            else {
                mx += S2Draw.line(verb, Self.meta, S2Draw.c(.g2), x: mx, mid: y + 12) + 5
                mx += S2Draw.line(it.app, Self.metaBold, S2Draw.c(.g1), x: mx, mid: y + 12, width: w / 2)
            }
            S2Draw.c(.g2).setFill(); NSBezierPath(ovalIn: NSRect(x: mx + 10, y: y + 10, width: 4, height: 4)).fill()
            S2Draw.line(QuickRules.ago(it.at, now: m.now), Self.meta, S2Draw.c(.g2), x: mx + 24, mid: y + 12)
        }
        y += S2Space.chipSmall + 16
        let fs = it.clip == .text || m.formatted(it) ? m.forms(it).forms : []
        let hs = hints(m)
        let hintH = hs.isEmpty ? 0 : drawHints(hs, x: x, y: 0, width: w, draw: false)
        let tail = (fs.isEmpty ? 0 : 16 + 26) + (hs.isEmpty ? 0 : 18 + hintH)
        y += content(m, it, x: x, y: y, width: w, room: max(44, room - (y - y0) - tail), draw: draw)
        if !fs.isEmpty {
            y += 16
            if draw { formNames([m.firstFormName(it)] + fs.map(\.name), chosen: m.formIx, x: x, y: y, width: w) }
            y += 26
        }
        if !hs.isEmpty { y += 18; drawHints(hs, x: x, y: y, width: w, draw: draw); y += hintH }
        return y - y0
    }

    /// The chosen row's content: a picture large, several files, a table, code, a link's or file's address, else its
    /// words large (`.s2-paper`, smaller as they grow). Returns the height.
    private func content(_ m: Quick, _ it: QuickItem, x: CGFloat, y y0: CGFloat, width w: CGFloat, room: CGFloat, draw: Bool) -> CGFloat {
        var y = y0
        let ink = S2Draw.c(.ink), g1 = S2Draw.c(.g1), g2 = S2Draw.c(.g2)
        let parts = TapeDraw.clipParts(it.clip, text: it.text, title: it.title, bytes: it.bytes, ocr: it.ocr, shape: it.shape,
                                       note: it.note, look: it.look, picture: !it.picture.isEmpty)
        if it.clip == .image || (it.clip == .file && it.shape == .pdf), !it.picture.isEmpty, let img = TapeDraw.thumb(History.clipURL(it.picture)) {
            let box = NSRect(x: x, y: y, width: w, height: min(Self.pictureH, room - 26))
            let s = min(box.width / max(1, img.size.width), box.height / max(1, img.size.height))
            let h = (img.size.height * s).rounded()
            if draw {
                let r = NSRect(x: x, y: y, width: (img.size.width * s).rounded(), height: h)
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14).addClip()
                img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
                NSGraphicsContext.restoreGraphicsState()
            }
            y += h + 10
            if draw, let p = parts { S2Draw.line([p.main, p.rest].filter { !$0.isEmpty }.joined(separator: " · "), .small, g2, x: x, mid: y + 9, width: w) }
            return y + 18 - y0
        }
        let plain = m.shownForm(it) == nil
        switch it.clip {
        case .file where it.shape == .files:
            if draw { S2Draw.line(parts?.main ?? "Files", .rowChosen, ink, x: x, mid: y + 11, width: w) }
            y += 30
            let paths = it.text.split(separator: "\n").map(String.init)
            for p in paths.prefix(5) {
                if draw {
                    Icons.file(p)?.draw(in: NSRect(x: x, y: y + 1, width: 18, height: 18), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                    S2Draw.line((p as NSString).abbreviatingWithTildeInPath, .base, g1, x: x + 26, mid: y + 10, width: w - 26, cut: .byTruncatingMiddle)
                }
                y += 24
            }
            if paths.count > 5 {
                if draw { S2Draw.line("+ \(paths.count - 5) more", .small, g2, x: x + 26, mid: y + 10, width: w - 26) }
                y += 24
            }
            return y - y0
        case .text where it.shape == .table && plain:
            if draw { S2Draw.line(parts?.main ?? "Table", .rowChosen, ink, x: x, mid: y + 11, width: w) }
            y += 32
            let cells = ClipKindRules.cells(it.text, rows: 6, cols: 5, chars: 16)
            y += TapeDraw.grid(cells, x: x, y: y, width: w, font: Soft2.nsFont(.small), draw: draw,
                               colors: (ink: ink, muted: g2, line: S2Draw.c(.line2)))
            return y - y0
        case .text where it.shape == .code && plain:
            if draw, let p = parts { S2Draw.line(p.main, .small, g2, x: x, mid: y + 9, width: w) }
            y += 26
            let mono = Native.mono(13), lh: CGFloat = 20, most = max(1, min(12, Int((room - 26) / lh)))
            // bounded before layout: the first lines only, each cut at 300 characters
            let body = it.text.prefix(Self.paneChars).split(separator: "\n", omittingEmptySubsequences: false).prefix(most)
                .map { String($0.prefix(300)) }.joined(separator: "\n")
            let n = TapeDraw.lines(body, width: w, font: mono, lh: lh, max: most)
            if draw { TapeDraw.block(body, x: x, y: y, width: w, font: mono, color: ink, lh: lh, max: most) }
            return y + CGFloat(n) * lh - y0
        case .link, .file:
            // a link: its saved title large (else its host); a file: its name, then its size and folder
            let main = String((it.clip == .link && !(parts?.rest ?? "").isEmpty ? parts!.rest : parts?.main ?? it.text).prefix(300))
            let ps = QuickRules.paneSize(chars: main.count), t = S2Type(size: min(26, ps.size), line: min(36, ps.line), weight: 700)
            let n = S2Draw.lines(main, t, width: w, max: 3)
            if draw { S2Draw.block(main, t, ink, x: x, y: y, width: w, max: 3) }
            y += CGFloat(n) * t.line + 10
            if it.clip == .file, let rest = parts?.rest, !rest.isEmpty {
                if draw { S2Draw.line(rest, .small, g2, x: x, mid: y + 9, width: w) }
                y += 24
            }
            let more = String((it.clip == .link ? it.text : (it.text as NSString).abbreviatingWithTildeInPath).prefix(Self.paneChars))
            let n2 = S2Draw.lines(more, .base, width: w, max: 3)
            if draw { S2Draw.block(more, .base, g2, x: x, y: y, width: w, max: 3) }
            return y + CGFloat(n2) * S2Type.base.line - y0
        default:
            let full = m.chosenText(it), body = String(full.prefix(Self.paneChars))   // bounded before layout
            let ps = QuickRules.paneSize(chars: full.count)
            let t = S2Type(size: CGFloat(ps.size), line: CGFloat(ps.line), weight: ps.weight)
            let most = max(1, Int(room / t.line)), n = S2Draw.lines(body, t, width: w, max: most)
            if draw { S2Draw.block(body, t, it.image && it.picture.isEmpty ? g2 : ink, x: x, y: y, width: w, max: most) }
            return CGFloat(n) * t.line
        }
    }

    /// The written forms as names in a row after their key: the shown one on the selection tint, the rest quiet.
    private func formNames(_ names: [String], chosen: Int, x x0: CGFloat, y: CGFloat, width w: CGFloat) {
        let mid = y + 12
        var x = x0 + S2Draw.keyCap("← →", x: x0, mid: mid) + 12
        for (i, n) in names.enumerated() {
            let on = i == chosen, t: S2Type = on ? S2Type(size: 13, line: 18, weight: 700) : .small
            let r = NSRect(x: x, y: mid - 13, width: S2Draw.width(n, t) + 24, height: 26)
            if r.maxX > x0 + w { break }
            if on { S2Draw.ledged(r, radius: 13, face: S2Draw.c(.selT), ledge: S2Ledge.selectionFlat.rest, ledgeColor: S2Draw.c(.selS)) }
            S2Draw.line(n, t, S2Draw.c(on ? .ink : .g2), x: r.minX + 12, mid: mid)
            x = r.maxX + 6
        }
    }

    // MARK: the foot (`.s2-qfoot`): how many were found or what just happened, Copy (main) and Insert (ink)

    private func row(_ m: Quick) -> QuickRules.PickerRow? {
        guard let it = m.current else { return nil }
        return QuickRules.PickerRow(clip: it.clip, target: it.clip == .text ? m.target(it)?.kind : nil,
                                    forms: m.mode == .list && (it.clip == .text || m.formatted(it)) ? m.forms(it).forms.count : 0,
                                    image: it.image, picture: !it.picture.isEmpty, pinned: it.pinned,
                                    shape: it.shape, formatted: m.formatted(it))
    }
    func buttons(_ m: Quick) -> [[QuickRules.PickerButton]] {
        QuickRules.buttons(row(m), quick: m.look == .quick, rework: m.mode == .rework, result: m.run == .result)
    }

    private func drawFoot(_ m: Quick, y: CGFloat, size: NSSize) {
        S2Draw.c(.host).setFill(); NSRect(x: 0, y: y, width: size.width, height: size.height - y).fill()
        let groups = buttons(m)
        if m.look == .quick {   // the held chord: two lines of hints
            var x = Self.listX, mid = y + 14 + 13
            for (gi, g) in groups.enumerated() {
                if gi == 2 { x = Self.listX; mid += 32 }
                for b in g {
                    x += S2Draw.hint(b.key, b.word, x: x, mid: mid, type: b.ink ? S2Type(size: 13, line: 18, weight: 700) : .small,
                                     color: S2Draw.c(b.ink ? .ink : .g2)) + 16
                }
            }
            return
        }
        let top = y + 18, mid = top + S2Space.bigMinH / 2
        let first = groups.first ?? []
        var right = size.width - 16
        if let b = first.first(where: \.ink) {
            right -= S2Draw.bigWidth(b.word, key: b.key, .ink)
            S2Draw.big(b.word, key: b.key, x: right, top: top, .ink); right -= 20
        }
        if let b = first.first(where: \.primary) {
            right -= S2Draw.bigWidth(b.word, key: b.key, .main)
            S2Draw.big(b.word, key: b.key, x: right, top: top, .main); right -= 20
        }
        if let b = first.first(where: { $0.id == "close" }) {   // nothing to copy or insert: only esc
            right -= S2Draw.hintWidth(b.key, b.word); S2Draw.hint(b.key, b.word, x: right, mid: mid); right -= 20
        }
        let x = Self.listX + 8
        if m.notice.isEmpty {   // `.s2-found`: the number in ink, then "found"
            let n = "\(m.shown.count)", nt = S2Type(size: 14, line: 20, weight: 800)
            let nw = S2Draw.line(n, nt, S2Draw.c(.ink), x: x, mid: mid)
            S2Draw.line(" found", S2Type(size: 14, line: 20, weight: 600), S2Draw.c(.g2), x: x + nw, mid: mid)
        } else {
            S2Draw.line(QuickRules.footWords(found: m.shown.count, notice: m.notice), S2Type(size: 14, line: 20, weight: 600), S2Draw.c(.g1),
                        x: x, mid: mid, width: right - x)
        }
    }

    // MARK: VoiceOver

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .list }
    override func accessibilityLabel() -> String? {
        guard let m = model else { return nil }
        let chosen = m.current.map { Self.flat(m.chosenText($0)) } ?? "nothing"
        return "Clipboard picker, \(m.shown.count) rows, \(QuickRules.kindWord(m.kind)), chosen: \(chosen). "
            + buttons(m).flatMap { $0 }.map { "\($0.word) \($0.key)" }.joined(separator: ", ")
    }
}

/// The apps' own icons by the name a row keeps (the front app's localized name), and the files' own icons; cached.
/// nil: no such app on this Mac (the row draws the app's line glyph, TapeDraw.appMark).
enum Icons {
    private static var apps: [String: NSImage] = [:], noApp: Set<String> = []
    private static var files: [String: NSImage] = [:]
    static func app(_ name: String) -> NSImage? {
        guard !name.isEmpty else { return nil }
        if let i = apps[name] { return i }
        if noApp.contains(name) { return nil }
        var path = NSWorkspace.shared.runningApplications.first { $0.localizedName == name }?.bundleURL?.path
        if path == nil {
            let dirs = ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities", NSHomeDirectory() + "/Applications"]
            path = dirs.map { "\($0)/\(name).app" }.first { FileManager.default.fileExists(atPath: $0) }
        }
        guard let p = path else { noApp.insert(name); return nil }
        let i = NSWorkspace.shared.icon(forFile: p)
        apps[name] = i
        return i
    }
    /// The first file of a file row: its own icon when it is there, else its type's icon.
    static func file(_ text: String) -> NSImage? {
        guard let first = text.split(separator: "\n").first.map(String.init), !first.isEmpty else { return nil }
        let path = (first as NSString).expandingTildeInPath
        if let i = files[path] { return i }
        if files.count > 200 { files.removeAll() }
        let i = FileManager.default.fileExists(atPath: path) ? NSWorkspace.shared.icon(forFile: path)
            : NSWorkspace.shared.icon(for: UTType(filenameExtension: (path as NSString).pathExtension) ?? .data)
        files[path] = i
        return i
    }
}
