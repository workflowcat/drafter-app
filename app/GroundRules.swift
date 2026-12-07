// Where a Soft 2 panel's painted ground (drop and ledge) goes when it lives in a panel of its own behind the
// interactive window (app/GroundPanel.swift), pure. Tests: tests/ground_rules.swift.
import CoreGraphics

enum GroundRules {
    /// How far the ground reaches past the interactive window on each side; `bottom` is down on the screen.
    struct Reach: Equatable {
        let top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat
        static func all(_ v: CGFloat) -> Reach { Reach(top: v, left: v, bottom: v, right: v) }
        static func under(_ v: CGFloat) -> Reach { Reach(top: 0, left: 0, bottom: v, right: 0) }
    }
    /// The ground panel's frame (screen coordinates, y up) round the owner's.
    static func frame(owner o: CGRect, _ r: Reach) -> CGRect {
        CGRect(x: o.minX - r.left, y: o.minY - r.bottom, width: o.width + r.left + r.right, height: o.height + r.top + r.bottom)
    }
    /// The owner's rect inside the ground view (flipped, y down).
    static func face(owner size: CGSize, _ r: Reach) -> CGRect { CGRect(x: r.left, y: r.top, width: size.width, height: size.height) }
    /// The interactive window's frame for a card placed at `card` (screen): the card itself, nothing painted round it.
    static func interactive(card: CGRect) -> CGRect { card }
}
