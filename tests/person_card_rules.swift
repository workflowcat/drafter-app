// swiftc -O -parse-as-library app/PersonCardRules.swift app/MentionRules.swift app/EntityRules.swift app/RefRules.swift tests/person_card_rules.swift -o app/build/person-card-rules-test && app/build/person-card-rules-test
// Made-up people only.
import Foundation

@main
struct PersonCardRulesTest {
    static func main() {
        var ana = Entity(id: "p:ana", kind: "person", name: "Ana Maria Example")
        ana.who = "designer, at Sample Studio"
        ana.handles = ["phone": ["+380 44 555 0100", "+380 67 000 0000"], "email": ["ana@example.test"], "address": ["Sample st 1; office 2\nKyiv"]]
        precondition(PersonCardRules.role(ana) == "designer")
        precondition(PersonCardRules.text(ana) == "Ana Maria Example\ndesigner, Sample Studio\n+380 44 555 0100\n+380 67 000 0000\nana@example.test\nSample st 1; office 2, Kyiv")
        let v = PersonCardRules.vcard(ana)!
        precondition(v == ["BEGIN:VCARD", "VERSION:3.0", "N:Example;Ana Maria;;;", "FN:Ana Maria Example", "ORG:Sample Studio", "TITLE:designer",
                           "TEL;TYPE=CELL,PREF:+380 44 555 0100", "TEL;TYPE=VOICE:+380 67 000 0000", "EMAIL;TYPE=INTERNET,PREF:ana@example.test",
                           "ADR:;;Sample st 1\\; office 2\\, Kyiv;;;;", "END:VCARD"].joined(separator: "\r\n") + "\r\n", v)
        precondition(PersonCardRules.fileName(ana) == "Ana Maria Example.vcf" && PersonCardRules.has(ana))

        // no role, the contact's own company; one word of a name
        var bo = Entity(id: "p:bo", kind: "person", name: "Bo")
        bo.org = "Sample, Studio LLC"; bo.who = "at Sample, Studio LLC"; bo.handles = ["email": ["bo@example.test"]]
        precondition(PersonCardRules.role(bo) == nil)
        precondition(PersonCardRules.text(bo) == "Bo\nSample, Studio LLC\nbo@example.test")
        precondition(PersonCardRules.vcard(bo)!.contains("N:;Bo;;;\r\nFN:Bo\r\nORG:Sample\\, Studio LLC\r\nEMAIL"))
        precondition(!PersonCardRules.vcard(bo)!.contains("TITLE"))

        // a company card
        var org = Entity(id: "o:1", kind: "org", name: "Made-up Legal"); org.handles = ["phone": ["+380 44 555 0101"]]
        precondition(PersonCardRules.vcard(org)!.contains("N:;;;;\r\nFN:Made-up Legal\r\nORG:Made-up Legal\r\nX-ABShowAs:COMPANY\r\nTEL"))

        // nothing to share: a name alone, a private record, a project
        let bare = Entity(id: "p:x", kind: "person", name: "No Handles")
        precondition(!PersonCardRules.has(bare) && PersonCardRules.text(bare) == "No Handles")
        var secret = ana; secret.private = true
        precondition(!PersonCardRules.has(secret) && PersonCardRules.text(secret) == nil && PersonCardRules.vcard(secret) == nil, "never a private record")
        var tool = ana; tool.kind = "tool"
        precondition(!PersonCardRules.has(tool))

        // escapes, folding, file names
        precondition(PersonCardRules.escape("a\\b,c;d\ne") == "a\\\\b\\,c\\;d\\ne")
        let long = "NOTE:" + String(repeating: "я", count: 60)   // 125 bytes
        let folded = PersonCardRules.fold(long)
        precondition(folded.components(separatedBy: "\r\n ").joined() == long, "unfolds to the same line")
        precondition(folded.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 }, "75 bytes a line")
        precondition(PersonCardRules.fold("FN:Ana") == "FN:Ana")
        var odd = Entity(id: "p:o", kind: "person", name: "A/B: \"Odd\" <Name>. ")
        precondition(PersonCardRules.fileName(odd) == "AB Odd Name.vcf")
        odd = Entity(id: "p:o", kind: "person", name: "///")
        precondition(PersonCardRules.fileName(odd) == "contact.vcf")

        // every copy has a folder of its own: namesakes do not overwrite each other
        let twin = Entity(id: "p:twin", kind: "person", name: "Ana Maria Example")
        let a = PersonCardRules.place(ana, token: "0A1B-22"), b = PersonCardRules.place(twin, token: "0A1B-23")
        precondition(a == ["drafter-cards", "0A1B-22", "Ana Maria Example.vcf"] && a.last == b.last && a != b)
        precondition(PersonCardRules.place(ana, token: "../../x/..") == ["drafter-cards", "x", "Ana Maria Example.vcf"], "a token is never a path")
        precondition(PersonCardRules.place(ana, token: "/")[1] == "copy")

        // a record with far too many handles: the first ten of a kind, each once, and quickly
        var big = Entity(id: "p:big", kind: "person", name: "Ana Manyko")
        big.handles = ["email": (0..<200_000).map { "a\($0 / 2)@example.test" }, "phone": (0..<50).map { "+380 44 555 \(1000 + $0)" }]
        let t0 = Date()
        let lines = PersonCardRules.text(big)!.components(separatedBy: "\n")
        precondition(lines.count == 1 + 2 * PersonCardRules.most && lines[11] == "a0@example.test" && lines[12] == "a1@example.test")
        precondition(PersonCardRules.vcard(big)!.components(separatedBy: "EMAIL;").count - 1 == PersonCardRules.most)
        var dups = big; dups.handles = ["email": Array(repeating: "same@example.test", count: 300_000) + ["last@example.test"]]
        precondition(PersonCardRules.text(dups) == "Ana Manyko\nsame@example.test\nlast@example.test")
        precondition(Date().timeIntervalSince(t0) < 5)

        // the mention list: 7 is the share
        let s = MentionRules.slots(ana)
        precondition(s.count == 7 && s[6].label == "share" && s[6].text == "Ana Maria Example.vcf" && MentionRules.shareKey == 7)
        precondition(MentionRules.slots(bare)[6].text == nil)
        print("person_card_rules: ok")
    }
}
