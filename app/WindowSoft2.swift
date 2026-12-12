// The main window's Soft 2 parts (hand-over step 15): the sidebar's places, the page's panes, labels, fields and
// pills. Each keeps the frame of the part it replaces on a page (PageChrome.swift), so no control takes clicks over a
// larger area than main's: ledges are drawn under the face without taking room or clicks. Numbers:
// app/WindowLookRules.swift. The shell itself: app/Window.swift and app/WindowRail.swift.
import AppKit
import SwiftUI

// MARK: the sidebar's places

/// One place in the sidebar: a round glyph well, the word and its key cap; the page you are on on the flat
/// selection pill (`.s2-sel-flat`, never an outline) with its chip solid. It takes clicks over its whole drawn row
/// (`WindowLookRules.placeHit`, the named exception for page navigation).
struct S2PlaceRow: View {
    let place: WindowRail.Place
    let on: Bool
    let action: () -> Void
    @State private var hover = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme), lift: S2Lift? = on ? .flat : nil
        HStack(spacing: 10) {
            Image(systemName: place.symbol)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(p[on ? .onSolid : .g1])
                .frame(width: S2Space.chip, height: S2Space.chip)
                .background(Circle().fill(p[on ? .solid : hover ? .line : .well]))
            HStack(spacing: 0) {
            Text(place.word).font(.system(size: 15.5, weight: on ? .bold : .medium, design: .rounded))
                .foregroundStyle(p[.ink]).lineLimit(1)
            Spacer(minLength: 6)
            if WindowLookRules.showsKey(place.word), !place.key.isEmpty {
                Text(place.key).font(.system(size: 11.5, weight: .bold, design: .rounded)).foregroundStyle(p[.kcFg])
                    .padding(.horizontal, 6).frame(minWidth: 22, minHeight: 22)
                    .background {
                        RoundedRectangle(cornerRadius: S2Radius.keyCap, style: .continuous).fill(p[.kcLedge]).offset(y: 2)
                        RoundedRectangle(cornerRadius: S2Radius.keyCap, style: .continuous).fill(p[.kcBg])
                    }
                    .accessibilityHidden(true)
            }
            }
        }
        .padding(.leading, 7).padding(.trailing, 10)
        .frame(height: WindowLookRules.rowH)
        .background {
            if let l = lift {
                Capsule(style: .continuous).fill(p[l.ledge.color]).offset(y: l.ledge.rest)
                Capsule(style: .continuous).fill(p[.selT])
            }
        }
        .scaleEffect(lift?.scale ?? 1)
        .zIndex(on ? 1 : 0)
        // no spring on the pill: a page switch animated it for about a second and laid the whole window out
        // thousands of times (PREVIEW_ONLY=idle); the sidebar is a working surface, so the pill moves at once
        .overlay(alignment: .leading) {
            // the click area: the whole drawn row at main's 42 high (page navigation, the named exception)
            GeometryReader { g in
                let hit = WindowLookRules.placeHit(row: g.size)
                Button(action: action) { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .frame(width: hit.width, height: hit.height)
                    .offset(x: hit.minX, y: hit.minY)
                    .onHover { hover = $0 }
                    .help(place.key.isEmpty ? place.word : "\(place.word) (\(place.key))")
                    .accessibilityLabel(place.word)
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

/// One place on the compact rail (a narrow window): main's 54 x 42 button, symbol over the short word, in Soft 2
/// colours; the page you are on on the selection tint.
struct S2RailButton: View {
    let place: WindowRail.Place
    let on: Bool
    let action: () -> Void
    @State private var hover = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: place.symbol).font(.system(size: 14, weight: on ? .bold : .medium, design: .rounded))
                Text(place.short).font(.system(size: 10, weight: on ? .bold : .medium, design: .rounded)).lineLimit(1)
                    .minimumScaleFactor(0.75)   // "Recordings" fits main's 54 wide button; the shorter words are unchanged
            }
            .foregroundStyle(p[on || hover ? .ink : .g2])
            .frame(width: WindowLookRules.mainPlace.width, height: WindowLookRules.mainPlace.height)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p[.selS]).offset(y: 3)
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p[.selT])
                } else if hover { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p[.well]) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(place.key.isEmpty ? place.word : "\(place.word) (\(place.key))")
        .accessibilityLabel(place.word)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// The window's three lights as the preview draws them (a borderless window has none), where the real ones are
