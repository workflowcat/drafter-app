// Soft 2 entities (hand-over section 3, build step 5): recognised people and projects as soft clickable pills, the
// underline form for names in running speech, a search hit, and the entity card with its related rows. Parts only:
// no screen uses them yet and nothing here looks anything up; the caller passes the name and the rows.
import AppKit
import SwiftUI

/// An entity pill (`.s2-ent`): a soft pill with a tiny glyph; `open` while its card shows (tinted, small ledge);
/// `inChosenRow` turns it paper and heavier; `large` is the entity page's pill. Clicking it runs `action`.
struct S2EntityPill: View {
    enum Size { case normal, small, large }
    let name: String
    var kind: S2EntityKind = .person
    var open = false
    var inChosenRow = false
    var size: Size = .normal
    /// The words' type when the pill sits in running text (it takes the text's size).
    var type: S2Type = .row
    var action: () -> Void = {}
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        let look = S2EntityLook.of(open: open, inChosenRow: inChosenRow, large: size == .large)
        let pad = size == .small ? S2EntitySpace.smallPad : size == .large ? S2EntitySpace.largePad : S2EntitySpace.pillPad
        let base = size == .large ? S2Type(size: 15, line: 32, weight: 700) : type
        let t = S2Type(size: base.size, line: base.line, weight: look.weight ?? (size == .small ? 600 : base.weight))
        Button(action: action) {
            HStack(spacing: S2EntitySpace.pillGap) {
                Image(systemName: kind.symbol).font(.system(size: S2EntitySpace.glyph * 0.8, weight: .semibold, design: .rounded))
                    .foregroundStyle(p[.g1]).frame(width: S2EntitySpace.glyph, height: S2EntitySpace.glyph)
                Text(name).s2Type(t).foregroundStyle(p[.ink]).lineLimit(1)
            }
            .padding(EdgeInsets(top: pad.top, leading: pad.leading, bottom: pad.bottom, trailing: pad.trailing))
            .background {
                if let l = look.ledge { Capsule(style: .continuous).fill(p[l]).offset(y: look.ledgeHeight) }
                Capsule(style: .continuous).fill(p[look.ground])
            }
            .padding(.bottom, look.ledgeHeight)
            .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(kind.word) \(name)\(open ? ", open" : "")")
    }
}

/// One piece of running text: plain words, a name underlined (`.s2-ment`), a search hit (`.s2n-hit`) or a pill.
enum S2Piece: Hashable {
    case words(String), mention(String), hit(String), entity(String, S2EntityKind)
}

/// A line of running text with names underlined, hits marked and entity pills inline, on one baseline.
struct S2RunningText: View {
    let pieces: [S2Piece]
    var type = S2Type(size: 16, line: 24, weight: 500)
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        let font = Soft2.nsFont(type)
        // the bar's middle sits underline-offset + half its thickness under the baseline
        let barMid = S2EntitySpace.underlineOffset + S2EntitySpace.underline / 2
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                switch piece {
                case .words(let w):
                    Text(w).font(Soft2.font(type)).foregroundStyle(p[.ink])
                case .mention(let w):
                    Text(w).font(Soft2.font(type)).foregroundStyle(p[.ink])
                        .background(alignment: .bottom) {
                            Rectangle().fill(p[.entU]).frame(height: S2EntitySpace.underline)
                                .offset(y: barMid - (-font.descender + font.leading) + S2EntitySpace.underline / 2)
                        }
                case .hit(let w):
                    Text(w).font(Soft2.font(S2Type(size: type.size, line: type.line, weight: 700))).foregroundStyle(p[.ink])
                        .padding(.horizontal, S2EntitySpace.hitPadX)
                        .background {
                            RoundedRectangle(cornerRadius: S2EntitySpace.hitRadius, style: .continuous).fill(p[.selS]).offset(y: S2EntitySpace.hitLedge)
                            RoundedRectangle(cornerRadius: S2EntitySpace.hitRadius, style: .continuous).fill(p[.selT])
                        }
                case .entity(let name, let k):
                    S2EntityPill(name: name, kind: k, type: type)
                }
            }
        }
        .fixedSize()
    }
}

