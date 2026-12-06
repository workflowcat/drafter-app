// Soft 2's character, the "Short nib" (hand-over section 8): a nib-shaped eye on the orange blob, a round pupil in the
// nib's breather hole and a short slit below. One view for every state, the calm version, every size, and Reduce
// Motion; plus the menu-bar template icon as a shape (not in the real menu bar yet). Path data, timing and which parts
// show are in app/Soft2Rules.swift (S2CharPaths, S2CharMotion), drawn here in the sheet's 100 x 100 box.
import AppKit
import SwiftUI

/// The character. `time` draws one still moment (previews and the gallery); without it the character moves on its own,
/// and stands still when Reduce Motion is on (`reduceMotion` overrides the system setting for previews).
struct S2Character: View {
    var state: S2CharState = .idle
    var size: CGFloat = S2CharSize.standard
    var calm = false
    var time: Double? = nil
    var reduceMotion: Bool? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var systemReduce

    var body: some View {
        let still = reduceMotion ?? systemReduce
        Group {
            if let t = time { frame(t, still: still) }
            else if still { frame(0, still: true) }
            else { TimelineView(.animation) { ctx in frame(ctx.date.timeIntervalSinceReferenceDate, still: false) } }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func frame(_ t: Double, still: Bool) -> some View {
        let pose = S2CharMotion.pose(state, calm: calm, size: size, t: t, reduceMotion: still)
        let p = S2Palette(scheme), size = self.size
        let colors = (blob: p[.lightA], iris: p[.lightB], ink: p[.notch], shine: p[.cShine], drop: p[.ink], zz: p[.g2])
        // the parts can move past the box (overflow visible): draw on a canvas bigger than the frame
        let room = size * 0.4
        return Canvas { ctx, _ in
            var c = ctx
            c.translateBy(x: room, y: room)
            c.scaleBy(x: size / 100, y: size / 100)
            S2CharDraw.draw(&c, pose: pose, size: size, colors: colors)
        }
        .frame(width: size + 2 * room, height: size + 2 * room)
        .frame(width: size, height: size)
    }
}

enum S2CharDraw {
    static let blob = Path(S2SVGPath.parse(S2CharPaths.blob)!)
    static let iris = Path(S2SVGPath.parse(S2CharPaths.iris)!)
    static let slit = Path(S2SVGPath.parse(S2CharPaths.slit)!)
    static let ink = Path(S2SVGPath.parse(S2CharPaths.ink)!)
    static let smile = Path(S2SVGPath.parse(S2CharPaths.smile)!)
    static let lid = Path(S2SVGPath.parse(S2CharPaths.lid)!)
    /// transform-box: fill-box origins
    static let bodyBox = blob.boundingRect.union(iris.boundingRect)
    static let eyeBox = iris.boundingRect.union(ink.boundingRect).union(smile.boundingRect).union(lid.boundingRect)
    static let dotsBox: CGRect = S2CharPaths.dots.map { CGRect(x: $0.c.x - $0.r, y: $0.c.y - $0.r, width: 2 * $0.r, height: 2 * $0.r) }
        .reduce(CGRect.null) { $0.union($1) }

    static func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }

    /// Runs `body` in a copy of the context turned round `origin` the CSS way: translate, rotate, scale.
    static func around(_ ctx: GraphicsContext, _ origin: CGPoint, dx: CGFloat = 0, dy: CGFloat = 0, degrees: Double = 0,
                       sx: CGFloat = 1, sy: CGFloat = 1, _ body: (inout GraphicsContext) -> Void) {
        var c = ctx
        c.translateBy(x: origin.x + dx, y: origin.y + dy)
        if degrees != 0 { c.rotate(by: .degrees(degrees)) }
        c.scaleBy(x: sx, y: sy)
        c.translateBy(x: -origin.x, y: -origin.y)
        body(&c)
    }

    static func draw(_ ctx: inout GraphicsContext, pose p: S2CharPose, size: CGFloat,
                     colors: (blob: Color, iris: Color, ink: Color, shine: Color, drop: Color, zz: Color)) {
        let round = StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round)
        func stroke(_ w: CGFloat) -> StrokeStyle { var s = round; s.lineWidth = w; return s }
        let bodyOrigin = CGPoint(x: bodyBox.midX, y: p.bodyOriginBottom ? bodyBox.maxY : bodyBox.midY)
        around(ctx, bodyOrigin, dy: p.bodyDY, degrees: p.bodyDegrees, sx: p.bodyScale.width, sy: p.bodyScale.height) { body in
            body.fill(blob, with: .color(colors.blob))
            around(body, CGPoint(x: eyeBox.midX, y: eyeBox.midY), sy: p.eyeScaleY) { eye in
                if p.irisOutline { eye.stroke(iris, with: .color(colors.ink), style: stroke(S2CharPaths.outlineWidth)) }
                else { eye.fill(iris, with: .color(colors.iris)) }
                if p.showPupil {
                    around(eye, S2CharPaths.dot.c, dx: p.pupil.x, dy: p.pupil.y, sx: p.pupilScale, sy: p.pupilScale) { pu in
                        pu.fill(circle(S2CharPaths.dot.c, S2CharPaths.dot.r), with: .color(colors.ink))
                        if p.showShine { pu.fill(circle(S2CharPaths.shine.c, S2CharPaths.shine.r), with: .color(colors.shine)) }
                    }
                }
                if p.showSlit { eye.stroke(slit, with: .color(colors.blob), style: stroke(S2CharSize.slitWidth(size))) }
                if p.showInk {
                    var s = stroke(S2CharPaths.inkWidth); s.dash = [S2CharPaths.inkDash]; s.dashPhase = p.inkOffset
                    eye.stroke(ink, with: .color(colors.ink), style: s)
                }
                if p.showSmile { eye.stroke(smile, with: .color(colors.ink), style: stroke(S2CharPaths.smileWidth)) }
                if p.showLid { eye.stroke(lid, with: .color(colors.ink), style: stroke(S2CharPaths.lidWidth)) }
            }
        }
        if p.showDrop && p.dropOpacity > 0 {
            var d = ctx; d.opacity = p.dropOpacity
            d.fill(circle(CGPoint(x: S2CharPaths.drop.c.x + p.drop.x, y: S2CharPaths.drop.c.y + p.drop.y), S2CharPaths.drop.r), with: .color(colors.drop))
        }
        if p.showDots {
            around(ctx, CGPoint(x: dotsBox.midX, y: dotsBox.midY), dx: p.dots.x, dy: p.dots.y, sx: p.dotsScale, sy: p.dotsScale) { d in
                for dot in S2CharPaths.dots { d.fill(circle(dot.c, dot.r), with: .color(colors.blob)) }
            }
        }
        if p.showZz && p.zzOpacity > 0 {
            var z = ctx; z.opacity = p.zzOpacity
            z.translateBy(x: p.zz.x, y: p.zz.y)
            for item in S2CharPaths.zz {
                z.draw(Text("z").font(.system(size: item.size, weight: .heavy, design: .rounded)).foregroundColor(colors.zz),
                       at: item.at, anchor: .bottomLeading)
            }
        }
    }
}

