// Soft 2 step 8 (the S2Caret board): the small tip at the caret, the glow on words just taken, the dotted line under a
// word. Drawn parts only: the panels they sit in (owned by Ghost and FixMarks) never take clicks or focus, and nothing
// here runs a timer. The tip and the line are drawn when what they say changes, never per keystroke; the glow is one Core Animation
// fade that runs off the main thread. Tokens: app/Soft2Rules.swift (soft2-cursor.css `.s2c-tip`, `.s2c-taken`,
// `.s2c-off`, `.s2c-fixed`); which keys a tip names: GhostRules.tip.
import AppKit

/// The tip (`.s2c-tip`): one paper pill, a few words and today's key caps, a tail toward the caret, the tip's drop.
final class CaretTip: NSView {
    override var isFlipped: Bool { true }
    var tip: GhostRules.Tip? { didSet { if tip != oldValue { needsDisplay = true } } }
    /// The tail points up (a tip under the caret) or down (a tip over a word).
    var tailUp = true { didSet { if tailUp != oldValue { needsDisplay = true } } }
    /// The tail's middle, from the pill's left edge: at the caret (or the word's start), 20 pt in by default.
    var tailX: CGFloat = 20 { didSet { if tailX != oldValue { needsDisplay = true } } }

    static let padV: CGFloat = 5, gap: CGFloat = 8, sepSide: CGFloat = 4
    /// Room around the pill for the tail and the drop (S2Drop.tip: 3 pt ledge, 10 pt down, 22 pt blur).
    static let roomSide: CGFloat = 12, roomTop: CGFloat = 8, roomBottom: CGFloat = 20
    static let words = S2Type(size: 13.5, line: 18, weight: 600), bold = S2Type(size: 13.5, line: 18, weight: 800)

    /// Where the pill sits in the view.
    var pill: NSRect {
        let s = CaretTip.pillSize(tip)
        return NSRect(x: CaretTip.roomSide, y: CaretTip.roomTop, width: s.width, height: s.height)
    }
    /// The view's size for a tip: the pill and its room.
    static func size(_ t: GhostRules.Tip?) -> NSSize {
        let s = pillSize(t)
        return NSSize(width: s.width + 2 * roomSide, height: s.height + roomTop + roomBottom)
    }

    private enum Part { case cap(String), text(String, S2Type, S2Token), sep, gap(CGFloat) }
    private static func parts(_ t: GhostRules.Tip?) -> [Part] {
        guard let t else { return [] }
        switch t {
        case .keys(let ks):
            var p: [Part] = []
            for (i, k) in ks.enumerated() {
                if i > 0 { p += [.gap(gap), .sep, .gap(gap)] }
                p += [.cap(k.key), .gap(gap), .text(k.words, words, .g1)]
            }
            return p
        case .fix(let w): return [.text("→", words, .g1), .gap(4), .text(w, bold, .ink), .gap(gap), .cap("⇥")]
        case .yours(let w, let key):
            return [.text("yours:", words, .g1), .gap(4), .text(w, bold, .ink)] + (key ? [.gap(gap), .cap("⇥")] : [])
        }
    }
    private static func width(_ p: Part) -> CGFloat {
        switch p {
        case .cap(let k): return S2Draw.capWidth(k)
        case .text(let s, let t, _): return S2Draw.width(s, t)
        case .sep: return sepSide
        case .gap(let g): return g
        }
    }
    /// The board's padding: 6 pt before a key cap, 12 pt before words and after the last part. Measured once per
    /// content (the realign after each typed letter asks again; the type does not change with light or dark).
    private static var sizes: [String: NSSize] = [:]
    static func pillSize(_ t: GhostRules.Tip?) -> NSSize {
        guard let t else { return .zero }
        let key = String(describing: t)
        if let s = sizes[key] { return s }
        let s = measure(t)
        if sizes.count > 64 { sizes.removeAll() }
        sizes[key] = s
        return s
    }
    private static func measure(_ t: GhostRules.Tip) -> NSSize {
        let ps = parts(t)
        guard let first = ps.first else { return .zero }
        let lead: CGFloat = { if case .cap = first { return 6 } else { return 12 } }()
        let w = lead + ps.reduce(0) { $0 + width($1) } + 12
        return NSSize(width: ceil(w), height: S2Space.keyCapMin.height + S2Ledge.keyCap.rest + 2 * padV)
    }

