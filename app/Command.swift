// The command panel (2026-10-21; nothing opens it today): one line typed anywhere - a ";sig" snippet key, or words from a
// recent voice take or recording - becomes options that insert or copy. Nothing runs before the user picks: ↑↓ choose,
// Enter or Tab runs the chosen one, Esc closes. The Claude Haiku reading, the calendar, reminder and free-slot options,
// the action files and their ⌘Z undo were cut with Actions (owner, 7 December 2026, Soft 2 step 17). Fixed size (Codex
// review 2026-10-21: switching options changes words, never the shape), the shared card surface.
import AppKit

final class CommandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// The panel's solid surface (drawn, so nothing behind shows through): the panels' one ground (app/Panel.swift).
final class CardView: NSView {
    var appearanceChanged: (() -> Void)?
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true; appearanceChanged?() }
    override func draw(_ r: NSRect) { Panel.ground(bounds, glass: true) }
}

final class Command: NSObject, NSTextFieldDelegate {
    static let shared = Command()
    private var panel: CommandPanel?
    private let input = NSTextField()
    private var rows: [NSTextField] = []
    private let status = NSTextField(labelWithString: "")
    private var options: [[String: Any]] = []
    private var chosen = 0
    private var planned = ""             // the text the options belong to
    private var seq = 0
    private var timer: Timer?
    private var origin: Spot?            // the field the user was in, for snippets and inserts
    var isOpen: Bool { panel?.isVisible ?? false }
    var previewPanel: CommandPanel? { panel }   // previews and the typing bench


