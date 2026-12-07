// swift-runner: skip (built twice by tests/pick_output_vs_main.sh: once with this branch's app/PickRules.swift, once with main's)
// Prints what Pick parts copies, keeps and inserts for made-up texts at every level, picked by clicks and by keys, so
// the two builds can be compared byte for byte. Made-up text only.
import Foundation

@main
enum PickOutputDriver {
    static let texts = [
        "We moved the studio meeting to Thursday. Ana Example books the big room. The heating works again, so bring nothing warm.\n\nThe budget for the winter fair grew by 2.5 percent, e.g. for the stands. Sam Sample asks whether we still need the van. If not, he cancels it by Monday.\n\nDrawings are at https://example.com/fair/drawings. Questions go to the fair chat.",
        "Packing for the fair:\n- two folding tables\n- extension cords, the long ones\n- price cards in two languages\n1. call the venue about parking\n2. print 40 flyers\n- [ ] spare batteries\n  for the card reader",
        "Rent for December: 18 500 грн, due 2026-12-05.\nDeposit back: $400 on 20 листопада.\nContract: https://example.com/docs/lease.pdf\nLandlord: owner@example.org, after 18:00 only.\nNext review on March 1, 2027.",
        "| Item | Qty |\n|---|---|\n| Tables | 2 |\n| Cords | 4 |\n\nA plain line after the table. Another one, i.e. the last.",
        "Короткий текст. Друге речення, напр. з прикладом. Третє речення?\nНовий рядок без крапки\nі продовження з малої літери.",
        "One line only",
        "",
    ]
    static func line(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\n", with: "\\n") }

    static func main() {
        var out: [String] = []
        func effect(_ e: PickEffect) -> String {
            switch e {
            case .none: return "none"; case .redraw: return "redraw"; case .close: return "close"
            case .save(let s): return "save:" + line(s); case .insert(let s): return "insert:" + line(s)
            case .saveRest(let s): return "rest:" + line(s); case .nothing(let w): return "nothing:" + w
            }
        }
        for (ti, t) in texts.enumerated() {
            out.append("text \(ti) start \(PickRules.levelId(PickRules.startLevel(t))) worth \(PickRules.worthPicking(t))")
            for l in PickLevel.allCases {
                let ps = PickRules.split(t, l)
                out.append("  \(PickRules.levelId(l)) \(ps.count) " + ps.map { "\($0.range.location),\($0.range.length)" }.joined(separator: " "))
                let n = ps.count
                let picks: [Set<Int>] = [[], [0], PickRules.all(n), Set(stride(from: 0, to: n, by: 2)), n > 2 ? [1, n - 1] : [], PickRules.toEnd(from: n / 2, n)]
                for p in picks where p.allSatisfy({ $0 < n }) {
                    let ids = p.sorted().map(String.init).joined(separator: ",")
                    out.append("    [\(ids)] result " + line(PickRules.result(t, ps, p, l)))
                    out.append("    [\(ids)] nomarks " + line(PickRules.result(t, ps, p, l, marks: false)))
                    out.append("    [\(ids)] rest " + line(PickRules.rest(t, ps, p)))
                }
                // the panel's own path: clicks, keys and the three ways out
                for keys: [PickKey] in [[.enter], [.space, .enter], [.space, .down, .space, .cmdEnter], [.down, .shiftDown, .optEnter],
                                        [.toEnd, .enter], [.char("a"), .cmdEnter], [.char("m"), .char("a"), .enter], [.space, .undo, .enter],
                                        [.char("/"), .char("t"), .char("h"), .enter, .char("a"), .enter], [.char("3"), .space, .enter], [.esc]] {
                    var s = PickState(text: t, level: l)
                    if n > 1 { s.click(n - 1) }
                    let effects = keys.map { effect(s.key($0)) }
                    out.append("    keys \(keys.count): " + effects.joined(separator: " | "))
                }
            }
        }
        print(out.joined(separator: "\n"))
    }
}
