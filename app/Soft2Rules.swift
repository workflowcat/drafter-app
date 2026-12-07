// Soft 2, the new look (approved 7 December 2026; design hand-over "Soft 2: build hand-over for Drafter", sections 2, 3
// and 8). Pure tables and maths only, no drawing: every colour token light and dark, the radii, the hard ledges and how
// far a part sinks when pressed, the spacing that repeats, the rounded type scale, the character's states, sizes and
// motion, and a small SVG path reader for the character's own path data. The views are in app/Soft2.swift,
// app/Soft2Char.swift and app/Soft2Gallery.swift. Test: tests/soft2_rules.swift.
// Values are the newer `soft2.css` copy (window/new), with the to-do rules left out. Nothing here is used by an existing
// screen yet.
import Foundation
import CoreGraphics

// MARK: colours

/// One colour as the sheets write it: `#rrggbb` or `rgba(r,g,b,a)`.
struct S2RGBA: Equatable {
    var r: Double, g: Double, b: Double, a: Double
    /// Reads `#rrggbb`, `#rgb` or `rgba(r,g,b,a)` (r, g, b 0-255, a 0-1). Nil for anything else.
    static func parse(_ css: String) -> S2RGBA? {
        let s = css.trimmingCharacters(in: .whitespaces).lowercased()
        if s.hasPrefix("#") {
            var hex = String(s.dropFirst())
            if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
            guard hex.count == 6, let v = UInt32(hex, radix: 16) else { return nil }
            return S2RGBA(r: Double((v >> 16) & 0xff) / 255, g: Double((v >> 8) & 0xff) / 255, b: Double(v & 0xff) / 255, a: 1)
        }
        if s.hasPrefix("rgba("), s.hasSuffix(")") {
            let parts = s.dropFirst(5).dropLast().split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
            guard parts.count == 4, let r = parts[0], let g = parts[1], let b = parts[2], let a = parts[3],
                  (0...255).contains(r), (0...255).contains(g), (0...255).contains(b), (0...1).contains(a) else { return nil }
            return S2RGBA(r: r / 255, g: g / 255, b: b / 255, a: a)
        }
        return nil
    }
    /// WCAG relative luminance (alpha ignored).
    var luminance: Double {
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }
    /// WCAG contrast ratio between two opaque colours.
    static func contrast(_ x: S2RGBA, _ y: S2RGBA) -> Double {
        let a = x.luminance, b = y.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

/// Every Soft 2 colour token. The raw value is the CSS custom property without its dashes (`--sel-t` is `sel-t`).
/// Tokens that the sheets hard-code (no custom property) have a made-up name with an `x-` prefix.
enum S2Token: String, CaseIterable {
    // 2.1 core, soft2.css
    case desk, bar, host, host2, paper, well, line, line2, depth, drop
    case ink, g1, g2, disc, solid, onSolid = "on-solid", solidLedge = "solid-ledge"
    case kcBg = "kc-bg", kcFg = "kc-fg", kcLedge = "kc-ledge"
    case cVoice = "c-voice", cText = "c-text", cClip = "c-clip", cScreen = "c-screen", cLink = "c-link"
    case onChip = "on-chip", onLink = "on-link"
    case selT = "sel-t", selS = "sel-s"
    case main, onMain = "on-main", mainLedge = "main-ledge", mainKc = "main-kc", mainKcLedge = "main-kc-ledge"
    case fill, tick, onTick = "on-tick"
    case lightA = "light-a", lightB = "light-b"
    case notch, onNotch = "on-notch", onNotch2 = "on-notch2", nkcBg = "nkc-bg", nkcLedge = "nkc-ledge"
    case lens, rec, recHalo = "rec-halo"
    // added later in the same sheet
    case entT = "ent-t", entU = "ent-u", entOpen = "ent-open"
    case inkKc = "ink-kc", inkKcFg = "ink-kc-fg", inkKcLedge = "ink-kc-ledge", ok
    // hard-coded in soft2.css
    case winRed = "x-win-red", winYellow = "x-win-yellow", winGreen = "x-win-green"
    case notchMainLedge = "x-notch-main-ledge", notchClip = "x-notch-clip", notchClipGlyph = "x-notch-clip-glyph"
    case ecard = "x-ecard", kcOnFg = "x-kc-on-fg"
    // 2.2 group sheets
    case s2cGhost = "s2c-ghost", s2cGhostU = "s2c-ghost-u", s2cNew = "s2c-new"
    case s2pBar = "s2p-bar", s2pBar2 = "s2p-bar2", s2pDim = "s2p-dim", s2pPlan = "s2p-plan", s2pBlk = "s2p-blk"
    case s2pThem2 = "s2p-them2", s2pShade = "s2p-shade"
    case s2wOff = "s2w-off", s2wKnobLedge = "s2w-knob-ledge"
    case cShine = "c-shine"
    case nibf, nibh
    case icInk = "ic-ink", icRim = "ic-rim", icGrey = "ic-grey", icOrange = "ic-orange", icIndigo = "ic-indigo"
    case icNib = "ic-nib", icCream = "ic-cream", icLedge = "ic-ledge"

    /// Light and dark values, as the sheets write them.
    var css: (light: String, dark: String) {
        switch self {
        case .desk: return ("#f4e4cc", "#2b2127")
        case .bar: return ("#fbf3e4", "#4d3c45")          // newer copy; the older one had #75606b in dark
        case .host: return ("#fbf3e4", "#342830")
        case .host2: return ("#f4e8d4", "#3a2d35")
        case .paper: return ("#fffcf5", "#3d2f36")
        case .well: return ("#f3e8d6", "#4b3b43")
        case .line: return ("#ebdcc4", "#4d3c44")
        case .line2: return ("#e8d7bc", "#56444d")
        case .depth: return ("#e3cfb1", "#1a1115")
        case .drop: return ("rgba(110,72,24,.16)", "rgba(0,0,0,.4)")
        case .ink: return ("#2b2420", "#fbefe2")
        case .g1: return ("#5e524a", "#d8c6b8")
        case .g2: return ("#6b5e54", "#c4b2a3")
        case .disc: return ("#9c8a78", "#9a8792")
        case .solid: return ("#2b2420", "#fbefe2")
        case .onSolid: return ("#fbf3e4", "#241a1f")
        case .solidLedge: return ("#000000", "#8d7a70")
        case .kcBg: return ("#fffcf5", "#4d3b43")
        case .kcFg: return ("#5e524a", "#f1e3d5")
        case .kcLedge: return ("#b29d84", "#1a1115")
        case .cVoice: return ("#c9452c", "#ff8a6a")
        case .cText: return ("#b03c73", "#ee86b4")
        case .cClip: return ("#2a8560", "#5fd39f")
        case .cScreen: return ("#6f50c8", "#b49cff")
        case .cLink: return ("#2b2420", "#fbefe2")
        case .onChip: return ("#ffffff", "#241a1f")
        case .onLink: return ("#fbf3e4", "#241a1f")
        case .selT: return ("#ffe3d8", "#4f3833")
        case .selS: return ("#f0c3b2", "#1f1418")
        case .main: return ("#c93b24", "#ff8a6a")
        case .onMain: return ("#ffffff", "#241a1f")
        case .mainLedge: return ("#9a2a16", "#a8452c")
        case .mainKc: return ("#9a2a16", "#ffc0ad")
        case .mainKcLedge: return ("#6f1c0d", "#a8452c")
        case .fill: return ("#5e524a", "#d8c6b8")
        case .tick: return ("#2a8560", "#5fd39f")
        case .onTick: return ("#ffffff", "#241a1f")
        case .lightA: return ("#ff6a4f", "#ff6a4f")
        case .lightB: return ("#f6b92b", "#f6b92b")
        case .notch: return ("#000000", "#000000")
        case .onNotch: return ("#fbf3e4", "#fbf3e4")
        case .onNotch2: return ("#c9bcab", "#c9bcab")
        case .nkcBg: return ("#3a322d", "#3f3238")
        case .nkcLedge: return ("#6e6157", "#7a6670")
        case .lens: return ("#1e1b1d", "#262124")
        case .rec: return ("#ff6a4f", "#ff6a4f")
        case .recHalo: return ("rgba(255,106,79,.38)", "rgba(255,106,79,.38)")
        case .entT: return ("#f3e5d0", "#4a3a40")
        case .entU: return ("#e9cfae", "#7a5f58")
        case .entOpen: return ("#ffe3d8", "#5a3e38")
        case .inkKc: return ("#4a403a", "#e2d2c2")
        case .inkKcFg: return ("#fbf3e4", "#241a1f")
        case .inkKcLedge: return ("#000000", "#8d7a70")
        case .ok: return ("#2a8560", "#5fd39f")
        case .winRed: return ("#e8533a", "#e8533a")
        case .winYellow: return ("#f6b92b", "#f6b92b")
        case .winGreen: return ("#3dbe96", "#3dbe96")
        case .notchMainLedge: return ("#5e1a0d", "#5e1a0d")
        case .notchClip: return ("#5fd39f", "#5fd39f")
        case .notchClipGlyph: return ("#000000", "#000000")
        case .ecard: return ("#fffcf5", "#46363e")          // light: --paper; dark is hard-coded
        case .kcOnFg: return ("#ffffff", "#241a1f")         // light: --on-main; dark is hard-coded
        case .s2cGhost: return ("#86636f", "#c49aab")
        case .s2cGhostU: return ("#e2c8cf", "#6a4a56")
        case .s2cNew: return ("#9a2a16", "#ffc0ad")
        case .s2pBar: return ("#b0701e", "#e0a24a")
        case .s2pBar2: return ("#2a8560", "#5fd39f")
        case .s2pDim: return ("rgba(52,34,20,.46)", "rgba(0,0,0,.55)")
        case .s2pPlan: return ("#efe0c6", "#4b3b43")
        case .s2pBlk: return ("#dfc9a6", "#64515a")
        case .s2pThem2: return ("#2a8560", "#5fd39f")
        case .s2pShade: return ("rgba(110,72,24,.16)", "rgba(0,0,0,.4)")
        case .s2wOff: return ("#857261", "#a8949d")
        case .s2wKnobLedge: return ("rgba(43,36,32,.38)", "#1a1115")   // dark: var(--depth)
        case .cShine: return ("#fbf3e4", "#fbf3e4")
        case .nibf: return ("#1c1c1e", "#fbf3e4")
        case .nibh: return ("#fbf3e4", "#1c1c1e")
        case .icInk: return ("#1c1c1e", "#1c1c1e")
        case .icRim: return ("#3a3a3e", "#3a3a3e")
        case .icGrey: return ("#8a8a8e", "#8a8a8e")
        case .icOrange: return ("#d2603a", "#d2603a")
        case .icIndigo: return ("#25104f", "#25104f")
        case .icNib: return ("#ffffff", "#ffffff")
        case .icCream: return ("#fbf3e4", "#fbf3e4")
        case .icLedge: return ("#000000", "#000000")
        }
    }
    /// The token's colour in one appearance.
    func rgba(dark: Bool) -> S2RGBA { S2RGBA.parse(dark ? css.dark : css.light)! }
    /// The section 2.1 palette in the Rules board's order, with the board's names (for the gallery).
    static let palette: [(S2Token, String)] = [
        (.desk, "Desk"), (.bar, "Bar"), (.host, "Host"), (.host2, "Host 2"), (.paper, "Paper"), (.well, "Well"),
        (.line, "Line"), (.line2, "Line 2"), (.depth, "Depth"), (.drop, "Drop"), (.ink, "Ink"), (.g1, "Grey 1"),
        (.g2, "Grey 2"), (.disc, "Disc"), (.solid, "Solid"), (.onSolid, "On solid"), (.solidLedge, "Solid ledge"),
        (.kcBg, "Key face"), (.kcFg, "Key text"), (.kcLedge, "Key ledge"),
        (.cVoice, "Voice"), (.cText, "Text"), (.cClip, "Clip"), (.cScreen, "Screen"), (.cLink, "Link"),
        (.onChip, "On chip"), (.onLink, "On link"), (.selT, "Sel. tint"), (.selS, "Sel. ledge"),
        (.main, "Main"), (.onMain, "On main"), (.mainLedge, "Main ledge"), (.mainKc, "Main key"), (.mainKcLedge, "Main key ledge"),
        (.fill, "Fill"), (.tick, "Tick"), (.onTick, "On tick"), (.lightA, "Character"), (.lightB, "Its eye"),
        (.notch, "Notch"), (.onNotch, "On notch"), (.onNotch2, "On notch 2"), (.nkcBg, "Notch key"), (.nkcLedge, "Notch key ledge"),
        (.lens, "Lens"), (.rec, "Record"), (.recHalo, "Record halo"),
        (.entT, "Entity"), (.entU, "Entity line"), (.entOpen, "Entity open"),
        (.inkKc, "Ink key"), (.inkKcFg, "Ink key text"), (.inkKcLedge, "Ink key ledge"), (.ok, "OK"),
    ]
}

/// The edge round the black notch in dark (`--halo`): a 1 px glow; none in light.
enum S2Halo {
    static func glow(dark: Bool) -> (radius: Double, color: S2RGBA)? { dark ? (1, S2RGBA(r: 251 / 255, g: 239 / 255, b: 226 / 255, a: 0.55)) : nil }
}

// MARK: radii (2.3)

enum S2Radius {
    /// A capsule (999px): buttons, rows, fields, pills, tip, entity pill, time stamp, switch.
    static let pill: CGFloat = 999
    static let keyCap: CGFloat = 8, keyCapNotch: CGFloat = 10, keyCapSettings: CGFloat = 9
    static let snippetKey: CGFloat = 11, snippetKeyLarge: CGFloat = 14
    static let hostWindow: CGFloat = 28
    /// Quick, Studio, deck, record window, main window frame.
    static let panel: CGFloat = 32
    static let welcome: CGFloat = 36
    /// Inner panes and the caret popover, menu bar menu.
    static let pane: CGFloat = 26, popover: CGFloat = 26
    static let entityCard: CGFloat = 22, entityCardTail: CGFloat = 4
    static let card: CGFloat = 20, deckCaption: CGFloat = 18
    /// A row that wraps (in popovers and lists).
    static let wrappedRow: CGFloat = 22
    static let speakerThem: CGFloat = 9, speakerThemSmall: CGFloat = 8
    static let avatar: CGFloat = 19
}

// MARK: ledges (2.4) and how a part sinks

/// A hard ledge under a pressable part: a shadow `0 Npx 0` with no blur, and the same height kept free below it
/// (`margin-bottom`) so the layout does not jump when the part sinks.
struct S2Ledge: Equatable {
    /// The ledge's height at rest and when pressed.
    let rest: CGFloat, pressed: CGFloat
    /// The colour of the ledge.
    let color: S2Token
    /// How far the face moves down when pressed: what the ledge loses.
    var sink: CGFloat { rest - pressed }
    /// The room kept below the part, at rest and pressed alike.
    var room: CGFloat { rest }
    /// The ledge and the face's drop for a press amount 0...1 (0 at rest, 1 fully down).
    func at(_ press: Double) -> (ledge: CGFloat, drop: CGFloat) {
        let p = CGFloat(min(1, max(0, press)))
        return (rest - (rest - pressed) * p, sink * p)
    }
    static let keyCap = S2Ledge(rest: 2, pressed: 0, color: .kcLedge)
    static let keyCapNotch = S2Ledge(rest: 3, pressed: 0, color: .nkcLedge)
    static let keyCapNotchSmall = S2Ledge(rest: 2, pressed: 0, color: .nkcLedge)
    static let keyCapOnMain = S2Ledge(rest: 2, pressed: 0, color: .mainKcLedge)
    static let keyCapOnInk = S2Ledge(rest: 2, pressed: 0, color: .inkKcLedge)
    /// Plain buttons and the round button: 3px; pressed sinks onto a 1px ledge like the main button.
    static let plain = S2Ledge(rest: 3, pressed: 1, color: .depth)
    static let main = S2Ledge(rest: 4, pressed: 1, color: .mainLedge)
    static let ink = S2Ledge(rest: 4, pressed: 1, color: .solidLedge)
    static let roundSolid = S2Ledge(rest: 3, pressed: 1, color: .solidLedge)
    static let roundLarge = S2Ledge(rest: 4, pressed: 1, color: .solidLedge)
    static let selection = S2Ledge(rest: 6, pressed: 6, color: .selS)
    static let selectionFlat = S2Ledge(rest: 4, pressed: 4, color: .selS)
    static let hostWindow = S2Ledge(rest: 5, pressed: 5, color: .depth)
    static let card = S2Ledge(rest: 3, pressed: 3, color: .depth)
    static let timeStamp = S2Ledge(rest: 2, pressed: 2, color: .depth)
}

/// A soft drop under a floating part (`0 Ypx Bpx var(--drop)`), drawn with its hard ledge above it.
struct S2Drop: Equatable {
    let ledge: CGFloat, y: CGFloat, blur: CGFloat
    static let panel = S2Drop(ledge: 8, y: 30, blur: 60)
    static let popover = S2Drop(ledge: 6, y: 26, blur: 50)
    static let entityCard = S2Drop(ledge: 6, y: 24, blur: 50)
    static let menu = S2Drop(ledge: 7, y: 30, blur: 60)
    static let tip = S2Drop(ledge: 3, y: 10, blur: 22)
}

/// Press timing. Not in the design files: these are the hand-over's *suggested* values (section 3). Zero when
/// Reduce Motion is on.
enum S2Motion {
    static func keyDown(reduce: Bool) -> Double { reduce ? 0 : 0.06 }
    static func keyUp(reduce: Bool) -> Double { reduce ? 0 : 0.12 }
    static func buttonDown(reduce: Bool) -> Double { reduce ? 0 : 0.08 }
    static func buttonUp(reduce: Bool) -> Double { reduce ? 0 : 0.14 }
    static func selection(reduce: Bool) -> Double { reduce ? 0 : 0.16 }
}

// MARK: selection pill (3)

/// The lift of a chosen row: a tinted pill raised over a ledge, never an outline.
struct S2Lift: Equatable {
    let dy: CGFloat, scale: CGFloat, degrees: Double, ledge: S2Ledge
    /// `.s2-sel`: translateY(-3px) scale(1.04) rotate(-.8deg), 6px ledge.
    static let sel = S2Lift(dy: -3, scale: 1.04, degrees: -0.8, ledge: .selection)
    /// `.s2-sel-flat` (sidebars, chapter lists, nav, filter weeks): scale(1.03), 4px ledge, no turn.
    static let flat = S2Lift(dy: 0, scale: 1.03, degrees: 0, ledge: .selectionFlat)
    /// Wrapped window rows: translateY(-3px) scale(1.025) rotate(-.6deg).
    static let wrapped = S2Lift(dy: -3, scale: 1.025, degrees: -0.6, ledge: .selection)
}

// MARK: spacing (2.5)

struct S2Insets: Equatable { let top: CGFloat, trailing: CGFloat, bottom: CGFloat, leading: CGFloat }

enum S2Space {
    static let rowMinH: CGFloat = 44, rowPad = S2Insets(top: 6, trailing: 14, bottom: 6, leading: 7), rowGap: CGFloat = 12
    static let popRowMinH: CGFloat = 42, popRowPad = S2Insets(top: 5, trailing: 12, bottom: 5, leading: 6), popRowGap: CGFloat = 10
    static let commandRowMinH: CGFloat = 46, menuRowMinH: CGFloat = 46, menuRowSmallMinH: CGFloat = 38, navRowMinH: CGFloat = 44
    static let buttonMinH: CGFloat = 38, buttonPad = S2Insets(top: 6, trailing: 16, bottom: 6, leading: 16), buttonGap: CGFloat = 8
    /// The main button with a key cap inside: 6 10 6 18.
    static let mainPad = S2Insets(top: 6, trailing: 10, bottom: 6, leading: 18)
    static let bigMinH: CGFloat = 48, bigPad = S2Insets(top: 6, trailing: 10, bottom: 6, leading: 24), bigGap: CGFloat = 12
    static let bigFooterMinW: CGFloat = 150
    static let smallPillH: CGFloat = 30, smallPillPad = S2Insets(top: 3, trailing: 12, bottom: 3, leading: 12)
    static let keyCapMin = CGSize(width: 24, height: 24), keyCapPad = S2Insets(top: 2, trailing: 7, bottom: 2, leading: 7)
    static let keyCapNotchSmallMin = CGSize(width: 22, height: 18)
    static let keyCapNotchMin = CGSize(width: 34, height: 30), keyCapNotchPad = S2Insets(top: 4, trailing: 10, bottom: 4, leading: 10)
    static let keyCapInButtonMin = CGSize(width: 28, height: 26)
    static let chip: CGFloat = 30, chipSmall: CGFloat = 24, chipWelcome: CGFloat = 44, chipNamesBig: CGFloat = 48
    static let round: CGFloat = 38, roundLarge: CGFloat = 48
    static let labelPad = S2Insets(top: 10, trailing: 12, bottom: 6, leading: 12)
    static let quickListW: CGFloat = 476, quickFieldMinH: CGFloat = 60
    static let windowPad: CGFloat = 14, windowGap: CGFloat = 14, sidebarW: CGFloat = 226, pageHeadMinH: CGFloat = 54
}

// MARK: type (2.6)

/// One role of the rounded type scale: size and line height in points, CSS weight (400...800).
struct S2Type: Equatable {
    let size: CGFloat, line: CGFloat, weight: Int
    var upper = false, tracking: CGFloat = 0, tabular = false, rounded = true
    /// Your words, in Quick and on the Journal page.
    static let paper = S2Type(size: 32, line: 44, weight: 600)
    static let live = S2Type(size: 26, line: 36, weight: 600)
    /// The tentative tail of the live words (`.s2-tent`).
    static let liveTail = S2Type(size: 26, line: 36, weight: 500)
    /// The notch's wings (`.s2-wing`, big 15, small 14) and its foot (`.s2-into`, the app 800).
    static let wing = S2Type(size: 15, line: 18, weight: 700), wingSmall = S2Type(size: 14, line: 18, weight: 700)
    static let into = S2Type(size: 14, line: 18, weight: 600), intoApp = S2Type(size: 14, line: 18, weight: 800)
    static let liveMini = S2Type(size: 21, line: 30, weight: 600)
    static let query = S2Type(size: 26, line: 34, weight: 700)
    static let commandQuery = S2Type(size: 24, line: 32, weight: 700)
    static let offer = S2Type(size: 20, line: 26, weight: 700)
    static let transcript = S2Type(size: 18, line: 27, weight: 500)
    static let row = S2Type(size: 15, line: 22, weight: 500)
    static let rowChosen = S2Type(size: 15, line: 22, weight: 700)
    static let base = S2Type(size: 14, line: 20, weight: 500)
    static let small = S2Type(size: 13, line: 18, weight: 500)
    static let time = S2Type(size: 13, line: 18, weight: 600, tabular: true)
    /// Uppercase with .06em tracking.
    static let label = S2Type(size: 12, line: 16, weight: 800, upper: true, tracking: 0.72)
    static let keyCap = S2Type(size: 12, line: 16, weight: 700)
    static let keyCapNotch = S2Type(size: 15, line: 20, weight: 700)
    static let keyCapNotchSmall = S2Type(size: 11, line: 14, weight: 700)
    static let keyCapInButton = S2Type(size: 14, line: 16, weight: 700)
    static let button = S2Type(size: 14, line: 20, weight: 600)
    static let buttonMain = S2Type(size: 15, line: 20, weight: 700)
    static let buttonBig = S2Type(size: 18, line: 24, weight: 600)
    static let buttonBigMain = S2Type(size: 18, line: 24, weight: 700)
    static let pageTitle = S2Type(size: 28, line: 34, weight: 800)
    static let entityName = S2Type(size: 34, line: 40, weight: 800)
    static let clock = S2Type(size: 58, line: 64, weight: 800, tabular: true)
    static let welcome = S2Type(size: 36, line: 44, weight: 800)
    /// Text of a host app (not Drafter): the plain system font.
    static let hostDoc = S2Type(size: 20, line: 32, weight: 400, rounded: false)
    /// The scale in the Rules board's order, with its names (for the gallery and the test).
    static let scale: [(String, S2Type)] = [
        ("Your words", paper), ("Live in the notch", live), ("Search query", query), ("Notch offer", offer),
        ("Transcript", transcript), ("Row", row), ("Small, times", small), ("Label", label),
    ]
}

// MARK: kinds (3, glyph chip)

/// The five kinds, each a round glyph chip in its one hue. No kind words in rows: the chip says the kind.
enum S2Kind: String, CaseIterable {
    case voice, text, clip, screen, link
    var fill: S2Token {
        switch self { case .voice: return .cVoice; case .text: return .cText; case .clip: return .cClip; case .screen: return .cScreen; case .link: return .cLink }
    }
    var glyphColor: S2Token { self == .link ? .onLink : .onChip }
    /// The SF Symbol drawn on the chip (line glyphs, as on the boards). Text has no matching symbol: its "T" is drawn
    /// from the board's own path (`textGlyph`, a 24 x 24 box, stroke 2, round ends).
    var symbol: String? {
        switch self { case .voice: return "mic"; case .text: return nil; case .clip: return "doc.on.doc"
        case .screen: return "camera"; case .link: return "link" }
    }
    static let textGlyph = "M4 5 H20 M12 5 V20 M8 20 H16"
}

// MARK: entities (3, entity pill and card)

/// What a recognised entity is: a person or a project. Each is a soft pill with a tiny glyph, and a card.
enum S2EntityKind: String, CaseIterable {
    case person, project
    /// The pill's and the chip's glyph (the boards draw a head and shoulders, and a folder).
    var symbol: String { self == .person ? "person" : "folder" }
    /// The word in the card's head.
    var word: String { self == .person ? "Person" : "Project" }
    var chipFace: S2Token { self == .person ? .solid : .well }
    var chipGlyph: S2Token { self == .person ? .onSolid : .g1 }
}

/// How an entity pill looks: its ground and its ledge (none at rest; open: `0 2px 0 --sel-s`; large: `0 2px 0 --ent-u`).
struct S2EntityLook: Equatable {
    let ground: S2Token, ledge: S2Token?, ledgeHeight: CGFloat, weight: Int?
    static func of(open: Bool, inChosenRow: Bool, large: Bool) -> S2EntityLook {
        if inChosenRow { return S2EntityLook(ground: .paper, ledge: open ? .selS : nil, ledgeHeight: open ? 2 : 0, weight: 800) }
        if open { return S2EntityLook(ground: .entOpen, ledge: .selS, ledgeHeight: 2, weight: large ? 700 : nil) }
        if large { return S2EntityLook(ground: .entT, ledge: .entU, ledgeHeight: 2, weight: 700) }
        return S2EntityLook(ground: .entT, ledge: nil, ledgeHeight: 0, weight: nil)
    }
}

enum S2EntitySpace {
    /// `.s2-ent` padding 0 9 0 7, gap 5; small `.s2-ent-sm` 0 8 0 6 (600); large `.s2n-ent-lg` 0 13 0 10, 15/32 700.
    static let pillPad = S2Insets(top: 0, trailing: 9, bottom: 0, leading: 7), pillGap: CGFloat = 5
    static let smallPad = S2Insets(top: 0, trailing: 8, bottom: 0, leading: 6)
    static let largePad = S2Insets(top: 0, trailing: 13, bottom: 0, leading: 10)
    static let glyph: CGFloat = 13
    /// In running speech a name is an underline: 4px thick, 3px under the baseline, colour `--ent-u`.
    static let underline: CGFloat = 4, underlineOffset: CGFloat = 3
    /// A search hit (`.s2n-hit`): `--sel-t`, radius 7, padding 0 3, 700, 2px `--sel-s` ledge.
    static let hitRadius: CGFloat = 7, hitPadX: CGFloat = 3, hitLedge: CGFloat = 2
    /// The card (`.s2-ecard`, newer copy): 330 wide, padding 8 8 6, radius 22, tail an 18px square (radius 4) turned
    /// 45deg, 7px above the card, its left edge 66px in.
    static let cardW: CGFloat = 330, cardPad = S2Insets(top: 8, trailing: 8, bottom: 6, leading: 8)
    static let tail: CGFloat = 18, tailTop: CGFloat = -7, tailLeft: CGFloat = 66
    static let headPad = S2Insets(top: 2, trailing: 8, bottom: 0, leading: 4), headGap: CGFloat = 10
    static let name = S2Type(size: 18, line: 24, weight: 800)
    static let labelPad = S2Insets(top: 4, trailing: 8, bottom: 2, leading: 8)
    /// Related rows (`.s2-row-e`): min 32, padding 3 10 3 6, gap 10, words 13.5/20 (card), small chips.
    static let rowMinH: CGFloat = 32, rowPad = S2Insets(top: 3, trailing: 10, bottom: 3, leading: 6), rowGap: CGFloat = 10
    static let rowWords = S2Type(size: 13.5, line: 20, weight: 500)
    static let footPad = S2Insets(top: 4, trailing: 8, bottom: 0, leading: 8)
    static let hint = S2Type(size: 13, line: 18, weight: 600)
}

// MARK: the character, "Short nib" (8)

enum S2CharState: String, CaseIterable { case idle, listening, working, done, wrong, asleep }

/// The character's sizes in points (square). 32 when none is named.
enum S2CharSize {
    static let all: [CGFloat] = [18, 24, 32, 40, 48, 64, 96, 128, 160]
    static let standard: CGFloat = 32
    /// 18 to 32 drop the satellite dots and the "z z"; 18 and 24 drop the shine too.
    static func showsDots(_ s: CGFloat) -> Bool { s > 32 }
    static func showsZz(_ s: CGFloat) -> Bool { s > 32 }
    static func showsShine(_ s: CGFloat) -> Bool { s > 24 }
    /// At 18 the slit is drawn with stroke 3 (2 otherwise).
    static func slitWidth(_ s: CGFloat) -> CGFloat { s <= 18 ? 3 : 2 }
}

/// The character's exact path data (from the comment at the top of soft2-char.css), in a 100 x 100 box.
enum S2CharPaths {
    static let blob = "M18 50 C16 32 34 22 52 23 C72 24 86 36 83 54 C80 72 62 80 44 78 C27 76 19 66 18 50 Z"
    static let iris = "M42 30 H58 Q64 30 64 36 V46.8 C64 58.8 55.6 61.2 51.7 68 Q50 70.4 48.3 68 C44.4 61.2 36 58.8 36 46.8 V36 Q36 30 42 30 Z"
    static let slit = "M50 53.6 V60.6"
    static let ink = "M50 53.6 V63.6"
    static let smile = "M44 48 Q50 40 56 48"
    static let lid = "M42 45 Q50 53 58 45"
    static let dot = (c: CGPoint(x: 50, y: 46), r: CGFloat(5.6))
    static let shine = (c: CGPoint(x: 52, y: 44), r: CGFloat(1.5))
    static let drop = (c: CGPoint(x: 50, y: 74), r: CGFloat(2.4))
    static let dots: [(c: CGPoint, r: CGFloat)] = [(CGPoint(x: 11, y: 30), 4), (CGPoint(x: 89, y: 21), 3), (CGPoint(x: 87, y: 81), 4.5)]
    /// "z" at 11px and a second "z" at 8px, by their baselines.
    static let zz: [(at: CGPoint, size: CGFloat)] = [(CGPoint(x: 74, y: 24), 11), (CGPoint(x: 82, y: 15), 8)]
    static let slitWidth: CGFloat = 2, inkWidth: CGFloat = 2.4, inkDash: CGFloat = 12, smileWidth: CGFloat = 3.2, lidWidth: CGFloat = 3.4
    /// The closed eye's nib outline (S2Icon `.s2n-outl`): stroke `--notch`, 2.6, round joins.
    static let outlineWidth: CGFloat = 2.6
    /// The menu-bar template icon (`.s2c-mb`, 16 x 16): the nib outline turned -22deg round (48, 50), stroke 9 with
    /// round joins, a pupil r 10, and two satellite dots.
    static let menuNib = "M36 16 H60 Q71 16 71 27 V43.7 C71 63.5 57.2 67.5 50.8 78.7 Q48 82.7 45.2 78.7 C38.8 67.5 25 63.5 25 43.7 V27 Q25 16 36 16 Z"
    static let menuTurn = (degrees: -22.0, about: CGPoint(x: 48, y: 50))
    static let menuStroke: CGFloat = 9
    static let menuPupil = (c: CGPoint(x: 48, y: 43), r: CGFloat(10))
    static let menuDots: [(c: CGPoint, r: CGFloat)] = [(CGPoint(x: 86, y: 24), 7), (CGPoint(x: 84, y: 78), 5)]
}

/// A small reader for the absolute SVG path commands the character uses (M L H V C Q Z).
enum S2SVGPath {
    /// The path, or nil on a command it does not know or a short number list.
    static func parse(_ d: String) -> CGPath? {
        var tokens: [String] = []
        var cur = ""
        func flush() { if !cur.isEmpty { tokens.append(cur); cur = "" } }
        for ch in d {
            if ch.isLetter { flush(); tokens.append(String(ch)) }
            else if ch == " " || ch == "," || ch == "\n" || ch == "\t" { flush() }
            else if ch == "-" && !cur.isEmpty && cur.last != "e" { flush(); cur.append(ch) }
            else { cur.append(ch) }
        }
        flush()
        let p = CGMutablePath()
        var i = 0, cmd = "", at = CGPoint.zero, started = false
        func num() -> CGFloat? {
            guard i < tokens.count, let v = Double(tokens[i]) else { return nil }
            i += 1; return CGFloat(v)
        }
        while i < tokens.count {
            if tokens[i].first?.isLetter == true { cmd = tokens[i]; i += 1 }
            switch cmd {
            case "M":
                guard let x = num(), let y = num() else { return nil }
                at = CGPoint(x: x, y: y); p.move(to: at); started = true; cmd = "L"
            case "L":
                guard started, let x = num(), let y = num() else { return nil }
                at = CGPoint(x: x, y: y); p.addLine(to: at)
            case "H":
                guard started, let x = num() else { return nil }
                at = CGPoint(x: x, y: at.y); p.addLine(to: at)
            case "V":
                guard started, let y = num() else { return nil }
                at = CGPoint(x: at.x, y: y); p.addLine(to: at)
            case "C":
                guard started, let x1 = num(), let y1 = num(), let x2 = num(), let y2 = num(), let x = num(), let y = num() else { return nil }
                at = CGPoint(x: x, y: y); p.addCurve(to: at, control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            case "Q":
                guard started, let x1 = num(), let y1 = num(), let x = num(), let y = num() else { return nil }
                at = CGPoint(x: x, y: y); p.addQuadCurve(to: at, control: CGPoint(x: x1, y: y1))
            case "Z":
                guard started else { return nil }
                p.closeSubpath(); cmd = ""
                if i < tokens.count, tokens[i].first?.isLetter != true { return nil }
            default: return nil
            }
        }
        return started ? p : nil
    }
}

/// CSS timing: a cubic Bézier easing, solved for the curve's y at time x.
struct S2Ease: Equatable {
    let x1: Double, y1: Double, x2: Double, y2: Double
    static let easeInOut = S2Ease(x1: 0.42, y1: 0, x2: 0.58, y2: 1)
    static let look = S2Ease(x1: 0.45, y1: 0, x2: 0.55, y2: 1)
    static let hop = S2Ease(x1: 0.34, y1: 1.3, x2: 0.64, y2: 1)
    func callAsFunction(_ x: Double) -> Double {
        let x = min(1, max(0, x))
        func bx(_ t: Double) -> Double { 3 * (1 - t) * (1 - t) * t * x1 + 3 * (1 - t) * t * t * x2 + t * t * t }
        func by(_ t: Double) -> Double { 3 * (1 - t) * (1 - t) * t * y1 + 3 * (1 - t) * t * t * y2 + t * t * t }
        var lo = 0.0, hi = 1.0, t = x
        for _ in 0..<40 { t = (lo + hi) / 2; if bx(t) < x { lo = t } else { hi = t } }
        return by(t)
    }
}

/// One CSS keyframe animation over vectors of numbers; the easing applies to each segment between keyframes.
struct S2Keyframes {
    let frames: [(at: Double, v: [Double])]
    let duration: Double, ease: S2Ease, delay: Double
    init(_ frames: [(Double, [Double])], duration: Double, ease: S2Ease = .easeInOut, delay: Double = 0) {
        self.frames = frames.map { (at: $0.0, v: $0.1) }.sorted { $0.at < $1.at }
        self.duration = duration; self.ease = ease; self.delay = delay
    }
    /// The value at time `t` seconds (infinite loop; a negative delay starts part way in).
    func value(_ t: Double) -> [Double] {
        var phase = ((t - delay) / duration).truncatingRemainder(dividingBy: 1)
        if phase < 0 { phase += 1 }
        guard let first = frames.first else { return [] }
        if phase <= first.at { return first.v }
        for k in 1..<frames.count where phase <= frames[k].at {
            let a = frames[k - 1], b = frames[k]
            let span = b.at - a.at, u = span <= 0 ? 1 : ease((phase - a.at) / span)
            return zip(a.v, b.v).map { $0 + ($1 - $0) * u }
        }
        return frames.last!.v
    }
}

/// Where each part of the character is at one moment. Lengths are in the 100 x 100 box.
struct S2CharPose: Equatable {
    var bodyScale = CGSize(width: 1, height: 1), bodyDY: CGFloat = 0, bodyDegrees: Double = 0
    /// The body's transform origin: bottom centre (breathe, hop, tilt) or centre (listening).
    var bodyOriginBottom = true
    var eyeScaleY: CGFloat = 1
    var pupil = CGPoint.zero, pupilScale: CGFloat = 1
    var dots = CGPoint.zero, dotsScale: CGFloat = 1
    var inkOffset: CGFloat = 12
    var drop = CGPoint.zero, dropOpacity: Double = 0
    var zz = CGPoint.zero, zzOpacity: Double = 0
    // which parts show
    var showPupil = true, showSlit = true, showInk = false, showSmile = false, showLid = false, showDots = true
    var showShine = true, showZz = false, showDrop = false
    /// Asleep: the eye is closed to the nib outline (a dark outline, no yellow fill), as on the approved S2Icon board.
    var irisOutline = false
}

enum S2CharMotion {
    static let breathe = S2Keyframes([(0, [1, 1]), (0.5, [1.035, 0.975]), (1, [1, 1])], duration: 4)
    static func blink(calm: Bool) -> S2Keyframes {
        S2Keyframes([(0, [1]), (0.88, [1]), (0.92, [0.08]), (0.96, [1]), (1, [1])], duration: calm ? 8 : 4, delay: calm ? -2 : 0)
    }
    static func look(calm: Bool) -> S2Keyframes {
        S2Keyframes([(0, [0, 0]), (0.2, [3, -1]), (0.42, [3, -1]), (0.62, [-3, 1]), (0.84, [-3, 1]), (1, [0, 0])],
                    duration: calm ? 6 : 4, ease: .look)
    }
    static let float = S2Keyframes([(0, [0, 0]), (0.5, [1, -2]), (1, [0, 0])], duration: 3)
    static let voice = S2Keyframes([(0, [1.05]), (0.25, [1.12]), (0.5, [0.97]), (0.75, [1.1]), (1, [1.05])], duration: 3.6)
    static let voiceCalm = S2Keyframes([(0, [1.02]), (0.25, [1.06]), (0.5, [0.99]), (0.75, [1.05]), (1, [1.02])], duration: 3.6)
    /// The voice notch's character while the user speaks: its size follows the voice (S2Swell.speech, 0...1) from 1 to
    /// 1.12 in place of the 3.6 s loop; quiet is 1 (8 December 2026).
    static let voiceMax: CGFloat = 1.12
    static func voiceScale(_ level: CGFloat) -> CGFloat { 1 + (voiceMax - 1) * S2Swell.unit(level) }
    static let fill = S2Keyframes([(0, [12]), (0.6, [0]), (0.85, [0]), (1, [-12])], duration: 2.4)
    static let down = S2Keyframes([(0, [0]), (0.5, [2]), (1, [0])], duration: 2.4)
    static let hop = S2Keyframes([(0, [0]), (0.3, [-7]), (0.55, [0]), (0.68, [-2]), (0.8, [0]), (1, [0])], duration: 1.6, ease: .hop)
    static let tilt = S2Keyframes([(0, [6]), (0.5, [9]), (1, [6])], duration: 3)
    /// The drop falls 7 over the whole loop; its opacity has its own keyframes (CSS eases each property between the
    /// keyframes that name it).
    static let dripMove = S2Keyframes([(0, [0]), (1, [7])], duration: 3)
    static let dripFade = S2Keyframes([(0, [0]), (0.25, [1]), (1, [0])], duration: 3)
    /// "z z": dx, dy over the whole loop; opacity peaks at 30%.
    static let zzMove = S2Keyframes([(0, [0, 0]), (1, [6, -10])], duration: 4)
    static let zzFade = S2Keyframes([(0, [0]), (0.3, [1]), (1, [0])], duration: 4)

    /// The pose for a state at time `t` seconds. `reduceMotion`: every animation stops and the parts keep their still
    /// values (in working the ink shows full). `size` drops the parts too small to read.
    /// `voice`: listening in the voice notch, the user's level 0...1: the size follows it (the eye still looks and blinks).
    static func pose(_ state: S2CharState, calm: Bool, size: CGFloat = S2CharSize.standard, t: Double, reduceMotion: Bool, voice: CGFloat? = nil) -> S2CharPose {
        var p = S2CharPose()
        let move = !reduceMotion
        // the default (idle) rules
        if move {
            let b = breathe.value(t); p.bodyScale = CGSize(width: b[0], height: b[1])
            p.eyeScaleY = CGFloat(blink(calm: calm).value(t)[0])
            let l = look(calm: calm).value(t); p.pupil = CGPoint(x: l[0], y: l[1])
            let f = float.value(t); p.dots = CGPoint(x: f[0], y: f[1])
        }
        switch state {
        case .idle: break
        case .listening:
            p.bodyOriginBottom = false; p.bodyScale = CGSize(width: 1, height: 1)
            if move {
                let s = voice.map(voiceScale) ?? CGFloat((calm ? voiceCalm : S2CharMotion.voice).value(t)[0])
                p.bodyScale = CGSize(width: s, height: s)
                p.dots = .zero; p.dotsScale = CGFloat(S2CharMotion.voice.value(t)[0])
            } else { p.dots = .zero }
        case .working:
            p.showInk = true
            p.inkOffset = move ? CGFloat(fill.value(t)[0]) : 0
            p.pupil = move ? CGPoint(x: 0, y: down.value(t)[0]) : .zero
        case .done:
            p.showPupil = false; p.showSlit = false; p.showSmile = true; p.eyeScaleY = 1; p.pupil = .zero
            p.bodyScale = CGSize(width: 1, height: 1)
            p.bodyDY = move ? CGFloat(hop.value(t)[0]) : 0
        case .wrong:
            p.bodyScale = CGSize(width: 1, height: 1)
            p.bodyDegrees = move ? tilt.value(t)[0] : 0
            p.eyeScaleY = 1
            p.pupil = CGPoint(x: 0, y: 4); p.pupilScale = 0.9
            p.showDrop = true
            if move { p.drop = CGPoint(x: 0, y: dripMove.value(t)[0]); p.dropOpacity = dripFade.value(t)[0] } else { p.dropOpacity = 1 }
        case .asleep:
            p.eyeScaleY = 1; p.pupil = .zero
            // the owner approved S2Icon's asleep (the eye closed to the nib outline), not the CSS lid line
            p.showPupil = false; p.showSlit = false; p.showLid = false; p.irisOutline = true; p.showDots = false
            p.showZz = true
            if move { let z = zzMove.value(t); p.zz = CGPoint(x: z[0], y: z[1]); p.zzOpacity = zzFade.value(t)[0] } else { p.zzOpacity = 1 }
        }
        if calm { p.showDots = false; p.showShine = false }
        if !S2CharSize.showsDots(size) { p.showDots = false }
        if !S2CharSize.showsShine(size) { p.showShine = false }
        if !S2CharSize.showsZz(size) { p.showZz = false }
        return p
    }
}

// MARK: the notch's bottom edge (VSoft2Notch `.s2-wave`, step 7)

/// The bottom edge of the black notch is the live voice level: quarter curves of `corner` at both sides (the sides drop
/// that far), then one smooth swell across the width whose lowest point follows loudness. Lengths in points, y down
/// from the body's bottom. The board's swell runs from about 26 (quiet, flat) to about 70 (loud) in a 72-high box.
enum S2Swell {
    static let corner: CGFloat = 26, loud: CGFloat = 70, box: CGFloat = 72
    /// The record notch's small edge (the board's 329-wide notch): corners of 12, a soft swell to 18.
    static let smallCorner: CGFloat = 12, smallLoud: CGFloat = 18
    /// Smoothing (hand-over: a short attack, a slower release) so it reads as one breathing swell.
    static let attack = 0.05, release = 0.25
    /// The voice notch reacts faster (8 December 2026, the owner: "more reactive"): a 30 ms attack, drawn at up to 30
    /// frames a second while the user speaks (ComposerStrip.level).
    static let speakAttack = 0.03, speakEvery = 1.0 / 30
    /// Where speech sits on the meter's 0...1 (Pill.share: -50 ... -6 dB): a normal voice about 0.45-0.9, room noise
    /// under 0.3. `speech` spreads 0.35...0.85 over the whole travel, so a person speaking uses all of it and silence
    /// is flat (the owner: "the movement in the notch is barely noticeable at all").
    static let speechFrom: CGFloat = 0.35, speechTo: CGFloat = 0.85
    static func speech(_ share: CGFloat) -> CGFloat { unit((unit(share) - speechFrom) / (speechTo - speechFrom)) }
    /// The voice notch's bump: narrower and steeper under the centre than the board's, so a few points of travel read
    /// as motion (still one smooth curve: the controls each side of the lowest point stay level with it).
    static let tightNear: CGFloat = 0.30, tightFar: CGFloat = 0.55
    /// Where the controls sit, as a share of the span from the peak to each side (fitted to the board's paths).
    static let near: CGFloat = 0.42, far: CGFloat = 0.70

    /// A level 0...1; anything not finite (NaN, infinity) is quiet, never the loudest (`min(1, .nan)` is 1).
    static func unit(_ v: CGFloat) -> CGFloat { v.isFinite ? max(0, min(1, v)) : 0 }

    /// One smoothing step from `prev` toward `target` (both 0...1) after `dt` seconds: fast up, slow down.
    static func smooth(_ prev: CGFloat, toward target: CGFloat, dt: Double, attack up: Double = attack) -> CGFloat {
        let t = unit(target), p = unit(prev)
        guard dt.isFinite, dt > 0 else { return p }
        let a = CGFloat(1 - exp(-dt / (t > p ? (up.isFinite && up > 0 ? up : attack) : release)))
        return p + (t - p) * a
    }

    /// Reduce Motion: no smoothing and no movement in between, three still steps (quiet, speaking, loud). A step goes
    /// up at 0.35 / 0.7 and comes back down only under 0.25 / 0.6, so a level near a line never makes it flicker.
    static let steps: [CGFloat] = [0, 0.5, 1]
    static let stepUp: [CGFloat] = [0.35, 0.7], stepDown: [CGFloat] = [0.25, 0.6]
    static func step(_ prev: Int, level: CGFloat) -> Int {
        var s = max(0, min(steps.count - 1, prev))
        let level = unit(level)
        while s < steps.count - 1, level >= stepUp[s] { s += 1 }
        while s > 0, level < stepDown[s - 1] { s -= 1 }
        return s
    }

    /// The depth of the lowest point for a level 0...1: `corner` (flat) at 0, `loud` at 1.
    static func depth(_ level: CGFloat, corner c: CGFloat = corner, loud l: CGFloat = loud) -> CGFloat {
        let cc = c.isFinite ? max(0, c) : 0, ll = l.isFinite ? max(cc, l) : cc
        return cc + (ll - cc) * unit(level)
    }

    /// The edge's points, left to right in drawing order from the right side: the right corner's end, two controls,
    /// the lowest point, two controls, the left corner's start. `peak` is where the lowest point sits, 0...1 across
    /// the span between the corners.
    struct Edge: Equatable {
        var width: CGFloat, corner: CGFloat
        var rightEnd: CGPoint, c1: CGPoint, c2: CGPoint, low: CGPoint, c3: CGPoint, c4: CGPoint, leftStart: CGPoint
    }
    static func edge(width w: CGFloat, depth d: CGFloat, corner c: CGFloat = corner, peak p: CGFloat = 0.5, near nr: CGFloat = near, far fr: CGFloat = far) -> Edge {
        // never self-crossing, never NaN: a width that is not finite is 0, the corner fits in half the width, the depth is
        // at least the corner, the peak sits inside the span
        let w = w.isFinite ? max(0, w) : 0
        let c = c.isFinite ? max(0, min(c, w / 2)) : 0
        let dd = d.isFinite ? max(c, d) : c, pk = p.isFinite ? max(0, min(1, p)) : 0.5
        let span = max(0, w - 2 * c)
        // the controls' shares: finite, 0...1, the near one never past the far one (the curve never crosses itself)
        let fa = nr.isFinite && fr.isFinite ? max(0, min(1, fr)) : far, ne = nr.isFinite && fr.isFinite ? max(0, min(fa, nr)) : near
        let near = ne, far = fa
        func x(_ f: CGFloat) -> CGFloat { c + f * span }
        return Edge(width: w, corner: c,
                    rightEnd: CGPoint(x: w - c, y: c),
                    c1: CGPoint(x: x(pk + far * (1 - pk)), y: c), c2: CGPoint(x: x(pk + near * (1 - pk)), y: dd),
                    low: CGPoint(x: x(pk), y: dd),
                    c3: CGPoint(x: x(pk - near * pk), y: dd), c4: CGPoint(x: x(pk - far * pk), y: c),
                    leftStart: CGPoint(x: c, y: c))
    }
    /// The whole shape under the body, closed along y 0 (the body's bottom): `M0 0 H w V0 Q w c (w-c) c C … Q 0 c 0 0 Z`,
    /// moved down by `top`.
    static func path(width w: CGFloat, depth d: CGFloat, corner c: CGFloat = corner, top: CGFloat = 0, peak: CGFloat = 0.5,
                     near nr: CGFloat = near, far fr: CGFloat = far) -> CGPath {
        let e = edge(width: w, depth: d, corner: c, peak: peak, near: nr, far: fr)
        let ew = e.width, ec = e.corner, y0 = top.isFinite ? top : 0
        func p(_ q: CGPoint) -> CGPoint { CGPoint(x: q.x, y: q.y + y0) }
        let m = CGMutablePath()
        m.move(to: CGPoint(x: 0, y: y0)); m.addLine(to: CGPoint(x: ew, y: y0))
        m.addQuadCurve(to: p(e.rightEnd), control: CGPoint(x: ew, y: y0 + ec))
        m.addCurve(to: p(e.low), control1: p(e.c1), control2: p(e.c2))
        m.addCurve(to: p(e.leftStart), control1: p(e.c3), control2: p(e.c4))
        m.addQuadCurve(to: CGPoint(x: 0, y: y0), control: CGPoint(x: 0, y: y0 + ec))
        m.closeSubpath()
        return m
    }
}

/// A value made from a token once per theme and kept (scroll round, 7 December 2026: Soft 2 colours were parsed from
/// their CSS on every draw). Keyed by the token and by light or dark, in two separate tables, so a light/dark switch or
/// a window drawn in another appearance than the app's asks for the other key and never gets the first theme's value.
/// Safe from any thread.
final class S2Kept<V>: @unchecked Sendable {
    private var light: [S2Token: V] = [:], dark: [S2Token: V] = [:]
    private let lock = NSLock()
    init() {}
    func value(_ t: S2Token, dark d: Bool, make: () -> V) -> V {
        lock.lock(); defer { lock.unlock() }
        if let v = d ? dark[t] : light[t] { return v }
        let v = make()
        if d { dark[t] = v } else { light[t] = v }
        return v
    }
    var count: Int { lock.lock(); defer { lock.unlock() }; return light.count + dark.count }
}
