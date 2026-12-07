// Where each part of the voice strip goes (14 November 2026). Pure (Foundation and CoreGraphics only), so it builds
// alone in tests/strip_rules.swift. app/ComposerStrip.swift draws what this places; app/ClassicStrip.swift is the old
// one-row strip, restored as it was, and places itself.
//
// The user: "two places where typing happens at the same time", "when creating an input and sending it to the agent,
// it should be easily visible", "fix the notch". The composer, in the Soft 2 look (VSoft2Notch, 7 December 2026), made
// smaller the same day (the owner: "it's covering half the screen"; the words while speaking are a glance, he is "just
// checking that it exists"):
//   - while the user speaks: the housing's black with a narrow wing each side, the character (its eye looking around)
//     left and the time right; under it one small line, the newest words cut at the start; then the bottom edge, which
//     is the user's level: one smooth swell (S2Swell in Soft2Rules.swift), its room part of the size so it never
//     changes size while the user speaks. No state word, no "into", no keys.
//   - one width for the whole dictation (8 December 2026, the owner: "the sizes of all the notches are a little
//     different", "one with no jump"): listening, speaking, finishing, the draft, every receipt are the record notch's
//     width (the housing plus 46 a side, its panel; the black 1 pt in from each side, as the record notch). Finishing
//     and "In the field" are the speaking size, the state in its one line; a draft and the other receipts only grow
//     DOWNWARD under that line: small words like the speaking line, a draft's buttons under them.
//   - a recording, an offer or a message: main's (pre-Soft 2) footprint, the character and state left of the
//     housing, the keys right, the words in lines of 20 under it, a calm edge of 8 taken out of main's bottom room.
//   - no housing (an external display): a capsule at the top centre under the menu bar; a voice note keeps the
//     speaking capsule's width (one row: the character, the line, the time) and grows down the same way.
// Every rect counts from the strip's top-left corner, y down.
import Foundation
import CoreGraphics   // CGRect geometry only; no AppKit

/// Setting `stripStyle`. Old values ("two", "a", "b", "c" from the try-out round) and unknown ones read as composer.
enum StripStyle: String, CaseIterable {
    case classic, composer
    static func of(_ s: String?) -> StripStyle { StripStyle(rawValue: s ?? "") ?? .composer }
    var name: String { self == .classic ? "Classic" : "Composer" }
}

/// What the strip shows, for its size.
enum StripMode: Equatable {
    case take(lines: Int, level: Bool, buttons: Bool = false)   // a voice note: the band, 0-4 lines of words, a row of keys
    case long(call: Bool)                       // a long recording or a call: title, levels, a point, Stop
    case offer(rows: Int)                       // a question (1-2 rows) and its keys as buttons, with time running out
    case message(lines: Int, button: Bool, inBand: Bool = false)   // a receipt or a text, maybe with Undo; inBand: one
                                                                   // short line beside the mark, in the band itself
}

struct StripLayout {
    var size: CGSize
    var hangs: Bool                 // hangs from the top edge of the screen (with a housing) or floats (a capsule)
    var top: CGFloat                // from the top edge of the screen to the strip's top
    var centre: CGFloat             // x in the strip that sits at the screen's centre (under the camera)
    var notch: CGRect               // the camera housing in strip coordinates (empty without one)
    var band: CGFloat               // the first row's height (the band beside the housing)
    var mark: CGRect                // the state mark: the character in a voice note, a dot, chip or glyph otherwise
    var level: CGRect? = nil        // a note: the room under the body where the bottom edge swells with the level
    var levels: [CGRect] = []       // a recording: me, then them (each a bar; a label sits left of it)
    var labels: [CGRect] = []       // "me", "them"
    var text: CGRect? = nil         // the words, a title, a question or a message
    var text2: CGRect? = nil        // a second row: a point, the rest of a question
    var state: CGRect? = nil        // the state word
    var count: CGRect? = nil        // a note: the time, right of the housing
    var foot: CGRect? = nil         // a note: where the words go ("into Notes"), left in the foot
    var hints: CGRect? = nil        // the keys
    var buttons: CGRect? = nil
    var countdown: CGRect? = nil
    var body: CGFloat = 0           // the black body's bottom; the bottom edge hangs under it
    var edge: CGFloat = 0           // the bottom edge's corner (its sides drop this far); 0: none (a plain capsule)
    var loud: CGFloat = 0           // a note: the bottom edge at its deepest (the swell's room); else the edge
    var voice = false               // a voice note's layout: one width, the record notch's sides (no fillets)
    /// Everything with letters in it.
    var readable: [CGRect] { [text, text2, state, count, foot, hints].compactMap { $0 } + labels }
    var bounds: CGRect { CGRect(origin: .zero, size: size) }
}

