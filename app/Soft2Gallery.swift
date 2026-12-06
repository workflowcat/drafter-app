// Soft 2 gallery (dev only): every token swatch, the type scale, the ledge parts, chips, rows, the selection pill, the
// character in every state, size and calm, and the menu-bar icon, in one appearance. Nothing in the app opens it; it is
// drawn to PNG by tests/render_soft2_gallery.sh to check against the S2Rules and S2Icon boards. All words are made up.
import SwiftUI

struct Soft2Gallery: View {
    var dark = false
    /// Which moment of the character's loops to draw for each state (a frame where the state reads clearly).
    static let stillTime: [S2CharState: Double] = [.idle: 1.2, .listening: 0.9, .working: 1.7, .done: 0.48, .wrong: 0.9, .asleep: 1.2]

    var body: some View {
        let p = S2Palette(dark: dark)
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                S2Character(state: .idle, size: 48, time: 1.2)
                Text("Soft 2: the parts").s2Type(.pageTitle).foregroundStyle(p[.ink])
                Text("Drafter, \(dark ? "dark" : "light") theme. Values from app/Soft2Rules.swift.").s2Type(.small).foregroundStyle(p[.g2])
            }
            HStack(alignment: .top, spacing: 22) {
                VStack(alignment: .leading, spacing: 22) {
                    card("Palette, light and dark") { swatches(S2Token.palette) }
                    card("Group sheets and hard-coded") { swatches(Self.groupTokens) }
                }.frame(width: 640)
                VStack(alignment: .leading, spacing: 22) {
                    card("Type, ui-rounded") { typeScale(p) }
                    card("Parts, drawn once") { parts(p) }
                    card("Entities") { entities(p) }
                }.frame(width: 600)
            }
            card("Character: the short nib, every state") { character(p) }
        }
        .padding(32)
        .frame(width: 1326, alignment: .topLeading)
        .background(p[.desk])
        .environment(\.colorScheme, dark ? .dark : .light)
    }

    static let groupTokens: [(S2Token, String)] = [
        (.s2cGhost, "Ghost"), (.s2cGhostU, "Ghost line"), (.s2cNew, "New words"), (.s2pBar, "Level bar"), (.s2pBar2, "Level bar 2"),
        (.s2pDim, "Capture dim"), (.s2pPlan, "Plan"), (.s2pBlk, "Block"), (.s2pThem2, "Them 2"), (.s2pShade, "Shade"),
        (.s2wOff, "Switch off"), (.s2wKnobLedge, "Knob ledge"), (.cShine, "Shine"), (.nibf, "Nib fill"), (.nibh, "Nib hole"),
        (.icInk, "Icon ink"), (.icRim, "Icon rim"), (.icGrey, "Icon grey"), (.icOrange, "Icon orange"), (.icIndigo, "Icon indigo"),
        (.icNib, "Icon nib"), (.icCream, "Icon cream"), (.icLedge, "Icon ledge"),
        (.winRed, "Window red"), (.winYellow, "Window yellow"), (.winGreen, "Window green"), (.notchMainLedge, "Notch main ledge"),
        (.notchClip, "Notch clip"), (.notchClipGlyph, "Notch clip glyph"), (.ecard, "Entity card"), (.kcOnFg, "Key on main"),
    ]

    // MARK: pieces

    private func card<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        let p = S2Palette(dark: dark)
        return VStack(alignment: .leading, spacing: 8) {
            S2Label(title).padding(.leading, -12)
            content()
        }
        .padding(EdgeInsets(top: 10, leading: 22, bottom: 22, trailing: 22))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: S2Radius.pane, style: .continuous).fill(p[.paper]))
    }

    private func swatches(_ list: [(S2Token, String)]) -> some View {
        let p = S2Palette(dark: dark)
        let cols = [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)]
        return LazyVGrid(columns: cols, alignment: .leading, spacing: 8) {
            ForEach(list.indices, id: \.self) { i in
                let (t, name) = list[i]
                HStack(spacing: 6) {
                    ForEach([false, true], id: \.self) { d in
                        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Soft2.color(t, dark: d))
                            .frame(width: 22, height: 22)
                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(p[.line], lineWidth: 1))
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).font(Soft2.font(S2Type(size: 12.5, line: 16, weight: 800))).foregroundStyle(p[.ink])
                        Text(short(t.css.light) + " " + short(t.css.dark)).font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(p[.g2]).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: S2Radius.card, style: .continuous).fill(p[.well]))
    }
    private func short(_ css: String) -> String { css.replacingOccurrences(of: "rgba", with: "") }

    private func typeScale(_ p: S2Palette) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(S2Type.scale.indices, id: \.self) { i in
                let (name, t) = S2Type.scale[i]
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text("\(Int(t.size))/\(Int(t.line)) · \(t.weight)").font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(p[.g2]).frame(width: 92, alignment: .leading)
                    Text(name).s2Type(t).foregroundStyle(p[.ink])
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text("13/18 · 600").font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(p[.g2]).frame(width: 92, alignment: .leading)
                Text("Times 9:05 10:41 12:00").s2Type(.time).foregroundStyle(p[.g2])
                Text("Key").s2Type(.keyCap).foregroundStyle(p[.g1])
                Text("Title 28").s2Type(.pageTitle).foregroundStyle(p[.ink])
            }
        }
    }

    private func line<C: View>(_ name: String, _ p: S2Palette, @ViewBuilder _ content: () -> C) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(name).s2Type(S2Type(size: 13, line: 18, weight: 700)).foregroundStyle(p[.g1]).frame(width: 74, alignment: .leading)
            content()
        }
    }

    private func parts(_ p: S2Palette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            line("Row", p) {
                VStack(spacing: 6) {
                    S2Row(kind: .voice, words: "Ask Ana Example about Friday", time: "9:14")
                    S2Row(kind: .clip, words: "Room 12, second floor, after 5", time: "9:02", lift: .sel)
                    S2Row(kind: .text, words: "Notes for the Tuesday call", time: "8:40")
                    S2Row(kind: .screen, words: "Budget sheet, page two", time: "8:21", lift: .flat)
                }
            }
            line("Chips", p) {
                HStack(spacing: 8) {
                    ForEach(S2Kind.allCases, id: \.self) { S2Chip($0) }
                    S2Chip.person()
                    ForEach(S2Kind.allCases, id: \.self) { S2Chip($0, small: true) }
                }
            }
            line("Key caps", p) {
                HStack(spacing: 8) {
                    S2KeyCap("esc"); S2KeyCap("⌘"); S2KeyCap("⌘C", style: .onMain); S2KeyCap("↩", style: .onInk)
                    S2KeyCap("esc", pressed: true)
                    HStack(spacing: 8) { S2KeyCap("↩", style: .notch); S2KeyCap("esc", style: .notch) }
                        .padding(EdgeInsets(top: 6, leading: 10, bottom: 4, trailing: 10))
                        .background(Capsule().fill(p[.notch]))
                }
            }
            line("Buttons", p) {
                HStack(spacing: 10) {
                    S2Button(word: "Copy", key: "⌘C", kind: .main)
                    S2Button(word: "Insert", key: "↩", kind: .ink)
                    S2Button(word: "1×", kind: .smallPill)
                    S2Button(word: "Share", kind: .main)
                    S2Button(word: "Later")
                }
            }
            line("Big", p) {
                HStack(spacing: 10) {
                    S2Button(word: "Copy", key: "⌘C", kind: .main, big: true, footer: true)
                    S2Button(word: "Insert", key: "↩", kind: .ink, big: true, footer: true)
                }
            }
            line("Round", p) {
                HStack(spacing: 10) {
                    S2RoundButton(symbol: "backward.fill"); S2RoundButton(symbol: "forward.fill", solid: true)
                    S2RoundButton(symbol: "play.fill", large: true)
                }
            }
            line("Pressed", p) {
                HStack(spacing: 10) {
                    S2Button(word: "Copy", key: "⌘C", kind: .main, pressed: true)
                    S2Button(word: "Insert", key: "↩", kind: .ink, pressed: true)
                    S2Button(word: "Later", pressed: true)
                    S2RoundButton(symbol: "pause.fill", large: true, pressed: true)
                    Text("sinks onto its ledge").s2Type(.small).foregroundStyle(p[.g2])
                }
            }
        }
    }

    private func entities(_ p: S2Palette) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            line("Pills", p) {
                HStack(spacing: 8) {
                    S2EntityPill(name: "Ana Example")
                    S2EntityPill(name: "Garden plan", kind: .project)
                    S2EntityPill(name: "Ben Sample", open: true)
                    S2EntityPill(name: "Ana", size: .small, type: .small)
                }
            }
            line("Large", p) {
                HStack(spacing: 8) {
                    S2EntityPill(name: "Garden plan", kind: .project, size: .large)
                    S2Row(kind: .voice, words: "Call with", time: "4:10", lift: .flat)
                        .overlay(alignment: .leading) { S2EntityPill(name: "Ana Example", inChosenRow: true, type: .rowChosen).padding(.leading, 120).padding(.bottom, 2) }
                }
            }
            line("In words", p) {
                HStack(spacing: 12) {
                    S2RunningText(pieces: [.words("Ask "), .mention("Ana Example"), .words(" about the "), .hit("plan")])
                    Text("mention, search hit").s2Type(.small).foregroundStyle(p[.g2])
                }
            }
            line("In a line", p) {
                S2RunningText(pieces: [.words("Lunch with "), .entity("Ben Sample", .person), .words(" on "), .entity("Garden plan", .project)])
            }
            line("Card", p) {
                S2EntityCard(name: "Ana Example", related: [
                    .init(kind: .voice, words: "This recording", time: "Thu"),
                    .init(kind: .voice, words: "Ask Ana Example about the garden plan", time: "Mon"),
                    .init(kind: .clip, words: "Room 12, second floor, after 5", time: "Fri"),
                    .init(kind: .link, words: "example.com/garden-plan", time: "Mon"),
                ], foot: (["⌘", "↩"], "Search everything with Ana Example"))
                .padding(.top, 14).padding(.bottom, 30)
            }
        }
    }

    private func character(_ p: S2Palette) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(S2CharState.allCases, id: \.self) { s in
                    VStack(spacing: 8) {
                        S2Character(state: s, size: 96, time: Self.stillTime[s])
                        HStack(alignment: .bottom, spacing: 14) {
                            S2Character(state: s, size: 48, time: Self.stillTime[s])
                            S2Character(state: s, size: 48, calm: true, time: Self.stillTime[s])
                            S2Character(state: s, size: 24, calm: true, time: Self.stillTime[s])
                        }
                        Text(s.rawValue.capitalized).s2Type(S2Type(size: 13, line: 18, weight: 800)).foregroundStyle(p[.ink])
                        Text("full 96, 48 · calm 48, 24").s2Type(.small).foregroundStyle(p[.g2])
                    }
                    .padding(EdgeInsets(top: 22, leading: 10, bottom: 12, trailing: 10))
                    .frame(width: 186)
                    .background(RoundedRectangle(cornerRadius: S2Radius.card, style: .continuous).fill(p[.host]))
                }
            }
            HStack(alignment: .bottom, spacing: 22) {
                ForEach(S2CharSize.all, id: \.self) { s in
                    VStack(spacing: 6) {
                        S2Character(state: .idle, size: s, time: 1.2)
                        Text("\(Int(s))").s2Type(.time).foregroundStyle(p[.g2])
                    }
                }
                VStack(spacing: 6) {
                    S2Character(state: .working, size: 48, reduceMotion: true)
                    Text("still").s2Type(.time).foregroundStyle(p[.g2])
                }
            }
            HStack(alignment: .center, spacing: 18) {
                Text("Menu bar").s2Type(S2Type(size: 13, line: 18, weight: 700)).foregroundStyle(p[.g1])
                S2MenuNibShape().fill(p[.ink]).frame(width: 16, height: 16)
                    .padding(8).background(RoundedRectangle(cornerRadius: 8).fill(p[.bar]))
                S2MenuNibShape().fill(p[.ink]).frame(width: 48, height: 48)
                    .padding(14).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(p[.bar]))
                S2MenuNibShape().fill(Color.white).frame(width: 48, height: 48)
                    .padding(14).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black))
                Text("1x and 3x, one colour template").s2Type(.small).foregroundStyle(p[.g2])
                Spacer()
                HStack(spacing: 10) {
                    S2Character(state: .listening, size: 32, calm: true, time: 0.9)
                    Text("Listening").s2Type(S2Type(size: 15, line: 18, weight: 700)).foregroundStyle(p[.onNotch])
                    Spacer()
                    Text("0:07").s2Type(.time).foregroundStyle(p[.onNotch])
                }
                .padding(.horizontal, 16).frame(width: 260, height: 52)
                .background(UnevenRoundedRectangle(bottomLeadingRadius: 26, bottomTrailingRadius: 26).fill(p[.notch]))
            }
        }
    }
}
