// The grey text at the caret and the action chip under it. A non-activating panel: it never takes focus or clicks
// (a click on the chip is caught on the event tap, Keys.handle and hitChip).
// Soft 2 (step 8, the S2Caret board): the panel's geometry and movement are main's. Only its paint changed (the tint,
// the dotted line under inline words). The tip under the caret and the glow on words just taken are separate
// click-through panels the ghost owns (app/CaretSoft2.swift), placed when a ghost shows, never per typed letter.
import AppKit
import ScreenCaptureKit
import Carbon

final class Ghost {
    static let shared = Ghost()
    let panel: NSPanel
    let label = NSTextField(labelWithString: "")
    let chip = NSTextField(labelWithString: "")
    private(set) var text = ""
    /// How many characters at the end of `text` the model was less sure of: drawn lighter (2026-10-21, Cotypist's few words).
    var unsure = 0
    private var ghostColor = NSColor.secondaryLabelColor
    private(set) var action: [String: Any]? = nil
    /// The letters a fix replaces (Fixer.swift): the ghost reads "→ word" and typing through it does not keep it.
    private(set) var replace = ""
    /// Mid-line (setting `midLine`, 2026-11-15): text follows the caret on its line, so the grey words cannot sit at the
    /// caret without covering it. They are drawn on a small card just under the caret's line, starting at the caret.
    private(set) var mid = false
    let midBox: Ground = { let g = Ground(); g.radius = 6; return g }()
    /// Fallback anchor (round 2026-11-17-anchor): the field gave no place for the caret, so the grey words sit on the
    /// action chip's row near the field (Focus.chipAnchor) instead of inline. Tab takes them as always.
    private(set) var boxed = false
    var visible: Bool { panel.isVisible && (!text.isEmpty || action != nil) }

    /// Soft 2 (map 1.4, 1.6-1.8): the chip under the caret, the caret tip's pill (CaretChipView, CaretChipRules).
    let chipBox = CaretChipView()
    private var fontCache: (AXUIElement, NSFont, NSColor?)?

    /// Soft 2: the tip naming today's keys and the glow on words just taken, each in its own panel that never takes the
    /// mouse, never becomes key or main. Both lie outside the ghost's panel, which moves as on main.
    let tipPanel = FixMarks.overlay(), tip = CaretTip()
    let glowPanel = FixMarks.overlay(), glow = TakenGlow(frame: .zero)
    /// The caret (cocoa) and field the tip was placed for. `tipWanted`: a ⇥ or ⌫ back asks for one fresh placement at
    /// the next show (Keys.accept's place at the landed caret).
    private var tipAt: CGRect?, tipEl: AXUIElement?, tipWanted = false
    /// The field and the secure-input check; previews give their own.
    var currentField: () -> AXUIElement? = { Keys.shared.spot?.el }
    var secure: () -> Bool = { IsSecureEventInputEnabled() }
    /// ⌫ back is named only while KeyHooks' undo record can still run (KeyHooks.backLive); `backCheck` for previews.
    private(set) var back = false
    var backCheck: () -> Bool = { KeyHooks.backLive() }
    /// A ⇥ took words and the rest stayed: the glow waits for the caret the field reports (Keys.accept's place) on the
    /// same line. `lastCaret`: the caret at the last show, the line a take is on. `glowCaret`: where a glow is lit.
    private var pendingGlow: (lead: CGFloat, width: CGFloat, line: CGFloat)?, lastCaret = CGRect.zero, lastH: CGFloat = 0
    private var glowCaret: CGPoint?, glowSeq = 0
    /// The ground under the field from its text colour (GhostRules.hostDark); nil = not known, the Mac's own look.
    private(set) var hostDark: Bool?
    private var tintCache: (field: NSColor?, tint: NSColor)?
    /// Previews only: the made-up field's text colour, the screen, and the other side of GhostRules.takeTipEveryGhost.
    var previewField: NSColor?, previewScreen: CGRect?, previewEveryGhost: Bool?