enum StripRules {
    static let gap: CGFloat = 10          // nothing readable comes closer to the housing's edge
    static let maxLines = 4               // then the older lines scroll up
    static let row2: CGFloat = 26         // a row of buttons
    static let wing: CGFloat = 172        // each side of the housing, as before Soft 2 (a note's result, a recording, a message)
    static let floatWidth: CGFloat = 560
    static let offerWidth: CGFloat = 480
    // Made smaller (the owner, 7 December 2026: "it's covering half the screen"). While the user speaks the notch is a
    // glance, not a reader: the housing with a narrow wing each side (the character left, the time right), one small
    // line of the newest words under it, then the swell. A voice note keeps that width to the end (8 December 2026).
    /// A voice note's wing each side of the housing: the record notch's (NotchPlace.wing, checked in
    /// tests/notch_rules.swift), so the two notches are one width. The black sits 1 pt in from each side of the panel.
    static let voiceWing: CGFloat = 46, speakLine: CGFloat = 16, speakCharacter: CGFloat = 22
    static let speakFloat: CGFloat = 300, speakFloatRow: CGFloat = 30
    /// The swell while speaking: the record notch's corner of 3 at rest, 18 at the loudest (14 in a capsule, whose cap
    /// is 44 tall). The body hangs 18 under the band (1, the line, 1) so the swell has that room inside 36.
    static let speakCorner: CGFloat = 3, speakFloatCorner: CGFloat = 6, speakLoud: CGFloat = 18, speakFloatLoud: CGFloat = 14
    /// A note once the user stopped: lines of the speaking line's size; at most 3 of the newest words in the journal,
    /// a draft's whole text in 4; its buttons (the Soft 2 button, 29 with its ledge) under them.
    static let keptLines = 3, draftLines = 4, voiceButton: CGFloat = 29
    /// The rest: lines of 20 as before Soft 2, a 20 pt character, a calm edge of 8 taken out of main's bottom room.
    static let line: CGFloat = 20, character: CGFloat = 20, calm: CGFloat = 8

    /// How far the strip reaches under the menu bar (its black, the edge included; the loudest swell while speaking).
    static func below(_ l: StripLayout) -> CGFloat { drawn(l).height - (l.hangs ? l.notch.height : 0) }
    /// The black's size at its largest (the loudest swell while speaking), without the small top fillets.
    static func drawn(_ l: StripLayout) -> CGSize { CGSize(width: l.size.width, height: l.body + (l.level != nil ? l.loud : l.edge)) }
    /// A voice note's one width (its black): the housing plus the record notch's wing each side, less the 1 pt each
    /// side the black sits in from its panel; without a housing the speaking capsule.
    static func voiceWidth(notch n: CGFloat, screen: CGFloat = 1512) -> CGFloat {
        min(n > 0 ? n + 2 * voiceWing - 2 : speakFloat, screen - 40)
    }
    /// The width one line of a note's words has (lines are counted for it while the user speaks).
    static func wordsWidth(notch n: CGFloat, screen: CGFloat = 1512) -> CGFloat { voiceWidth(notch: n, screen: screen) - 24 }

