// A person's e-mail address from its start (6 December 2026, the user: "type emails very quickly"), pure. Two ways
// in, both with an `@` typed, so an ordinary word never sets it off; all local (data/entities.json), nothing is sent.
// - the start of an address the store holds: `ana@ex`, `ana.ex@` -> the chip offers the whole address;
// - a name and `@`: `ana@`, `example@`, `ганна@` -> the address of the person with that name (an exact name, alias or
//   case form first, then a name that starts so).
// Only a single answer is offered: one person, one address. When what was typed fits several people, or several
// addresses of one person, there is no chip; the `;` people list is where the user chooses.
// Tab swaps what was typed for the address. Never a private record, never while the token already is a whole address,
// never inside a URL (`https://host:ana@`, `mailto:a@example.test,ana@`) or right after a quote of any kind, never in a terminal, a code editor,
// a coding agent's app or a skipped app.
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
    // the token starts the line or follows a space or one of ( [ < , ; and never a quote of any kind (" ' « „ “) or a
    // colon: an unfinished string and `user:password@host` are not a person being written to
    private static let rx = try! NSRegularExpression(pattern: #"(?:^|[\s(\[<,;])(([\p{L}\p{N}][\p{L}\p{N}._%+'’ʼ-]{1,63})@([A-Za-z0-9.-]{0,60}))$"#)
    /// Terminals, code editors and coding agents' apps (RefRules) and the other editors and terminals the app knows by
    /// name: text there is code or a command, where `name@` is a login, a remote or a decorator.
    static let codeApps: Set<String> = Set(RefRules.terminals + RefRules.agentApps + [
        "io.alacritty", "co.zeit.hyper", "org.tabby", "com.sublimetext.4", "com.panic.Nova", "com.barebones.bbedit", "com.vscodium"])

    /// The chip may show in this app: not a terminal, a code editor (JetBrains too), a coding agent or a skipped app.
    static func allowed(bundle: String?, skip: [String] = []) -> Bool {
        guard let b = bundle, !b.isEmpty else { return true }
        return !codeApps.contains(b) && !skip.contains(b) && !b.hasPrefix("com.jetbrains.")
    }

    /// The end of the line before the caret, read as the start of an address, or nil.
    static func parse(_ before: String) -> EmailTyped? {
        let line = before.components(separatedBy: "\n").last ?? ""
        guard line.contains("@"), let m = rx.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let tok = Range(m.range(at: 1), in: line), let l = Range(m.range(at: 2), in: line), let d = Range(m.range(at: 3), in: line) else { return nil }
        // part of a URL: `//` or a scheme's colon anywhere in the run of characters the token ends (https://host/(ana@,
        // ssh://ana@, mailto:first@example.test,ana@)
        let run = line[..<tok.lowerBound].split(omittingEmptySubsequences: false, whereSeparator: { $0.isWhitespace }).last ?? ""
        if run.contains("//") || run.contains(":") { return nil }
        return EmailTyped(old: String(line[tok]), local: String(line[l]), domain: String(line[d]))
    }

    private static func emails(_ e: Entity) -> [String] {
        (e.handles?["email"] ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.contains("@") }
    }
    private static func usable(_ e: Entity) -> Bool { (e.kind == "person" || e.kind == "org") && !e.isPrivate }

    /// The address to offer for what was typed, or nil: no one, the address is already whole, or more than one answer
    /// (several people, or several addresses of the one person).
    static func offer(_ before: String, in store: EntityStore) -> EmailOffer? {
        guard let t = parse(before) else { return nil }
        let typed = t.old.lowercased()
        // 1. the start of a stored address: one record and one address of it, or nothing (an address two records
        //    share has two owners, and the chip would name only one)
        var found: (Int, String)? = nil
        for (i, e) in store.records.enumerated() where usable(e) {
            for a in emails(e) {
                let low = a.lowercased()
                if low == typed { return nil }
                guard low.hasPrefix(typed) else { continue }
                if let f = found, f.0 != i || f.1.lowercased() != low { return nil }
                if found == nil { found = (i, a) }
            }
        }
        if let (i, a) = found { return sole(i, a, t, byName: false, in: store) }
        // 2. a name and `@`: the one person or company with that name, when they have one address
        guard t.domain.isEmpty, t.local.count >= 2, t.local.contains(where: { $0.isLetter }) else { return nil }
        let hits = EntityRules.find(t.local, in: store, limit: 64).filter { usable(store.records[$0]) }
        guard hits.count == 1, let i = hits.first else { return nil }
        let all = emails(store.records[i])
        guard let a = all.first, Set(all.map { $0.lowercased() }).count == 1 else { return nil }
        return sole(i, a, t, byName: true, in: store)
    }

    /// The only way an offer is made, whatever found it: the address must be held by this record alone. Any other
    /// record with it (a person, a company, a private one, any kind) means two owners, and the chip names one: no offer.
    private static func sole(_ i: Int, _ address: String, _ t: EmailTyped, byName: Bool, in store: EntityStore) -> EmailOffer? {
        let low = address.lowercased()
        for (j, e) in store.records.enumerated() where j != i {
            if emails(e).contains(where: { $0.lowercased() == low }) { return nil }
        }
        return EmailOffer(index: i, old: t.old, address: address, byName: byName)
    }

    /// The chip's words: "Ana Example · ana@example.test".
    static func chip(_ o: EmailOffer, in store: EntityStore) -> String { store.records[o.index].name + " · " + o.address }
}
