// The main window's Soft 2 shell in numbers (hand-over step 15, board S2Journal and the six other window pages): the
// sidebar, where the window's lights sit in it, the page's room, which places show their key, and the click-target
// rule (no control larger than main's). Pure: the views are app/WindowRail.swift, app/Window.swift and
// app/WindowSoft2.swift. Test: tests/window_look_rules.swift.
import CoreGraphics

enum WindowLookRules {
    // MARK: main (before Soft 2)

    /// Main's icon rail: 68 pt wide, each place a 54 x 42 button.
    static let mainRailW: CGFloat = 68
    static let mainPlace = CGSize(width: 54, height: 42)
    /// Main's smallest window (JournalLayout.minWindow) and the page room it left beside the rail.
    static let mainMinWindowW: CGFloat = 520
    static var mainLeastPage: CGFloat { mainMinWindowW - mainRailW }
    /// Main's page controls: PagePillButton 28 high, PageField and PageSearchField 30 high.
    static let mainPillH: CGFloat = 28, mainFieldH: CGFloat = 30

    // MARK: the sidebar

    /// The board's frame padding and gap (14) and sidebar width (226). The sidebar sits 8 from the window's top, left
    /// and bottom (the board's 14 would put macOS's lights on its edge; see `lights`).
    static let pad: CGFloat = 14, gap: CGFloat = 14, sidebarW: CGFloat = 226, sideInset: CGFloat = 8
    /// The sidebar's own padding (`.s2w-side`: 14 10 12) and the room kept on top for the lights.
    static let sideTop: CGFloat = 14, sideH: CGFloat = 10, sideBottom: CGFloat = 12, lightsRoom: CGFloat = 26
    /// A place's row: the board's 44 pt is cut to main's 42 so the row is never taller than main's button.
    static let rowH: CGFloat = 42
    /// What the page column starts after: the full sidebar, or the compact rail at main's 68.
    enum Side: Equatable { case full, compact }
    static var fullColumn: CGFloat { sideInset + sidebarW + gap }
    /// The full sidebar only while the page keeps at least main's room at main's smallest window; else the compact
    /// rail, main's width and buttons in Soft 2 colours.
    static func side(window w: CGFloat) -> Side { w - fullColumn - pad >= mainLeastPage ? .full : .compact }
    /// The page's width beside the sidebar (`WindowModel.width`, which pages read to choose wide layouts).
    static func pageWidth(window w: CGFloat) -> CGFloat {
        side(window: w) == .full ? w - fullColumn - pad : w - mainRailW
    }

    /// Where a place takes clicks in its row: main's 54 x 42 at the row's start (its chip and the start of its word),
    /// never more. The rest of the row is drawn, not pressed.
    static func placeHit(row: CGSize) -> CGRect {
        let w = min(row.width, mainPlace.width), h = min(row.height, mainPlace.height)
        return CGRect(x: 0, y: ((row.height - h) / 2).rounded(), width: w, height: h)
    }

    /// The places that show their key cap in the sidebar: the board shows none for Journal and Settings, and Help
    /// (not on the board) follows Settings. Their keys stay in the ⋯ menu and in Help.
    static func showsKey(_ short: String) -> Bool { !["Journal", "Settings", "Help"].contains(short) }

    // MARK: the lights

    /// macOS puts the window's three lights at x 9, 32, 55 and 9 from the top (14 pt each, in a 32 pt title bar). Moved
    /// by this much they sit inside the sidebar's top left, as on the board, and stay inside the title bar.
    static let lightsShift = CGSize(width: 12, height: 7)
    static let lightsTitlebarH: CGFloat = 32, lightSide: CGFloat = 14
    /// The lights' top left after the shift, from the window's top left, for macOS's place `at`.
    static func lights(at: [CGPoint]) -> [CGPoint] { at.map { CGPoint(x: $0.x + lightsShift.width, y: $0.y + lightsShift.height) } }
    /// True when every light is inside the title bar (else AppKit would clip it) and inside the sidebar.
    static func lightsFit(_ p: [CGPoint]) -> Bool {
        p.allSatisfy { $0.y >= 0 && $0.y + lightSide <= lightsTitlebarH && $0.y >= sideInset + 4 && $0.x >= sideInset + 8
            && $0.x + lightSide <= sideInset + sidebarW }
    }

    // MARK: targets

    /// A control is no larger than main's in either direction.
    static func noLarger(_ new: CGSize, than main: CGSize) -> Bool { new.width <= main.width + 0.5 && new.height <= main.height + 0.5 }
}
