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
        // never part of a URL, never after a colon or a quote
        precondition(p("https://host:ana@") == nil && p("open https://ana@ex") == nil && p("ssh://ana@") == nil, "a URL's user part")
        precondition(p("see https://host.example/(ana@") == nil, "inside a URL's path")
        precondition(p("mailto:ana@") == nil && p("cc:ana@") == nil && p("user:ana@ex") == nil, "a colon right before the name")
        precondition(p("\"ana@") == nil && p("x = 'ana@ex") == nil, "an unfinished string")
        precondition(p("«ana@") == nil && p("„ana@") == nil && p("“ana@") == nil && p("‘ana@") == nil, "any opening quote")
        precondition(p("mailto:first@example.test,ana@") == nil && p("mailto:first@example.test;ana@ex") == nil, "a scheme earlier in the same run")
        precondition(p("to:first@example.test,ana@") == nil && p("x:(ana@") == nil)
        precondition(p("first@example.test, ana@")?.old == "ana@" && p("first@example.test,ana@")?.old == "ana@", "a plain list of addresses")
        precondition(p("see https://host.example and write to ana@")?.old == "ana@", "a URL earlier on the line is not this token")
        precondition(p("cc: ana@")?.old == "ana@" && p("to (ana@")?.old == "ana@" && p("a; ana@")?.old == "ana@")

        // --- where the chip may show
        precondition(EmailRules.allowed(bundle: "com.apple.mail") && EmailRules.allowed(bundle: nil) && EmailRules.allowed(bundle: "com.tinyspeck.slackmacgap"))
        for b in ["com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable", "com.microsoft.VSCode",
                  "com.apple.dt.Xcode", "dev.zed.Zed", "com.openai.codex", "com.jetbrains.intellij", "com.sublimetext.4"] {
            precondition(!EmailRules.allowed(bundle: b), b)
        }
        precondition(!EmailRules.allowed(bundle: "com.example.notes", skip: ["com.example.notes"]), "a skipped app")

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
        precondition(o("ana@")?.address == "ana@example.test" && o("ana@")?.byName == false, "one stored address starts so")
        precondition(o("ana.h") == nil && o("ana.h@") == nil)
        precondition(o("an.missing@") == nil)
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
        precondition(o("sample@") == nil, "two records carry the name (Bo Sample, Sample Studio): no silent pick")
        precondition(o("studio@")?.address == "office@sample.example", "the one record with that word")
        precondition(o("zed@") == nil && o("12@") == nil)
        precondition(EmailRules.chip(o("ana@ex")!, in: st) == "Ana Example · ana@example.test")

        // --- several answers: no chip, the `;` list is the place to choose
        st.records.append(ent("p:6", "Ana Second", ["ana@second.example"], heat: 8))
        st.surfaces["ana"]?.append(EntityHit(index: 7, how: "first"))
        precondition(o("ana@") == nil, "two people's addresses start so: never the warmer one")
        precondition(o("ana@e")?.address == "ana@example.test" && o("ana@s")?.address == "ana@second.example", "one more letter decides")
        st.records.append(ent("p:7", "Mira Twin", ["mira.one@example.test"])); st.records.append(ent("p:8", "Mira Other", ["m.other@example.test"]))
        precondition(o("mira@") == nil, "two people with the name")
        precondition(o("twin@")?.address == "mira.one@example.test" && o("mira.one@")?.address == "mira.one@example.test" && o("mira.o@") == nil)
        st.records.append(ent("p:9", "Olha Both", ["olha@work.example", "olha@home.example"]))
        precondition(o("olha@") == nil && o("both@") == nil, "one person, two addresses: the typed text has not narrowed to one")
        precondition(o("olha@w")?.address == "olha@work.example" && o("olha@h")?.address == "olha@home.example")
        st.records.append(ent("p:10", "Same Mail", ["Shared@example.test"])); st.records.append(ent("o:2", "Same Mail Office", ["shared@example.test"], kind: "org"))
        precondition(o("shared@") == nil && o("shared@ex") == nil, "one address, two owners: the chip would name only one")
        precondition(o("same@") == nil && o("mail@") == nil && o("office@") != nil, "by name too: the address has two owners")
        st.records.append(ent("p:14", "Vira Named", ["team@example.test"])); st.records.append(ent("p:15", "Zoe Other", ["Team@example.test"]))
        precondition(o("vira@") == nil && o("named@") == nil && o("zoe@") == nil, "found by name, but another person holds the address")
        var quiet = ent("p:16", "Quiet Holder", ["solo@example.test"]); quiet.private = true
        st.records.append(ent("p:17", "Lina Solo", ["solo@example.test"])); st.records.append(quiet)
        precondition(o("lina@") == nil && o("solo@") == nil, "a private record holding it is an owner too")
        st.records.append(ent("p:18", "Nadia Alone", ["nadia.alone@example.test"]))
        precondition(o("nadia@")?.byName == true && o("nadia.alone@")?.byName == false && o("alone@")?.address == "nadia.alone@example.test" && o("alone@")?.byName == true)
        st.records.append(ent("p:13", "Dup Address", ["dup@example.test", "DUP@example.test"]))
        precondition(o("dup@")?.address == "dup@example.test", "one person holding the address twice is one answer")
        st.records.append(ent("p:11", "Petro Quiet", [])); st.records.append(ent("p:12", "Petro Loud", ["loud@example.test"]))
        precondition(o("petro@") == nil, "a namesake with no address still makes it two people")
        print("email_rules: ok")
    }
}