    init() {
        panel = PassivePanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)   // never key or main
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.level = .popUpMenu; panel.ignoresMouseEvents = true; panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let v = NSView(); panel.contentView = v
        label.lineBreakMode = .byClipping
        chip.lineBreakMode = .byTruncatingTail
        chipBox.addSubview(chip)
        v.addSubview(midBox); v.addSubview(label); v.addSubview(chipBox)
        midBox.isHidden = true
        tipPanel.contentView = tip; glowPanel.contentView = glow
        // another screen layout, app or Space: the tip and the glow go (a new ghost places the tip again)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.quietParts()
        }
        for n in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.quietParts() }
        }
    }

    /// The field's font and text colour at the caret (read once per field), else a size from the caret's height.
    /// No colour from AX (Chromium, Dia): GhostRules.ghostColour's mid grey, the same on light and dark pages.
    private func fieldFont(_ height: CGFloat) -> (NSFont, NSColor) {
        func tint(_ c: NSColor?) -> NSColor {
            if let t = tintCache, t.field === c { return t.tint }   // the same field's colour: worked out once
            let rgb = Ghost.rgb(c)
            hostDark = GhostRules.hostDark(field: rgb)
            let g = GhostRules.ghostColour(field: rgb)
            let t = NSColor(srgbRed: g.0, green: g.1, blue: g.2, alpha: g.3)
            tintCache = (c, t)
            return t
        }
        var web = false
        if let s = Keys.shared.spot {
            if let c = fontCache, CFEqual(c.0, s.el) { return (c.1, tint(c.2)) }
            if let (f, col) = Focus.font(s.el, caret: s.caret) { fontCache = (s.el, f, col); return (f, tint(col)) }
            web = Focus.isWeb(s.app)
        }
        return (.systemFont(ofSize: GhostRules.fallbackSize(caretHeight: Double(height), web: web)), tint(previewField))
    }

    /// A text colour from AX as sRGB, nil when there is none or it is see-through (GhostRules.fieldColour).
    static func rgb(_ c: NSColor?) -> (Double, Double, Double)? {
        guard let s = c?.usingColorSpace(.sRGB) else { return nil }
        return GhostRules.fieldColour(Double(s.redComponent), Double(s.greenComponent), Double(s.blueComponent), alpha: Double(s.alphaComponent))
    }

    /// The ground under a field Drafter read the colour of, from the cache only (no Accessibility call): FixMarks.
    func hostDark(for el: AXUIElement) -> Bool? {
        guard let c = fontCache, CFEqual(c.0, el) else { return nil }
        return GhostRules.hostDark(field: Ghost.rgb(c.2))
    }

    /// The visible frame of the screen holding `p` (cocoa); previews give their own.
    func visibleFrame(at p: CGPoint) -> CGRect? {
        if let r = previewScreen { return r }
        return (NSScreen.screens.first(where: { $0.frame.contains(p) }) ?? NSScreen.main)?.visibleFrame
    }

    /// A click (event tap location, top-left based) on the action chip: keys round three runs an outside action only
    /// by click, so the tap swallows that click and runs the chip. The panel itself never takes clicks.
    func hitChip(_ p: CGPoint) -> Bool {
        guard panel.isVisible, action != nil, !chipBox.isHidden, !isDraft else { return false }
        let h = NSScreen.screens.first?.frame.height ?? 0
        let f = chipBox.convert(chipBox.pill, to: nil).offsetBy(dx: panel.frame.minX, dy: panel.frame.minY)
        return f.insetBy(dx: -2, dy: -2).contains(NSPoint(x: p.x, y: h - p.y))
    }

    /// The chip's words in Soft 2's ink for the field's light or dark (the chip takes the host's palette, as the tip).
    private func chipLook() -> (NSAppearance?, NSColor, NSFont) {
        let look = NSAppearance.host(dark: hostDark)
        let dk = hostDark ?? (NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let v = S2Token.ink.rgba(dark: dk)
        return (look, NSColor(srgbRed: v.r, green: v.g, blue: v.b, alpha: v.a), Soft2.nsFont(CaretTip.words))
    }
    private func newInk() -> NSColor {
        let dk = hostDark ?? (NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let v = S2Token.s2cNew.rgba(dark: dk)
        return NSColor(srgbRed: v.r, green: v.g, blue: v.b, alpha: v.a)
    }

    /// A click (event tap location, top-left based) on a visible next-message / instant-reply draft card:
    /// expands if folded and truncated, else inserts the shown draft option instead of clicking through to the app.
    func hitDraft(_ p: CGPoint) -> Bool {
        guard panel.isVisible, isDraft, !card.isHidden else { return false }
        let h = NSScreen.screens.first?.frame.height ?? 0
        let f = card.frame.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY)
        return f.insetBy(dx: -2, dy: -2).contains(NSPoint(x: p.x, y: h - p.y))
    }

    /// AX rects are top-left based on the primary screen; Cocoa windows are bottom-left.
    func cocoa(_ r: CGRect) -> CGRect {
        let h = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
    }

    /// Ghost-hide round (2026-11-18): the plain ghost's length as drawn (with every part added) and how many of its
    /// letters the user typed into it, for the "ghost gone" log line. Numbers only, never its words.
    private(set) var shownLen = 0
    private(set) var typedIn = 0
    /// Timestamp and reason when a visible plain ghost vanished involuntarily (used by KeyRules.tabHoldAfterVanish).
    private(set) var lastPlainHidden: (at: Date, why: String)?
    func clearLastPlainHidden() { lastPlainHidden = nil }
    /// A plain grey ghost (no chip, fix offer or next-message card) with words on screen.
    var plainVisible: Bool { visible && action == nil && replace.isEmpty && !isDraft && !text.isEmpty }

    /// One line per plain ghost that leaves the screen: how ("vanished": nothing in its place; "shorter" / "longer":
    /// other grey words took its place), why, its length, the letters the user typed into it, what was left, and the new
    /// ghost's length. `why` is a fixed word from the caller. The user, 18 November 2026: the ghost gets shorter, "but
    /// sometimes it just disappears" - both show here.
    func gone(_ why: String, new: Int? = nil) {
        guard plainVisible else { return }
        let how = new.map { $0 < text.count ? "shorter" : "longer" } ?? "vanished"
        log("ghost gone \(how) \(why) len \(shownLen) typed \(typedIn) left \(text.count)" + (new.map { " new \($0)" } ?? ""))
    }

    func show(_ suggestion: String, action: [String: Any]?, at caret: CGRect, replace: String = "", mid: Bool = false, why: String = "replaced") {
        // secure input: nothing is drawn over the field (a late answer, realign or ⇥ placing comes to nothing)
        if secure() { if panel.isVisible || tipShown { hide("secure input") }; return }
        let newWords = suggestion != text || replace != self.replace
        // the same words drawn again at the caret (realign) keep their counts; anything else is a new ghost
        if suggestion != text || action != nil || !replace.isEmpty {
            if plainVisible { gone(why, new: action == nil && replace.isEmpty ? suggestion.count : nil) }
            shownLen = suggestion.count; typedIn = 0
        }
        plain()
        self.mid = mid && action == nil && replace.isEmpty && !suggestion.isEmpty
        boxed = !self.mid && action == nil && replace.isEmpty && !suggestion.isEmpty && Focus.chipAnchor == caret
        midBox.isHidden = !self.mid
        if !self.replace.isEmpty, replace.isEmpty { Fixer.hidden() }   // a fix offer covered by a chip ends here (Argon 22)
        text = suggestion; self.action = action; self.replace = replace; altHint = ""
        let c = cocoa(caret)
        // the grey words in the field's own font, as if already typed; no keycap after them since 1 November 2026
        // (The user: "I know what tab does, clean it up")
        let (font0, fieldColor) = fieldFont(c.height)
        let font = boxed ? chipLook().2 : font0
        let color = self.mid ? Native.muted : boxed ? chipLook().1 : fieldColor   // on the pill's paper, not the field's: Soft 2 ink
        label.font = font; label.textColor = color; ghostColor = color
        unsure = min(unsure, suggestion.count)
        paint(suggestion)
        label.sizeToFit()
        let lh = max(c.height, label.frame.height)
        var w: CGFloat = suggestion.isEmpty ? 0 : label.frame.width
        // a chip: a flat row under the caret - kind square, then the offer
        var chipH: CGFloat = 0, chipW: CGFloat = 0
        if let a = action, let t = a["chip"] as? String {
            // a chip: the caret tip's pill under the caret - a glyph chip for what it offers, the words, the key that
            // takes it (⇥ only when Tab takes this chip: KeyRules.tabRunsChip; a click runs the others)
            let (look, ink, font) = chipLook()
            if chipBox.appearance != look { chipBox.appearance = look }
            chipBox.look = CaretChipRules.look(a["id"] as? String ?? "")
            chipBox.key = CaretChipRules.key(tabTakes: KeyRules.tabRunsChip(kind: (a["run"] as? [String: Any])?["kind"] as? String))
            chip.font = font; chip.textColor = ink
            chip.isHidden = false
            chip.stringValue = CaretChipRules.words(t)
            // the pause rewrite (app/PauseRewrite.swift): up to 3 lines, the changed words marked in the accent ink
            let rewrite = a["id"] as? String == "pauseRewrite"
            chip.maximumNumberOfLines = rewrite ? 3 : 1
            chip.lineBreakMode = rewrite ? .byWordWrapping : .byTruncatingTail
            if let ms = a["marks"] as? [[Int]], !ms.isEmpty {
                let at = NSMutableAttributedString(string: chip.stringValue, attributes: [.font: font, .foregroundColor: ink])
                let n = (chip.stringValue as NSString).length
                for m in ms where m.count == 2 && m[0] >= 0 && m[1] > 0 && m[0] + m[1] <= n {
                    at.addAttributes([.underlineStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: newInk()],
                                     range: NSRange(location: m[0], length: m[1]))
                }
                chip.attributedStringValue = at
            }
            if rewrite { chip.frame.size = chip.sizeThatFits(NSSize(width: 420, height: 200)) } else { chip.sizeToFit() }
            let tw = min(chip.frame.width, 420)
            chipH = CaretChipRules.height(words: chip.frame.height, capH: CaretChipView.capH)
            chipW = CaretChipRules.width(words: tw, key: CaretChipView.capWidth(chipBox.key))
            chipBox.pillSize = NSSize(width: chipW, height: chipH)
            chipBox.frame = NSRect(origin: .zero, size: CaretChipView.size(pill: chipBox.pillSize))
            chip.frame = NSRect(origin: chipBox.wordsOrigin(chip.frame.height), size: NSSize(width: tw, height: chip.frame.height))
            chipBox.isHidden = false
        } else { chipBox.isHidden = true }
        if self.mid || boxed || action != nil || suggestion.isEmpty { quietParts() }
        if self.mid { placeMid(c, lh: lh); appear(); return }
        if boxed { fitBoxed(at: c); appear(); return }
        // a chip: its pill starts at the caret, 8 pt under the line (the tail reaches up into the gap); the view's room
        // for the drop lies outside the pill, so the panel starts that much further left and lower
        let gap: CGFloat = chipH > 0 ? 8 : 0
        let side: CGFloat = chipH > 0 ? CaretChipView.side : 0, below: CGFloat = chipH > 0 ? CaretChipView.bottom : 0
        let frame = NSRect(x: c.maxX - side, y: c.minY - chipH - gap - below, width: max(w + 4, chipW) + 2 * side, height: lh + chipH + gap + below)
        panel.setFrame(frame, display: false)
        // baseline: the grey text sits on the caret's line, centred in its height like the text it continues
        label.frame = NSRect(x: side, y: below + chipH + gap + (lh - label.frame.height) / 2, width: label.frame.width, height: label.frame.height)
        appear()
        if action == nil, !suggestion.isEmpty { caretParts(c, lh: lh, newWords: newWords) }
    }

    // MARK: Soft 2: the tip and the glow (their own panels; nothing here runs per typed letter)
    //
    // One rule: the tip is a passing hint. It is placed when a ghost is newly shown, or once after a ⇥ (at the caret
    // the field reports, naming the next word or ⌫ back). It goes at the first thing that could make it stale and
    // never follows: a typed letter, a ⇥, a scroll, another Space, app or field, a caret jump, secure input, a new
    // screen layout, a hide. It is never re-texted in place; only a fresh placement draws it. The same events stop
    // the glow.

    /// After the plain ghost or a fix is drawn at `c`. A realign after a typed letter (same words, the tip already
    /// gone) does nothing here but compare.
    private func caretParts(_ c: CGRect, lh: CGFloat, newWords: Bool) {
        lastCaret = c; lastH = lh
        let el = currentField()
        let otherField: Bool
        switch (el, tipEl) { case (nil, nil): otherField = false; case let (x?, y?): otherField = !CFEqual(x, y); default: otherField = true }
        tipEl = el
        if otherField { hideTip(); stopGlow(); back = false; tipAt = nil; if !newWords { tipWanted = false } }
        if let p = pendingGlow {   // Keys.accept's place: the caret the field reports after the ⇥'s insert
            pendingGlow = nil
            if abs(p.line - c.minY) <= 1 { lightGlow(c, lh: lh, p) }
        } else if let g = glowCaret, abs(g.x - c.maxX) > 1 || abs(g.y - c.minY) > 1 { stopGlow() }
        if newWords || tipWanted {
            if newWords { back = false }
            tipWanted = false
            placeTip(c, lh: lh)
        } else if let a = tipAt, abs(a.maxX - c.maxX) > 1 || abs(a.minY - c.minY) > 1 {
            hideTip(); tipAt = nil   // the caret jumped: the tip does not follow
        }
    }

    /// The tip under the caret by GhostRules.place on the screen holding the caret: flipped above with no room below,
    /// slid inside the screen's sides, not shown when it cannot fit.
    private func placeTip(_ c: CGRect, lh: CGFloat) {
        tipAt = c
        guard !secure(), let t = GhostRules.tip(ghost: text, fix: !replace.isEmpty, back: back,
                                                everyGhost: previewEveryGhost ?? GhostRules.takeTipEveryGhost),
              let scr = visibleFrame(at: CGPoint(x: c.minX, y: c.midY)) else { hideTip(); return }
        let ps = CaretTip.pillSize(t)
        let pl = GhostRules.place(anchor: Double(c.maxX), line: CGRect(x: c.maxX, y: c.minY, width: 1, height: lh), pill: ps,
                                  left: 20, above: false, screen: scr)
        guard pl.fits else { hideTip(); return }
        let look = NSAppearance.host(dark: hostDark)
        if tip.appearance != look { tip.appearance = look; tip.needsDisplay = true }
        tip.tip = t; tip.tailUp = !pl.above; tip.tailX = CGFloat(pl.tailX)
        tipSeq += 1; tip.isHidden = false
        let s = CaretTip.size(t)
        tipPanel.setFrame(NSRect(x: CGFloat(pl.x) - CaretTip.roomSide, y: CGFloat(pl.y) - CaretTip.roomBottom, width: s.width, height: s.height), display: true)
        tipPanel.orderFrontRegardless()
    }

    /// The tip on screen.
    var tipShown: Bool { tipPanel.isVisible && !tip.isHidden }
    private var tipSeq = 0
    /// Gone in this key's own drawing (the view hidden); the window leaves the screen just after, off the key's path.
    private func hideTip() {
        guard tipShown else { return }
        tip.isHidden = true
        tipSeq += 1
        let seq = tipSeq
        DispatchQueue.main.async { [weak self] in
            guard let self, self.tipSeq == seq, self.tip.isHidden else { return }
            self.tipPanel.orderOut(nil)
        }
    }

    /// The glow over the words just taken, ending at the caret the field reported. Its place is kept under Reduce
    /// Motion too; only the fade is left out there.
    private func lightGlow(_ c: CGRect, lh: CGFloat, _ p: (lead: CGFloat, width: CGFloat, line: CGFloat)) {
        glowCaret = CGPoint(x: c.maxX, y: c.minY)
        glowSeq += 1
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, !secure() else { return }
        let r = NSRect(x: c.maxX - p.lead, y: c.minY - 2, width: p.width, height: lh + 2)
        let look = NSAppearance.host(dark: hostDark)
        if glow.appearance != look { glow.appearance = look; glow.needsDisplay = true }
        if glowPanel.frame.size != r.size { glow.needsDisplay = true }   // another word's width: drawn again
        glowPanel.setFrame(r, display: false)
        glow.flash(NSRect(origin: .zero, size: r.size))
        glowPanel.orderFrontRegardless()
        let seq = glowSeq
        DispatchQueue.main.asyncAfter(deadline: .now() + TakenGlow.hold + TakenGlow.fade + 0.05) { [weak self] in
            guard let self, self.glowSeq == seq else { return }
            self.glowPanel.orderOut(nil)
        }
    }

    private func stopGlow() {
        pendingGlow = nil; glowCaret = nil; glowSeq += 1
        if glowPanel.isVisible { glow.stop(); glowPanel.orderOut(nil) }
    }

    /// The tip and the glow away (a chip, a card, the boxed or mid-line words, a hide, a scroll, another app, Space or
    /// screen layout, secure input).
    private func quietParts() {
        hideTip(); stopGlow()
        tipAt = nil; tipEl = nil; tipWanted = false; back = false
    }

    /// Keys: a scroll (the text may move under the tip and the glow).
    func scrolled() { if tipShown || glowPanel.isVisible || pendingGlow != nil || tipWanted { quietParts() } }

    /// KeyHooks: its ⇥ undo record changed, a key came, or its time ran out. ⌫ back is named only while
    /// KeyHooks.backLive: going live asks for one fresh placement at the caret Keys.accept's place reads; ending takes
    /// a tip that named it away (it is not re-texted in place).
    func undoChanged() {
        let live = visible && action == nil && replace.isEmpty && !mid && !boxed && !isDraft && backCheck()
        guard live != back else { return }
        back = live
        if live {
            DispatchQueue.main.asyncAfter(deadline: .now() + KeyRules.tabBackSeconds + 0.05) { [weak self] in self?.undoChanged() }
            tipWanted = true
        } else if case .keys(let ks)? = tip.tip, ks.contains(where: { $0.key == "⌫" }) {
            hideTip(); tipAt = nil
        }
    }

    /// The grey words as a chip: the action chip's ground and row, a mark, then the words; its top under `c` (a chip
    /// anchor's 1-pt rect), or kept where it is (`c` nil) as the words change. The panel never follows the typing.
    private func fitBoxed(at c: CGRect? = nil) {
        label.sizeToFit()
        if label.superview?.subviews.last !== label { panel.contentView?.addSubview(label, positioned: .above, relativeTo: chipBox) }
        let look = NSAppearance.host(dark: hostDark)
        if chipBox.appearance != look { chipBox.appearance = look }
        chipBox.look = CaretChipRules.look("next"); chipBox.key = "⇥"   // grey words: ⇥ takes them, as always
        let tw = min(label.frame.width, 420)
        let h = CaretChipRules.height(words: label.frame.height, capH: CaretChipView.capH)
        let w = CaretChipRules.width(words: tw, key: CaretChipView.capWidth(chipBox.key))
        chipBox.pillSize = NSSize(width: w, height: h)
        let size = CaretChipView.size(pill: chipBox.pillSize)
        let o = c.map { NSPoint(x: $0.minX - CaretChipView.side, y: $0.minY - h - CaretChipView.bottom) } ?? panel.frame.origin
        panel.setFrame(NSRect(x: o.x, y: o.y, width: size.width, height: size.height), display: c == nil)
        chipBox.frame = NSRect(origin: .zero, size: size)
        chip.isHidden = true; chipBox.isHidden = false
        // the label lives in the panel (not flipped): the pill's words place, counted from the bottom
        let wo = chipBox.wordsOrigin(label.frame.height)
        label.frame = NSRect(x: wo.x, y: size.height - wo.y - label.frame.height, width: tw, height: label.frame.height)
    }

    /// The mid-line card: the grey words on a flat card ground one line under the caret, its left edge at the caret,
    /// so the text after the caret stays readable and the words read as what
    /// goes in at that point. Above the caret's line when there is no room under it.
    static let midPad: CGFloat = 5, midGap: CGFloat = 2
    private func placeMid(_ c: CGRect, lh: CGFloat) {
        let p = Ghost.midPad
        let w = label.frame.width + 2 * p, h = lh + 2
        var y = c.minY - Ghost.midGap - h
        if let scr = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: c.midX, y: c.midY)) }) ?? NSScreen.main,
           y < scr.visibleFrame.minY { y = c.maxY + Ghost.midGap }
        panel.setFrame(NSRect(x: c.maxX - p, y: y, width: w, height: h), display: false)
        midBox.frame = NSRect(x: 0, y: 0, width: w, height: h); midBox.needsDisplay = true
        label.frame = NSRect(x: p, y: (h - label.frame.height) / 2, width: label.frame.width, height: label.frame.height)
    }

    /// Grey words show at full strength in their first frame (14 November 2026, speed first: a 90 ms fade from zero
    /// made the logged "shown" come before the words could be read). A new chip still fades in over 90 ms (none under
    /// Reduce Motion); one that follows another while the user types just changes, so nothing blinks.
    private func appear() {
        if panel.isVisible || action == nil || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.alphaValue = 1; panel.orderFrontRegardless(); return
        }
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in ctx.duration = Native.motion("fade"); panel.animator().alphaValue = 1 }
    }

    /// The user's next message for an empty box (2026-10-20, like ChatGPT's suggested prompt): a small card just above the
    /// field (the app's placeholder stays uncovered). Several options: "‹ 2/5 · label ›" on top, the message in two
    /// lines under it; ←/→ flip, ↓ opens the whole message, ↑ folds it back, Tab puts the shown one in.
    private(set) var isDraft = false
    private(set) var expanded = false
    private(set) var cut = false   // folded and the message has more lines than the two shown (GhostRules.draftTab)
    let card: Ground = { let g = Ground(); g.radius = Panel.corner; return g }()
    let head = NSTextField(labelWithString: "")
    let cardKey = KeyCap()   // ↓ / ↑: the whole message or folded
    let cardMark = KindMark()   // the next message: an item, blue
    private var draftField: CGRect?, draftCaret = CGRect.zero
    private var options: [[String: String]] = [], index = 0
    /// The next-message option on show (nil when no card): its extra keys, e.g. "avail" (app/Availability.swift).
    var shownOption: [String: String]? { isDraft && index < options.count ? options[index] : nil }

    func showDraft(_ opts: [[String: String]], field: CGRect?, caret: CGRect) {
        if secure() { return }
        quietParts()
        gone("draft")   // a next-message card in the place of grey words
        options = opts; index = 0; expanded = false; draftField = field; draftCaret = caret
        layoutDraft()
    }

    /// Instant replies: option i of the card shown now (⌥1-3), nil when there is no such option.
    func draftOption(_ i: Int) -> [String: String]? { isDraft && i >= 0 && i < options.count ? options[i] : nil }

    func flip(_ by: Int) {
        guard isDraft, options.count > 1 else { return }
        index = (index + by + options.count) % options.count
        layoutDraft()
    }

    func expand(_ on: Bool) { guard isDraft, expanded != on else { return }; expanded = on; layoutDraft() }

    private func layoutDraft() {
        guard index < options.count else { return }
        let o = options[index]
        text = o["text"] ?? ""; action = nil; isDraft = true; mid = false; midBox.isHidden = true
        let c = cocoa(draftCaret)
        let size = max(11, min(14, c.height * 0.72))
        let width = min(520, max(240, (draftField?.width ?? 440) * 0.8))
        if card.superview == nil {
            panel.contentView?.addSubview(card, positioned: .below, relativeTo: label)
            panel.contentView?.addSubview(head)
            panel.contentView?.addSubview(cardKey)
            panel.contentView?.addSubview(cardMark)
        }
        card.isHidden = false; head.isHidden = false; cardMark.isHidden = false; chipBox.isHidden = true
        card.needsDisplay = true
        // head: the kind's mark, the gist, "1/3 ←→" in quiet mono; one keycap on the right says what ↓/↑ do
        cardMark.kind = .next
        let gist = o["label"] ?? ""
        let h1 = NSMutableAttributedString(string: gist, attributes: [.font: Native.text(12, .medium), .foregroundColor: Native.muted])
        if options.count > 1 {
            h1.append(NSAttributedString(string: "   \(index + 1)/\(options.count) ←→", attributes: [.font: Native.mono(10), .foregroundColor: Native.faint]))
        }
        head.attributedStringValue = h1
        head.lineBreakMode = .byTruncatingTail
        head.sizeToFit()
        cardKey.label = expanded ? "↑" : "↓"
        cardKey.size = 10; cardKey.faint = false; cardKey.fit(); cardKey.isHidden = false; cardKey.needsDisplay = true
        label.font = Native.text(size + 0.5); label.textColor = Native.ink
        label.lineBreakMode = .byWordWrapping; label.maximumNumberOfLines = expanded ? 10 : 2
        label.cell?.truncatesLastVisibleLine = true
        label.preferredMaxLayoutWidth = width - 24
        label.stringValue = text
        let fit = label.sizeThatFits(NSSize(width: width - 24, height: 600))
        if !expanded { label.maximumNumberOfLines = 0; cut = label.sizeThatFits(NSSize(width: width - 24, height: 6000)).height > fit.height + 0.5; label.maximumNumberOfLines = 2 } else { cut = false }
        let hh = max(16, head.frame.height, cardKey.frame.height)
        let h = fit.height + hh + 26
        let x = (draftField.map { cocoa($0).minX } ?? c.minX - 8)
        let top = draftField.map { cocoa($0).maxY } ?? c.maxY
        panel.setFrame(NSRect(x: x, y: top + 10, width: width, height: h), display: false)
        card.frame = NSRect(x: 0, y: 0, width: width, height: h)
        let k1 = cardKey.frame.width
        let headY = h - 10 - hh
        cardKey.frame.origin = NSPoint(x: width - 10 - k1, y: (headY + (hh - cardKey.frame.height) / 2).rounded())
        cardMark.frame = NSRect(x: 10, y: (headY + (hh - 16) / 2).rounded(), width: 16, height: 16); cardMark.needsDisplay = true
        head.frame = NSRect(x: 32, y: (headY + (hh - head.frame.height) / 2).rounded(), width: width - 52 - k1, height: head.frame.height)
        label.frame = NSRect(x: 12, y: 10, width: width - 24, height: fit.height)
        panel.orderFrontRegardless()
    }

    private func plain() {
        guard isDraft else { return }
        isDraft = false; expanded = false; card.isHidden = true; head.isHidden = true; cardKey.isHidden = true; cardMark.isHidden = true
        label.lineBreakMode = .byClipping; label.maximumNumberOfLines = 1; label.preferredMaxLayoutWidth = 0
    }

    /// Parity round: a quiet "1/3" after the grey words while other ideas are ready (⌥1-⌥3); "" = none. Only drawn,
    /// never part of `text`.
    private(set) var altHint = ""
    func hint(_ h: String) {
        guard visible, action == nil, replace.isEmpty, !isDraft, h != altHint else { return }
        altHint = h
        paint(text)
        if boxed { fitBoxed(); return }
        label.sizeToFit()
        var f = panel.frame
        f.size.width = label.frame.width + (mid ? 2 * Ghost.midPad : 4)
        panel.setFrame(f, display: true)
        if mid { midBox.frame.size.width = f.size.width; midBox.needsDisplay = true }
    }

    /// The grey words: the sure part in the ghost colour, the less sure tail at half of it.
    private func paint(_ t: String) {
        let font = label.font ?? .systemFont(ofSize: 13)
        let cut = t.index(t.endIndex, offsetBy: -min(unsure, t.count))
        let m = NSMutableAttributedString()
        // a fix: a coral arrow, then the whole word as it should be
        if !replace.isEmpty { m.append(NSAttributedString(string: " → ", attributes: [.font: font, .foregroundColor: Native.warn])) }
        // Soft 2: the inline words keep a dotted line in their own tint (`.s2c-ghost`); none on a card or a fix
        var line: [NSAttributedString.Key: Any] = [:]
        if !mid, !boxed, replace.isEmpty {
            line = [.underlineStyle: NSUnderlineStyle.thick.rawValue | NSUnderlineStyle.patternDot.rawValue,
                    .underlineColor: ghostColor.withAlphaComponent(ghostColor.alphaComponent * 0.5)]
        }
        m.append(NSAttributedString(string: String(t[..<cut]), attributes: [.font: font, .foregroundColor: ghostColor].merging(line) { a, _ in a }))
        m.append(NSAttributedString(string: String(t[cut...]), attributes: [.font: font, .foregroundColor: ghostColor.withAlphaComponent(ghostColor.alphaComponent * 0.55)].merging(line) { a, _ in a }))
        if !altHint.isEmpty, replace.isEmpty {
            m.append(NSAttributedString(string: "  " + altHint, attributes: [.font: NSFont.systemFont(ofSize: max(9, font.pointSize * 0.7)),
                                                                        .foregroundColor: ghostColor.withAlphaComponent(ghostColor.alphaComponent * 0.6),
                                                                        .baselineOffset: font.pointSize * 0.25]))
        }
        label.attributedStringValue = m
    }

    /// Two-step ghost (round two, 2026-11-13): more words at the end of the grey text being shown, in place. Nothing
    /// moves and the words already there stay as they were; `unsure` is how many characters at the end are lighter.
    func extend(_ more: String, unsure tail: Int) {
        guard visible, action == nil, !isDraft, replace.isEmpty, !more.isEmpty else { return }
        text += more; shownLen += more.count
        unsure = max(0, min(tail, text.count))
        paint(text)
        if boxed { fitBoxed(); return }
        label.sizeToFit()
        var f = panel.frame
        f.size.width = max(f.size.width, label.frame.width + (mid ? 2 * Ghost.midPad : 4))
        panel.setFrame(f, display: true)
        if mid { midBox.frame.size.width = f.size.width; midBox.needsDisplay = true }
        if tipShown, let a = tipAt, !mid { placeTip(a, lh: lastH) }   // more words, nothing typed yet: placed afresh (⇧⇥ may be named now)
    }

    /// Typing the same letters as the ghost keeps it and only drops what was typed.
    /// Letters that only differ as apostrophes, quotes or a no-break space match (GhostRules.typedInto).
    /// `taken`: ⇥ took these words (Keys.accept): the glow waits for the caret the field reports. The look only.
    func consume(_ typed: String, taken: Bool = false) -> Bool {
        guard !text.isEmpty, action == nil, !isDraft, replace.isEmpty, let n = GhostRules.typedInto(ghost: text, typed: typed) else { return false }
        if taken { tookWords(typed) } else if tipShown || tipAt != nil || glowCaret != nil || pendingGlow != nil || back {
            hideTip(); tipAt = nil; tipWanted = false; stopGlow(); undoChanged()   // the first letter typed: the hint goes
        }
        typedIn += n
        if text.count == n { hide("typed all"); return true }   // typed it all: nothing left to show
        text.removeFirst(n)
        unsure = min(unsure, text.count); altHint = ""   // the other ideas were for the spot before these letters
        paint(text)
        if boxed { fitBoxed(); return true }   // a chip stays put while the user types into it
        label.sizeToFit()
        var f = panel.frame
        // move right by the width of what was typed
        let typedW = (typed as NSString).size(withAttributes: [.font: label.font as Any]).width
        f.origin.x += typedW; f.size.width = label.frame.width + (mid ? 2 * Ghost.midPad : 4)
        panel.setFrame(f, display: true)
        if mid { midBox.frame.size.width = f.size.width; midBox.needsDisplay = true }
        return true
    }

    /// Where the glow will go: the words just taken, measured in the field's font, ending at the caret.
    private func tookWords(_ piece: String) {
        stopGlow(); hideTip(); tipAt = nil
        tipWanted = true   // once more at the landed caret (Keys.accept's place), for the next word or ⌫ back
        guard !mid, !boxed, let span = GhostRules.glowSpan(piece: piece, width: { [font = label.font] in
            Double(($0 as NSString).size(withAttributes: [.font: font as Any]).width) }) else { return }
        pendingGlow = (CGFloat(span.lead), CGFloat(span.width), lastCaret.minY)
    }

    func hide(_ why: String = "other") {
        if plainVisible {
            lastPlainHidden = GhostRules.involuntaryHide(why) ? (Date(), why) : nil
        }
        gone(why)
        if !replace.isEmpty { Fixer.hidden() }   // a fix offer went: taken, typed over or expired (log)
        text = ""; action = nil; replace = ""; unsure = 0; altHint = ""; mid = false; boxed = false; midBox.isHidden = true; plain()
        quietParts()
        panel.orderOut(nil)
    }

    /// A short line at the screen's top right ("Text has changed"), 1.6 s, on its own paper capsule (app/Unhappy.swift):
    /// it was grey text straight on the wallpaper.
    func flash(_ s: String) {
        guard let scr = NSScreen.main else { return }
        hide("flash")
        S2Toast.show(s, on: scr)
    }
}


