// swiftc -parse-as-library app/Soft2Rules.swift tests/soft2_rules.swift -o app/build/soft2-rules-test && app/build/soft2-rules-test
// Soft 2's pure tables (app/Soft2Rules.swift): every token parses in light and dark and matches the hand-over, text and
// marks keep their contrast, ledges keep their room and sink by what they lose, the lift never outlines, the type
// scale, the character's paths, timing, states, calm, sizes and Reduce Motion; the notch's swell edge (level -> points,
// smoothing, Reduce Motion steps).
import Foundation
import CoreGraphics

@main
struct Soft2RulesTest {
    static var failed = 0, checks = 0
    static func check(_ ok: Bool, _ what: String) { checks += 1; if !ok { failed += 1; print("FAIL " + what) } }
    static func near(_ a: Double, _ b: Double, _ e: Double = 1e-6) -> Bool { abs(a - b) <= e }

    static func main() {
        tokens(); contrast(); ledges(); lift(); type(); kinds(); entities(); paths(); easing(); character(); swell(); kept()
        if failed > 0 { print("\(failed) of \(checks) failed"); exit(1) }
        print("soft2 rules: all \(checks) passed")
    }

    static func tokens() {
        for t in S2Token.allCases {
            check(S2RGBA.parse(t.css.light) != nil, "\(t.rawValue) light parses")
            check(S2RGBA.parse(t.css.dark) != nil, "\(t.rawValue) dark parses")
        }
        // spot values from the hand-over, 2.1 (newer copy) and 2.2
        check(S2Token.desk.css == ("#f4e4cc", "#2b2127"), "desk")
        check(S2Token.bar.css.dark == "#4d3c45", "dark bar is the newer value")
        check(S2Token.main.css == ("#c93b24", "#ff8a6a"), "main")
        check(S2Token.selT.css == ("#ffe3d8", "#4f3833") && S2Token.selS.css == ("#f0c3b2", "#1f1418"), "selection")
        check(S2Token.kcLedge.css == ("#b29d84", "#1a1115"), "key cap ledge")
        check(S2Token.lightA.css.light == S2Token.lightA.css.dark, "light-a is not overridden in dark")
        check(S2Token.notch.css == ("#000000", "#000000"), "notch black in both")
        check(S2Token.s2wKnobLedge.css.dark == S2Token.depth.css.dark, "knob ledge dark is var(--depth)")
        check(S2Token.ecard.css.light == S2Token.paper.css.light, "entity card light is paper")
        let drop = S2Token.drop.rgba(dark: false)
        check(near(drop.r, 110 / 255) && near(drop.a, 0.16), "drop rgba")
        check(S2RGBA.parse("#abc") == S2RGBA.parse("#aabbcc"), "short hex")
        check(S2RGBA.parse("#12345") == nil && S2RGBA.parse("rgba(1,2,3)") == nil && S2RGBA.parse("blue") == nil, "bad colours")
        // the palette lists every 2.1 token once
        let names = S2Token.palette.map { $0.0 }
        check(Set(names).count == names.count, "palette has no repeats")
        check(names.count == 54, "palette has the 47 core + 7 later tokens (\(names.count))")
        // no blue: no chip, main or selection hue is blue-dominant
        for t in [S2Token.cVoice, .cText, .cClip, .cScreen, .cLink, .main, .selT, .lightA, .lightB] {
            for dark in [false, true] {
                let c = t.rgba(dark: dark)
                check(!(c.b > c.r + 0.15 && c.b > c.g + 0.15 && c.r < 0.4), "\(t.rawValue) is not blue")
            }
        }
    }