    /// `notch` 0: a screen without one. `bar`: the menu bar's height. `buttons`: the width of the buttons' row (0 = none).
    static func layout(_ m: StripMode, notch n: CGFloat, bar: CGFloat, screen: CGFloat = 1512, buttons bw: CGFloat = 0) -> StripLayout {
        let hangs = n > 0
        if case .take(let k, let level, let keys) = m {
            return level ? speaking(notch: n, bar: bar, screen: screen) : after(lines: k, buttons: keys ? bw : nil, notch: n, bar: bar, screen: screen)
        }
        let hb: CGFloat = hangs ? max(28, bar) : 32
        let mid = hb / 2
        let want: CGFloat = {
            if case .offer = m { return max(offerWidth, 24 + 240 + 16 + bw + 16, hangs ? n + 2 * 140 : 0) }
            return hangs ? 2 * wing + n : floatWidth
        }()
        let w = min(want, screen - 40)
        let side = hangs ? (w - n) / 2 : 0
        // the band: left part (mark, state) and right part (level bars, keys, a button)
        let leftEnd = hangs ? side - gap : w / 2 - 10
        let rightStart = hangs ? side + n + gap + 2 : w - 16 - 200
        var l = StripLayout(size: CGSize(width: w, height: hb), hangs: hangs, top: hangs ? 0 : bar + 6, centre: w / 2,
                            notch: hangs ? CGRect(x: side, y: 0, width: n, height: hb) : .zero, band: hb,
                            mark: CGRect(x: 16, y: mid - 8, width: 16, height: 16))
        /// The black ends `calm` above main's bottom, its calm edge filling the rest: main's footprint exactly.
        func end(_ bottom: CGFloat, edge e: CGFloat = calm) { l.edge = e; l.body = bottom - e; l.size.height = bottom }
        switch m {
        case .take: break   // above
        case .long(let call):
            l.mark = CGRect(x: 18, y: mid - 9, width: 18, height: 18)
            l.state = CGRect(x: 44, y: mid - 10, width: leftEnd - 44, height: 20)
            let lab: CGFloat = 30
            var x = rightStart
            for i in 0..<(call ? 2 : 1) {
                if call { l.labels.append(CGRect(x: x, y: mid - 8, width: i == 0 ? 22 : lab, height: 16)); x += i == 0 ? 24 : lab + 2 }
                l.levels.append(CGRect(x: x, y: mid - 2, width: 44, height: 4)); x += 44 + 14
            }
            l.text = CGRect(x: 24, y: hb + 4, width: w - 48, height: 20)
            let y2 = hb + 4 + 20 + 4
            l.buttons = CGRect(x: 20, y: y2, width: bw, height: row2)
            let t2 = 20 + bw + (bw > 0 ? 12 : 0)
            l.text2 = CGRect(x: t2, y: y2, width: w - 24 - t2, height: row2)
            end(y2 + row2 + 12)
        case .offer(let rows):
            // calm and flat: the kind beside its chip; the question and its line left, the buttons right
            l.mark = CGRect(x: 16, y: mid - 10, width: 20, height: 20)
            l.state = CGRect(x: 44, y: mid - 10, width: leftEnd - 44, height: 20)
            let block: CGFloat = rows >= 2 ? 20 + 2 + 16 : 20
            let tw = w - 24 - 16 - bw - 16
            l.text = CGRect(x: 24, y: hb + 6, width: tw, height: 20)
            if rows >= 2 { l.text2 = CGRect(x: 24, y: hb + 6 + 22, width: tw, height: 16) }
            l.buttons = CGRect(x: w - 16 - bw, y: hb + 6 + (max(block, row2) - row2) / 2, width: bw, height: row2)
            end(hb + 6 + max(block, row2) + 14)
            l.countdown = CGRect(x: 24, y: l.body - 4, width: w - 48, height: 2)
        case .message(let lines, let button, let inBand):
            let k = CGFloat(max(1, lines))
            let end_ = button ? w - 16 - bw - 12 : w - 24
            if !hangs {
                // a capsule: the message is its first row, beside the mark (no empty band)
                l.text = CGRect(x: 44, y: 6, width: end_ - 44, height: k * 20)
                l.size.height = max(32, k * 20 + 12)
                l.mark = CGRect(x: 18, y: (lines > 1 ? 8 : (l.size.height - 16) / 2), width: 16, height: 16)
                if button { l.buttons = CGRect(x: w - 16 - bw, y: (l.size.height - 26) / 2, width: bw, height: 26) }
                l.body = l.size.height; l.edge = 0
            } else if inBand {
                // one short line beside the mark, left of the housing; its button right of the housing
                l.text = CGRect(x: 44, y: mid - 9, width: leftEnd - 44, height: 18)
                if button { l.buttons = CGRect(x: max(rightStart, w - 16 - bw), y: (hb - 26) / 2, width: bw, height: 26) }
                end(hb, edge: min(calm, max(2, hb - (mid + 9))))
            } else {
                l.text = CGRect(x: 24, y: hb + 6, width: end_ - 24, height: k * 20)
                if button { l.buttons = CGRect(x: w - 16 - bw, y: hb + 6 + 10 - 13, width: bw, height: 26) }
                end(hb + 6 + k * 20 + 12)
            }
        }
        return l
    }