/// The suggestion panel (2026-10-21; native colours since 23 November 2026): the system look, one
/// ink, square corners (2 px), no shadow; a colour only as a small square for the kind of offer.


/// A keycap: the panels' small key cap (Panel.keycap); with `tint` (the field's text colour) a quiet cap in that ink.
final class KeyCap: NSView {
    var label = "tab" { didSet { invalidateIntrinsicContentSize(); needsDisplay = true } }
    var size: CGFloat = 11
    var faint = false
    var tint: NSColor?   // the field's text colour, for the keycap after the grey words
    private var ink: NSColor { tint ?? Native.muted }
    private var attrs: [NSAttributedString.Key: Any] {
        [.font: Native.text(size, .medium), .foregroundColor: ink.withAlphaComponent(faint ? 0.55 : 1)]
    }
    override var intrinsicContentSize: NSSize {
        let t = (label as NSString).size(withAttributes: attrs)
        return NSSize(width: max(ceil(t.height) + 6, ceil(t.width) + 10), height: ceil(t.height) + 6)
    }
    func fit() { setFrameSize(intrinsicContentSize) }
    override func draw(_ r: NSRect) {
        let b = bounds, p = NSBezierPath(roundedRect: b.insetBy(dx: 0.25, dy: 0.25), xRadius: Panel.key, yRadius: Panel.key)
        (tint == nil ? Native.key : ink.withAlphaComponent(faint ? 0.06 : 0.09)).setFill(); p.fill()
        (tint == nil ? Native.line : ink.withAlphaComponent(faint ? 0.14 : 0.22)).setStroke(); p.lineWidth = 0.5; p.stroke()
        let t = (label as NSString).size(withAttributes: attrs)
        (label as NSString).draw(at: NSPoint(x: ((b.width - t.width) / 2).rounded(), y: ((b.height - t.height) / 2).rounded()), withAttributes: attrs)
    }
}