/// moved to (`WindowLookRules.lights`), in the board's colours.
struct S2PreviewLights: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        let at = WindowLookRules.lightFrames(mac: WindowLookRules.macLights, titlebarH: 32, sidebar: true, fullScreen: false).map(\.origin)
        ZStack(alignment: .topLeading) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(p[[S2Token.winRed, .winYellow, .winGreen][i]])
                    .frame(width: WindowLookRules.lightSide, height: WindowLookRules.lightSide)
                    .offset(x: at[i].x, y: at[i].y)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Keeps the real window's three lights where `WindowLookRules.lightFrames` says: inside the sidebar beside it, where
/// AppKit put them in full screen and beside the compact rail. AppKit lays the title bar out again on its own (resize,
/// key and main changes, full screen, title-bar changes), so the placer watches for each and places them again. A
/// frame it did not set itself is AppKit's new choice: it is kept as the base the shift is taken from.
///
/// AppKit calls relied on: `NSWindow.standardWindowButton(_:)`, the button's `superview` (the title-bar view) and its
/// `frame`, `NSView.setFrameOrigin(_:)`, `postsFrameChangedNotifications` with `NSView.frameDidChangeNotification` on
/// each button and the title-bar view, `NSWindow.styleMask.contains(.fullScreen)`, and the window notifications
/// didResize, didBecomeKey, didResignKey, didBecomeMain, didResignMain, willEnterFullScreen, didEnterFullScreen,
/// willExitFullScreen, didExitFullScreen.
final class WindowLightsPlacer {
    private weak var window: NSWindow?
    private var sidebar: () -> Bool
    private var watch: [NSObjectProtocol] = []
    /// AppKit's own frames (window top left), the base the shift is taken from.
    private(set) var mac: [CGRect] = []
    /// What the placer set last; a frame that differs came from AppKit.
    private var placed: [CGRect] = []
    private var inFullScreen = false
    private static let kinds: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]

    init(_ w: NSWindow, sidebar: @escaping () -> Bool) {
        window = w; self.sidebar = sidebar
        let nc = NotificationCenter.default
        let again: [NSNotification.Name] = [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
                                           NSWindow.didBecomeMainNotification, NSWindow.didResignMainNotification,
                                           NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification]
        for n in again { watch.append(nc.addObserver(forName: n, object: w, queue: .main) { [weak self] _ in self?.soon() }) }
        // into full screen: AppKit's own places back first, then hands off; out of it: placed again on exit
        watch.append(nc.addObserver(forName: NSWindow.willEnterFullScreenNotification, object: w, queue: .main) { [weak self] _ in
            self?.inFullScreen = true; self?.restore() })
        watch.append(nc.addObserver(forName: NSWindow.willExitFullScreenNotification, object: w, queue: .main) { [weak self] _ in
            self?.inFullScreen = false })
        var views: [NSView] = buttons()
        if let bar = views.first?.superview { views.append(bar) }
        for v in views {
            v.postsFrameChangedNotifications = true
            watch.append(nc.addObserver(forName: NSView.frameDidChangeNotification, object: v, queue: nil) { [weak self] _ in self?.soon() })
        }
        place()
    }
    deinit { watch.forEach { NotificationCenter.default.removeObserver($0) } }

    private func buttons() -> [NSView] { Self.kinds.compactMap { window?.standardWindowButton($0) } }

    /// Places them on the next turn of the run loop, once: AppKit moves the three one by one inside its own layout, and
    /// moving them in the middle of that would take a half-done layout as AppKit's choice.
    private var pending = false
    private func soon() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.async { [weak self] in self?.pending = false; self?.place() }
    }

    /// The lights where the rules say, for the window as it is now.
    func place() {
        guard let w = window else { return }
        let bs = buttons()
        guard bs.count == 3, let bar = bs[0].superview else { return }
        let barH = bar.frame.height
        let now = bs.map { WindowLookRules.topLeft($0.frame, barH: barH) }
        // a light the placer did not put where it is was put there by AppKit: that one is AppKit's new choice
        if mac.count != 3 { mac = now }
        else { for i in 0..<3 where placed.count != 3 || now[i] != placed[i] { mac[i] = now[i] } }
        let full = inFullScreen || w.styleMask.contains(.fullScreen)
        if full { placed = []; return }   // full screen: AppKit's, untouched
        let to = WindowLookRules.lightFrames(mac: mac, titlebarH: barH, sidebar: sidebar(), fullScreen: false)
        placed = to
        for (b, f) in zip(bs, to) {
            let origin = WindowLookRules.appKit(f, barH: barH).origin
            if b.frame.origin != origin { b.setFrameOrigin(origin) }
        }
    }
    /// AppKit's own places back (before full screen).
    private func restore() {
        let bs = buttons()
        guard bs.count == 3, mac.count == 3, let bar = bs[0].superview else { return }
        placed = []
        for (b, f) in zip(bs, mac) { b.setFrameOrigin(WindowLookRules.appKit(f, barH: bar.frame.height).origin) }
    }
}