    /// While the user speaks: with a housing, the housing and a narrow wing each side (the character left, the time
    /// right), one small line of the newest words under it, then the swell; without one, a single row (the character,
    /// the line, the time) with the swell under it. No state word, no "into", no keys: the character says it listens.
    static func speaking(notch n: CGFloat, bar: CGFloat, screen: CGFloat) -> StripLayout {
        let hangs = n > 0
        let w = voiceWidth(notch: n, screen: screen)
        if hangs {
            let side = (w - n) / 2, hb = bar, mid = hb / 2
            var l = StripLayout(size: .zero, hangs: true, top: 0, centre: w / 2, notch: CGRect(x: side, y: 0, width: n, height: hb), band: hb,
                                mark: CGRect(x: ((side - speakCharacter) / 2).rounded(), y: mid - speakCharacter / 2, width: speakCharacter, height: speakCharacter))
            // the time centred in the right wing (as the record notch's), 4 pt clear of the housing
            let cx = side + n + 4
            l.count = CGRect(x: cx, y: mid - 8, width: max(1, w - 4 - cx), height: 16)
            l.text = CGRect(x: 12, y: hb + 1, width: w - 24, height: speakLine)
            l.body = hb + 1 + speakLine + 1
            l.edge = speakCorner; l.loud = speakLoud; l.voice = true
            l.level = CGRect(x: 0, y: l.body, width: w, height: l.loud)
            l.size = CGSize(width: w, height: l.body + l.loud)
            return l
        }
        let hb = speakFloatRow, mid = hb / 2
        var l = StripLayout(size: .zero, hangs: false, top: bar + 6, centre: w / 2, notch: .zero, band: hb,
                            mark: CGRect(x: 8, y: mid - speakCharacter / 2, width: speakCharacter, height: speakCharacter))
        l.count = CGRect(x: w - 44, y: mid - 8, width: 36, height: 16)
        l.text = CGRect(x: 38, y: mid - speakLine / 2, width: w - 44 - 6 - 38, height: speakLine)
        l.body = hb
        l.edge = speakFloatCorner; l.loud = speakFloatLoud; l.voice = true
        l.level = CGRect(x: 0, y: l.body, width: w, height: l.loud)
        l.size = CGSize(width: w, height: l.body + l.loud)
        return l
    }

    /// A note once the user stopped (a draft, in the journal, on the clipboard): the speaking notch, its width and its
    /// top unchanged; its one line says the state (the view puts a key hint, or where a draft goes, at its right when
    /// they fit); `lines` small lines of words under it, then a draft's buttons at the right; then a calm edge. With no
    /// words and no buttons it is the speaking notch at rest. It only ever grows downward.
    static func after(lines k0: Int, buttons bw: CGFloat?, notch n: CGFloat, bar: CGFloat, screen: CGFloat = 1512) -> StripLayout {
        var l = speaking(notch: n, bar: bar, screen: screen)
        let w = l.size.width, rest = l.body
        l.level = nil
        l.state = l.text; l.text = nil
        var y = l.hangs ? l.state!.maxY : l.band
        let k = CGFloat(min(max(0, k0), maxLines))
        if k > 0 { l.text = CGRect(x: 12, y: y + 2, width: w - 24, height: k * speakLine); y += 2 + k * speakLine }
        if let bw {
            l.buttons = CGRect(x: w - 12 - bw, y: y + 4, width: bw, height: voiceButton)
            y += 4 + voiceButton
        }
        l.body = k > 0 || bw != nil ? y + (bw != nil ? 5 : 4) : rest
        l.loud = l.edge
        l.size = CGSize(width: w, height: l.body + l.edge)
        return l
    }

    // MARK: what a level update redraws

