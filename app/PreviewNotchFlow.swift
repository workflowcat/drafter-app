// PREVIEW_ONLY=notchflow: the voice notch through a whole dictation, at true scale (the owner, 7 December 2026: "the
// sizes of all the notches are a little different", "a weird behavior when you open and close it after you're done").
//   <out>/states/<state>-<notch|display>-<theme>.png   every voice state on a whole 1512x982 screen
//   <out>/film/<result>-<nn>-<theme>.png                 the top of the screen frame by frame: key down, speaking, key up,
//                                                         the result, every height change and the close, then gone
//   <out>/film/<result>-<theme>.txt                      one label per frame
// The frames between two sizes and during the close come from ComposerStrip.slide and ComposerStrip.closing, the
// curves place() and close() animate with. Prints each state's size. Made-up words only; never puts a panel on screen.
import AppKit

extension UIShots {
    static func notchFlowShots(_ folder: String, dark: Bool) throws {
        let tag = dark ? "dark" : "light", screen = NSSize(width: 1512, height: 982)
        let comp = ComposerStrip.shared
        Pill.shared.forced = .composer
        let states = folder + "/states", film = folder + "/film"
        for d in [states, film] { try FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true) }
        let w1 = "Let's move the review to Friday"
        let w2 = w1 + " and keep the first half for the made-up launch plan"
        let w3 = w2 + ", then the budget sheet and the two drafts from Ana Example, and the made-up numbers for week two."

        /// Where the strip's panel sits on the made-up screen (y up), as place() puts it.
        func target() -> NSRect {
            let v = comp.view, l = v.layout, size = v.outer(l)
            let top = l.hangs ? screen.height : screen.height - l.top
            return NSRect(x: screen.width / 2 - v.inset(l).left - l.centre, y: top - size.height, width: size.width, height: size.height)
        }
        /// The strip drawn in the panel frame `f` (its content view takes the panel's size, as on screen).
        func draw(_ f: NSRect, alpha: CGFloat) {
            let v = comp.view
            v.frame = NSRect(origin: .zero, size: f.size)
            guard let img = bitmap(v) else { return }
            img.draw(in: f, from: .zero, operation: .sourceOver, fraction: alpha, respectFlipped: true, hints: nil)
        }
        func size(_ name: String, _ where_: String, bar: CGFloat) {
            let l = comp.view.layout, d = StripRules.drawn(l), rest = l.body + l.edge
            let under = l.hangs ? bar : -(l.top - bar)
            print(String(format: "size %@ %@: panel %.0fx%.0f, black %.0f wide, %.0f tall at rest%@, under the menu bar %.0f%@",
                         name, where_, comp.view.outer(l).width, comp.view.outer(l).height, d.width, rest,
                         l.level != nil ? String(format: " (%.0f loudest)", d.height) : "",
                         l.hangs ? rest - under : rest + (l.top - bar),
                         l.level != nil ? String(format: " (%.0f loudest)", l.hangs ? d.height - under : d.height + (l.top - bar)) : ""))
        }

        // every state at true scale
        for (where_, notch, bar) in [("notch", CGFloat(185), CGFloat(38)), ("display", CGFloat(0), CGFloat(24))] {
            func shot(_ name: String) throws {
                let f = target()
                try picture(screen, states + "/" + name + "-" + where_ + "-" + tag + ".png") { r in scene(r, notch: notch, bar: bar); draw(f, alpha: 1) }
                if !dark { size(name, where_, bar: bar) }
            }
            comp.previewStart(notch: notch, bar: bar); comp.view.previewTime = 0.9
            comp.listening(); comp.draft(w2)
            for (name, s) in [("speaking-rest", CGFloat(0)), ("speaking-mid", 0.5), ("speaking-loud", 1)] { comp.previewSet { $0.swell = s }; try shot(name) }
            comp.finishing(insert: false); try shot("finishing")
            comp.inserted(); try shot("inserted")
            comp.listening(); comp.draft(w2); comp.finishing(insert: false)
            comp.armed(w3); comp.target("→ Notes", button: "Insert"); try shot("draft-ready")
            comp.kept(w3); try shot("kept")
            comp.listening(); comp.draft(w2); comp.finishing(insert: false)
            comp.armed(w2 + "."); comp.target("No text field in Finder", button: "Copy"); try shot("draft-ready-no-field")
            comp.copied("No text field in Finder"); try shot("clipboard")
        }

        // the film: the top of the screen, frame by frame, for each result
        let crop = NSSize(width: 640, height: 190), notch: CGFloat = 185, bar: CGFloat = 38
        let ox = (screen.width - crop.width) / 2, oy = screen.height - crop.height
        for result in ["inserted-direct", "inserted-draft", "kept", "clipboard"] {
            var labels: [String] = []
            var last: NSRect?
            /// One frame, drawn now (the strip's state changes with the next call).
            func frame(_ label: String, _ panels: [(NSRect, CGFloat)]) throws {
                try picture(crop, film + String(format: "/%@-%02d-%@.png", result, labels.count, tag)) { r in
                    scene(r, notch: notch, bar: bar)
                    for (f, a) in panels { draw(f.offsetBy(dx: -ox, dy: -oy), alpha: a) }
                }
                labels.append(label)
            }
            func settle(_ label: String) throws { let f = target(); try frame(label, [(f, 1)]); last = f }
            /// After a state call: the frames while the panel goes from its last frame to the new one, then the new one.
            func change(_ label: String) throws {
                let to = target()
                if let from = last, from != to {
                    for t in [0.25, 0.5, 0.75] { try frame("\(label) · moving \(Int(t * 100))%", [(ComposerStrip.slide(from: from, to: to, t: CGFloat(t)), 1)]) }
                }
                try settle(label)
            }
            func close() throws {
                guard let f = last else { return }
                for t in [0.33, 0.66] {
                    if let c = ComposerStrip.closing(t: CGFloat(t)) { try frame("closing \(Int(t * 100))%", [(f.offsetBy(dx: 0, dy: c.rise), c.alpha)]) }
                }
                try frame("gone", []); last = nil
            }
            comp.previewStart(notch: notch, bar: bar); comp.view.previewTime = 0.9
            try frame("before key down", [])
            comp.listening(); try change("key down")
            comp.draft(w1); comp.previewSet { $0.swell = 0.25 }; try settle("speaking, quiet")
            comp.draft(w2); comp.previewSet { $0.swell = 1 }; try settle("speaking, loud")
            switch result {
            case "inserted-direct":
                comp.finishing(insert: true); try change("key up · finishing (↩ was pressed)")
                comp.inserted(); try change("in the field")
            case "inserted-draft":
                comp.finishing(insert: false); try change("key up · finishing")
                comp.armed(w2 + "."); comp.target("→ Notes", button: "Insert"); try change("draft ready")
                comp.inserted(); try change("↩ · in the field")
            case "kept":
                comp.finishing(insert: false); try change("key up · finishing")
                comp.armed(w2 + "."); comp.target("→ Notes", button: "Insert"); try change("draft ready")
                comp.kept(w2 + "."); try change("a key typed · in the journal")
            default:
                comp.finishing(insert: false); try change("key up · finishing")
                comp.armed(w2 + "."); comp.target("No text field in Finder", button: "Copy"); try change("draft ready, no field")
                comp.copied("No text field in Finder"); try change("↩ · on the clipboard")
            }
            try close()
            try labels.joined(separator: "\n").write(toFile: film + "/\(result)-\(tag).txt", atomically: true, encoding: .utf8)
        }
        comp.view.previewTime = nil
        print("notch flow: " + folder)
    }
}
