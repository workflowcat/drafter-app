// Where each part of the voice strip goes (14 November 2026). Pure (Foundation and CoreGraphics only), so it builds
// alone in tests/strip_rules.swift. app/ComposerStrip.swift draws what this places; app/ClassicStrip.swift is the old
// one-row strip, restored as it was, and places itself.
//
// The user: "two places where typing happens at the same time", "when creating an input and sending it to the agent,
// it should be easily visible", "fix the notch". The composer, in the Soft 2 look (VSoft2Notch, 7 December 2026):
//   - a voice note is the big black notch (680 wide): flat top against the menu bar, straight sides. Its top row
//     beside the camera housing: left the character and the state word (Listening, Finishing, Draft ready, In the
//     field), right the time. Nothing readable behind the housing.
//   - under it the words, 26/36, 1 line growing to 4, then the older lines scroll up; then the foot: where the words
//     go ("into Notes") left, the keys as notch key caps right ("↩ insert", "⌥ stop").
//   - the bottom edge is the user's level: one smooth swell under the body (S2Swell in Soft2Rules.swift); the room
//     for the loudest swell is part of the strip's size so it never changes size while the user speaks.
//   - a recording, an offer or a message keep the small top row and a calm flat edge.
//   - no housing (an external display): a capsule at the top centre under the menu bar with the same content.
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
    /// Everything with letters in it.
    var readable: [CGRect] { [text, text2, state, count, foot, hints].compactMap { $0 } + labels }
    var bounds: CGRect { CGRect(origin: .zero, size: size) }
}

enum StripRules {
    static let gap: CGFloat = 10          // nothing readable comes closer to the housing's edge
    static let line: CGFloat = 36         // one line of words (Soft 2 live words, 26/36)
    static let maxLines = 4               // then the older lines scroll up
    static let row2: CGFloat = 26         // a row of buttons
    // Soft 2 (VSoft2Notch): the big notch for a voice note, the small top row for the rest
    static let noteWidth: CGFloat = 680, noteBand: CGFloat = 58, noteBandTop: CGFloat = 12, character: CGFloat = 48
    static let wordsPad: CGFloat = 36, footRow: CGFloat = 33   // a notch key cap: 30 and its 3 pt ledge
    static let wing: CGFloat = 172        // each side of the housing, a recording or a message
    static let floatWidth: CGFloat = 560
    static let offerWidth: CGFloat = 480

    /// How far the strip reaches under the menu bar (its black, the edge's corner included).
    static func below(_ l: StripLayout) -> CGFloat { (l.body + l.edge) - (l.hangs ? l.notch.height : 0) }

