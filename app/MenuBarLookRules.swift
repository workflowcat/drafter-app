// The menu-bar menu's Soft 2 look (build step 14, board S2MenuBar), pure. Today's menu is a plain NSMenu (app/MenuBar.swift):
// AppKit draws its rows, highlight, keys and width. What AppKit lets us restyle without a custom window: a small
// mark beside a row (the board's coloured circles and plain symbols) and the state line's light and weight. Its items,
// titles, keys, actions and order stay today's; a row never grows (the preview measures the menu with and without).
import CoreGraphics

enum MenuBarLookRules {
    /// Today's rows that carry a mark on the board. Titles stay MenuBar.swift's; this names the row, not its words.
    enum Row: String, CaseIterable {
        case state, meeting, openDrafter, recentTakes, clipboard, transcribe, quit
    }
    /// A row's mark: an SF Symbol, on a coloured circle (`tint`, a Soft 2 token) or plain (nil: drawn in the menu's
    /// own text colour, as the board's Open Drafter and Quit).
    struct Mark: Equatable { let symbol: String; let tint: S2Token? }
    static func mark(_ r: Row) -> Mark? {
        switch r {
        case .state: return nil                                  // the state light instead (stateLight)
        case .meeting: return Mark(symbol: "mic.fill", tint: .cVoice)       // the board's Record
        case .recentTakes: return Mark(symbol: "mic.fill", tint: .cVoice)   // Recent: a take
        case .clipboard: return Mark(symbol: "doc.on.doc.fill", tint: .cClip) // Recent: a copy (the board's Quick)
        case .transcribe: return Mark(symbol: "waveform", tint: .cVoice)
        case .openDrafter: return Mark(symbol: "sidebar.left", tint: nil)
        case .quit: return Mark(symbol: "power", tint: nil)
        }
    }
    /// The mark's side: inside AppKit's own image column (measured: up to 15 pt keeps the menu's width), so no row
    /// grows taller or wider. Every mark, symbols included, is drawn into this square.
    static let markSide: CGFloat = 14
    /// The symbol inside a circle mark (white on the tint).
    static let markGlyph: CGFloat = 9

    /// The state line's light: paused grey, a lock or a busy engine amber, ready green, recording red.
    static func stateLight(paused: Bool, ready: Bool, recording: Bool, secure: Bool) -> S2Token {
        if recording { return .main }
        if paused { return .g2 }
        if secure || !ready { return .lightB }
        return .ok
    }
    /// The state light's diameter, drawn centred in a markSide square.
    static let lightSide: CGFloat = 8

    /// The menu with the look against the menu without it: never wider or taller (half a point for rounding).
    static func noLarger(_ new: CGSize, than main: CGSize) -> Bool {
        new.width <= main.width + 0.5 && new.height <= main.height + 0.5
    }
}