    static func contrast() {
        // the Rules board: text 4.5:1, marks 3:1
        for dark in [false, true] {
            let paper = S2Token.paper.rgba(dark: dark), desk = S2Token.desk.rgba(dark: dark)
            for t in [S2Token.ink, .g1, .g2] {
                check(S2RGBA.contrast(t.rgba(dark: dark), paper) >= 4.5, "\(t.rawValue) on paper 4.5:1 dark=\(dark)")
                check(S2RGBA.contrast(t.rgba(dark: dark), desk) >= 4.5, "\(t.rawValue) on desk 4.5:1 dark=\(dark)")
            }
            for k in S2Kind.allCases {
                check(S2RGBA.contrast(k.fill.rgba(dark: dark), k.glyphColor.rgba(dark: dark)) >= 3, "\(k) glyph on chip 3:1 dark=\(dark)")
                check(S2RGBA.contrast(k.fill.rgba(dark: dark), paper) >= 3, "\(k) chip on paper 3:1 dark=\(dark)")
            }
            check(S2RGBA.contrast(S2Token.main.rgba(dark: dark), S2Token.onMain.rgba(dark: dark)) >= 4.5, "words on main dark=\(dark)")
            check(S2RGBA.contrast(S2Token.solid.rgba(dark: dark), S2Token.onSolid.rgba(dark: dark)) >= 4.5, "words on ink dark=\(dark)")
            check(S2RGBA.contrast(S2Token.kcBg.rgba(dark: dark), S2Token.kcFg.rgba(dark: dark)) >= 4.5, "key cap words dark=\(dark)")
            check(S2RGBA.contrast(S2Token.notch.rgba(dark: dark), S2Token.onNotch.rgba(dark: dark)) >= 4.5, "words on notch")
            check(S2RGBA.contrast(S2Token.selT.rgba(dark: dark), S2Token.ink.rgba(dark: dark)) >= 4.5, "words on the selection")
        }
    }

    static func ledges() {
        // 2.4: key cap 2, notch key 3, plain and round 3, main and ink 4; pressed main 4 -> 1, sink 3; key cap sinks 2
        check(S2Ledge.keyCap.rest == 2 && S2Ledge.keyCap.sink == 2 && S2Ledge.keyCap.pressed == 0, "key cap ledge")
        check(S2Ledge.keyCapNotch.rest == 3 && S2Ledge.keyCapNotch.sink == 3, "notch key cap")
        check(S2Ledge.plain.rest == 3 && S2Ledge.plain.color == .depth, "plain button")
        check(S2Ledge.main.rest == 4 && S2Ledge.main.pressed == 1 && S2Ledge.main.sink == 3 && S2Ledge.main.color == .mainLedge, "main button")
        check(S2Ledge.ink.rest == 4 && S2Ledge.ink.sink == 3 && S2Ledge.ink.color == .solidLedge, "ink button")
        check(S2Ledge.roundLarge.rest == 4 && S2Ledge.roundLarge.sink == 3, "large round")
        let all: [S2Ledge] = [.keyCap, .keyCapNotch, .keyCapOnMain, .keyCapOnInk, .plain, .main, .ink, .roundSolid, .roundLarge,
                              .selection, .selectionFlat, .hostWindow, .card, .timeStamp]
        for l in all {
            // the layout never jumps: the room below stays the ledge's resting height, and the face's bottom (drop +
            // ledge) stays at that same line at every press amount
            for p in stride(from: 0.0, through: 1.0, by: 0.25) {
                let a = l.at(p)
                check(abs(a.ledge + a.drop - l.room) < 1e-9, "ledge + drop == room at \(p) for \(l)")
                check(a.ledge >= 0 && a.drop >= 0 && a.drop <= l.sink, "ledge in range at \(p)")
            }
            check(l.at(-1) == l.at(0) && l.at(2) == l.at(1), "press amount is clamped")
        }
        check(S2Drop.panel == S2Drop(ledge: 8, y: 30, blur: 60), "panel drop")
        check(S2Drop.popover.ledge == 6 && S2Drop.entityCard.y == 24 && S2Drop.menu.ledge == 7 && S2Drop.tip.blur == 22, "drops")
        // motion: suggested values, nothing moves with Reduce Motion
        check(S2Motion.buttonDown(reduce: false) == 0.08 && S2Motion.buttonUp(reduce: false) == 0.14, "button timing")
        check(S2Motion.keyDown(reduce: false) == 0.06 && S2Motion.keyUp(reduce: false) == 0.12, "key timing")
        for f in [S2Motion.keyDown, S2Motion.keyUp, S2Motion.buttonDown, S2Motion.buttonUp, S2Motion.selection] { check(f(true) == 0, "reduce motion = 0") }
    }

    static func lift() {
        check(S2Lift.sel == S2Lift(dy: -3, scale: 1.04, degrees: -0.8, ledge: .selection), "sel")
        check(S2Lift.flat.dy == 0 && S2Lift.flat.scale == 1.03 && S2Lift.flat.degrees == 0 && S2Lift.flat.ledge.rest == 4, "sel-flat")
        check(S2Lift.wrapped.scale == 1.025 && S2Lift.wrapped.degrees == -0.6, "wrapped")
        check(S2Ledge.selection.color == .selS && S2Ledge.selection.rest == 6, "selection ledge is the tinted ledge, not a ring")
    }

