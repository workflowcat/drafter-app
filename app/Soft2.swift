// Soft 2, the new look: its colours, rounded type and the ledge parts in SwiftUI (hand-over sections 2 and 3, build
// steps 1 to 4). Tables and maths are in app/Soft2Rules.swift; the character in app/Soft2Char.swift; every part side by
// side in app/Soft2Gallery.swift. Nothing in the app uses these yet: the screens move over one by one in later steps.
// Light and dark come from the SwiftUI colour scheme (`S2Palette`), or from the app's appearance for AppKit (`nsColor`).
// Reduce Motion: parts still sink when pressed, but at once, with no animation.
import AppKit
import SwiftUI

enum Soft2 {
    /// A token's colour in one appearance. Read from its CSS once and kept (scroll round, 7 December 2026: it was
    /// parsed again on every draw of every row).
    static func color(_ t: S2Token, dark: Bool) -> Color {
        let key = t.rawValue + (dark ? "|d" : "|l")
        keptLock.lock(); defer { keptLock.unlock() }
        if let c = colorKept[key] { return c }
        let c = t.rgba(dark: dark)
        let v = Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: c.a)
        colorKept[key] = v
        return v
    }
    private static let keptLock = NSLock()
    nonisolated(unsafe) private static var colorKept: [String: Color] = [:]   // behind keptLock
    /// A token as an AppKit colour that follows the appearance it is drawn in (both values read once).
    static func nsColor(_ t: S2Token) -> NSColor {
        let l = t.rgba(dark: false), d = t.rgba(dark: true)
        let light = NSColor(srgbRed: l.r, green: l.g, blue: l.b, alpha: l.a), dark = NSColor(srgbRed: d.r, green: d.g, blue: d.b, alpha: d.a)
        return NSColor(name: NSColor.Name("soft2." + t.rawValue)) { ap in ap.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light }
    }
    /// CSS weight to a system weight.
    static func weight(_ w: Int) -> NSFont.Weight {
        switch w { case ..<450: return .regular; case ..<550: return .medium; case ..<650: return .semibold; case ..<750: return .bold; default: return .heavy }
    }
    static func swiftWeight(_ w: Int) -> Font.Weight {
        switch w { case ..<450: return .regular; case ..<550: return .medium; case ..<650: return .semibold; case ..<750: return .bold; default: return .heavy }
    }
    /// The rounded system font (`ui-rounded`, SF Pro Rounded) for a type role; host-app text keeps the plain font.
    static func nsFont(_ t: S2Type) -> NSFont {
        let base = NSFont.systemFont(ofSize: t.size, weight: weight(t.weight))
        guard t.rounded, let d = base.fontDescriptor.withDesign(.rounded) else { return base }
        return NSFont(descriptor: d, size: t.size) ?? base
    }
    static func font(_ t: S2Type) -> Font {
        let f = Font.system(size: t.size, weight: swiftWeight(t.weight), design: t.rounded ? .rounded : .default)
        return t.tabular ? f.monospacedDigit() : f
    }
    /// The font's own line height, to pad it out to the role's line height.
    /// Kept per size, weight and design: it was measured on every draw of every label (scroll round, 7 December 2026:
    /// the Journal's day heads made a scroll step slower than main's).
    static func naturalLine(_ t: S2Type) -> CGFloat {
        let key = "\(t.size)|\(t.weight)|\(t.rounded)"
        keptLock.lock(); defer { keptLock.unlock() }
        if let v = lineKept[key] { return v }
        let f = nsFont(t)
        let v = (f.ascender - f.descender + f.leading).rounded(.up)
        lineKept[key] = v
        return v
    }
    nonisolated(unsafe) private static var lineKept: [String: CGFloat] = [:]   // behind keptLock
}

/// The tokens for the colour scheme a view is drawn in.
struct S2Palette {
    let dark: Bool
    init(_ scheme: ColorScheme) { dark = scheme == .dark }
    init(dark: Bool) { self.dark = dark }
    subscript(_ t: S2Token) -> Color { Soft2.color(t, dark: dark) }
}

// MARK: type

private struct S2TypeModifier: ViewModifier {
    let t: S2Type
    func body(content: Content) -> some View {
        let extra = max(0, t.line - Soft2.naturalLine(t))
        content
            .font(Soft2.font(t))
            .tracking(t.tracking)
            .textCase(t.upper ? .uppercase : nil)
            .lineSpacing(extra)
            .padding(.vertical, extra / 2)
    }
}

