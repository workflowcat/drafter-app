// A person's card to share (6 December 2026, the user: "people cards I can share"), pure: a compact text block and a
// vCard 3.0 file that Contacts, Mail and the phones open. Built from one record of data/entities.json; only what a
// card holds (name, role, company, phones, e-mails, address), never a fact, a relation or a note. A private record
// gives nothing. Tests: tests/person_card_rules.swift.
import Foundation

enum PersonCardRules {
    /// The most phones, and the most e-mails, one card shows: the first ones. A card is something to read and send.
    static let most = 10

    private static func list(_ e: Entity, _ key: String) -> [String] {
        var out: [String] = [], seen = Set<String>()
        for v in e.handles?[key] ?? [] {
            if out.count == most { break }
            let t = v.split(whereSeparator: { $0.isNewline }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: ", ")
            if !t.isEmpty, seen.insert(t).inserted { out.append(t) }
        }
        return out
    }

    /// "designer, at Sample Studio" -> "designer"; a who line with no role gives none.
    static func role(_ e: Entity) -> String? {
        let r = e.whoLine.replacingOccurrences(of: #"(?:^|, )at .+$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return r.isEmpty ? nil : r
    }

    /// Something beyond the name to share.
    static func has(_ e: Entity) -> Bool {
        !e.isPrivate && (e.kind == "person" || e.kind == "org") && !(list(e, "phone") + list(e, "email")).isEmpty
    }

    /// The text block: the name, then one line each for role and company, phones, e-mails and address.
    static func text(_ e: Entity) -> String? {
        guard !e.isPrivate else { return nil }
        var lines = [e.name]
        let work = [role(e), MentionRules.company(e)].compactMap { $0 }.joined(separator: ", ")
        if !work.isEmpty { lines.append(work) }
        lines += list(e, "phone") + list(e, "email") + list(e, "address").prefix(1)
        return lines.joined(separator: "\n")
    }

    static func escape(_ s: String) -> String {
        var out = ""
        for ch in s {
            switch ch {
            case "\\": out += "\\\\"
            case ",": out += "\\,"
            case ";": out += "\\;"
            case "\n", "\r\n", "\r": out += "\\n"
            default: out.append(ch)
            }
        }
        return out
    }

    /// vCard 3.0 with CRLF line ends, lines folded at 75 bytes. The last word of a person's name is the family name.
    static func vcard(_ e: Entity) -> String? {
        guard !e.isPrivate else { return nil }
        var lines = ["BEGIN:VCARD", "VERSION:3.0"]
        let company = MentionRules.company(e)
        if e.kind == "org" {
            lines += ["N:;;;;", "FN:" + escape(e.name), "ORG:" + escape(e.name), "X-ABShowAs:COMPANY"]
        } else {
            let words = e.name.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            let family = words.count > 1 ? words[words.count - 1] : ""
            let given = words.count > 1 ? words.dropLast().joined(separator: " ") : e.name
            lines += ["N:" + escape(family) + ";" + escape(given) + ";;;", "FN:" + escape(e.name)]
            if let company { lines.append("ORG:" + escape(company)) }
            if let r = role(e) { lines.append("TITLE:" + escape(r)) }
        }
        for (i, p) in list(e, "phone").enumerated() { lines.append("TEL;TYPE=" + (i == 0 ? "CELL,PREF" : "VOICE") + ":" + escape(p)) }
        for (i, m) in list(e, "email").enumerated() { lines.append("EMAIL;TYPE=INTERNET" + (i == 0 ? ",PREF" : "") + ":" + escape(m)) }
        for a in list(e, "address").prefix(1) { lines.append("ADR:;;" + escape(a) + ";;;;") }
        lines.append("END:VCARD")
        return lines.map(fold).joined(separator: "\r\n") + "\r\n"
    }

    /// A content line over 75 bytes continues on the next line after a space (RFC 2426), never inside a character.
    static func fold(_ line: String) -> String {
        guard line.utf8.count > 75 else { return line }
        var out = "", n = 0, limit = 75
        for ch in line {
            let w = String(ch).utf8.count
            if n + w > limit { out += "\r\n "; n = 0; limit = 74 }
            out.append(ch); n += w
        }
        return out
    }

    /// Where one copy's file goes under the temporary folder: a folder of its own for every copy (`token`, a fresh
    /// random one each time), the readable name inside. Namesakes and two copies of one person never share a path.
    static func place(_ e: Entity, token: String) -> [String] {
        let t = token.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" }.map(String.init).joined()
        return ["drafter-cards", t.isEmpty ? "copy" : String(t.prefix(64)), fileName(e)]
    }

    /// "Ana Example.vcf": the name with nothing a file name cannot hold.
    static func fileName(_ e: Entity) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters).union(.newlines)
        var n = e.name.unicodeScalars.filter { !bad.contains($0) }.map(String.init).joined().trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        if n.count > 80 { n = String(n.prefix(80)).trimmingCharacters(in: .whitespaces) }
        return (n.isEmpty ? "contact" : n) + ".vcf"
    }
}