    static func type() {
        let names = S2Type.scale.map { $0.0 }
        check(names == ["Your words", "Live in the notch", "Search query", "Notch offer", "Transcript", "Row", "Small, times", "Label"], "scale order")
        let sizes = S2Type.scale.map { $0.1.size }
        check(sizes == sizes.sorted(by: >), "scale falls")
        check(S2Type.paper == S2Type(size: 32, line: 44, weight: 600), "your words 32/44 600")
        check(S2Type.row.size == 15 && S2Type.row.line == 22 && S2Type.rowChosen.weight == 700, "row 15/22, chosen 700")
        check(S2Type.label.upper && near(Double(S2Type.label.tracking), 0.06 * 12) && S2Type.label.weight == 800, "label")
        check(S2Type.keyCap == S2Type(size: 12, line: 16, weight: 700), "key cap 12/16 700")
        check(S2Type.time.tabular && S2Type.clock.tabular, "numbers are tabular")
        check(!S2Type.hostDoc.rounded && S2Type.scale.allSatisfy { $0.1.rounded }, "only host text is not rounded")
        for (n, t) in S2Type.scale { check(t.line >= t.size && (400...800).contains(t.weight), "\(n) sane") }
    }

    static func kinds() {
        check(S2Kind.allCases.count == 5, "five kinds")
        check(Set(S2Kind.allCases.map { $0.fill }).count == 5, "one hue each")
        check(S2Kind.link.glyphColor == .onLink && S2Kind.voice.glyphColor == .onChip, "link glyph")
        check(S2Kind.text.symbol == nil && S2SVGPath.parse(S2Kind.textGlyph)?.boundingBoxOfPath == CGRect(x: 4, y: 5, width: 16, height: 15), "text chip T")
        check(S2Kind.allCases.filter { $0 != .text }.allSatisfy { $0.symbol != nil }, "other chips use a symbol")
    }

    static func entities() {
        check(S2EntityKind.person.symbol == "person" && S2EntityKind.project.symbol == "folder", "entity glyphs")
        check(S2EntityKind.person.word == "Person" && S2EntityKind.project.word == "Project", "card kind words")
        check(S2EntityKind.person.chipFace == .solid && S2EntityKind.project.chipFace == .well, "entity chips")
        let rest = S2EntityLook.of(open: false, inChosenRow: false, large: false)
        check(rest.ground == .entT && rest.ledge == nil && rest.ledgeHeight == 0, "pill at rest: no ledge, no outline")
        let open = S2EntityLook.of(open: true, inChosenRow: false, large: false)
        check(open.ground == .entOpen && open.ledge == .selS && open.ledgeHeight == 2, "open pill")
        check(S2EntityLook.of(open: false, inChosenRow: false, large: true) == S2EntityLook(ground: .entT, ledge: .entU, ledgeHeight: 2, weight: 700), "large pill")
        let inSel = S2EntityLook.of(open: false, inChosenRow: true, large: false)
        check(inSel.ground == .paper && inSel.weight == 800, "pill inside a chosen row")
        check(S2EntitySpace.cardW == 330 && S2EntitySpace.tailLeft == 66 && S2EntitySpace.tail == 18, "card uses the newer copy")
        check(S2EntitySpace.underline == 4 && S2EntitySpace.underlineOffset == 3, "underline")
        check(S2EntitySpace.rowMinH == 32 && S2EntitySpace.rowWords.size == 13.5, "related rows")
        for dark in [false, true] {
            check(S2RGBA.contrast(S2Token.entT.rgba(dark: dark), S2Token.ink.rgba(dark: dark)) >= 4.5, "words on entity pill dark=\(dark)")
            check(S2RGBA.contrast(S2Token.entOpen.rgba(dark: dark), S2Token.ink.rgba(dark: dark)) >= 4.5, "words on open pill dark=\(dark)")
            check(S2RGBA.contrast(S2Token.ecard.rgba(dark: dark), S2Token.g2.rgba(dark: dark)) >= 4.5, "small words on the card dark=\(dark)")
        }
    }

