// Soft 2's character, the "Short nib" (hand-over section 8): a nib-shaped eye on the orange blob, a round pupil in the
// nib's breather hole and a short slit below. One view for every state, the calm version, every size, and Reduce
// Motion; plus the menu-bar template icon as a shape (not in the real menu bar yet). Path data, timing and which parts
// show are in app/Soft2Rules.swift (S2CharPaths, S2CharMotion), drawn here in the sheet's 100 x 100 box.
import AppKit
import SwiftUI

/// The character. `time` draws one still moment: every working surface passes it (the owner's rule: calm inside
/// working surfaces, full only on Welcome and empty states), and a still character is one drawing, no timer, no state.
/// Without it the character moves on its own (Welcome and empty states only), at most 15 frames a second and only while
/// its window is shown, not miniaturised, not covered and key; it stands still when Reduce Motion is on
/// (`reduceMotion` overrides the system setting for previews). Idle round, 7 December 2026: the sidebar's character
/// moved at the display's rate for as long as the window lived and laid the whole window out on every frame.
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
            else { S2CharacterLive(draw: { frame($0, still: false) }) }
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

extension S2Character {
    /// The still moment working surfaces draw (the sidebar, the recording window): the same frame the previews show.
    static let still: Double = 0
}

/// A moving character's clock: ticks at most 15 times a second, and only while its window is shown and key. It runs in
/// its own small hosting view (`S2Island`), so a tick redraws the character, not the window's views around it. Step 16:
/// a TimelineView here kept the window's update cycle running between its ticks (about 15,000 layout passes a second
/// off screen, the Welcome window included); a plain timer draws 15 frames and lays out 15 times (PREVIEW_ONLY=idle).
private struct S2CharacterLive<V: View>: View {
    let draw: (Double) -> V
    @Environment(\.colorScheme) private var scheme
    var body: some View { S2Island(content: S2CharacterClock(draw: draw).environment(\.colorScheme, scheme)) }
}

private struct S2CharacterClock<V: View>: View {
    let draw: (Double) -> V
    @StateObject private var clock = S2CharClock()
    @State private var shown = false
    var body: some View {
        let _ = (S2CharDraw.frames += 1)
        draw(clock.t)
            .background(S2WindowShown(shown: $shown))
            .onChange(of: shown) { _, on in clock.run(on) }
            .onDisappear { clock.run(false) }
    }
}

/// The character's own clock: a plain timer at 15 a second that runs only while asked to (the window shown and key).
/// Not a TimelineView: an animation timeline keeps the window's update cycle going every frame, even between its ticks.
final class S2CharClock: ObservableObject {
    @Published private(set) var t: Double = 0
    private var timer: Timer?
    func run(_ on: Bool) {
        if !on { timer?.invalidate(); timer = nil; return }
        guard timer == nil else { return }
        let tm = Timer(timeInterval: 1.0 / 15, repeats: true) { [weak self] _ in self?.t = Date().timeIntervalSinceReferenceDate }
        RunLoop.main.add(tm, forMode: .common); timer = tm
        t = Date().timeIntervalSinceReferenceDate
    }
    deinit { timer?.invalidate() }
}

/// A SwiftUI view in its own hosting view, sized by its caller: what changes inside it lays out only itself.
struct S2Island<C: View>: NSViewRepresentable {
    let content: C
    func makeNSView(context: Context) -> NSHostingView<C> {
        let h = NSHostingView(rootView: content)
        h.sizingOptions = []   // its size comes from outside; nothing inside reports a new size to the window
        return h
    }
    func updateNSView(_ h: NSHostingView<C>, context: Context) { h.rootView = content }
}

/// Whether the view's window is on screen, uncovered, not miniaturised and key, kept up to date from the window's own
/// notifications (no polling).
struct S2WindowShown: NSViewRepresentable {
    @Binding var shown: Bool
    func makeNSView(context: Context) -> Probe { let v = Probe(); v.report = { s in if shown != s { shown = s } }; return v }
    func updateNSView(_ v: Probe, context: Context) { v.report = { s in if shown != s { shown = s } } }
    final class Probe: NSView {
        var report: ((Bool) -> Void)?
        private var watching: [NSObjectProtocol] = []
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            watching.forEach(NotificationCenter.default.removeObserver); watching = []
            if let w = window {
                for n in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
                          NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
                    watching.append(NotificationCenter.default.addObserver(forName: n, object: w, queue: .main) { [weak self] _ in self?.check() })
                }
            }
            DispatchQueue.main.async { [weak self] in self?.check() }
        }
        /// PREVIEW_ONLY=idle only: counts a window as shown and key, so the check can measure what a moving
        /// character costs in a window off every screen (it can be neither on screen nor key there). Never set in the app.
        nonisolated(unsafe) static var assumeShown = false
        static func shows(_ w: NSWindow?) -> Bool {
            guard let w else { return false }
            if assumeShown { return w.isVisible }
            return w.isVisible && !w.isMiniaturized && w.occlusionState.contains(.visible) && w.isKeyWindow
        }
        func check() { report?(Self.shows(window)) }
        deinit { watching.forEach(NotificationCenter.default.removeObserver) }
    }
}