    override func draw(_ dirty: NSRect) {
        let ps = CaretTip.parts(tip)
        guard let first = ps.first else { return }
        let r = pill
        S2Draw.panel(r, radius: r.height / 2, face: .paper, drop: .tip)
        // the tail: a 12 pt square turned 45 degrees, 14 pt in, half over the pill's edge
        let t = NSBezierPath(roundedRect: NSRect(x: -6, y: -6, width: 12, height: 12), xRadius: 3, yRadius: 3)
        var m = AffineTransform(translationByX: r.minX + max(18, min(tailX, r.width - 18)), byY: tailUp ? r.minY + 1 : r.maxY - 1)
        m.rotate(byDegrees: 45)
        t.transform(using: m)
        S2Draw.c(.paper).setFill(); t.fill()
        var x = r.minX + { if case .cap = first { return CGFloat(6) } else { return CGFloat(12) } }()
        let mid = r.midY
        for p in ps {
            switch p {
            case .cap(let k): x += S2Draw.keyCap(k, x: x, mid: mid)
            case .text(let s, let ty, let tok): x += S2Draw.line(s, ty, S2Draw.c(tok), x: x, mid: mid)
            case .sep:
                S2Draw.c(.g2).setFill()
                NSBezierPath(ovalIn: NSRect(x: x, y: mid - 2, width: 4, height: 4)).fill(); x += 4
            case .gap(let g): x += g
            }
        }
    }
}

/// The words just taken (`.s2c-taken`): a warm glow with its ledge that fades once. It lies over the other app's text,
/// so it is see-through (the words stay readable under it). Off under Reduce Motion (the caller does not start it).
final class TakenGlow: NSView {
    override var isFlipped: Bool { true }
    /// See-through so the words under it stay ink: the face in the selection's ledge colour at 0.38, its ledge at 0.7.
    static let hold = 0.25, fade = 0.55, face: CGFloat = 0.38, ledge: CGFloat = 0.7
    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true; alphaValue = 0 }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirty: NSRect) {
        let r = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height - 2)
        // see-through: the ledge only where the face is not, so no part is covered twice
        let rad = min(8, r.height / 3)
        let face = NSBezierPath(roundedRect: r, xRadius: rad, yRadius: rad)
        NSGraphicsContext.saveGraphicsState()
        let outside = NSBezierPath(rect: bounds); outside.append(face); outside.windingRule = .evenOdd; outside.addClip()
        S2Draw.c(.selS).withAlphaComponent(TakenGlow.ledge).setFill()
        NSBezierPath(roundedRect: r.offsetBy(dx: 0, dy: 2), xRadius: rad, yRadius: rad).fill()
        NSGraphicsContext.restoreGraphicsState()
        // light: the selection's ledge tint darkens a light ground under ink words; dark: the main colour at 0.2 lifts a
        // dark ground to the board's dark --sel-t (#4f3833 over #1e1e1e) and light words stay light
        (S2Draw.dark ? S2Draw.c(.main).withAlphaComponent(0.2) : S2Draw.c(.selS).withAlphaComponent(TakenGlow.face)).setFill()
        face.fill()
    }
    /// Light up at `frame` and fade: one animation on the layer, nothing on the main thread after this call.
    func flash(_ frame: NSRect) {
        if self.frame.size != frame.size { needsDisplay = true }
        self.frame = frame
        isHidden = false
        alphaValue = 0                       // where it ends; the animation shows it meanwhile
        guard let l = layer else { return }
        l.removeAnimation(forKey: "glow")
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = [1, 1, 0]; a.keyTimes = [0, NSNumber(value: TakenGlow.hold / (TakenGlow.hold + TakenGlow.fade)), 1]
        a.duration = TakenGlow.hold + TakenGlow.fade
        a.timingFunctions = [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: .easeOut)]
        l.add(a, forKey: "glow")
    }
    func stop() { layer?.removeAnimation(forKey: "glow"); alphaValue = 0; isHidden = true }
}