/// The menu-bar icon (`.s2c-mb`): a tilted nib outline with a round pupil and two satellite dots, all one colour, as a
/// fillable shape (the outline is the nib's stroke turned into an area). 16 x 16 in the menu bar.
struct S2MenuNibShape: Shape {
    static let unit: CGPath = {
        let nib = S2SVGPath.parse(S2CharPaths.menuNib)!
        let t = S2CharPaths.menuTurn
        let turn = CGAffineTransform(translationX: t.about.x, y: t.about.y).rotated(by: t.degrees * .pi / 180)
            .translatedBy(x: -t.about.x, y: -t.about.y)
        let p = CGMutablePath()
        p.addPath(nib.copy(strokingWithWidth: S2CharPaths.menuStroke, lineCap: .round, lineJoin: .round, miterLimit: 4), transform: turn)
        let pu = S2CharPaths.menuPupil
        p.addEllipse(in: CGRect(x: pu.c.x - pu.r, y: pu.c.y - pu.r, width: 2 * pu.r, height: 2 * pu.r), transform: turn)
        for d in S2CharPaths.menuDots { p.addEllipse(in: CGRect(x: d.c.x - d.r, y: d.c.y - d.r, width: 2 * d.r, height: 2 * d.r)) }
        return p
    }()
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 100
        return Path(Self.unit).applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: k, y: k))
    }
    /// The icon as a template image for the status item (black, `isTemplate`), `points` square. Not wired in yet.
    static func templateImage(points: CGFloat = 16) -> NSImage {
        let img = NSImage(size: NSSize(width: points, height: points), flipped: true) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.scaleBy(x: r.width / 100, y: r.height / 100)
            c.addPath(unit); c.setFillColor(NSColor.black.cgColor); c.fillPath(using: .winding)
            return true
        }
        img.isTemplate = true
        return img
    }
}