extension View {
    /// A type role from the Soft 2 scale: rounded font, weight, tracking, case, and its line height.
    func s2Type(_ t: S2Type) -> some View { modifier(S2TypeModifier(t: t)) }
}

// MARK: the ledge

private struct S2PressedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// True inside a pressed button, so its key cap sinks with it (`.s2-pressed .s2-kc-on`).
    var s2Pressed: Bool { get { self[S2PressedKey.self] } set { self[S2PressedKey.self] = newValue } }
}

private struct S2LedgeModifier<S: Shape>: ViewModifier {
    let shape: S, face: Color, ledge: S2Ledge, ledgeColor: Color, pressed: Bool
    let down: Double, up: Double
    func body(content: Content) -> some View {
        let at = ledge.at(pressed ? 1 : 0)
        content
            .background(shape.fill(face))
            .background(shape.fill(ledgeColor).offset(y: at.ledge))
            .offset(y: at.drop)
            .padding(.bottom, ledge.room)
            .animation(pressed ? (down > 0 ? .easeOut(duration: down) : nil) : (up > 0 ? .spring(response: up * 2, dampingFraction: 0.62) : nil), value: pressed)
    }
}

extension View {
    /// Sits the view on a hard ledge (`box-shadow: 0 Npx 0`, no blur) and keeps the ledge's room below it, so the layout
    /// does not jump when it sinks. `pressed` sinks the face onto the ledge.
    func s2Ledge<S: Shape>(_ shape: S, face: Color, ledge: S2Ledge, color: Color, pressed: Bool = false,
                           down: Double = 0, up: Double = 0) -> some View {
        modifier(S2LedgeModifier(shape: shape, face: face, ledge: ledge, ledgeColor: color, pressed: pressed, down: down, up: up))
    }
}

// MARK: key cap

/// A key cap (`.s2-kc`): face, text and a 2px ledge; inside the main or ink button a bigger cap of their colours; on
/// the notch a bigger dark cap with a 3px ledge. It sinks to its ledge when pressed or inside a pressed button.
struct S2KeyCap: View {
    enum Style { case plain, onMain, onInk, notch }
    let key: String
    var style: Style = .plain
    var pressed = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.s2Pressed) private var inPressed
    @Environment(\.accessibilityReduceMotion) private var reduce
    init(_ key: String, style: Style = .plain, pressed: Bool = false) { self.key = key; self.style = style; self.pressed = pressed }
    var body: some View {
        let p = S2Palette(scheme)
        let (face, fg, ledge, type, minSize, pad, radius): (S2Token, S2Token, S2Ledge, S2Type, CGSize, S2Insets, CGFloat) = {
            switch style {
            case .plain: return (.kcBg, .kcFg, .keyCap, .keyCap, S2Space.keyCapMin, S2Space.keyCapPad, S2Radius.keyCap)
            case .onMain: return (.mainKc, .kcOnFg, .keyCapOnMain, .keyCapInButton, S2Space.keyCapInButtonMin, S2Space.keyCapPad, S2Radius.keyCap)
            case .onInk: return (.inkKc, .inkKcFg, .keyCapOnInk, .keyCapInButton, S2Space.keyCapInButtonMin, S2Space.keyCapPad, S2Radius.keyCap)
            case .notch: return (.nkcBg, .onNotch, .keyCapNotch, .keyCapNotch, S2Space.keyCapNotchMin, S2Space.keyCapNotchPad, S2Radius.keyCapNotch)
            }
        }()
        let down = pressed || (inPressed && style != .plain && style != .notch)
        Text(key).font(Soft2.font(type)).foregroundStyle(p[fg]).lineLimit(1)
            .padding(EdgeInsets(top: pad.top, leading: pad.leading, bottom: pad.bottom, trailing: pad.trailing))
            .frame(minWidth: minSize.width, minHeight: minSize.height)
            .s2Ledge(RoundedRectangle(cornerRadius: radius, style: .continuous), face: p[face], ledge: ledge, color: p[ledge.color],
                     pressed: down, down: S2Motion.keyDown(reduce: reduce), up: S2Motion.keyUp(reduce: reduce))
            .fixedSize()
            .accessibilityLabel("key \(key)")
    }
}

// MARK: buttons