    static func paths() {
        for (n, d) in [("blob", S2CharPaths.blob), ("iris", S2CharPaths.iris), ("slit", S2CharPaths.slit), ("ink", S2CharPaths.ink),
                       ("smile", S2CharPaths.smile), ("lid", S2CharPaths.lid), ("menu", S2CharPaths.menuNib)] {
            check(S2SVGPath.parse(d) != nil, "\(n) parses")
        }
        let blob = S2SVGPath.parse(S2CharPaths.blob)!.boundingBoxOfPath
        check(blob.minX > 15 && blob.maxX < 88 && blob.minY > 20 && blob.maxY < 81, "blob inside the box: \(blob)")
        let iris = S2SVGPath.parse(S2CharPaths.iris)!.boundingBoxOfPath
        check(near(Double(iris.minX), 36, 0.01) && near(Double(iris.maxX), 64, 0.01) && near(Double(iris.minY), 30, 0.01), "iris box: \(iris)")
        check(iris.maxY > 68 && iris.maxY < 70.5, "nib tip: \(iris.maxY)")
        check(blob.contains(iris), "eye sits on the blob")
        let slit = S2SVGPath.parse(S2CharPaths.slit)!.boundingBoxOfPath
        check(near(Double(slit.minY), 53.6, 1e-4) && near(Double(slit.maxY), 60.6, 1e-4) && slit.width == 0, "slit")
        check(S2SVGPath.parse("M1 2 A3 3 0 0 1 4 4") == nil, "unknown command refused")
        check(S2SVGPath.parse("L1 2") == nil && S2SVGPath.parse("M1") == nil && S2SVGPath.parse("") == nil, "bad paths refused")
        check(S2SVGPath.parse("M0 0 L-5-5")!.boundingBoxOfPath.minX == -5, "negative numbers without spaces")
    }

    static func easing() {
        for e in [S2Ease.easeInOut, .look, .hop] { check(near(e(0), 0, 1e-4) && near(e(1), 1, 1e-4), "ends") }
        check(near(S2Ease.easeInOut(0.5), 0.5, 1e-3), "ease-in-out middle")
        check(S2Ease.easeInOut(0.25) < 0.25, "ease-in-out starts slow")
        check((0..<100).map { S2Ease.hop(Double($0) / 100) }.max()! > 1, "hop overshoots")
        let k = S2Keyframes([(0, [0]), (0.5, [10]), (1, [0])], duration: 2)
        check(near(k.value(0)[0], 0) && near(k.value(1)[0], 10, 1e-3) && near(k.value(2)[0], 0, 1e-3), "keyframes loop")
        check(near(k.value(5)[0], 10, 1e-3), "keyframes repeat")
        let d = S2Keyframes([(0, [0]), (0.5, [10]), (1, [0])], duration: 2, delay: -1)
        check(near(d.value(0)[0], 10, 1e-3), "negative delay starts part way in")
    }