// MARK: the page's parts

/// A page's pane (`.s2w-pane`): `--host`, radius 26, no border; it replaces PageCard on a Soft 2 page.
struct S2PagePane<Content: View>: View {
    var padding: CGFloat = 18
    let content: Content
    @Environment(\.colorScheme) private var scheme
    init(padding: CGFloat = 18, @ViewBuilder content: () -> Content) { self.padding = padding; self.content = content() }
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: S2Radius.pane, style: .continuous).fill(S2Palette(scheme)[.host]))
    }
}

/// A pane's head (`.s2-label`): its title in the uppercase label type, and a count when given.
struct S2PageLabel: View {
    let title: String
    var count: Int? = nil
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        HStack(spacing: 8) {
            Text(title).s2Type(.label).foregroundStyle(p[.g2])
            if let count {
                Text("\(count)").font(.system(size: 12, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(p[.g1])
                    .padding(.horizontal, 7).frame(height: 19).background(Capsule().fill(p[.well]))
                    .accessibilityLabel("\(count) items")
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// A field on a page: main's 30 pt PageField as a well pill; while typing in it, the paper face on a small ledge
/// (drawn under it, no outline, no ring, no room taken).
struct S2PageField: View {
    let placeholder: String
    @Binding var text: String
    var mono = false
    var focus: FocusState<Bool>.Binding? = nil
    var onSubmit: (() -> Void)? = nil
    @FocusState private var localFocus: Bool
    @Environment(\.colorScheme) private var scheme
    private var isFocused: Bool { focus?.wrappedValue ?? localFocus }
    private var focusBinding: FocusState<Bool>.Binding { focus ?? $localFocus }
    var body: some View {
        let p = S2Palette(scheme)
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(mono ? .system(size: 13, weight: .semibold, design: .monospaced) : .system(size: 14, weight: .medium, design: .rounded))
            .foregroundStyle(p[.ink])
            .focused(focusBinding)
            .onSubmit { onSubmit?() }
            .padding(.horizontal, 12)
            .frame(height: WindowLookRules.mainFieldH)
            .background {
                if isFocused { Capsule(style: .continuous).fill(p[.selS]).offset(y: 2) }
                Capsule(style: .continuous).fill(p[isFocused ? .paper : .well])
            }
            .contentShape(Capsule())
            .onTapGesture { focusBinding.wrappedValue = true }
    }
}

/// A pill button on a page: main's PagePillButton frame (28 high, 11 a side, 12 pt words), as a Soft 2 pill: the
/// well, or solid ink for the page's one strong action, on a 2 pt ledge drawn under it.
struct S2PagePill: View {
    let title: String
    var glyph: String? = nil
    var primary = false
    var enabled = true
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) { EmptyView() }
            .buttonStyle(Face(title: title, glyph: glyph, primary: primary, enabled: enabled, hover: hover))
            .disabled(!enabled)
            .onHover { hover = $0 }
            .fixedSize()   // never cut to "…" when a Soft 2 page head (the larger title) leaves the bar less room; its size is main's
    }
    struct Face: ButtonStyle {
        let title: String, glyph: String?, primary: Bool, enabled: Bool, hover: Bool
        func makeBody(configuration: Configuration) -> some View { PillFace(face: self, pressed: configuration.isPressed) }
    }
    struct PillFace: View {
        let face: Face, pressed: Bool
        @Environment(\.colorScheme) private var scheme
        var body: some View {
            let p = S2Palette(scheme)
            let fill: S2Token = !face.enabled ? .well : face.primary ? .solid : face.hover ? .line : .well
            let ledge: S2Token = face.primary && face.enabled ? .solidLedge : .depth
            HStack(spacing: 5) {
                if let g = face.glyph { Glyph(g, size: 12) }
                Text(face.title).font(NativeFont.text(12, .medium))   // main's words: the rounded face made pills 1-2 pt narrower, bold 1-2 pt wider
            }
            .foregroundStyle(p[!face.enabled ? .disc : face.primary ? .onSolid : .ink])
            .padding(.horizontal, 11)
            .frame(height: WindowLookRules.mainPillH)
            .background {
                Capsule(style: .continuous).fill(p[ledge]).offset(y: pressed ? 0.5 : 2)
                Capsule(style: .continuous).fill(p[fill]).offset(y: pressed ? 1.5 : 0)
            }
            .contentShape(Capsule())
        }
    }
}

/// A quiet word button on a page (Hide, Drop, Undo): main's plain button, its words in Soft 2 colours.
struct S2PageWord: View {
    let title: String
    var size: CGFloat = 12
    var strong = false
    var enabled = true
    var pad: CGFloat = 4
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: size, weight: strong ? .medium : .semibold, design: .rounded))   // Undo keeps main's weight: bold made it 1 pt wider
            .foregroundStyle(p[!enabled ? .disc : strong ? .main : .g2])
            .padding(.horizontal, pad)
            .disabled(!enabled)
    }
}