enum S2CharDraw {
    /// Moving frames drawn, counted by PREVIEW_ONLY=idle (app/PreviewIdle.swift).
    nonisolated(unsafe) static var frames = 0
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

/// The same character for drawn AppKit views (the notch strip): one still pose into a Core Graphics context whose y
/// runs down (a flipped view). The caller picks the moment, so the strip moves it only when its level updates arrive.
/// The "z z" of asleep is left out here (no surface that draws this way shows it).
enum S2CharCG {
    static let blob = S2SVGPath.parse(S2CharPaths.blob)!, iris = S2SVGPath.parse(S2CharPaths.iris)!
    static let slit = S2SVGPath.parse(S2CharPaths.slit)!, ink = S2SVGPath.parse(S2CharPaths.ink)!
    static let smile = S2SVGPath.parse(S2CharPaths.smile)!, lid = S2SVGPath.parse(S2CharPaths.lid)!
    static let bodyBox = blob.boundingBoxOfPath.union(iris.boundingBoxOfPath)
    static let eyeBox = iris.boundingBoxOfPath.union(ink.boundingBoxOfPath).union(smile.boundingBoxOfPath).union(lid.boundingBoxOfPath)
    static let dotsBox = S2CharDraw.dotsBox

    struct Colors { var blob, iris, ink, shine, drop: CGColor }
    /// The character's colours for one appearance (the same tokens as S2Character).
    static func colors(dark: Bool) -> Colors {
        func c(_ t: S2Token) -> CGColor { let v = t.rgba(dark: dark); return CGColor(srgbRed: v.r, green: v.g, blue: v.b, alpha: v.a) }
        return Colors(blob: c(.lightA), iris: c(.lightB), ink: c(.notch), shine: c(.cShine), drop: c(.ink))
    }

    private static func around(_ c: CGContext, _ o: CGPoint, dx: CGFloat = 0, dy: CGFloat = 0, degrees: Double = 0,
                               sx: CGFloat = 1, sy: CGFloat = 1, _ body: () -> Void) {
        c.saveGState()
        c.translateBy(x: o.x + dx, y: o.y + dy)
        if degrees != 0 { c.rotate(by: CGFloat(degrees * .pi / 180)) }
        c.scaleBy(x: sx, y: sy)
        c.translateBy(x: -o.x, y: -o.y)
        body()
        c.restoreGState()
    }
    private static func circle(_ c: CGContext, _ p: CGPoint, _ r: CGFloat) { c.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }
    private static func stroke(_ c: CGContext, _ path: CGPath, _ col: CGColor, _ w: CGFloat, dash: [CGFloat] = [], phase: CGFloat = 0) {
        c.addPath(path); c.setStrokeColor(col); c.setLineWidth(w); c.setLineCap(.round); c.setLineJoin(.round)
        c.setLineDash(phase: phase, lengths: dash); c.strokePath(); c.setLineDash(phase: 0, lengths: [])
    }

    /// Draws `pose` with the 100 x 100 box scaled into `r` (square).
    static func draw(_ c: CGContext, in r: CGRect, pose p: S2CharPose, size: CGFloat, colors k: Colors) {
        c.saveGState()
        c.translateBy(x: r.minX, y: r.minY); c.scaleBy(x: r.width / 100, y: r.height / 100)
        let bodyOrigin = CGPoint(x: bodyBox.midX, y: p.bodyOriginBottom ? bodyBox.maxY : bodyBox.midY)
        around(c, bodyOrigin, dy: p.bodyDY, degrees: p.bodyDegrees, sx: p.bodyScale.width, sy: p.bodyScale.height) {
            c.addPath(blob); c.setFillColor(k.blob); c.fillPath()
            around(c, CGPoint(x: eyeBox.midX, y: eyeBox.midY), sy: p.eyeScaleY) {
                if p.irisOutline { stroke(c, iris, k.ink, S2CharPaths.outlineWidth) }
                else { c.addPath(iris); c.setFillColor(k.iris); c.fillPath() }
                if p.showPupil {
                    around(c, S2CharPaths.dot.c, dx: p.pupil.x, dy: p.pupil.y, sx: p.pupilScale, sy: p.pupilScale) {
                        circle(c, S2CharPaths.dot.c, S2CharPaths.dot.r); c.setFillColor(k.ink); c.fillPath()
                        if p.showShine { circle(c, S2CharPaths.shine.c, S2CharPaths.shine.r); c.setFillColor(k.shine); c.fillPath() }
                    }
                }
                if p.showSlit { stroke(c, slit, k.blob, S2CharSize.slitWidth(size)) }
                if p.showInk { stroke(c, ink, k.ink, S2CharPaths.inkWidth, dash: [S2CharPaths.inkDash], phase: p.inkOffset) }
                if p.showSmile { stroke(c, smile, k.ink, S2CharPaths.smileWidth) }
                if p.showLid { stroke(c, lid, k.ink, S2CharPaths.lidWidth) }
            }
        }
        if p.showDrop && p.dropOpacity > 0 {
            c.saveGState(); c.setAlpha(CGFloat(p.dropOpacity))
            circle(c, CGPoint(x: S2CharPaths.drop.c.x + p.drop.x, y: S2CharPaths.drop.c.y + p.drop.y), S2CharPaths.drop.r)
            c.setFillColor(k.drop); c.fillPath(); c.restoreGState()
        }
        if p.showDots {
            around(c, CGPoint(x: dotsBox.midX, y: dotsBox.midY), dx: p.dots.x, dy: p.dots.y, sx: p.dotsScale, sy: p.dotsScale) {
                for d in S2CharPaths.dots { circle(c, d.c, d.r) }
                c.setFillColor(k.blob); c.fillPath()
            }
        }
        c.restoreGState()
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