    static func character() {
        // CSS timings: blink 4s (calm 8s, -2s), look 4s (calm 6s), breathe 4s, listening 3.6s, working 2.4s, done 1.6s, wrong 3s
        check(S2CharMotion.blink(calm: false).duration == 4 && S2CharMotion.blink(calm: true).duration == 8 && S2CharMotion.blink(calm: true).delay == -2, "blink")
        check(S2CharMotion.look(calm: false).duration == 4 && S2CharMotion.look(calm: true).duration == 6, "look")
        check(S2CharMotion.voice.duration == 3.6 && S2CharMotion.fill.duration == 2.4 && S2CharMotion.hop.duration == 1.6 && S2CharMotion.tilt.duration == 3, "durations")
        // blink closes at 92% of 4s
        check(near(Double(S2CharMotion.pose(.idle, calm: false, size: 48, t: 3.68, reduceMotion: false).eyeScaleY), 0.08, 1e-3), "blink shut at 92%")
        check(S2CharMotion.pose(.idle, calm: false, size: 48, t: 1, reduceMotion: false).eyeScaleY == 1, "eye open")
        // breathe peaks at 2s
        let b = S2CharMotion.pose(.idle, calm: false, size: 48, t: 2, reduceMotion: false).bodyScale
        check(near(Double(b.width), 1.035, 1e-4) && near(Double(b.height), 0.975, 1e-4), "breathe at half")
        // look: (3,-1) between 20% and 42%
        check(S2CharMotion.pose(.idle, calm: false, size: 48, t: 1.2, reduceMotion: false).pupil == CGPoint(x: 3, y: -1), "look right")
        // listening swells from the centre, 1.12 at 25%; calm 1.06
        let l = S2CharMotion.pose(.listening, calm: false, size: 48, t: 0.9, reduceMotion: false)
        check(!l.bodyOriginBottom && near(Double(l.bodyScale.width), 1.12, 1e-3), "listening swell")
        check(near(Double(S2CharMotion.pose(.listening, calm: true, size: 48, t: 0.9, reduceMotion: false).bodyScale.width), 1.06, 1e-3), "calm swell")
        // working: ink full between 60% and 85%, pupil down
        let w = S2CharMotion.pose(.working, calm: false, size: 48, t: 1.7, reduceMotion: false)
        check(w.showInk && near(Double(w.inkOffset), 0, 1e-6), "ink full")
        check(S2CharMotion.pose(.working, calm: false, size: 48, t: 0, reduceMotion: false).inkOffset == 12, "ink empty at start")
        check(near(Double(S2CharMotion.pose(.working, calm: false, size: 48, t: 1.2, reduceMotion: false).pupil.y), 2, 1e-3), "pupil down")
        // done: smile, no pupil or slit, hop -7 at 30%
        let dn = S2CharMotion.pose(.done, calm: false, size: 48, t: 0.48, reduceMotion: false)
        check(dn.showSmile && !dn.showPupil && !dn.showSlit && near(Double(dn.bodyDY), -7, 1e-3), "done hop")
        // wrong: lean 6..9deg, pupil low and smaller, drop visible at 25%
        let wr = S2CharMotion.pose(.wrong, calm: false, size: 48, t: 1.5, reduceMotion: false)
        check(near(wr.bodyDegrees, 9, 1e-3) && wr.pupil == CGPoint(x: 0, y: 4) && wr.pupilScale == 0.9, "wrong lean")
        check(near(S2CharMotion.pose(.wrong, calm: false, size: 48, t: 0.75, reduceMotion: false).dropOpacity, 1, 1e-3), "drop shows")
        // asleep: lid, no pupil, no dots, z z
        let a = S2CharMotion.pose(.asleep, calm: false, size: 48, t: 1.2, reduceMotion: false)
        check(!a.showLid && a.irisOutline && !a.showPupil && !a.showSlit && !a.showDots && a.showZz && near(a.zzOpacity, 1, 1e-3), "asleep: closed to the nib outline")
        // calm: no dots, no shine
        for s in S2CharState.allCases {
            let c = S2CharMotion.pose(s, calm: true, size: 160, t: 0.3, reduceMotion: false)
            check(!c.showDots && !c.showShine, "calm \(s) has no dots or shine")
        }
        // sizes: 18 to 32 drop dots and z z; 18 and 24 drop the shine; 18 thickens the slit
        check(S2CharSize.all == [18, 24, 32, 40, 48, 64, 96, 128, 160], "sizes")
        for s in S2CharSize.all {
            let p = S2CharMotion.pose(.asleep, calm: false, size: s, t: 1, reduceMotion: false)
            let i = S2CharMotion.pose(.idle, calm: false, size: s, t: 1, reduceMotion: false)
            check(i.showDots == (s > 32) && p.showZz == (s > 32) && i.showShine == (s > 24), "size \(s) drops")
        }
        check(S2CharSize.slitWidth(18) == 3 && S2CharSize.slitWidth(24) == 2, "slit width")
        // Reduce Motion: nothing moves at any time; working shows the ink full; still parts keep their still values
        for s in S2CharState.allCases {
            let p0 = S2CharMotion.pose(s, calm: false, size: 96, t: 0, reduceMotion: true)
            for t in [0.37, 1.1, 2.9, 7.3] { check(S2CharMotion.pose(s, calm: false, size: 96, t: t, reduceMotion: true) == p0, "\(s) still at \(t)") }
            check(p0.bodyScale == CGSize(width: 1, height: 1) && p0.bodyDY == 0 && p0.bodyDegrees == 0 && p0.eyeScaleY == 1, "\(s) body still")
        }
        check(S2CharMotion.pose(.working, calm: false, t: 0, reduceMotion: true).inkOffset == 0, "reduce motion: ink full")
        let rw = S2CharMotion.pose(.wrong, calm: false, size: 96, t: 0, reduceMotion: true)
        check(rw.pupil == CGPoint(x: 0, y: 4) && rw.dropOpacity == 1, "reduce motion: wrong keeps pupil low and the drop")
    }