    /// `notch` 0: a screen without one. `bar`: the menu bar's height. `buttons`: the width of the buttons' row (0 = none).
    static func layout(_ m: StripMode, notch n: CGFloat, bar: CGFloat, screen: CGFloat = 1512, buttons bw: CGFloat = 0) -> StripLayout {
        let hangs = n > 0
        let note: Bool = { if case .take = m { return true }; return false }()
        let hb: CGFloat = note ? max(noteBand, bar) : hangs ? max(32, bar) : 32
        let mid = note ? (hangs ? noteBandTop + (hb - noteBandTop) / 2 : hb / 2) : hb / 2
        let want: CGFloat = {
            switch m {
            case .take: return hangs ? max(noteWidth, n + 2 * 200) : noteWidth
            case .offer: return max(offerWidth, 24 + 240 + 16 + bw + 16, hangs ? n + 2 * 140 : 0)
            default: return hangs ? 2 * wing + n : floatWidth
            }
        }()
        let w = min(want, screen - 40)
        let side = hangs ? (w - n) / 2 : 0
        // the band: left part (mark, state) and right part (time, level bars, a button)
        let leftEnd = hangs ? side - gap : w / 2 - 10
        let rightStart = hangs ? side + n + gap + 2 : w - 16 - 200
        var l = StripLayout(size: CGSize(width: w, height: hb), hangs: hangs, top: hangs ? 0 : bar + 6, centre: w / 2,
                            notch: hangs ? CGRect(x: side, y: 0, width: n, height: hb) : .zero, band: hb,
                            mark: CGRect(x: 18, y: mid - 8, width: 16, height: 16))
        let edge: CGFloat = hangs || note ? 26 : 0
        switch m {
        case .take(let lines, let level, let keys):
            // the big notch: the character and the state word, the time; the words; the foot ("into …", the keys)
            l.mark = CGRect(x: 18, y: mid - character / 2, width: character, height: character)
            l.state = CGRect(x: 74, y: mid - 12, width: leftEnd - 74, height: 24)
            let cx = hangs ? rightStart : w - 16 - 90
            l.count = CGRect(x: cx, y: mid - 12, width: w - 16 - cx, height: 24)
            let k = CGFloat(min(max(0, lines), maxLines))
            var y = hb
            if k > 0 {
                l.text = CGRect(x: wordsPad, y: hb + 8, width: w - 2 * wordsPad, height: k * line)
                y = hb + 8 + k * line + 4
            }
            let fy = y + 10
            if keys {   // the draft's keys as buttons, at the right end of the foot
                l.buttons = CGRect(x: w - 22 - bw, y: fy + (footRow - 3 - 26) / 2, width: bw, height: 26)
                l.foot = CGRect(x: wordsPad, y: fy, width: w - 22 - bw - 12 - wordsPad, height: footRow - 3)
            } else {
                let half = ((w - wordsPad - 22) * 0.42).rounded()
                l.foot = CGRect(x: wordsPad, y: fy, width: half, height: footRow - 3)
                l.hints = CGRect(x: wordsPad + half + 12, y: fy, width: w - 22 - (wordsPad + half + 12), height: footRow - 3)
            }
            l.body = fy + footRow + 6
            l.edge = edge
            // the bottom edge is the level: room for the loudest swell under the body, kept in every phase of a note so
            // the strip does not change size when the words stop
            if level { l.level = CGRect(x: 0, y: l.body, width: w, height: 72) }
            l.size.height = l.body + 72
        case .long(let call):
            l.mark = CGRect(x: 18, y: mid - 9, width: 18, height: 18)
            l.state = CGRect(x: 44, y: mid - 10, width: leftEnd - 44, height: 20)
            let lab: CGFloat = 30
            var x = rightStart
            for i in 0..<(call ? 2 : 1) {
                if call { l.labels.append(CGRect(x: x, y: mid - 8, width: i == 0 ? 22 : lab, height: 16)); x += i == 0 ? 24 : lab + 2 }
                l.levels.append(CGRect(x: x, y: mid - 2, width: 44, height: 4)); x += 44 + 14
            }
            l.text = CGRect(x: 24, y: hb + 6, width: w - 48, height: 26)
            let y2 = hb + 6 + 26 + 6
            l.buttons = CGRect(x: 20, y: y2, width: bw, height: row2)
            let t2 = 20 + bw + (bw > 0 ? 12 : 0)
            l.text2 = CGRect(x: t2, y: y2, width: w - 24 - t2, height: row2)
            l.body = y2 + row2 + 8
            l.edge = edge
            l.size.height = l.body + edge
        case .offer(let rows):
            // calm and flat: the kind beside its chip; the question and its line left, the buttons right
            l.mark = CGRect(x: 18, y: mid - 12, width: 24, height: 24)
            l.state = CGRect(x: 50, y: mid - 10, width: leftEnd - 50, height: 20)
            let block: CGFloat = rows >= 2 ? 26 + 2 + 18 : 26
            let tw = w - 24 - 16 - bw - 16
            l.text = CGRect(x: 24, y: hb + 8, width: tw, height: 26)
            if rows >= 2 { l.text2 = CGRect(x: 24, y: hb + 8 + 28, width: tw, height: 18) }
            l.buttons = CGRect(x: w - 16 - bw, y: hb + 8 + (block - 26) / 2, width: bw, height: 26)
            l.body = hb + 8 + max(block, 26) + 14
            l.countdown = CGRect(x: 24, y: l.body - 5, width: w - 48, height: 2)
            l.edge = edge
            l.size.height = l.body + edge
        case .message(let lines, let button, let inBand):
            let k = CGFloat(max(1, lines))
            let end = button ? w - 16 - bw - 12 : w - 24
            if !hangs {
                // a capsule: the message is its first row, beside the mark (no empty band)
                l.text = CGRect(x: 44, y: 6, width: end - 44, height: k * 20)
                l.size.height = max(32, k * 20 + 12)
                l.mark = CGRect(x: 18, y: (lines > 1 ? 8 : (l.size.height - 16) / 2), width: 16, height: 16)
                if button { l.buttons = CGRect(x: w - 16 - bw, y: (l.size.height - 26) / 2, width: bw, height: 26) }
                l.body = l.size.height
            } else if inBand {
                // one short line beside the mark, left of the housing; its button right of the housing
                l.text = CGRect(x: 44, y: mid - 10, width: leftEnd - 44, height: 20)
                if button { l.buttons = CGRect(x: max(rightStart, w - 16 - bw), y: (hb - 26) / 2, width: bw, height: 26) }
                l.body = hb
            } else {
                l.text = CGRect(x: 24, y: hb + 6, width: end - 24, height: k * 20)
                l.body = hb + 6 + k * 20 + 8
                if button { l.buttons = CGRect(x: w - 16 - bw, y: hb + 6 + 10 - 13, width: bw, height: 26) }
            }
            l.edge = edge
            l.size.height = l.body + edge
        }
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
        let below = l.readable.filter { $0.minY >= l.mark.minY }.map(\.minY).min() ?? lv.minY
        if m.maxY > below { m.size.height = max(0, below - m.minY) }
        return [lv.insetBy(dx: -2, dy: -2).intersection(CGRect(x: -2, y: l.body - 2, width: l.size.width + 4, height: l.size.height - l.body + 4)), m]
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
            var first = "… " + out[0]
            while measure(first) > room, first.count > 3 { first.removeLast() }
            out[0] = first
        }
        return out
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
        if case .take(let k, _, _) = m, k <= maxLines, let t = l.text, t.height < CGFloat(k) * line - 0.5 { bad.append("no room for \(k) lines") }
        if case .take(_, _, let keys) = m {
            if !keys && l.hints == nil { bad.append("a note without its keys") }
            for r in [l.foot, l.hints, l.buttons].compactMap({ $0 }) where r.maxY > l.body { bad.append("the foot below the body") }
            if let t = l.text, let f = l.foot, f.minY < t.maxY { bad.append("the foot over the words") }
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