/// A panel ground at the caret (a chip, a card): the panels' one ground (Panel.ground), its corner by size.
final class Ground: NSView {
    var radius: CGFloat = Panel.control
    override func draw(_ r: NSRect) { Panel.ground(bounds, radius: radius) }
}

/// The kind of offer as its symbol, drawn in the kind's colour (`Kind` in Look.swift).
final class KindMark: NSView {
    var kind: Kind = .action { didSet { needsDisplay = true } }
    override func draw(_ r: NSRect) { Native.drawMark(kind.mark, in: bounds, tint: kind.color) }
}


extension Ghost {
    /// Test: a picture of the panel and what is around it into data/ghost.png (post <bundle id>.ghostshot).
    func shot() {
        guard panel.isVisible, let scr = NSScreen.screens.first else { log("ghostshot: nothing shown"); return }
        let f = panel.frame, h = scr.frame.height
        let r = CGRect(x: f.minX - 260, y: h - f.maxY - 60, width: max(560, f.width + 300), height: f.height + 120)
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { c, _ in
            guard let d = c?.displays.first else { return }
            let cfg = SCStreamConfiguration()
            cfg.sourceRect = r; cfg.width = Int(r.width * 2); cfg.height = Int(r.height * 2)
            SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: d, excludingWindows: []), configuration: cfg) { img, _ in
                let out = Home.data.appendingPathComponent("ghost.png")
                if let img, let dest = CGImageDestinationCreateWithURL(out as CFURL, "public.png" as CFString, 1, nil) {
                    CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
                }
                log("ghostshot: \(img == nil ? "failed" : "saved")")
            }
        }
    }
}
