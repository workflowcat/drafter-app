// A person's e-mail address from its start (6 December 2026, the user: "type emails very quickly"), pure. Two ways
// in, both with an `@` typed, so an ordinary word never sets it off; all local (data/entities.json), nothing is sent.
// - the start of an address the store holds: `ana@ex`, `ana.ex@` -> the chip offers the whole address;
// - a name and `@`: `ana@`, `example@`, `ганна@` -> the first address of the person with that name (an exact name,
//   alias or case form first, then a name that starts so; warmest first).
// Tab swaps what was typed for the address. Never a private record, never while the token already is a whole address.
// Tests: tests/email_rules.swift.
import Foundation

struct EmailTyped: Equatable {
    let old: String       // the token before the caret: `ana@ex`
    let local: String     // `ana`
    let domain: String    // `ex`, or empty right after the `@`
}

struct EmailOffer: Equatable {
    let index: Int        // the record
    let old: String
    let address: String
    let byName: Bool      // found by the person's name, not by the address
}

enum EmailRules {
    private static let rx = try! NSRegularExpression(pattern: #"(?:^|[\s(\[<«"',;:])(([\p{L}\p{N}][\p{L}\p{N}._%+'’ʼ-]{1,63})@([A-Za-z0-9.-]{0,60}))$"#)

    /// The end of the line before the caret, read as the start of an address, or nil.
    static func parse(_ before: String) -> EmailTyped? {
        let line = before.components(separatedBy: "\n").last ?? ""
        guard line.contains("@"), let m = rx.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let tok = Range(m.range(at: 1), in: line), let l = Range(m.range(at: 2), in: line), let d = Range(m.range(at: 3), in: line) else { return nil }
        return EmailTyped(old: String(line[tok]), local: String(line[l]), domain: String(line[d]))
    }

    private static func emails(_ e: Entity) -> [String] {
        (e.handles?["email"] ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.contains("@") }
    }
    private static func usable(_ e: Entity) -> Bool { (e.kind == "person" || e.kind == "org") && !e.isPrivate }
    private static func warmer(_ a: Entity, _ b: Entity) -> Bool {
        (a.heat ?? 0) != (b.heat ?? 0) ? (a.heat ?? 0) > (b.heat ?? 0) : a.name < b.name
    }

    /// The address to offer for what was typed, or nil: no one, or the address is already whole.
    static func offer(_ before: String, in store: EntityStore) -> EmailOffer? {
        guard let t = parse(before) else { return nil }
        let typed = t.old.lowercased()
        // 1. the start of a stored address
        var best: (Int, String)? = nil
        for (i, e) in store.records.enumerated() where usable(e) {
            for a in emails(e) {
                let low = a.lowercased()
                if low == typed { return nil }
                guard low.hasPrefix(typed) else { continue }
                if let b = best {
                    let eb = store.records[b.0]
                    if i == b.0 || !warmer(e, eb) { continue }
                }
                best = (i, a)
            }
        }
        if let (i, a) = best { return EmailOffer(index: i, old: t.old, address: a, byName: false) }
        // 2. a name and `@`
        guard t.domain.isEmpty, t.local.count >= 2, t.local.contains(where: { $0.isLetter }) else { return nil }
        for i in EntityRules.find(t.local, in: store, limit: 24) {
            let e = store.records[i]
            guard usable(e), let a = emails(e).first else { continue }
            return EmailOffer(index: i, old: t.old, address: a, byName: true)
        }
        return nil
    }

    /// The chip's words: "Ana Example · ana@example.test".
    static func chip(_ o: EmailOffer, in store: EntityStore) -> String { store.records[o.index].name + " · " + o.address }
}