    private func make() -> CommandPanel {
        let p = CommandPanel(contentRect: NSRect(x: 0, y: 0, width: 620, height: 166),
                             styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.hidesOnDeactivate = false
        let v = CardView(frame: NSRect(x: 0, y: 0, width: 620, height: 166))
        p.contentView = GlassHost(v, inset: 0)   // Rebuild B: frosted glass
        v.appearanceChanged = { [weak self] in self?.draw() }
        input.frame = NSRect(x: 18, y: 166 - 44, width: 584, height: 28)
        input.isBordered = false; input.drawsBackground = false; input.focusRingType = .exterior
        input.font = .systemFont(ofSize: 17); input.textColor = Native.ink
        input.placeholderAttributedString = NSAttributedString(string: "A ;snippet, or words from a recent take or recording",
            attributes: [.foregroundColor: Native.muted, .font: NSFont.systemFont(ofSize: 17)])
        input.delegate = self
        v.addSubview(input)
        for i in 0..<3 {
            let r = NSTextField(labelWithString: "")
            r.frame = NSRect(x: 12, y: 166 - 82 - CGFloat(i) * 30, width: 596, height: 26)
            r.font = Panel.font; r.lineBreakMode = .byTruncatingTail
            r.wantsLayer = true; r.layer?.cornerRadius = Panel.control - 2
            v.addSubview(r); rows.append(r)
        }
        status.frame = NSRect(x: 18, y: 8, width: 584, height: 16)
        status.font = Panel.hint; status.textColor = Native.muted
        v.addSubview(status)
        return p
    }

    func preview(_ folder: String) throws {
        if panel == nil { panel = make() }
        input.stringValue = "Find the recording about the interface"
        options = [["chip": "Sample · Voice panel design discussion"], ["chip": "Sample · Color notes"], ["chip": "Sample · Light appearance check"]]
        chosen = 0; status.stringValue = "↑↓ choose · ⏎ copy · esc close"
        draw()
        if let view = panel?.contentView?.subviews.first { try UIShots.save(view, folder + "/command.png") }
    }

    func toggle() { isOpen ? close() : open() }

    func open() {
        if panel == nil { panel = make() }
        origin = Focus.spot(skip: Drafter.shared.settings.skip).0
        Ghost.shared.hide()
        input.stringValue = ""; planned = ""; chosen = 0; top = 0
        chosenMoved = false
        options = recent("")
        status.stringValue = options.isEmpty ? "↑↓ choose · ⏎ or ⇥ run · esc close"
            : "recent recordings · ↑↓ choose · ⏎ copy · or type a request"
        draw()
        if let s = NSScreen.main, let p = panel {
            p.setFrameOrigin(NSPoint(x: s.frame.midX - 310, y: s.visibleFrame.maxY - 130 - 166))   // below the voice strip, never under it
        }
        panel?.makeKeyAndOrderFront(nil)
        panel?.makeFirstResponder(input)
        log("command: opened")
    }

    func close() {
        timer?.invalidate(); seq += 1
        panel?.orderOut(nil)
    }

    // MARK: typing

    /// Recent voice takes and recordings (newest first), as options that copy the text. With a query: only the ones
    /// whose text holds every word of it. Shown at once, before (and under) what the engine plans.
    private func recent(_ q: String) -> [[String: Any]] {
        let words = q.lowercased().split(separator: " ").map(String.init).filter { $0.count > 1 }
        let f = DateFormatter(); f.dateFormat = "d.MM HH:mm"
        var out: [[String: Any]] = []
        // long notes and calls first when they match: their transcript or live text
        let calls = ((try? FileManager.default.contentsOfDirectory(at: Spool.root, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .sorted { $0.lastPathComponent > $1.lastPathComponent }.prefix(20)
        for d in calls {
            let t = (try? String(contentsOf: d.appendingPathComponent("transcript.txt"), encoding: .utf8))
                ?? (try? String(contentsOf: d.appendingPathComponent("live.txt"), encoding: .utf8)) ?? ""
            guard !t.isEmpty, words.allSatisfy({ t.lowercased().contains($0) }) else { continue }
            let one = t.replacingOccurrences(of: "\n", with: " ")
            out.append(["chip": "Recording \(d.lastPathComponent.prefix(16).replacingOccurrences(of: "T", with: " ")) · \(t.count) chars · \(one.prefix(90))",
                        "run": ["kind": "copy", "text": t] as [String: Any]])
            if out.count >= 3 { break }
        }
        for r in History.read(History.takesFile, last: 400) {
            guard let t = r["text"] as? String, t.count > 3, words.allSatisfy({ t.lowercased().contains($0) }) else { continue }
            let when = f.string(from: Date(timeIntervalSince1970: r["t"] as? Double ?? 0))
            out.append(["chip": "\(when) · \(r["app"] as? String ?? "") · \(t.replacingOccurrences(of: "\n", with: " ").prefix(110))",
                        "run": ["kind": "copy", "text": t] as [String: Any]])
            if out.count >= 9 { break }
        }
        return out
    }

    func controlTextDidChange(_ n: Notification) {
        seq += 1; chosenMoved = false
        let q = input.stringValue.trimmingCharacters(in: .whitespaces)
        options = recent(q).prefix(q.isEmpty ? 9 : 3).map { $0 }; chosen = 0; top = 0; planned = ""
        draw()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: false) { [weak self] _ in self?.plan() }
    }

    func control(_ c: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        switch sel {
        case #selector(NSResponder.cancelOperation(_:)): close(); return true
        case #selector(NSResponder.moveUp(_:)): pick(-1); return true
        case #selector(NSResponder.moveDown(_:)): pick(1); return true
        case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertNewline(_:)):
            let t = input.stringValue.trimmingCharacters(in: .whitespaces)
            // Enter on a chosen row runs it; Enter on fresh text plans it first (a recording row is chosen by moving to it)
            if (t == planned || chosenMoved || t.isEmpty), !options.isEmpty { runChosen() } else { timer?.invalidate(); plan() }
            return true
        default: return false
        }
    }

    private var top = 0                  // first option shown in the three rows
    private var chosenMoved = false
    private func pick(_ by: Int) {
        guard !options.isEmpty else { return }
        chosen = (chosen + by + options.count) % options.count
        chosenMoved = true
        if chosen < top { top = chosen } else if chosen > top + 2 { top = chosen - 2 }
        draw()
    }

    private func plan() {
        let t = input.stringValue.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, t != planned else { return }
        seq += 1; let mine = seq; chosenMoved = false
        status.stringValue = "Thinking…"
        let started = Date()
        Engine.shared.post("/command", ["text": t], timeout: 30) { j in
            guard mine == self.seq else { return }
            self.planned = t; self.chosen = 0
            self.options = ((j?["options"] as? [[String: Any]]) ?? []) + Array(self.recent(t).prefix(3))
            self.top = 0
            let by = (j?["by"] as? String) == "snippet" ? "snippet" : "on this Mac"
            self.status.stringValue = self.options.isEmpty ? "No suggestions. Try rephrasing."
                : "\(by) · " + String(format: "%.1f s", Date().timeIntervalSince(started)) + " · ↑↓ choose · ⏎ run"
            self.draw()
            log("command: \(self.options.count) options by \(j?["by"] as? String ?? "?") in \(j?["ms"] as? Int ?? 0) ms")
        }
    }

    private func draw() {
        if chosen < top || chosen > top + 2 { top = max(0, min(chosen, options.count - 3)) }
        for (k, r) in rows.enumerated() {
            let i = top + k
            guard i < options.count, let chip = options[i]["chip"] as? String else {
                r.stringValue = ""; r.layer?.backgroundColor = .clear; continue
            }
            let on = i == chosen
            r.stringValue = "  " + (on ? "⏎  " : "     ") + chip
            r.textColor = on ? Native.ink : Native.muted
            r.layer?.backgroundColor = on ? Native.pick.cgColor : NSColor.clear.cgColor
        }
    }

    // MARK: running

    private func runChosen() {
        guard chosen < options.count, let run = options[chosen]["run"] as? [String: Any], let kind = run["kind"] as? String else { return }
        let a = options[chosen]
        log("command: run \(kind)")
        switch kind {
        case "insert":
            let text = run["text"] as? String ?? ""
            close()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                if let s = Focus.spot(skip: Drafter.shared.settings.skip).0 { _ = Focus.insert(text, at: s) } else { History.copy(text); Pill.shared.flash("Copied · ⌘V to paste") }
            }
        case "copy":
            History.copy(run["text"] as? String ?? ""); done("Copied · ⌘V to paste")
        default: status.stringValue = a["chip"] as? String ?? ""
        }
    }

    /// The result stays in the line for a while, then the panel goes.
    private func done(_ text: String) {
        status.stringValue = "✓ " + text
        options = []; planned = input.stringValue; draw()
        let mine = seq
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { if mine == self.seq { self.close() } }
    }
}
