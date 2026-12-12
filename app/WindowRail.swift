// The window's places (Rebuild B, 26 November 2026, the user: "less like a document"; Soft 2 step 15, 7 December
// 2026): every page down the left, Settings and Help at the foot, the page you are on on the selection pill. A wide
// window shows the board's sidebar (word and key per place), a narrow one main's icon rail. A sidebar place takes
// clicks over its whole drawn row, page navigation's named exception (app/WindowLookRules.swift). The pages stay in the ⋯ menu too, with their keys.
import SwiftUI

struct WindowRail: View {
    @EnvironmentObject var m: WindowModel
    struct Place: Identifiable {
        /// `word`: the page's one name, as its title, the sidebar, the menus and Help say it (12 December 2026); `short`: what
        /// the 54 pt rail has room for, a word of that name.
        let page: WindowModel.Page, word: String, short: String, symbol: String, key: String
        var id: String { word }
    }
    static let top: [Place] = [
        Place(page: .tape, word: "Journal", short: "Journal", symbol: "text.line.first.and.arrowtriangle.forward", key: "⌘F"),
        Place(page: .recordings, word: "Recordings", short: "Recordings", symbol: "waveform", key: ""),   // no key (8 December 2026)
        Place(page: .names, word: "Names", short: "Names", symbol: "person.2", key: "⇧⌘N"),
        Place(page: .links, word: "Links & Files", short: "Links", symbol: "link", key: "⇧⌘L"),
        Place(page: .screen, word: "What Drafter sees", short: "Sees", symbol: "eye", key: "⇧⌘I"),
        Place(page: .dictionary, word: "Dictionary", short: "Dictionary", symbol: "character.book.closed", key: "⇧⌘D"),
        Place(page: .shortcuts, word: "Snippets", short: "Snippets", symbol: "command", key: "⌘J"),
    ]
    static let foot: [Place] = [
        Place(page: .settings, word: "Settings", short: "Settings", symbol: "gearshape", key: "⌘,"),
        Place(page: .help, word: "Help", short: "Help", symbol: "questionmark.circle", key: "⌘/"),
    ]
    /// Main's rail width (the compact rail keeps it).
    static let width: CGFloat = WindowLookRules.mainRailW
    /// Soft 2 (step 15): the full sidebar (board S2Journal) while the window is wide enough, else the compact rail.
    var full = true

    var body: some View {
        if full { sidebar } else { rail }
    }

    /// The board's sidebar: the lights' room, the character and "Drafter", the places, Settings and Help at the foot.
    var sidebar: some View {
        VStack(alignment: .leading, spacing: 3) {
            Color.clear.frame(height: WindowLookRules.lightsRoom)   // the window's three lights (WindowLights)
            SidebarBrand()
            ForEach(Self.top) { p in S2PlaceRow(place: p, on: on(p)) { go(p) } }
            Spacer(minLength: 8)
            ForEach(Self.foot) { p in S2PlaceRow(place: p, on: on(p)) { go(p) } }
        }
        .padding(EdgeInsets(top: WindowLookRules.sideTop, leading: WindowLookRules.sideH, bottom: WindowLookRules.sideBottom, trailing: WindowLookRules.sideH))
        .frame(width: WindowLookRules.sidebarW)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(SidebarGround())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pages")
    }

    /// A narrow window: main's rail, its 54 x 42 buttons in Soft 2 colours, on the sidebar's ground.
    var rail: some View {
        VStack(spacing: 4) {
            Color.clear.frame(height: 36)   // the window's three dots
            ForEach(Self.top) { p in S2RailButton(place: p, on: on(p)) { go(p) } }
            Spacer(minLength: 8)
            ForEach(Self.foot) { p in S2RailButton(place: p, on: on(p)) { go(p) } }
        }
        .padding(.bottom, 10)
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background(SidebarGround(square: true))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pages")
    }

    /// The place a recording was opened from covers it: the journal's, or the Recordings page's.
    func on(_ p: Place) -> Bool { m.page == p.page || (m.page == .doc && p.page == (m.docFrom == .recordings ? .recordings : .tape)) }
    func go(_ p: Place) {
        if p.page == .tape { m.docFrom = .tape; m.back(); m.commandMode = false; m.nav.region = .search }
        else { m.page = p.page }
    }
}

/// The sidebar's head: the character, idle, calm and still at 24 (hand-over section 8; still since the idle round), and "Drafter" 20/26 800.
struct SidebarBrand: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject var m: WindowModel
    var body: some View {
        HStack(spacing: 10) {
            S2Character(state: .idle, size: 24, calm: true, time: S2Character.still)   // still: a working surface, no timer
            Text("Drafter").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(S2Palette(scheme)[.ink])
        }
        .padding(EdgeInsets(top: 2, leading: 8, bottom: 14, trailing: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Drafter")
    }
}

/// The sidebar's ground: `--host`, radius 26 (square on the compact rail, which runs to the window's edge).
struct SidebarGround: View {
    var square = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        if square { p[.host].ignoresSafeArea() }
        else { RoundedRectangle(cornerRadius: S2Radius.pane, style: .continuous).fill(p[.host]) }
    }
}