/// A snippet's key as the board's chunky cap (`.s2w-snkey`): mono, on paper with a 3 pt ledge. Words, not a button.
struct S2SnippetKey: View {
    let key: String
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        Text(key).font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(p[.ink]).lineLimit(1)
            .padding(.horizontal, 12).frame(height: 30)
            .background {
                RoundedRectangle(cornerRadius: S2Radius.snippetKey, style: .continuous).fill(p[.depth]).offset(y: 3)
                RoundedRectangle(cornerRadius: S2Radius.snippetKey, style: .continuous).fill(p[.paper])
            }
            .padding(.bottom, 3)
    }
}

/// The page's search field: main's PageSearchField frame (30 high, 10 a side, 18 pt clear button) as a well pill;
/// while typing, the paper face on a small ledge (no outline, no ring).
struct S2PageSearchField: View {
    let placeholder: String
    @Binding var text: String
    var loading: Bool = false
    var focus: FocusState<Bool>.Binding? = nil
    var onSubmit: (() -> Void)? = nil
    var accessibility: String? = nil
    @FocusState private var localFocus: Bool
    @Environment(\.colorScheme) private var scheme
    private var isFocused: Bool { focus?.wrappedValue ?? localFocus }
    private var focusBinding: FocusState<Bool>.Binding { focus ?? $localFocus }
    var body: some View {
        let p = S2Palette(scheme)
        HStack(spacing: 8) {
            Glyph("search", size: 14).foregroundStyle(p[isFocused ? .ink : .g2])
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(NativeFont.text(13))
                .foregroundStyle(p[.ink])
                .focused(focusBinding)
                .onSubmit { onSubmit?() }
                .accessibilityLabel(accessibility ?? placeholder)
            if loading { ProgressView().controlSize(.mini).accessibilityLabel("Loading") }
            if !text.isEmpty {
                Button {
                    text = ""
                    focusBinding.wrappedValue = true
                } label: {
                    Glyph("close", size: 12).foregroundStyle(p[.g2]).frame(width: 18, height: 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Clear search").accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: WindowLookRules.mainFieldH)
        .background {
            if isFocused { Capsule(style: .continuous).fill(p[.selS]).offset(y: 2) }
            Capsule(style: .continuous).fill(p[isFocused ? .paper : .well])
        }
        .contentShape(Rectangle())
        .onTapGesture { focusBinding.wrappedValue = true }
    }
}

/// A list row's ground, drawn behind it (no room, no clicks): the chosen row on the tinted selection pill with its
/// ledge (`.s2-sel-flat`, never an outline), a hovered row on the well.
struct S2RowGround: View {
    var on = false
    var hover = false
    var radius: CGFloat = 14
    /// The row a merge goes into (Names): the selection pill on a ledge in the main colour, never an outline.
    var target = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme), shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            if on { shape.fill(p[target ? .main : .selS]).offset(y: S2Ledge.selectionFlat.rest); shape.fill(p[.selT]) }
            else if hover { shape.fill(p[.well]) }
        }
    }
}

/// A pane's face on its depth ledge, drawn behind a card (the Journal's open row and its Combine card): no outline,
/// no room, no clicks.
struct S2PaneGround: View {
    var radius: CGFloat = 14
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack { shape.fill(S2Ink.depth).offset(y: 3); shape.fill(S2Ink.host) }
    }
}