    static func swell() {
        typealias S = S2Swell
        // the board: the swell runs from about 26 (flat) to about 70 (loud) inside a 72-high box
        check(S.depth(0) == 26 && S.depth(1) == 70 && S.depth(1) <= S.box && S.depth(-1) == 26 && S.depth(3) == 70, "depth 26...70 in 72")
        check(S.depth(0.25) < S.depth(0.5) && S.depth(0.5) < S.depth(0.75), "louder is deeper")
        // quiet is flat: every point of the edge sits at the corner's depth
        let f = S.edge(width: 680, depth: S.depth(0))
        check([f.rightEnd, f.c1, f.c2, f.low, f.c3, f.c4, f.leftStart].allSatisfy { $0.y == 26 }, "quiet: flat")
        // the board's paths: mini quiet (600 wide, corner 22, peak 0.55, depth 24) and big (680, 26, peak .5306, depth 56)
        let m = S.edge(width: 600, depth: 24, corner: 22, peak: 0.55)
        check(near(Double(m.c1.x), 503, 1) && near(Double(m.c2.x), 433, 1) && near(Double(m.low.x), 328, 1) && near(Double(m.c3.x), 199.5, 1)
              && near(Double(m.c4.x), 113.8, 1) && m.low.y == 24 && m.c1.y == 22, "mini quiet matches the board: \(m)")
        let b = S.edge(width: 680, depth: 56, peak: (359.2 - 26) / 628)
        check(near(Double(b.c1.x), 565.6, 2) && near(Double(b.c2.x), 483, 2) && near(Double(b.c3.x), 219.3, 2) && near(Double(b.c4.x), 126, 2)
              && b.rightEnd == CGPoint(x: 654, y: 26) && b.leftStart == CGPoint(x: 26, y: 26), "big matches the board: \(b)")
        // the record notch's small edge (329 wide, corner 12, depth 18, peak .5): the board's 273.2 / 232.3 / 104.2 / 59.7 within 6
        let r = S.edge(width: 329, depth: 18, corner: 12)
        check(near(Double(r.c1.x), 273.2, 6) && near(Double(r.c2.x), 232.3, 6) && near(Double(r.c3.x), 104.2, 6) && near(Double(r.c4.x), 59.7, 6), "record notch edge: \(r)")
        // centred: mirror image
        let c = S.edge(width: 680, depth: 50)
        check(near(Double(c.c1.x + c.c4.x), 680, 1e-9) && near(Double(c.c2.x + c.c3.x), 680, 1e-9) && c.low.x == 340, "centred swell is symmetric")
        // the path stays in the box under the body
        let box = S.path(width: 680, depth: S.depth(1), top: 100).boundingBoxOfPath
        check(box.minY >= 100 - 1e-9 && box.maxY <= 100 + S.box && box.minX >= 0 && box.maxX <= 680, "path inside its box: \(box)")
        // smoothing: fast up (63% of the way in 50 ms), slow down (63% in 250 ms), never past the target, clamped
        check(near(Double(S.smooth(0, toward: 1, dt: 0.05)), 1 - exp(-1), 1e-6), "attack 50 ms")
        check(near(Double(S.smooth(1, toward: 0, dt: 0.25)), exp(-1), 1e-6), "release 250 ms")
        let up = S.smooth(0.2, toward: 0.9, dt: 0.08) - 0.2, down = 0.9 - S.smooth(0.9, toward: 0.2, dt: 0.08)
        check(up > 2 * down, "up \(up) much quicker than down \(down) per level update")
        check(S.smooth(0.4, toward: 0.6, dt: 10) <= 0.6 && S.smooth(0.4, toward: 0.6, dt: 0) == 0.4 && S.smooth(0.5, toward: 7, dt: 1) <= 1, "bounded")
        // at the strip's level rate (one update every 0.08 s) a steady level is reached and held
        var v: CGFloat = 0
        for _ in 0..<20 { v = S.smooth(v, toward: 0.6, dt: 0.08) }
        check(near(Double(v), 0.6, 1e-3), "settles")
        // Reduce Motion: three still steps with slack, so a level near a line does not flicker
        check(S.step(0, level: 0.3) == 0 && S.step(0, level: 0.4) == 1 && S.step(0, level: 0.9) == 2, "steps up")
        check(S.step(1, level: 0.3) == 1 && S.step(1, level: 0.2) == 0 && S.step(2, level: 0.65) == 2 && S.step(2, level: 0.5) == 1, "steps down with slack")
        var s = 0, changes = 0
        for i in 0..<200 { let n = S.step(s, level: 0.35 + (i % 2 == 0 ? 0.04 : -0.04)); if n != s { changes += 1 }; s = n }
        check(changes <= 1, "no flicker near a line (\(changes) changes)")
        check(S.steps.map { S.depth($0) } == [26, 48, 70], "the three still depths")
        // review: anything not finite is quiet, never the loudest; the edge never crosses itself or carries NaN
        check(S.unit(.nan) == 0 && S.unit(.infinity) == 0 && S.unit(-.infinity) == 0 && S.unit(0.4) == 0.4, "unit")
        check(S.depth(.nan) == 26 && S.depth(.infinity) == 26, "NaN depth is flat")
        check(S.smooth(0.3, toward: .nan, dt: 0.08) < 0.3 && S.smooth(.nan, toward: 0.5, dt: 0.08) > 0, "NaN level eases to quiet")
        check(S.smooth(0.3, toward: 0.6, dt: .nan) == 0.3, "NaN time: no step")
        check(S.step(2, level: .nan) == 0 && S.step(0, level: .nan) == 0, "NaN step is quiet")
        func sane(_ e: S.Edge) -> Bool {
            let pts = [e.rightEnd, e.c1, e.c2, e.low, e.c3, e.c4, e.leftStart]
            let xs = [e.rightEnd.x, e.c1.x, e.c2.x, e.low.x, e.c3.x, e.c4.x, e.leftStart.x]
            return pts.allSatisfy { $0.x.isFinite && $0.y.isFinite } && zip(xs, xs.dropFirst()).allSatisfy { $0 >= $1 }
                && pts.allSatisfy { $0.x >= 0 && $0.x <= e.width } && e.low.y >= e.corner
        }
        for (w, d, c, p) in [(CGFloat(10), CGFloat(50), CGFloat(26), CGFloat(0.5)), (0, 70, 26, 0.5), (-5, 30, 26, 0.5), (.nan, 30, 26, 0.5),
                             (680, .nan, 26, 0.5), (680, 50, .nan, 0.5), (680, 50, 26, .nan), (680, .infinity, 26, 2), (40, 10, 26, -1)] {
            let e = S.edge(width: w, depth: d, corner: c, peak: p)
            check(sane(e), "edge sane for w \(w) d \(d) c \(c) p \(p): \(e)")
            let box = S.path(width: w, depth: d, corner: c, top: .nan, peak: p).boundingBoxOfPath
            check(box.minX.isFinite && box.maxY.isFinite && box.minY >= 0, "path finite for w \(w) d \(d): \(box)")
        }
        check(S.edge(width: 10, depth: 50, corner: 26).corner == 5, "a corner fits half the width")
        // the voice notch (8 December 2026): speech spread over the whole travel, a faster attack, a tighter bump
        check(S.speech(0) == 0 && S.speech(0.3) == 0 && S.speech(S.speechFrom) == 0 && S.speech(S.speechTo) == 1 && S.speech(1) == 1, "speech: the ends")
        check(near(Double(S.speech(0.6)), 0.5, 1e-6) && S.speech(0.45) < S.speech(0.6) && S.speech(0.6) < S.speech(0.75), "speech: the middle, louder is more")
        check(S.speech(.nan) == 0 && S.speech(-1) == 0 && S.speech(7) == 1, "speech: not finite or out of range")
        // a normal voice (0.45 ... 0.9 of the meter) now uses most of the travel; before it was a third of it
        let span = S.speech(0.9) - S.speech(0.45), before = 0.9 - 0.45
        check(span >= 0.79 && span > 1.5 * before, "speech: a normal voice spans \(span), before \(before)")
        check(near(Double(S.smooth(0, toward: 1, dt: 0.03, attack: S.speakAttack)), 1 - exp(-1), 1e-6), "the voice notch's attack: 30 ms")
        check(S.smooth(0, toward: 1, dt: 0.033, attack: S.speakAttack) > S.smooth(0, toward: 1, dt: 0.033), "faster than the board's")
        check(near(Double(S.smooth(1, toward: 0, dt: 0.25, attack: S.speakAttack)), exp(-1), 1e-6), "release unchanged")
        check(S.smooth(0.2, toward: 0.6, dt: 0.03, attack: .nan) == S.smooth(0.2, toward: 0.6, dt: 0.03), "a bad attack is the board's")
        check(S.speakEvery <= 1.0 / 30 + 1e-9 && S.speakEvery >= 1.0 / 60, "at most 30 frames a second")
        // the tight bump: the same lowest point, its sides start nearer the centre (narrower), still smooth and sane
        let wide = S.edge(width: 275, depth: 18, corner: 3), tight = S.edge(width: 275, depth: 18, corner: 3, near: S.tightNear, far: S.tightFar)
        check(tight.low == wide.low && tight.c1.x < wide.c1.x && tight.c4.x > wide.c4.x && tight.c2.x < wide.c2.x, "tight: narrower under the centre")
        check(tight.c2.y == tight.low.y && tight.c3.y == tight.low.y && sane(tight), "tight: one smooth curve")
        check(sane(S.edge(width: 275, depth: 18, corner: 3, near: 0.9, far: 0.2)) && sane(S.edge(width: 275, depth: 18, corner: 3, near: .nan, far: 0.5)), "controls clamped")
        let tb = S.path(width: 275, depth: 18, corner: 3, top: 56, near: S.tightNear, far: S.tightFar).boundingBoxOfPath
        check(tb.minY >= 56 - 1e-9 && tb.maxY <= 56 + 18 + 1e-9 && tb.maxX <= 275, "tight path in its room: \(tb)")
        // the character's size follows the voice: 1 when quiet, 1.12 at the loudest, never past it; Reduce Motion still
        typealias M = S2CharMotion
        check(M.voiceScale(0) == 1 && near(Double(M.voiceScale(1)), 1.12, 1e-9) && M.voiceScale(5) == M.voiceScale(1) && M.voiceScale(.nan) == 1, "voice scale")
        for t in [0.0, 0.9, 1.7, 3.1] {
            let p = M.pose(.listening, calm: true, size: 22, t: t, reduceMotion: false, voice: 0.5)
            check(near(Double(p.bodyScale.width), 1.06, 1e-9) && p.bodyScale.width == p.bodyScale.height, "voice 0.5 at \(t): 1.06, not the loop")
            check(M.pose(.listening, calm: true, size: 22, t: t, reduceMotion: true, voice: 1).bodyScale == CGSize(width: 1, height: 1), "reduce motion: still")
        }
        let lk = M.pose(.listening, calm: true, size: 22, t: 1.7, reduceMotion: false, voice: 0.3)
        check(lk.pupil == M.pose(.listening, calm: true, size: 22, t: 1.7, reduceMotion: false).pupil && lk.pupil != .zero, "the eye still looks around")
    }

