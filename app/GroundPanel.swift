// The painted ground of an interactive Soft 2 panel (its soft drop and hard ledge), in a panel of its own behind it
// (review of Pick parts, 7 December 2026). The interactive window keeps the size it had before Soft 2, so a click or a
// scroll on the painted drop or ledge reaches the app below as it did, and the ground panel never takes the mouse or
// the keys (PassivePanel, mouse off; left out of Drafter's own screen pictures). It is a child window ordered below
// its owner: it shows and hides with it, and follows its frame. Sizes: app/GroundRules.swift.
import AppKit

final class GroundPanel {
    let panel = PassivePanel.make(mouse: false)
    private let view = GroundView()
    private weak var owner: NSWindow?
    private var watch: [NSObjectProtocol] = []
    /// How far the ground reaches past the owner on each side (points; `bottom` is down on the screen).
    let reach: GroundRules.Reach

    /// `draw(face)`: draws the ground in the ground view (flipped, y down), `face` the owner's rect in it.
    init(reach: GroundRules.Reach, draw: @escaping (NSRect) -> Void) {
        self.reach = reach
        view.paint = draw
        panel.contentView = view
    }

    func attach(to w: NSWindow) {
        owner = w
        panel.level = w.level
        w.addChildWindow(panel, ordered: .below)
        let nc = NotificationCenter.default
        for n in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            watch.append(nc.addObserver(forName: n, object: w, queue: .main) { [weak self] _ in self?.sync() })
        }
        sync()
    }

    /// The ground's frame round the owner's, and a fresh paint.
    func sync() {
        guard let w = owner else { return }
        let f = GroundRules.frame(owner: w.frame, reach)
        if panel.frame != f { panel.setFrame(f, display: false) }
        view.frame = NSRect(origin: .zero, size: f.size)
        view.face = GroundRules.face(owner: w.frame.size, reach)
        view.needsDisplay = true
    }
    func redraw() { view.needsDisplay = true }

    deinit { watch.forEach { NotificationCenter.default.removeObserver($0) } }
}

final class GroundView: NSView {
    var paint: (NSRect) -> Void = { _ in }
    var face = NSRect.zero
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    override func draw(_ dirty: NSRect) { paint(face) }
}

/// A preview's picture of a card on its ground (the two panels as they stack on screen): the ground painted round
/// `face`, the card's own bitmap on top.
final class GroundProof: NSView {
    let card: NSBitmapImageRep, reach: GroundRules.Reach, size0: NSSize, paint: (NSRect) -> Void
    init(card: NSBitmapImageRep, size: NSSize, reach: GroundRules.Reach, paint: @escaping (NSRect) -> Void) {
        self.card = card; self.reach = reach; self.size0 = size; self.paint = paint
        let f = GroundRules.frame(owner: CGRect(origin: .zero, size: size), reach)
        super.init(frame: NSRect(origin: .zero, size: f.size))
    }
    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override func draw(_ r: NSRect) {
        let face = GroundRules.face(owner: size0, reach)
        paint(face)
        card.draw(in: face, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
    /// The picture's bitmap.
    static func bitmap(_ v: NSView, reach: GroundRules.Reach, paint: @escaping (NSRect) -> Void) -> NSBitmapImageRep? {
        guard let card = UIShots.bitmap(v) else { return nil }
        let proof = GroundProof(card: card, size: v.bounds.size, reach: reach, paint: paint)
        proof.appearance = v.effectiveAppearance
        return UIShots.bitmap(proof)
    }
}