    /// Room round the character for its calm listening swell (scale 1.06: 1.5 pt at 48) and the done hop (3.4 pt).
    static let markRoom: CGFloat = 4
    /// What one level update redraws (strip coordinates): the swell's room under the body and the character with its
    /// room, cut off above anything with letters so the words are never rewrapped on a level update (review,
    /// 7 December 2026). Empty when the note shows no level.
    static func levelDirty(_ l: StripLayout) -> [CGRect] {
        guard let lv = l.level else { return [] }
        var m = l.mark.insetBy(dx: -markRoom, dy: -markRoom)
        m.origin.y = max(0, m.minY); m.size.height = l.mark.maxY + markRoom - m.minY
        let below = l.readable.filter { $0.minY >= l.mark.minY && $0.maxX > m.minX && $0.minX < m.maxX }.map(\.minY).min() ?? lv.minY
        if m.maxY > below { m.size.height = max(0, below - m.minY) }
        return [lv.insetBy(dx: -2, dy: -2).intersection(CGRect(x: -2, y: l.body - 1, width: l.size.width + 4, height: l.size.height - l.body + 3)), m]
    }

    // MARK: the words

    /// The lines of the words to show: wrapped to `room`, at most `maxLines`, the newest last. When older lines were
    /// left out the first shown line starts with "… ". `measure` gives a text's width.
    static func lines(_ text: String, room: CGFloat, max k: Int = maxLines, measure: (String) -> CGFloat) -> [String] {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
        if t.isEmpty { return [] }
        var out: [String] = [], cur = ""
        for w in t.split(separator: " ", omittingEmptySubsequences: true).map(String.init) {
            let next = cur.isEmpty ? w : cur + " " + w
            if cur.isEmpty || measure(next) <= room { cur = next } else { out.append(cur); cur = w }
            // a single word wider than the room: cut from its start (the newest letters stay)
            while measure(cur) > room, cur.count > 1 { cur.removeFirst() }
        }
        if !cur.isEmpty { out.append(cur) }
        if out.count > k {
            out = Array(out.suffix(k))
            // the first shown line loses its oldest words for the "… " (never its end: it runs on into the next line)
            var first = "… " + out[0]
            while measure(first) > room, let sp = first.dropFirst(2).firstIndex(of: " ") { first = "… " + first[first.index(after: sp)...] }
            while measure(first) > room, first.count > 3 { first.removeLast() }
            out[0] = first
        }
        return out
    }

