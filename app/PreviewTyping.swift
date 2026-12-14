// The typing surfaces (the screens map, 1.1 to 1.13): every one drawn over a made-up field, light or dark, into one
// folder, and what each costs to draw. Made-up words only; the real panels sit above every screen, never seen.
// `PREVIEW_ONLY=typing zsh scripts/look-preview.sh <out>` for the pictures, `PREVIEW_ONLY=typingbench` for the numbers.
import AppKit

enum TypingPreview {
    static let caret = CGRect(x: 600, y: -2600, width: 1, height: 20)   // AX, top-left: above every screen

    /// 1.1 grey words, 1.2 fix offered, 1.3 fixed word, 1.4 several fixes, 1.5 next-message card, 1.6 snippet, 1.7 person
    /// detail, 1.8 lookup chip, 1.9 lookup results, 1.10 the ; list (and the ;name list), 1.11 marked name, 1.12 which
    /// one?, 1.13 context to attach.
    static func run(_ folder: String, dark: Bool) throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try UIShots.onScreen(folder)   // ghost, ghost-fix, fixmark, chip-proofread, card, card-open, chip-snippet, chip-person
        let g = Ghost.shared
        for (name, typed, a) in chips where !["snippet", "proofread", "person"].contains(name) {
            g.unsure = 0; g.show("", action: a, at: caret)
            try UIShots.field(folder + "/chip-\(name).png", typed: typed, caret: caret, panel: g.panel)
            g.hide()
        }
        try Command.shared.preview(folder)                                  // command.png: the lookup results' panel
        let look = NSApp.appearance
        try CommandCard.previewShot(folder + "/list.png", dark: dark, uk: false)
        try MentionCard.previewShot(folder + "/mention.png", dark: dark)
        NSApp.appearance = look
        try EntityPreview.run(folder)                                       // mark, mark-two, context-choose, context-project
    }

    /// The chips drawn here: what each one says and which key takes it (as the app makes them).
    static let chips: [(String, String, [String: Any])] = [
        ("snippet", "my mail is au", ["id": "snippet", "chip": "⇥ alex@example.com", "run": ["kind": "expand"]]),
        ("proofread", "I recieve it tommorow", ["id": "proofread", "chip": "⇥ Fix 2 · recieve → receive, tommorow → tomorrow", "run": ["kind": "proofread"]]),
        ("person", "Mila's number is ", ["id": "person", "chip": "Mila Synthetic · phone · +380 00 000 0000", "run": ["kind": "insert"]]),
        ("lookup", ";docs project notes", ["id": "lookup", "chip": "Search Google Drive · project notes"]),
        ("availability", "I'm free ", ["id": "availability", "chip": "⇥ Tue 10:00, Wed 14:30 or Thu 11:00", "run": ["kind": "avail.typed"]]),
    ]

    // MARK: the numbers

    /// Main-thread time of each surface's show (laid out, drawn and the layer tree committed) and of drawing its view
    /// whole, 200 rounds each after a warm-up. One line per surface.
    static func bench() {
        let look = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? "dark" : "light"
        func ms(_ n: Int = 200, _ body: () -> Void) -> Double {
            for _ in 0..<20 { body() }
            let t0 = CACurrentMediaTime(); for _ in 0..<n { body(); CATransaction.flush() }
            return (CACurrentMediaTime() - t0) * 1000 / Double(n)
        }
        func whole(_ v: NSView) -> Double {
            guard v.bounds.width > 0, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return 0 }
            return ms { v.cacheDisplay(in: v.bounds, to: rep) }
        }
        func out(_ what: String, show: Double, draw: Double, _ v: NSView?) {
            let size = v.map { "\(Int($0.bounds.width))x\(Int($0.bounds.height)) pt" } ?? ""
            print(String(format: "typing (%@) %@: show %.3f ms · drawn whole %.3f ms %@", look, what, show, draw, size)); fflush(stdout)
        }
        let g = Ghost.shared
        g.previewScreen = CGRect(x: -5000, y: -5000, width: 20000, height: 20000)
        defer { g.previewScreen = nil; g.hide() }
        for (name, _, a) in chips {
            let s = ms { g.show("", action: a, at: caret) }
            out("chip " + name, show: s, draw: whole(g.panel.contentView!), g.panel.contentView)
            g.hide()
        }
        let fieldBox = CGRect(x: 300, y: -2580, width: 520, height: 40), caretBox = CGRect(x: 312, y: -2570, width: 1, height: 20)
        let opts = [["text": "Thanks, Mila! I'll send the act tonight and we can go over the numbers on Thursday at 11 if that works for you.", "label": "thanks + act tonight"],
                    ["text": "Sure, Thursday at 11 works.", "label": "sure"], ["text": "Can we move it to Friday?", "label": "move"]]
        let s = ms { g.showDraft(opts, field: fieldBox, caret: caretBox) }
        let f = ms { g.flip(1) }
        out("next-message card", show: s, draw: whole(g.panel.contentView!), g.panel.contentView)
        out("next-message card flip", show: f, draw: 0, nil)
        g.hide()
        // the lists: drawn whole is what a move of the selection costs (each move draws the view again)
        try? CommandCard.previewShot(NSTemporaryDirectory() + "typing-list.png", dark: look == "dark", uk: false)
        let lv = CommandCard.shared.view
        out("; list", show: 0, draw: whole(lv), lv)
        try? MentionCard.previewShot(NSTemporaryDirectory() + "typing-mention.png", dark: look == "dark")
        let mv = MentionCard.shared.view
        Entities.previewStore = MentionCard.sampleStore()
        out(";name list", show: 0, draw: whole(mv), mv)
        Entities.previewStore = nil
        try? Command.shared.preview(NSTemporaryDirectory())
        if let cv = Command.shared.previewView { out("lookup results", show: 0, draw: whole(cv), cv) }
        Entities.previewStore = EntityPreview.sample()
        defer { Entities.previewStore = nil; Entities.tray = [] }
        let cp = ContextPanel.shared, view = cp.view
        cp.mode = .choose; cp.options = [0, 3]; cp.name = "Ганні"; cp.sel = 0
        view.frame = NSRect(origin: .zero, size: view.fit())
        out("which one?", show: 0, draw: whole(view), view)
        Entities.tray = [.init(id: "p:hanna", level: 3, mentions: 2), .init(id: "x:lantern", level: 2, mentions: 1), .init(id: "t:gate", level: 3, mentions: 1)]
        cp.mode = .tray; cp.sel = 1
        view.frame = NSRect(origin: .zero, size: view.fit())
        out("context to attach", show: 0, draw: whole(view), view)
        let m = EntityMark.preview(width: 84, ambiguous: false), m2 = EntityMark.preview(width: 48, ambiguous: true)
        out("marked name", show: 0, draw: whole(m), m)
        out("marked name, two match", show: 0, draw: whole(m2), m2)
    }
}

extension Command {
    /// The panel's drawn view (previews and the bench only).
    var previewView: NSView? { previewPanel?.contentView?.subviews.first }
}
