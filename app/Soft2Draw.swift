// Soft 2 for drawn AppKit views (build step 6, the clipboard picker first): the same tokens, rounded type, chips, key
// caps, ledge pills and lifted rows as the SwiftUI parts in app/Soft2.swift, as plain drawing calls for a flipped
// NSView's draw(_:). Colours resolve for the appearance being drawn (light or dark). Tables live in app/Soft2Rules.swift.
import AppKit

enum S2Draw {
    /// The appearance being drawn is dark.
    static var dark: Bool { NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
    /// A token's colour for the appearance being drawn.
    static func c(_ t: S2Token) -> NSColor {
        let v = t.rgba(dark: dark)
        return NSColor(srgbRed: v.r, green: v.g, blue: v.b, alpha: v.a)
    }

    // MARK: type

    static func attrs(_ t: S2Type, _ color: NSColor, cut: NSLineBreakMode = .byTruncatingTail, lh: CGFloat? = nil) -> [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle(); p.lineBreakMode = cut
        if let lh { p.minimumLineHeight = lh; p.maximumLineHeight = lh }
        var a: [NSAttributedString.Key: Any] = [.font: Soft2.nsFont(t), .foregroundColor: color, .paragraphStyle: p]
        if t.tracking != 0 { a[.kern] = t.tracking }
        return a
    }
    static func width(_ s: String, _ t: S2Type) -> CGFloat {
        ceil((shown(s, t) as NSString).size(withAttributes: attrs(t, .black)).width)
    }
    private static func shown(_ s: String, _ t: S2Type) -> String { t.upper ? s.uppercased() : s }
    /// One line of `t` centred on `mid`, cut to `width`. Returns the width drawn.
    @discardableResult
    static func line(_ s: String, _ t: S2Type, _ color: NSColor, x: CGFloat, mid: CGFloat, width w: CGFloat = .greatestFiniteMagnitude,
                     cut: NSLineBreakMode = .byTruncatingTail) -> CGFloat {
        let f = Soft2.nsFont(t), lh = f.ascender - f.descender + f.leading
        let tw = min(w, width(s, t))
        (shown(s, t) as NSString).draw(with: NSRect(x: x, y: (mid - lh / 2).rounded(), width: tw + 1, height: lh + 2),
                                        options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs(t, color, cut: cut))
        return tw
    }
    /// Wrapped text of `t` (its own line height): the number of lines it takes, at most `n`.
    static func lines(_ s: String, _ t: S2Type, width w: CGFloat, max n: Int) -> Int {
        let a = attrs(t, .black, cut: .byWordWrapping, lh: t.line)
        let h = (s as NSString).boundingRect(with: NSSize(width: w, height: t.line * CGFloat(n + 1)), options: [.usesLineFragmentOrigin], attributes: a).height
        return min(n, max(1, Int((h / t.line).rounded(.up))))
    }
    static func block(_ s: String, _ t: S2Type, _ color: NSColor, x: CGFloat, y: CGFloat, width w: CGFloat, max n: Int) {
        let f = Soft2.nsFont(t), lift = ((t.line - (f.ascender - f.descender + f.leading)) / 2).rounded()
        (s as NSString).draw(with: NSRect(x: x, y: y - lift, width: w, height: t.line * CGFloat(n)),
                             options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs(t, color, cut: .byWordWrapping, lh: t.line))
    }

    // MARK: shapes

    /// A rounded face with its hard ledge under it (the face stays put, the ledge shows `ledge` points below).
    static func ledged(_ r: NSRect, radius: CGFloat, face: NSColor, ledge: CGFloat = 0, ledgeColor: NSColor? = nil) {
        let rad = min(radius, r.height / 2, r.width / 2)
        if ledge > 0, let lc = ledgeColor {
            lc.setFill(); NSBezierPath(roundedRect: r.offsetBy(dx: 0, dy: ledge), xRadius: rad, yRadius: rad).fill()
        }
        face.setFill(); NSBezierPath(roundedRect: r, xRadius: rad, yRadius: rad).fill()
    }

    /// An SF Symbol in one colour, centred in `r`.
    static func symbol(_ name: String, in r: NSRect, size: CGFloat, color: NSColor, weight: NSFont.Weight = .semibold) {
        let key = "\(name)|\(size)|\(weight.rawValue)|\(color.usingColorSpace(.sRGB).map { "\($0.redComponent),\($0.greenComponent),\($0.blueComponent),\($0.alphaComponent)" } ?? "")"
        var made = symbols[key]
        if made == nil {
            let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight).applying(NSImage.SymbolConfiguration(paletteColors: [color]))
            made = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
            if symbols.count > 200 { symbols.removeAll() }
            symbols[key] = made
        }
        guard let img = made else { return }
        let s = img.size
        img.draw(in: NSRect(x: (r.midX - s.width / 2).rounded(), y: (r.midY - s.height / 2).rounded(), width: s.width, height: s.height),
                 from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private static var symbols: [String: NSImage] = [:]   // drawn every frame: made once per name, size and colour
    private static let textGlyph = S2SVGPath.parse(S2Kind.textGlyph)
    /// A kind chip (`.s2-chip`): the kind's hue, its line glyph (the text kind draws the boards' own "T").
    static func chip(_ k: S2Kind, center p: NSPoint, side: CGFloat = S2Space.chip) {
        let r = NSRect(x: p.x - side / 2, y: p.y - side / 2, width: side, height: side)
        c(k.fill).setFill(); NSBezierPath(ovalIn: r).fill()
        let glyph = c(k.glyphColor)
        if let name = k.symbol { symbol(name, in: r, size: side * 0.44, color: glyph); return }
        guard let unit = textGlyph, let ctx = NSGraphicsContext.current?.cgContext else { return }
        let g = side * 0.5, k2 = g / 24
        ctx.saveGState()
        ctx.translateBy(x: r.midX - g / 2, y: r.midY - g / 2); ctx.scaleBy(x: k2, y: k2)
        ctx.addPath(unit); ctx.setStrokeColor(glyph.cgColor); ctx.setLineWidth(2); ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: key caps and buttons

    enum Cap { case plain, onMain, onInk, notch, notchSmall }   // notchSmall: the smaller notch's keys (7 December 2026)
    private static func capLook(_ s: Cap) -> (face: S2Token, fg: S2Token, ledge: S2Ledge, type: S2Type, min: CGSize) {
        switch s {
        case .plain: return (.kcBg, .kcFg, .keyCap, .keyCap, S2Space.keyCapMin)
        case .onMain: return (.mainKc, .kcOnFg, .keyCapOnMain, .keyCapInButton, S2Space.keyCapInButtonMin)
        case .onInk: return (.inkKc, .inkKcFg, .keyCapOnInk, .keyCapInButton, S2Space.keyCapInButtonMin)
        case .notch: return (.nkcBg, .onNotch, .keyCapNotch, .keyCapNotch, S2Space.keyCapNotchMin)
        case .notchSmall: return (.nkcBg, .onNotch, .keyCapNotchSmall, .keyCapNotchSmall, S2Space.keyCapNotchSmallMin)
        }
    }
    static func capWidth(_ key: String, _ s: Cap = .plain) -> CGFloat {
        let l = capLook(s)
        let pad = s == .notch ? S2Space.keyCapNotchPad : S2Space.keyCapPad
        return max(l.min.width, width(key, l.type) + pad.leading + pad.trailing)
    }
    /// A key cap (`.s2-kc`) whose face is centred on `mid`; returns its width.
    @discardableResult
    static func keyCap(_ key: String, x: CGFloat, mid: CGFloat, _ s: Cap = .plain) -> CGFloat {
        let l = capLook(s), w = capWidth(key, s), h = l.min.height
        let r = NSRect(x: x, y: (mid - h / 2 - l.ledge.rest / 2).rounded(), width: w, height: h)
        ledged(r, radius: s == .notch ? S2Radius.keyCapNotch : S2Radius.keyCap, face: c(l.face), ledge: l.ledge.rest, ledgeColor: c(l.ledge.color))
        line(key, l.type, c(l.fg), x: r.minX + (w - width(key, l.type)) / 2, mid: r.midY)
        return w
    }
    /// A key cap and its words after it (a hint); returns the width taken.
    @discardableResult
    static func hint(_ key: String, _ words: String, x: CGFloat, mid: CGFloat, type: S2Type = .small, color: NSColor? = nil) -> CGFloat {
        let kw = keyCap(key, x: x, mid: mid)
        let tw = line(words, type, color ?? c(.g2), x: x + kw + 7, mid: mid)
        return kw + 7 + tw
    }
    static func hintWidth(_ key: String, _ words: String, type: S2Type = .small) -> CGFloat { capWidth(key) + 7 + width(words, type) }

    enum Button { case plain, main, ink }
    /// The key cap inside a button: its own colours on main and ink, the plain cap on a plain button.
    static func cap(_ b: Button) -> Cap { b == .main ? .onMain : b == .ink ? .onInk : .plain }
    /// The big footer button's width (`.s2-btn.s2-big`, at least 150 in the footer).
    static func bigWidth(_ word: String, key: String, minW: CGFloat = S2Space.bigFooterMinW, _ b: Button) -> CGFloat {
        let t: S2Type = b == .plain ? .buttonBig : .buttonBigMain
        let capW = key.isEmpty ? 0 : capWidth(key, cap(b)) + S2Space.bigGap
        return max(minW, S2Space.bigPad.leading + width(word, t) + capW + S2Space.bigPad.trailing)
    }
    /// A big pill button: the word at the left, the key cap at the right end; its ledge below. Returns its rect.
    @discardableResult
    static func big(_ word: String, key: String, x: CGFloat, top: CGFloat, _ b: Button, minW: CGFloat = S2Space.bigFooterMinW) -> NSRect {
        let w = bigWidth(word, key: key, minW: minW, b), h = S2Space.bigMinH
        let face: S2Token = b == .main ? .main : b == .ink ? .solid : .well
        let fg: S2Token = b == .main ? .onMain : b == .ink ? .onSolid : .ink
        let ledge: S2Ledge = b == .main ? .main : b == .ink ? .ink : .plain
        let r = NSRect(x: x, y: top, width: w, height: h)
        ledged(r, radius: h / 2, face: c(face), ledge: ledge.rest, ledgeColor: c(ledge.color))
        line(word, b == .plain ? .buttonBig : .buttonBigMain, c(fg), x: r.minX + S2Space.bigPad.leading, mid: r.midY)
        if !key.isEmpty {
            let s = cap(b)
            keyCap(key, x: r.maxX - S2Space.bigPad.trailing - capWidth(key, s), mid: r.midY, s)
        }
        return r
    }

    /// A lifted chosen row (`.s2-sel`): everything `body` draws is turned and scaled round the row's middle, over a
    /// tinted pill on its ledge.
    static func lifted(_ r: NSRect, _ lift: S2Lift = .sel, body: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform()
        t.translateX(by: r.midX, yBy: r.midY + lift.dy)
        t.scale(by: lift.scale)
        t.rotate(byDegrees: CGFloat(lift.degrees))
        t.translateX(by: -r.midX, yBy: -r.midY)
        t.concat()
        ledged(r, radius: r.height / 2, face: c(.selT), ledge: lift.ledge.rest, ledgeColor: c(lift.ledge.color))
        body()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// A hover tip (`.s2-tip`, flipped view): a paper capsule on the tip drop, the word in ink and its key cap, above
    /// `bar` (under it when there is no room), centred on `r`, kept inside `bounds`.
    static func tip(_ word: String, key: String = "", over r: NSRect, bar: NSRect, bounds: NSRect) {
        guard !word.isEmpty else { return }
        let ww = width(word, .small), kw = key.isEmpty ? 0 : capWidth(key) + 8
        let h = S2Space.keyCapMin.height + S2Ledge.keyCap.rest + 8, w = 12 + ww + kw + (key.isEmpty ? 12 : 6)
        var y = bar.minY - 8 - h
        if y < bounds.minY + 2 { y = bar.maxY + 8 }
        let x = min(max(r.midX - w / 2, bounds.minX + 4), bounds.maxX - 4 - w)
        let t = NSRect(x: x.rounded(), y: y.rounded(), width: w.rounded(.up), height: h)
        panel(t, radius: h / 2, face: .paper, drop: .tip)
        line(word, .small, c(.ink), x: t.minX + 12, mid: t.midY)
        if !key.isEmpty { keyCap(key, x: t.minX + 12 + ww + 8, mid: t.midY) }
    }
    /// A small key cap for a tight place (the capture pill's buttons, a cap inside a 30 pt button): `h` high on its
    /// 2 pt ledge, the key cap's type. Returns its width.
    @discardableResult
    static func miniCap(_ key: String, x: CGFloat, mid: CGFloat, h: CGFloat = 17, _ s: Cap = .plain) -> CGFloat {
        let l = capLook(s), w = max(h + 2, width(key, .keyCap) + 10)
        let r = NSRect(x: x, y: (mid - h / 2 - 1).rounded(), width: w, height: h)
        ledged(r, radius: 6, face: c(l.face), ledge: 2, ledgeColor: c(l.ledge.color))
        line(key, .keyCap, c(l.fg), x: r.minX + (w - width(key, .keyCap)) / 2, mid: r.midY)
        return w
    }
    static func miniCapWidth(_ key: String, h: CGFloat = 17) -> CGFloat { max(h + 2, width(key, .keyCap) + 10) }

    /// The caret (`.s2-caret`): 3 wide, 1.05 em high, round ends, in the voice colour.
    static func caret(x: CGFloat, mid: CGFloat, size: CGFloat) {
        let h = (size * 1.05).rounded()
        c(.cVoice).setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: (mid - h / 2).rounded(), width: 3, height: h), xRadius: 1.5, yRadius: 1.5).fill()
    }

    /// A panel (`.s2-panel` and kin): the soft drop, the hard ledge under it, then the face. The drop is a wide blur,
    /// so the ground is drawn once per size and appearance and kept as a picture.
    private static var grounds: [String: NSImage] = [:]
    static func panel(_ r: NSRect, radius: CGFloat = S2Radius.panel, face: S2Token = .paper, drop d: S2Drop = .panel) {
        let room = d.blur + d.y, dk = dark
        let key = "\(r.width)x\(r.height)|\(radius)|\(face.rawValue)|\(d.blur)|\(dk)"
        let size = NSSize(width: r.width + 2 * room, height: r.height + 2 * room)
        if grounds[key] == nil {
            if grounds.count > 8 { grounds.removeAll() }
            grounds[key] = NSImage(size: size, flipped: true) { _ in
                drawPanel(NSRect(x: room, y: room, width: r.width, height: r.height), radius: radius, face: face, drop: d, dark: dk)
                return true
            }
        }
        grounds[key]?.draw(in: NSRect(x: r.minX - room, y: r.minY - room, width: size.width, height: size.height), from: .zero,
                           operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
    private static func drawPanel(_ r: NSRect, radius: CGFloat, face: S2Token, drop d: S2Drop, dark dk: Bool) {
        func c(_ t: S2Token) -> NSColor { let v = t.rgba(dark: dk); return NSColor(srgbRed: v.r, green: v.g, blue: v.b, alpha: v.a) }
        NSGraphicsContext.saveGraphicsState()
        let sh = NSShadow()
        sh.shadowColor = c(.drop); sh.shadowOffset = NSSize(width: 0, height: -(d.y - d.ledge)); sh.shadowBlurRadius = d.blur / 2
        sh.set()
        c(.depth).setFill(); NSBezierPath(roundedRect: r.offsetBy(dx: 0, dy: d.ledge), xRadius: radius, yRadius: radius).fill()
        NSGraphicsContext.restoreGraphicsState()
        c(face).setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
    }
}