/// A dotted line under a word (`.s2c-off` the fix ghost's word, in the main colour; `.s2c-fixed` a word Drafter changed,
/// in grey 2): round dots 2.5 pt across, 5 pt apart. Drawn when its size or kind changes.
final class DotLine: NSView {
    override var isFlipped: Bool { true }
    var token: S2Token = .g2 { didSet { if token != oldValue { needsDisplay = true } } }
    static let dot: CGFloat = 2.5, pitch: CGFloat = 5, height: CGFloat = 3
    override func draw(_ dirty: NSRect) {
        S2Draw.c(token).setFill()
        var x: CGFloat = 0
        let y = (bounds.height - DotLine.dot) / 2
        while x + DotLine.dot <= bounds.width + 0.5 {
            NSBezierPath(ovalIn: NSRect(x: x, y: y, width: DotLine.dot, height: DotLine.dot)).fill()
            x += DotLine.pitch
        }
    }
}

extension NSAppearance {
    /// Soft 2's light or dark palette for a surface over another app: the host's ground when known, else the Mac's.
    static func host(dark: Bool?) -> NSAppearance? { dark.map { NSAppearance(named: $0 ? .darkAqua : .aqua) } ?? nil }
}

/// A chip at the caret (CaretChipRules): the caret tip's paper pill on the tip drop with its tail up toward the caret,
/// a round glyph chip, and the key cap that takes it at the right end. The words are the Ghost's own label laid over
/// it (they may wrap and carry marks). The view holds the pill and room for the drop and the tail; drawn when the
/// chip changes, never per typed letter.
final class CaretChipView: NSView {
    override var isFlipped: Bool { true }
    var look = CaretChipRules.look("snippet") { didSet { if look != oldValue { needsDisplay = true } } }
    var key: String? { didSet { if key != oldValue { needsDisplay = true } } }
    var pillSize = NSSize.zero { didSet { if pillSize != oldValue { needsDisplay = true } } }
    static let side = CaretTip.roomSide, top = CaretTip.roomTop, bottom = CaretTip.roomBottom
    /// The pill in the view (flipped).
    var pill: NSRect { NSRect(x: CaretChipView.side, y: CaretChipView.top, width: pillSize.width, height: pillSize.height) }
    static func size(pill: NSSize) -> NSSize { NSSize(width: pill.width + 2 * side, height: pill.height + top + bottom) }
    /// Where the words go (flipped), `h` high.
    func wordsOrigin(_ h: CGFloat) -> NSPoint {
        NSPoint(x: pill.minX + CaretChipRules.lead + CaretChipRules.chip + CaretChipRules.gap, y: (pill.minY + (pill.height - h) / 2).rounded())
    }
    static var capH: CGFloat { S2Space.keyCapMin.height + S2Ledge.keyCap.rest }
    static func capWidth(_ key: String?) -> CGFloat? { key.map { S2Draw.capWidth($0) } }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    override func draw(_ dirty: NSRect) {
        let r = pill
        guard r.width > 0 else { return }
        S2Draw.panel(r, radius: min(r.height / 2, 18), face: .paper, drop: .tip)
        let t = NSBezierPath(roundedRect: NSRect(x: -6, y: -6, width: 12, height: 12), xRadius: 3, yRadius: 3)
        var m = AffineTransform(translationByX: r.minX + 18, byY: r.minY + 1)
        m.rotate(byDegrees: 45)
        t.transform(using: m)
        S2Draw.c(.paper).setFill(); t.fill()
        let cx = r.minX + CaretChipRules.lead + CaretChipRules.chip / 2
        let cr = NSRect(x: cx - CaretChipRules.chip / 2, y: (r.midY - CaretChipRules.chip / 2).rounded(), width: CaretChipRules.chip, height: CaretChipRules.chip)
        S2Draw.c(look.fill).setFill(); NSBezierPath(ovalIn: cr).fill()
        if let s = look.symbol { S2Draw.symbol(s, in: cr, size: CaretChipRules.chip * 0.46, color: S2Draw.c(look.glyph)) }
        else { S2Draw.chip(.text, center: NSPoint(x: cr.midX, y: cr.midY), side: CaretChipRules.chip) }
        if let k = key { S2Draw.keyCap(k, x: r.maxX - CaretChipRules.tail - S2Draw.capWidth(k), mid: r.midY) }
    }
}