    /// While the user speaks: the newest words that fit one line of `room`, cut at the start ("… " leads when older
    /// words were left out). Fewer words, never a bigger notch. A single word wider than the room keeps its newest letters.
    static func tail(_ text: String, room: CGFloat, measure: (String) -> CGFloat) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
        if t.isEmpty || measure(t) <= room { return t }
        var words = t.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        var out = ""
        while let w = words.popLast() {
            let next = out.isEmpty ? w : w + " " + out
            if measure("… " + next) > room { break }
            out = next
        }
        if out.isEmpty {   // one long word: its newest letters
            out = String(t.split(separator: " ").last ?? Substring(t))
            while out.count > 1, measure("… " + out) > room { out.removeFirst() }
        }
        return "… " + out
    }

    /// Where the newest `k` words start (a character offset): partial words may be one step quieter than these.
    static func newestFrom(_ shown: String, words k: Int = 3) -> Int {
        var seen = 0, i = shown.count
        let chars = Array(shown)
        while i > 0 {
            while i > 0, chars[i - 1] == " " { i -= 1 }
            if i == 0 { break }
            while i > 0, chars[i - 1] != " " { i -= 1 }
            seen += 1
            if seen == k { break }
        }
        if seen < k { return 0 }
        return i
    }

    // MARK: checks (the test and the preview run these)

    /// What is wrong with a layout; empty when nothing.
    static func problems(_ l: StripLayout, _ m: StripMode) -> [String] {
        var bad: [String] = []
        let b = l.bounds.insetBy(dx: -0.5, dy: -0.5)
        func inside(_ r: CGRect?, _ what: String) { if let r, r.width > 0, !b.contains(r) { bad.append("\(what) outside the strip") } }
        func apart(_ a: CGRect?, _ c: CGRect?, _ what: String) {
            if let a, let c, a.width > 0, c.width > 0, a.intersects(c) { bad.append(what) }
        }
        for (i, r) in l.readable.enumerated() { inside(r, "readable \(i)") }
        inside(l.level, "level"); inside(l.buttons, "buttons"); inside(l.mark, "mark")
        for (i, r) in l.levels.enumerated() { inside(r, "level row \(i)") }
        for r in l.readable where r.width < 1 { bad.append("a readable part has no room") }
        if l.notch.width > 0 {
            for r in l.readable + [l.mark] + l.levels + [l.level, l.buttons].compactMap({ $0 }) where r.intersects(l.notch) {
                bad.append("something behind the housing at \(Int(r.minX)),\(Int(r.minY))")
            }
            // the words sit below the band, never beside the housing
            if case .message(_, _, true) = m {} else {
                for r in [l.text, l.text2].compactMap({ $0 }) where r.minY < l.band - 0.5 { bad.append("words in the band") }
            }
        }
        for lv in [l.level].compactMap({ $0 }) + l.levels {
            for r in l.readable { apart(lv, r, "level over text") }
            apart(lv, l.buttons, "level over a button")
        }
        for r in [l.text, l.text2, l.state, l.hints] { apart(r, l.buttons, "a button over text") }
        apart(l.state, l.hints, "state over the keys"); apart(l.foot, l.hints, "where it goes over the keys"); apart(l.state, l.count, "state over the time")
        apart(l.mark, l.text, "mark over the words"); apart(l.mark, l.state, "mark over the state")
        if case .take(let k, false, _) = m, k <= maxLines, let t = l.text, t.height < CGFloat(k) * speakLine - 0.5 { bad.append("no room for \(k) lines") }
        if case .take(_, true, _) = m, let t = l.text, t.height < speakLine - 0.5 { bad.append("no room for the line") }
        if case .take(_, let level, let keys) = m {
            if !level && l.state == nil { bad.append("a note without its state line") }
            if keys && l.buttons == nil { bad.append("a draft without its buttons") }
            if !l.voice { bad.append("a note not in the voice notch") }
            for r in [l.foot, l.hints, l.buttons].compactMap({ $0 }) where r.maxY > l.body { bad.append("the foot below the body") }
            if let t = l.text, let f = l.foot, f.minY < t.maxY { bad.append("the foot over the words") }
            if let t = l.text, let b = l.buttons, b.minY < t.maxY { bad.append("the buttons over the words") }
        }
        if let lv = l.level, lv.minY < l.body - 0.5 { bad.append("the swell inside the body") }
        for r in l.readable where r.maxY > l.body + 0.5 { bad.append("letters below the body at \(Int(r.minX)),\(Int(r.minY))") }
        return bad
    }

    /// Keys written one way in the strip and in Help (14 November 2026, the lead: "⇧ right ⌥" was hard to read): the
    /// words where there is room, the glyphs only where the row is tight (then the tooltip gives the words).
    enum Key: CaseIterable { case rightOption, shiftRightOption, doubleRightOption, ret, esc, tab, ctrlOptR }
    static func key(_ k: Key, tight: Bool = false) -> String {
        switch k {
        case .rightOption: return tight ? "⌥" : "Right Option"
        case .shiftRightOption: return tight ? "⇧⌥" : "⇧ Right Option"
        case .ret: return tight ? "↩" : "Return"
        case .esc: return "Esc"
        case .tab: return tight ? "⇥" : "Tab"
        case .doubleRightOption: return tight ? "⌥⌥" : "Right Option twice"
        case .ctrlOptR: return "⌃⌥R"
        }
    }
    /// The key that puts the last take in again (keys round two): the double tap while `againTap` is on, else the user's
    /// `againKey` chord, else none (the hint then says nothing about it).
    static func againKey(tap: Bool, chord: String, tight: Bool = true) -> String? {
        if tap { return key(.doubleRightOption, tight: tight) }
        let c = chord.trimmingCharacters(in: .whitespaces)
        return c.isEmpty ? nil : c
    }

    /// The theme's colour jobs the composer draws letters with (contrast-checked on black in tests). The words are
    /// ink; partial words one step quieter (muted), never fainter.
    static let textJobs = ["ink", "muted", "warn", "mint"]   // words on the strip (never the faint grey: too dim on black); warn: "No text field in …" on a draft; mint: "In the field" while the user still speaks
}
