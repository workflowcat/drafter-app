// swiftc -O -parse-as-library app/EmailRules.swift app/EntityRules.swift app/RefRules.swift tests/email_rules.swift -o app/build/email-rules-test && app/build/email-rules-test
// Made-up people only.
import Foundation

@main
struct EmailRulesTest {
    static func main() {
        // --- what counts as the start of an address
        func p(_ s: String) -> EmailTyped? { EmailRules.parse(s) }
        precondition(p("ana@") == EmailTyped(old: "ana@", local: "ana", domain: ""))
        precondition(p("send it to ana@ex") == EmailTyped(old: "ana@ex", local: "ana", domain: "ex"))
        precondition(p("cc: <ana.ex@example.t") == EmailTyped(old: "ana.ex@example.t", local: "ana.ex", domain: "example.t"), "after a bracket")
        precondition(p("a, ганна@") == EmailTyped(old: "ганна@", local: "ганна", domain: ""), "a Cyrillic name")
        precondition(p("ana") == nil && p("ana @") == nil && p("@ana") == nil, "an @ right after the word, never a mention")
        precondition(p("a@") == nil, "two characters at least")
        precondition(p("ana@example.test ") == nil && p("ana@ex ample") == nil, "only at the caret")
        precondition(p("first ana@\nsecond") == nil, "only the line with the caret")
        precondition(p("x-ana@") == nil || p("x-ana@")?.local == "x-ana")

        // --- the store
        func ent(_ id: String, _ name: String, _ mails: [String], heat: Double = 1, kind: String = "person", aliases: [String] = []) -> Entity {
            var e = Entity(id: id, kind: kind, name: name); e.handles = mails.isEmpty ? [:] : ["email": mails]; e.heat = heat; e.aliases = aliases; return e
        }
        var hidden = ent("p:4", "Ana Hidden", ["ana.hidden@example.test"], heat: 9); hidden.private = true
        var st = EntityStore(records: [
            ent("p:1", "Ana Example", ["ana@example.test", "ana.home@example.org"], heat: 3),
            ent("p:2", "Anatoliy Demo", ["tolik@example.test"], heat: 5, aliases: ["Tolik"]),
            ent("p:3", "Ганна Зразок", ["hanna@example.test"]),
            hidden,
            ent("p:5", "Bo Sample", []),
            ent("o:1", "Sample Studio", ["office@sample.example"], kind: "org"),
            ent("t:1", "Anagram", ["anagram@example.test"], kind: "tool"),
        ])
        st.surfaces = ["ana": [EntityHit(index: 0, how: "first"), EntityHit(index: 3, how: "first")], "ганни": [EntityHit(index: 2, how: "form")],
                       "tolik": [EntityHit(index: 1, how: "alias")]]
        func o(_ s: String) -> EmailOffer? { EmailRules.offer(s, in: st) }

        // the start of an address
        precondition(o("to ana@ex") == EmailOffer(index: 0, old: "ana@ex", address: "ana@example.test", byName: false))
        precondition(o("ana.h@")?.address == nil, "the local part must match up to the @")
        precondition(o("ana.home@")?.address == "ana.home@example.org", "a second address by its own start")
        precondition(o("ANA@EXAMPLE.T")?.address == "ana@example.test" && o("ANA@EXAMPLE.T")?.old == "ANA@EXAMPLE.T", "case does not matter; what was typed goes")
        precondition(o("ana@example.test") == nil, "a whole address: nothing to offer")
        precondition(o("ana.hidden@") == nil && o("ana.hid@ex") == nil, "never a private record")
        precondition(o("anagram@") == nil, "people and companies only")
        precondition(o("office@")?.address == "office@sample.example", "a company's address")

        // a name and @
        precondition(o("tolik@") == EmailOffer(index: 1, old: "tolik@", address: "tolik@example.test", byName: false), "an address start wins over a name")
        precondition(o("anatoliy@") == EmailOffer(index: 1, old: "anatoliy@", address: "tolik@example.test", byName: true), "a first name")
        precondition(o("demo@")?.address == "tolik@example.test", "a family name")
        precondition(o("ганни@") == EmailOffer(index: 2, old: "ганни@", address: "hanna@example.test", byName: true), "a case form from the store")
        precondition(o("ганна@")?.address == "hanna@example.test", "the start of a name")
        precondition(o("anatoliy@ex") == nil, "a name works only right after the @")
        precondition(o("bo@") == nil, "no address: no chip")
        precondition(o("sample@")?.address == "office@sample.example", "Bo has none, the company does")
        precondition(o("zed@") == nil && o("12@") == nil)
        // two addresses start the same: the warmer person
        st.records.append(ent("p:6", "Ana Second", ["ana@second.example"], heat: 8))
        precondition(o("ana@")?.address == "ana@second.example", "the warmer of two")
        precondition(o("ana@e")?.address == "ana@example.test", "one more letter decides")
        precondition(EmailRules.chip(o("ana@e")!, in: st) == "Ana Example · ana@example.test")
        print("email_rules: ok")
    }
}