/// The pill buttons: plain (`--well`), main (the one per surface, Copy), ink (Insert, beside Copy). Big makes it 48px
/// high with 18px words; `footer` gives it 150px and puts the key at the right end.
struct S2ButtonStyle: ButtonStyle {
    enum Kind { case plain, main, ink, smallPill }
    var kind: Kind = .plain
    var big = false
    var footer = false
    var hasKey = false
    /// Draws it pressed whatever the mouse does (the gallery's pressed samples).
    var forcePressed = false
    func makeBody(configuration: Configuration) -> some View {
        Body(kind: kind, big: big, footer: footer, hasKey: hasKey, pressed: configuration.isPressed || forcePressed, label: configuration.label)
    }
    struct Body<L: View>: View {
        let kind: Kind, big: Bool, footer: Bool, hasKey: Bool, pressed: Bool
        let label: L
        @Environment(\.colorScheme) private var scheme
        @Environment(\.accessibilityReduceMotion) private var reduce
        var body: some View {
            let p = S2Palette(scheme)
            let face: S2Token = kind == .main ? .main : kind == .ink ? .solid : .well
            let fg: S2Token = kind == .main ? .onMain : kind == .ink ? .onSolid : .ink
            let ledge: S2Ledge = kind == .main ? .main : kind == .ink ? .ink : .plain
            let type: S2Type = big ? (kind == .plain ? .buttonBig : .buttonBigMain) : (kind == .main ? .buttonMain : kind == .ink ? S2Type(size: 14, line: 20, weight: 700) : .button)
            let pad: S2Insets = big ? S2Space.bigPad : kind == .smallPill ? S2Space.smallPillPad
                : kind == .main ? (hasKey ? S2Space.mainPad : S2Insets(top: 6, trailing: 20, bottom: 6, leading: 16)) : S2Space.buttonPad
            let minH: CGFloat = big ? S2Space.bigMinH : kind == .smallPill ? S2Space.smallPillH : S2Space.buttonMinH
            HStack(spacing: big ? S2Space.bigGap : S2Space.buttonGap) { label }
                .font(Soft2.font(type)).foregroundStyle(p[fg]).lineLimit(1)
                .padding(EdgeInsets(top: pad.top, leading: pad.leading, bottom: pad.bottom, trailing: pad.trailing))
                .frame(minWidth: footer ? S2Space.bigFooterMinW : nil, minHeight: minH)
                .environment(\.s2Pressed, pressed)
                .s2Ledge(Capsule(style: .continuous), face: p[face], ledge: ledge, color: p[ledge.color], pressed: pressed,
                         down: S2Motion.buttonDown(reduce: reduce), up: S2Motion.buttonUp(reduce: reduce))
                .contentShape(Capsule())
                .fixedSize()
        }
    }
}

/// A pill button with its word and, when given, its key cap at the right.
struct S2Button: View {
    let word: String
    var key = ""
    var kind: S2ButtonStyle.Kind = .plain
    var big = false
    var footer = false
    var pressed = false
    var action: () -> Void = {}
    var body: some View {
        Button(action: action) {
            Text(word)
            if footer { Spacer(minLength: 0) }
            if !key.isEmpty { S2KeyCap(key, style: kind == .main ? .onMain : kind == .ink ? .onInk : .plain) }
        }
        .buttonStyle(S2ButtonStyle(kind: kind, big: big, footer: footer, hasKey: !key.isEmpty, forcePressed: pressed))
    }
}

/// A round button (`.s2-round`): 38px on `--well`, or solid; `large` is the 48px solid play button.
struct S2RoundButton: View {
    let symbol: String
    var solid = false
    var large = false
    var pressed = false
    var action: () -> Void = {}
    var body: some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(Style(solid: solid || large, large: large, forcePressed: pressed))
            .accessibilityLabel(symbol)
    }
    struct Style: ButtonStyle {
        let solid: Bool, large: Bool, forcePressed: Bool
        func makeBody(configuration: Configuration) -> some View { Face(solid: solid, large: large, pressed: configuration.isPressed || forcePressed, label: configuration.label) }
    }
    struct Face<L: View>: View {
        let solid: Bool, large: Bool, pressed: Bool, label: L
        @Environment(\.colorScheme) private var scheme
        @Environment(\.accessibilityReduceMotion) private var reduce
        var body: some View {
            let p = S2Palette(scheme), side = large ? S2Space.roundLarge : S2Space.round
            let ledge: S2Ledge = large ? .roundLarge : solid ? .roundSolid : .plain
            label.font(.system(size: large ? 18 : 15, weight: .bold, design: .rounded))
                .foregroundStyle(p[solid ? .onSolid : .ink])
                .frame(width: side, height: side)
                .s2Ledge(Circle(), face: p[solid ? .solid : .well], ledge: ledge, color: p[ledge.color], pressed: pressed,
                         down: S2Motion.buttonDown(reduce: reduce), up: S2Motion.buttonUp(reduce: reduce))
                .contentShape(Circle())
        }
    }
}