/// A text field drawn as a Soft 2 well, inside the frame its caller gives it (main's sizes stay with the caller).
struct S2WellBox: View {
    var focused = false
    var radius: CGFloat = 10
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme), shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            if focused { shape.fill(p[.selS]).offset(y: 2) }
            shape.fill(p[focused ? .paper : .well])
        }
    }
}

/// Soft 2 colours that follow the view's light or dark by themselves (a dynamic NSColor, as UIInk's), for pages built
/// of many small views and extensions with no colour scheme of their own (Screen, Settings). Same values as S2Palette.
enum S2Ink {
    /// The token as a dynamic AppKit colour: both values read once, each draw picks by the appearance it draws in.
    static func ns(_ t: S2Token) -> NSColor { Soft2.nsColor(t) }
    static func c(_ t: S2Token) -> Color { Color(nsColor: ns(t)) }
    static let ink = c(.ink), g1 = c(.g1), g2 = c(.g2), disc = c(.disc), line = c(.line), line2 = c(.line2)
    static let well = c(.well), paper = c(.paper), host = c(.host), host2 = c(.host2)
    static let main = c(.main), onMain = c(.onMain), solid = c(.solid), onSolid = c(.onSolid)
    static let selT = c(.selT), selS = c(.selS), ok = c(.ok), cScreen = c(.cScreen), onChip = c(.onChip), rec = c(.rec), depth = c(.depth)
    /// A call's other side on the timeline, the level colour, a key cap's face (the Studio, step 16).
    static let them = c(.s2pThem2), level = c(.s2pBar), kcBg = c(.kcBg)
}

/// A pane's section head on a Soft 2 page: main's PageSectionHead (glyph and 13 semibold title, no clicks) in the
/// Soft 2 colours and rounded type.
struct S2SectionHead: View {
    let title: String
    var glyph: String? = nil
    var body: some View {
        HStack(spacing: 6) {
            if let glyph { Glyph(glyph, size: 14).foregroundStyle(S2Ink.g2) }
            Text(title).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(S2Ink.ink)
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// A two-or-more-way switch (Journal's Time | Topics): main's small segmented control as Soft 2: the words on a well
/// capsule, the one on as a paper face on its small ledge (no outline). Each segment no larger than main's (measured by
/// PREVIEW_ONLY=main against the native control with the same words).
struct S2Segments: View {
    let words: [String]
    let on: Int
    let pick: (Int) -> Void
    static let h: CGFloat = 18
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(words.enumerated()), id: \.offset) { i, w in
                Button { pick(i) } label: {
                    Text(w).font(NativeFont.text(11, .medium)).foregroundStyle(i == on ? S2Ink.ink : S2Ink.g1)
                        .padding(.horizontal, 9).frame(height: Self.h)
                        .background {
                            if i == on {
                                Capsule(style: .continuous).fill(S2Ink.c(.depth)).offset(y: 1)
                                Capsule(style: .continuous).fill(S2Ink.paper)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(i == on ? .isSelected : [])
            }
        }
        .padding(1)
        .background(Capsule(style: .continuous).fill(S2Ink.well))
        .fixedSize()
    }
}

/// The Soft 2 main button's face (the picker's and the capture deck's: `--main` on its ledge, words on `--on-main`)
/// painted over a system button that keeps main's size, click area, keys and focus (the open row's main action, the
/// player's Play, a recording's Share notes, Welcome's Open Accessibility). Paints only: no clicks, hidden from accessibility (the system button under it speaks). The system's
/// own prominent button drew grey in a window that is not key and the window's blue otherwise, so nothing marked the
/// one main button in Soft 2 (7 December 2026).
struct S2MainFace: View {
    let word: String
    var key = ""
    var symbol: String? = nil
    /// The words' size: the system button's under it (13, or 12 where its caller sets 12).
    var size: CGFloat = 13
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme), shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        HStack(spacing: 6) {
            if let s = symbol { Image(systemName: s) }
            Text(word)
            if !key.isEmpty { Text(key).font(NativeFont.num(11)).opacity(0.75) }
        }
        .font(NativeFont.text(size, .semibold)).foregroundStyle(p[.onMain]).lineLimit(1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shape.fill(p[.main]))
        .background(shape.fill(p[.mainLedge]).offset(y: 2))
        .padding(.vertical, 1).padding(.horizontal, 0.5)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
