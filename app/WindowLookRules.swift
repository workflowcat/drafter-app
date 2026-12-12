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

    /// Where a place takes clicks: its whole drawn row, as wide as the pill and at most main's 42 high. Page navigation
    /// is the one named exception to "no larger than main's" (the coordinator's ruling, 7 December 2026: the rule
    /// protects what inserts, deletes or sends; a drawn row that ignores clicks is worse). The click check prints it as
    /// an exception and still fails any other control that grows.
    static func placeHit(row: CGSize) -> CGRect {
        let h = min(row.height, mainPlace.height)
        return CGRect(x: 0, y: ((row.height - h) / 2).rounded(), width: row.width, height: h)
    }
    /// The controls allowed past main's size, each with why. Nothing else may grow.
    static let exceptions: [String: String] = ["place": "page navigation takes its whole drawn row (ruling of 7 December 2026)"]
    /// A control's size is allowed: no larger than main's, or a named exception that keeps main's height and stays
    /// inside its drawn row.
    static func allowed(_ new: CGSize, main: CGSize, exception: String? = nil, row: CGSize? = nil) -> Bool {
        if noLarger(new, than: main) { return true }
        guard let e = exception, exceptions[e] != nil, let row else { return false }
        return new.height <= main.height + 0.5 && new.width <= row.width + 0.5 && new.height <= row.height + 0.5
    }

    /// The places that show their key cap in the sidebar: the board shows none for Journal and Settings, and Help
    /// (not on the board) follows Settings. "What Drafter sees" shows none either: the row has 149 pt for the word and
    /// the cap, the word takes 134 chosen and the cap 39. Their keys stay in the tip, the ⋯ menu and Help.
    static func showsKey(_ word: String) -> Bool { !["Journal", "Settings", "Help", "What Drafter sees"].contains(word) }

    // MARK: the lights

    /// The window's three lights. macOS puts them (14 pt each) at x 9, 32, 55 and 9 from the top of a 32 pt title bar
    /// (macOS 26); `lightFrames` takes whatever AppKit chose, so another macOS that lays them out otherwise still works.
    static let lightsShift = CGSize(width: 12, height: 7)
    static let lightSide: CGFloat = 14
    /// Where AppKit puts them on macOS 26 (from the window's top left).
    static let macLights = [CGRect(x: 9, y: 9, width: 14, height: 14), CGRect(x: 32, y: 9, width: 14, height: 14), CGRect(x: 55, y: 9, width: 14, height: 14)]
    /// Where the lights go, from the window's top left. In full screen and beside the compact rail: where AppKit put
    /// them (`mac`), untouched. Beside the sidebar: moved by `lightsShift` into its top left, kept 2 pt inside the
    /// title bar (`titlebarH`) so AppKit never clips them.
    static func lightFrames(mac: [CGRect], titlebarH: CGFloat, sidebar: Bool, fullScreen: Bool) -> [CGRect] {
        guard sidebar, !fullScreen else { return mac }
        return mac.map { f in
            let y = max(0, min(f.minY + lightsShift.height, titlebarH - 2 - f.height))
            return CGRect(x: f.minX + lightsShift.width, y: y, width: f.width, height: f.height)
        }
    }
    /// True when every light is inside the title bar and inside the sidebar's top left (clear of its 26 pt corner).
    static func lightsFit(_ frames: [CGRect], titlebarH: CGFloat) -> Bool {
        let corner = CGPoint(x: sideInset + 26, y: sideInset + 26)
        return frames.allSatisfy { f in
            guard f.minY >= 0, f.maxY <= titlebarH, f.minY >= sideInset + 4, f.minX >= sideInset + 8, f.maxX <= sideInset + sidebarW else { return false }
            let c = CGPoint(x: f.midX, y: f.midY)
            let outsideCorner = c.x < corner.x && c.y < corner.y && hypot(corner.x - c.x, corner.y - c.y) > 26 - f.width / 2
            return !outsideCorner
        }
    }
    /// A light's frame read from AppKit (y up from the bottom of its title-bar view) to the window's top left, and back.
    static func topLeft(_ f: CGRect, barH: CGFloat) -> CGRect { CGRect(x: f.minX, y: barH - f.maxY, width: f.width, height: f.height) }
    static func appKit(_ f: CGRect, barH: CGFloat) -> CGRect { CGRect(x: f.minX, y: barH - f.maxY, width: f.width, height: f.height) }

    // MARK: targets

    /// A control is no larger than main's in either direction.
    static func noLarger(_ new: CGSize, than main: CGSize) -> Bool { new.width <= main.width + 0.5 && new.height <= main.height + 0.5 }
}