// MARK: chip, row, label

/// A round glyph chip, one hue per kind (30px, small 24px); `person` is the solid person chip.
struct S2Chip: View {
    var kind: S2Kind? = nil
    var small = false
    var symbol: String? = nil
    var face: S2Token = .solid, glyph: S2Token = .onSolid
    @Environment(\.colorScheme) private var scheme
    init(_ kind: S2Kind, small: Bool = false) { self.kind = kind; self.small = small }
    private init(entity: S2EntityKind, small: Bool) { kind = nil; self.small = small; symbol = entity.symbol; face = entity.chipFace; glyph = entity.chipGlyph }
    /// The person chip (`.s2-person`, solid) and the project chip (`.s2w-proj`, well).
    static func person(small: Bool = false) -> S2Chip { S2Chip(entity: .person, small: small) }
    static func entity(_ e: S2EntityKind, small: Bool = false) -> S2Chip { S2Chip(entity: e, small: small) }
    var body: some View {
        let p = S2Palette(scheme), side = small ? S2Space.chipSmall : S2Space.chip
        Group {
            if let k = kind, k.symbol == nil {
                S2TextGlyph().stroke(p[k.glyphColor], style: StrokeStyle(lineWidth: 2 * side * 0.5 / 24, lineCap: .round, lineJoin: .round))
                    .frame(width: side * 0.5, height: side * 0.5)
            } else {
                Image(systemName: kind?.symbol ?? symbol ?? "circle")
                    .font(.system(size: side * 0.44, weight: .semibold, design: .rounded))
                    .foregroundStyle(p[kind?.glyphColor ?? glyph])
            }
        }
            .frame(width: side, height: side)
            .background(Circle().fill(p[kind?.fill ?? face]))
            .accessibilityLabel(kind?.rawValue ?? symbol ?? "")
    }
}

/// The text chip's "T" (the boards' line glyph, 24 x 24 box).
struct S2TextGlyph: Shape {
    static let unit = S2SVGPath.parse(S2Kind.textGlyph)!
    func path(in r: CGRect) -> Path {
        let k = min(r.width, r.height) / 24
        return Path(Self.unit).applying(CGAffineTransform(translationX: r.minX, y: r.minY).scaledBy(x: k, y: k))
    }
}

/// One row (`.s2-row`): chip, one line of words, the time at the right. `lift` makes it the chosen row: a tinted pill
/// raised on its ledge (`.s2-sel`, `.s2-sel-flat`), its words bold. Never an outline.
struct S2Row: View {
    let kind: S2Kind
    let words: String
    var time = ""
    var lift: S2Lift? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        let p = S2Palette(scheme), pad = S2Space.rowPad
        HStack(spacing: S2Space.rowGap) {
            S2Chip(kind)
            Text(words).s2Type(lift == nil ? .row : .rowChosen).foregroundStyle(p[.ink]).lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !time.isEmpty { Text(time).s2Type(.time).foregroundStyle(p[.g2]) }
        }
        .padding(EdgeInsets(top: pad.top, leading: pad.leading, bottom: pad.bottom, trailing: pad.trailing))
        .frame(minHeight: S2Space.rowMinH)
        .background {
            if let l = lift {
                Capsule(style: .continuous).fill(p[l.ledge.color]).offset(y: l.ledge.rest)
                Capsule(style: .continuous).fill(p[.selT])
            }
        }
        .scaleEffect(lift?.scale ?? 1)
        .rotationEffect(.degrees(lift?.degrees ?? 0))
        .offset(y: lift?.dy ?? 0)
        .zIndex(lift == nil ? 0 : 1)
        .animation(reduce ? nil : .spring(response: 0.32, dampingFraction: 0.7), value: lift)
    }
}

/// A section label (`.s2-label`): 12/16 800, uppercase, tracked, `--g2`.
struct S2Label: View {
    let text: String
    @Environment(\.colorScheme) private var scheme
    init(_ text: String) { self.text = text }
    var body: some View {
        let pad = S2Space.labelPad
        Text(text).s2Type(.label).foregroundStyle(S2Palette(scheme)[.g2])
            .padding(EdgeInsets(top: pad.top, leading: pad.leading, bottom: pad.bottom, trailing: pad.trailing))
    }
}
