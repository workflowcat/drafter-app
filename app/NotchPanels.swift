// The notch's windows (Soft 2 review, 7 December 2026). A drawing panel shows the black and never takes the mouse,
// never becomes key or main, and never activates Drafter. A hit panel is a small clear panel over one control that
// takes its click (non-activating, never key or main) and runs it. Where they go: app/NotchRules.swift.
import AppKit

/// A borderless, non-activating panel that can never become key or main.
final class PassivePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    /// A panel above the menu bar on every Space, clear, `mouse`: whether it takes clicks at all.
    static func make(mouse: Bool, above: Int = 2) -> PassivePanel {
        let p = PassivePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
        p.ignoresMouseEvents = !mouse
        p.becomesKeyOnlyIfNeeded = true
        p.hidesOnDeactivate = false
        p.identifier = NSUserInterfaceItemIdentifier("drafter.strip")   // left out of Drafter's own screen pictures
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + above)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return p
    }
}

/// One clear click area over a control of a drawing panel.
final class NotchHit {
    let panel = PassivePanel.make(mouse: true, above: 3)
    private let view = HitArea()
    init() { panel.contentView = view }
    /// Puts the area at `rect` (screen coordinates) and shows it; a click there runs `run`.
    func show(_ rect: CGRect, run: @escaping () -> Void) {
        view.run = run
        panel.setFrame(rect, display: false)
        panel.orderFrontRegardless()
    }
    func hide() { panel.orderOut(nil) }

    final class HitArea: NSView {
        var run: (() -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with e: NSEvent) { run?() }
        override func draw(_ r: NSRect) { NSColor.black.withAlphaComponent(0.01).setFill(); bounds.fill() }   // clear, yet it takes clicks
    }
}