    /// The per-theme table behind the kept Soft 2 colours: light and dark are separate keys, a switch back and forth
    /// returns each theme's own value, each value is made once.
    static func kept() {
        let k = S2Kept<String>()
        var made = 0
        func v(_ t: S2Token, _ d: Bool) -> String { k.value(t, dark: d) { made += 1; return (d ? t.css.dark : t.css.light) } }
        for t in S2Token.allCases where t.css.light != t.css.dark {
            check(v(t, false) == t.css.light && v(t, true) == t.css.dark, "\(t.rawValue): light then dark")
            check(v(t, false) == t.css.light && v(t, true) == t.css.dark && v(t, false) == t.css.light, "\(t.rawValue): after a switch back")
        }
        let first = made
        for t in S2Token.allCases { _ = v(t, true); _ = v(t, false) }
        let all = S2Token.allCases.count
        check(made == 2 * all, "each token and theme made once (\(made) of \(2 * all))")
        check(first <= made && k.count == 2 * all, "two keys per token")
        // the dark-first order too: a window drawn dark before the app ever drew light
        let k2 = S2Kept<String>()
        for t in S2Token.allCases where t.css.light != t.css.dark {
            check(k2.value(t, dark: true) { t.css.dark } == t.css.dark && k2.value(t, dark: false) { t.css.light } == t.css.light, "\(t.rawValue): dark first")
        }
    }
}