/// One related row in the card (`.s2-row-e`): small chip, one line, time.
struct S2EntityRow: View {
    let kind: S2Kind
    let words: String
    var time = ""
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme), pad = S2EntitySpace.rowPad
        HStack(spacing: S2EntitySpace.rowGap) {
            S2Chip(kind, small: true)
            Text(words).s2Type(S2EntitySpace.rowWords).foregroundStyle(p[.ink]).lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !time.isEmpty { Text(time).s2Type(.time).foregroundStyle(p[.g2]) }
        }
        .padding(EdgeInsets(top: pad.top, leading: pad.leading, bottom: pad.bottom, trailing: pad.trailing))
        .frame(minHeight: S2EntitySpace.rowMinH)
    }
}

/// The entity card (`.s2-ecard`): head with chip, name and kind; "Related" rows; an optional foot hint with key caps.
/// It floats on a 6px ledge with the soft drop; the tail points up at the pill it came from.
struct S2EntityCard: View {
    struct Related: Hashable { let kind: S2Kind; let words: String; var time = "" }
    let name: String
    var kind: S2EntityKind = .person
    var related: [Related] = []
    /// Key caps and words for the foot (the board shows ⌘↩ "Search everything with <name>"; that key is not decided).
    var foot: (keys: [String], words: String)? = nil
    var width: CGFloat = S2EntitySpace.cardW
    var tailLeft: CGFloat? = S2EntitySpace.tailLeft
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme), pad = S2EntitySpace.cardPad, hp = S2EntitySpace.headPad, lp = S2EntitySpace.labelPad
        let drop = S2Drop.entityCard
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: S2EntitySpace.headGap) {
                S2Chip.entity(kind)
                Text(name).s2Type(S2EntitySpace.name).foregroundStyle(p[.ink]).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Text(kind.word).s2Type(.small).foregroundStyle(p[.g2])
            }
            .padding(EdgeInsets(top: hp.top, leading: hp.leading, bottom: hp.bottom, trailing: hp.trailing))
            if !related.isEmpty {
                Text("Related").s2Type(.label).foregroundStyle(p[.g2])
                    .padding(EdgeInsets(top: lp.top, leading: lp.leading, bottom: lp.bottom, trailing: lp.trailing))
                ForEach(related, id: \.self) { r in S2EntityRow(kind: r.kind, words: r.words, time: r.time) }
            }
            if let f = foot {
                let fp = S2EntitySpace.footPad
                HStack(spacing: 5) {
                    ForEach(f.keys, id: \.self) { S2KeyCap($0) }
                    Text(f.words).s2Type(S2EntitySpace.hint).foregroundStyle(p[.g2]).padding(.leading, 3).lineLimit(1)
                }
                .padding(EdgeInsets(top: fp.top + 2, leading: fp.leading, bottom: fp.bottom, trailing: fp.trailing))
            }
        }
        .padding(EdgeInsets(top: pad.top, leading: pad.leading, bottom: pad.bottom, trailing: pad.trailing))
        .frame(width: width, alignment: .leading)
        .background(alignment: .topLeading) {
            if let x = tailLeft {
                RoundedRectangle(cornerRadius: S2Radius.entityCardTail, style: .continuous).fill(p[.ecard])
                    .frame(width: S2EntitySpace.tail, height: S2EntitySpace.tail).rotationEffect(.degrees(45))
                    .offset(x: x, y: S2EntitySpace.tailTop)
            }
        }
        .background {
            let shape = RoundedRectangle(cornerRadius: S2Radius.entityCard, style: .continuous)
            ZStack {
                shape.fill(p[.drop]).blur(radius: drop.blur / 2).offset(y: drop.y)
                shape.fill(p[.depth]).offset(y: drop.ledge)
                shape.fill(p[.ecard])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(kind.word) \(name)")
    }
}
