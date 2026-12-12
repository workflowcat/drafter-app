// Soft 2's unhappy states (hand-over step 18, board S2Unhappy): the empty page, the line that says something did not
// work, and the character beside it. Shown only: no button, no key, no click area in here; a page keeps its own. The
// character is full on empty pages and calm beside an error, and always one still drawing (no clock). Which message is
// an error is UnhappyRules'. Every one of them with made-up words: PREVIEW_ONLY=unhappy (app/PreviewUnhappy.swift).
import AppKit
import SwiftUI

/// The character standing still in an unhappy state: full on an empty page, `calm` beside an error.
struct S2UnhappyMark: View {
    var state: S2CharState = .wrong
    var size: CGFloat = UnhappyRules.markSize
    var calm = true
    var body: some View { S2Character(state: state, size: size, calm: calm, time: UnhappyRules.moment(state)) }
}

/// An empty page or list: the full character, what is empty, and one line when the page has one.
struct S2Empty: View {
    let title: String
    var line = ""
    /// asleep: nothing here yet. idle: nothing found, it looks around. done: nothing left to do.
    var state: S2CharState = .asleep
    var size: CGFloat = UnhappyRules.pageSize
    var top: CGFloat = 80
    var body: some View {
        VStack(spacing: 6) {
            S2UnhappyMark(state: state, size: size, calm: false).padding(.bottom, 6)
            Text(title).font(.system(size: size >= UnhappyRules.pageSize ? 17 : 14, weight: .bold, design: .rounded)).foregroundStyle(S2Ink.ink)
                .multilineTextAlignment(.center)
            if !line.isEmpty {
                Text(line).font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(S2Ink.g1).multilineTextAlignment(.center)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity).padding(.top, top)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}

/// A short message on a page ("Saved", "Not saved: …"): when it says something did not work, the calm character stands
/// before it. The font and colour are the caller's; the mark takes no more height than the words' own line.
struct S2Notice: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        HStack(spacing: 6) {
            if UnhappyRules.tone(text) == .wrong { S2UnhappyMark().padding(.vertical, -5) }
            Text(text)
        }
    }
}

/// A list's own line while it loads, when it is empty (the character looks around) and when it did not load.
struct S2ListStatus: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        if UnhappyRules.tone(text) == .nothing { S2Empty(title: text, state: .idle, size: UnhappyRules.foundSize, top: 24) }
        else { S2Notice(text) }
    }
}

/// The small light before a page's state: the colour when all is well, the calm character when something needs a hand.
struct S2StateLight: View {
    let ok: Bool
    var color: Color = S2Ink.ok
    var side: CGFloat = 7
    var mark: CGFloat = UnhappyRules.markSize
    var body: some View {
        if ok { Circle().fill(color).frame(width: side, height: side) }
        else { S2UnhappyMark(size: mark).padding(.vertical, -5) }
    }
}

/// The same character for the AppKit-drawn surfaces (the notch, the picker), in a flipped view.
enum S2UnhappyDraw {
    static func mark(_ state: S2CharState = .wrong, in r: NSRect, calm: Bool = true) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        let pose = S2CharMotion.pose(state, calm: calm, size: r.width, t: UnhappyRules.moment(state), reduceMotion: false)
        S2CharCG.draw(cg, in: r, pose: pose, size: r.width, colors: S2CharCG.colors(dark: S2Draw.dark))
    }
}
