// PREVIEW_ONLY=menubar (Soft 2 step 14): the menu-bar menu with made-up state. AppKit draws a real NSMenu only on screen,
// so this draws a proof of the same items (marks, titles, keys, checks, separators) at the menu's own measured size, with
// the look and without it (today's), and fails if the look makes the menu wider or taller than today's.
import AppKit

enum MenuBarPreview {
    static func run(_ folder: String, dark: Bool) throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let tag = dark ? "dark" : "light"
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        NSApp.appearance = appearance
        MenuLook.preview = true
        defer { MenuLook.on = true; MenuLook.preview = false }
        func build(_ on: Bool) -> NSMenu { MenuLook.on = on; let m = NSMenu(); Menu.shared.menuNeedsUpdate(m); return m }
        let plain = build(false), look = build(true)
        let a = plain.size, b = look.size
        print("menubar: menu \(Int(b.width))x\(Int(b.height)) with the look (today \(Int(a.width))x\(Int(a.height))), \(look.items.count) items, same titles and keys: \(same(plain, look))")
        guard MenuBarLookRules.noLarger(b, than: a), same(plain, look) else {
            throw NSError(domain: "Preview", code: 6, userInfo: [NSLocalizedDescriptionKey: "menu bar: the look made the menu larger or changed its items"])
        }
        try proof(look, size: b, appearance: appearance, folder + "/menubar-menu-" + tag + ".png")
        try proof(plain, size: a, appearance: appearance, folder + "/menubar-today-" + tag + ".png")
    }

    /// The same items in the same order with the same titles, keys, actions and states.
    static func same(_ x: NSMenu, _ y: NSMenu) -> Bool {
        guard x.items.count == y.items.count else { return false }
        return zip(x.items, y.items).allSatisfy { p, q in
            p.title == q.title && p.keyEquivalent == q.keyEquivalent && p.action == q.action && p.state == q.state
                && p.isEnabled == q.isEnabled && p.isSeparatorItem == q.isSeparatorItem
        }
    }

    static func proof(_ m: NSMenu, size: NSSize, appearance: NSAppearance?, _ path: String) throws {
        let pad: CGFloat = 5, sep: CGFloat = 11
        let rows = m.items.filter { !$0.isSeparatorItem }.count, seps = m.items.count - rows
        let rowH = ((size.height - 2 * pad - CGFloat(seps) * sep) / CGFloat(max(rows, 1))).rounded()
        let scene = NSView(frame: NSRect(x: 0, y: 0, width: size.width + 40, height: size.height + 40))
        scene.wantsLayer = true; scene.appearance = appearance
        let card = ProofView(frame: NSRect(x: 20, y: 20, width: size.width, height: size.height))
        card.items = m.items; card.rowH = rowH; card.sep = sep; card.pad = pad; card.appearance = appearance
        scene.addSubview(card)
        appearance?.performAsCurrentDrawingAppearance { scene.layer?.backgroundColor = S2Draw.c(.paper).cgColor }
        try UIShots.save(scene, path)
    }

    final class ProofView: NSView {
        var items: [NSMenuItem] = [], rowH: CGFloat = 22, sep: CGFloat = 11, pad: CGFloat = 5
        override var isFlipped: Bool { true }
        override func draw(_ r: NSRect) {
            let b = bounds
            NSColor.windowBackgroundColor.setFill(); NSBezierPath(roundedRect: b, xRadius: 10, yRadius: 10).fill()
            NSColor.separatorColor.setStroke(); NSBezierPath(roundedRect: b.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10).stroke()
            let font = NSFont.menuFont(ofSize: 0)
            var y = pad
            for i in items {
                if i.isSeparatorItem {
                    NSColor.separatorColor.setFill(); NSRect(x: 14, y: y + sep / 2, width: b.width - 28, height: 1).fill(); y += sep; continue
                }
                let mid = y + rowH / 2
                let fg: NSColor = i.isEnabled ? .labelColor : .secondaryLabelColor
                if i.state == .on { NSAttributedString(string: "✓", attributes: [.font: font, .foregroundColor: fg]).draw(at: NSPoint(x: 10, y: mid - 8)) }
                if let img = i.image {
                    let s = NSSize(width: min(img.size.width, 16), height: min(img.size.height, 16))
                    let rect = NSRect(x: 26 + (16 - s.width) / 2, y: mid - s.height / 2, width: s.width, height: s.height)
                    if img.isTemplate {
                        let tinted = NSImage(size: s, flipped: false) { rr in img.draw(in: rr); fg.set(); rr.fill(using: .sourceAtop); return true }
                        tinted.draw(in: rect)
                    } else { img.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil) }
                }
                let title = i.attributedTitle ?? NSAttributedString(string: i.title, attributes: [.font: font, .foregroundColor: fg])
                title.draw(at: NSPoint(x: 48, y: mid - 8))
                var key = i.keyEquivalent.isEmpty ? "" : "⌘" + i.keyEquivalent.uppercased()
                if i.submenu != nil { key = "›" }
                let k = NSAttributedString(string: key, attributes: [.font: font, .foregroundColor: NSColor.secondaryLabelColor])
                k.draw(at: NSPoint(x: b.width - 16 - k.size().width, y: mid - 8))
                y += rowH
            }
        }
    }
}
