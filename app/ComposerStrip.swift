// Strip style "composer" (setting stripStyle, the default since 14 November 2026). StripRules.swift says where each
// part goes and why; this file holds the state and draws it. One view draws everything (no text fields).
// The band beside the camera housing says the state (left) and the user's level and the keys (right); the words sit under it,
// large and in the primary text colour, 1 line growing to 4, then the older lines scroll up. In `live` insert mode
// (setting voiceInsert) the words go into the field, so the strip shows the band only: one place where words show.
// Soft 2 (VSoft2Notch, step 7): the black notch in both appearances; the character beside the state word, the live
// words with their tentative tail and the caret, and the bottom edge swelling with the user's level (S2Swell, from the
// level updates that already arrive; no timer of its own while the user speaks).
// One notch for a whole dictation (8 December 2026, the owner: "one with no jump, a stronger edge, more reactive, ...
// smoother close with less clicks"): every voice state is the record notch's width (StripRules.voiceWidth) and only
// grows or shrinks downward, the width set at once and the height sliding with the drawing centred on the panel; one
// place() per state; the edge follows the voice over its whole travel at up to 30 frames a second, the character's
// size with it; the close is one short fade up into the housing (0.14 s), at once under Reduce Motion.
import AppKit

struct StripContent {
    enum Phase { case listening, piece, finishing, armed, kept, inserted, copied, recording, offer, message }
    var phase: Phase = .listening
    var words = ""                    // a note's words (live while listening, the final text in a draft)
    var quiet = false                 // no microphone signal yet
    var insertNext = false            // finishing: ↩ was pressed, the text goes in once it is read
    var held = false                  // live mode finishing: one ↩ held back
    var reason = ""                   // on the clipboard: why
    var place = "", button = "Insert" // a draft: where Return puts it ("→ Claude", "No text field in Finder"), its button
    var inBand = false                // a short message: in the band beside the mark
    var title = "", point = "", time = "", warning = false, call = false
    var rows: [String] = []           // an offer's rows, or a message
    var kind = "", side = ""
    var me: CGFloat = 0, them: CGFloat?
    var swell: CGFloat = 0            // the user's level, smoothed (S2Swell), 0 ... 1: how deep the bottom edge swells
    var swellStep = 0                 // Reduce Motion: the still step it stands on (quiet, speaking, loud)
    var still = false                 // Reduce Motion was on at the last level update
    var started: Date?                // a note's start, for the time beside the housing
    var clock = ""                    // that time, "0:07"
    var into = ""                     // the app in front while the user speaks ("into Notes")
    var countdown: (Date, Double)?
    var lines = 0                     // lines of words shown (a note grows, never shrinks while it lasts)
    // round three: Return while the user speaks puts in what the user said so far and the note goes on
    var band = ""                     // the quiet line in place of "Listening": "Inserting → Claude", "In the field"
    var bandOK = false                // the band says it is in the field (mint)
    var waking = false                // the voice engine loads; the user's audio is kept and goes in when it is ready
    var lang = ""                     // the language pin: "UK" / "EN" after the state word, "" unpinned
    var quietLine = ""                // what `quiet` says: a dead microphone, or one that works in a quiet room (MicSilenceRules)
    var inVoice = false               // a message that ends a voice note ("No mic signal"): in the same notch, small lines
}

final class ComposerStrip: StripFace {
    static let shared = ComposerStrip()
    let view = ComposerView()

    private var panel: NSPanel?
    private var hits: NSPanel?
    private let hitView = HitView()
    private var controls: [StripButton] = []
    private var hideToken = 0, layoutGen = 0
    private var screenID: NSNumber?
    private var warned: String?
    private var heldMe: Float = 0, heldThem: Float = 0, levelAt = Date.distantPast, meSeen = false, themSeen = false
    private var swellAt = Date.distantPast
    private var countdownTimer: Timer?
    private var settle: Timer?           // after key up: the swell eases back to flat (about a second), then stops
    private var closing = false, closeGen = 0, closeFrom = NSRect.zero
    private var bandGen = 0
    // the preview: a made-up housing and menu bar, nothing put on screen
    var previewing = false
    var previewNotch: CGFloat?
    var previewBar: CGFloat = 32
    var previewScreen: CGFloat = 1512
    var previewLive: Bool?
    /// PREVIEW_ONLY=idle: a real panel that opens, animates and closes off every screen (this rect stands for the screen).
    var offscreen: NSRect?

    private var c: StripContent { get { view.c } set { view.c = newValue } }
    /// On screen and not on its way out (a closing strip takes no more updates and is never reopened by one).
    private var shown: Bool { panel?.isVisible == true && !closing }
    /// What a test can ask after a close: nothing left running (no fade, no settling swell).
    var busy: Bool { closing || settle != nil || panel?.isVisible == true }
    private var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// PREVIEW_ONLY=idle: the panel's alpha and frame now (the close's fade, halfway).
    var panelAlpha: CGFloat { panel?.alphaValue ?? 1 }
    var panelFrame: NSRect { panel?.frame ?? .zero }
    /// Words show in the strip only when the field is not typed into while the user speaks.
    private var wordsShow: Bool { !(previewLive ?? (Drafter.shared.settings.voiceInsert == "live")) }

    private func make() -> NSPanel {
        // the drawing panel: never takes the mouse over any of its area (the swell's room included), never key or main
        // (PassivePanel, tests/notch_rules.swift); the buttons take clicks through the hit panel only
        let p = PassivePanel.make(mouse: false)
        p.identifier = OwnChrome.strip   // left out of Drafter's own screen pictures
        p.contentView = view
        return p
    }

    // MARK: the screen and the housing

    private var screen: NSScreen? {
        NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber) == screenID } ?? NSScreen.main
    }
    private func pin() {
        guard panel?.isVisible != true || !NSScreen.screens.contains(where: { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber) == screenID }) else { return }
        screenID = NSScreen.main?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
    }
    private var notch: CGFloat {
        if let previewNotch, previewing || offscreen != nil { return previewNotch }
        guard let s = screen, s.safeAreaInsets.top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea else { return 0 }
        return max(120, s.frame.width - l.width - r.width)
    }
    private var bar: CGFloat {
        if previewing || offscreen != nil { return previewBar }
        guard let s = screen else { return 24 }
        return s.safeAreaInsets.top > 0 ? s.safeAreaInsets.top : s.frame.maxY - s.visibleFrame.maxY
    }

    var mode: StripMode {
        switch c.phase {
        case .listening, .piece, .finishing, .armed, .kept, .inserted, .copied:
            // speaking, finishing and "In the field" are the speaking notch (the state in its one line)
            return .take(lines: c.lines, level: ComposerView.speakingSize(c.phase), buttons: c.phase == .armed && !controls.isEmpty)
        case .recording: return .long(call: c.call)
        case .offer: return .offer(rows: min(2, c.rows.count))
        case .message:
            // a voice note's message: the voice notch (one line: the speaking size; more: small lines under it)
            if c.inVoice { return .take(lines: c.lines, level: c.lines == 0 && controls.isEmpty, buttons: !controls.isEmpty) }
            return .message(lines: c.lines, button: !controls.isEmpty, inBand: c.inBand)
        }
    }

    /// Lays the strip out for what it shows now and puts it in place. A voice note keeps one width; should the width
    /// ever change it is set at once (the drawing is centred on the panel, so nothing is drawn off-centre or cut) and
    /// only the height slides (0.18 s), the top pinned: the notch grows and shrinks downward only.
    private func place() {
        let bw = controls.isEmpty ? 0 : controls.reduce(CGFloat(-8)) { $0 + $1.frame.width + 8 }
        let sw = previewing ? previewScreen : offscreen?.width ?? (screen?.frame.width ?? 1512)
        let l = StripRules.layout(mode, notch: notch, bar: bar, screen: sw, buttons: bw)
        view.layout = l
        let size = view.outer(l)
        let onScreen = shown
        if previewing || !onScreen { view.frame = NSRect(origin: .zero, size: size) }
        var x = l.buttons?.minX ?? 0
        for b in controls {
            if let r = l.buttons { b.setFrameOrigin(NSPoint(x: view.ox(size.width) + x, y: view.inset(l).top + r.minY)) }
            b.autoresizingMask = [.maxYMargin]   // the view runs y down: pinned to the top while the panel slides
            x += b.frame.width + 8
        }
        view.fitButtons()
        guard let p = panel else { return }
        let target = frame(l, size)
        layoutGen += 1; let gen = layoutGen
        if previewing { view.needsDisplay = true; return }
        if onScreen, p.frame.size != target.size, !still {
            if p.frame.width != target.width || p.frame.minX != target.minX {
                p.setFrame(NSRect(x: target.minX, y: p.frame.minY, width: target.width, height: p.frame.height), display: false)
            }
            if p.frame != target {
                hits?.orderOut(nil)
                NSAnimationContext.runAnimationGroup({ ctx in ctx.duration = 0.18; ctx.timingFunction = CAMediaTimingFunction(name: .easeOut); p.animator().setFrame(target, display: true) },
                                                     completionHandler: { [weak self] in
                                                         guard let self, gen == self.layoutGen else { return }
                                                         self.placeHits(target)
                                                     })
            } else { DispatchQueue.main.async { [weak self] in guard let self, gen == self.layoutGen else { return }; self.placeHits(target) } }
        } else {
            if p.frame != target { p.setFrame(target, display: true) }
            DispatchQueue.main.async { [weak self] in
                guard let self, gen == self.layoutGen else { return }
                self.placeHits(target)
            }
        }
        view.needsDisplay = true
    }
    /// Where the panel goes for a layout: centred under the housing, hanging from the screen's top (or under the bar).
    private func frame(_ l: StripLayout, _ size: CGSize) -> NSRect {
        let s = offscreen ?? screen?.frame ?? .zero, visibleTop = offscreen.map { $0.maxY - bar } ?? screen?.visibleFrame.maxY ?? 0
        let topY = l.hangs ? s.maxY : visibleTop - (l.top - bar)
        return NSRect(x: s.midX - view.inset(l).left - l.centre, y: topY - size.height, width: size.width, height: size.height)
    }

    /// The panel's frame `t` (0...1) of the way through a size change from `from` to `to`, as place() animates it
    /// (PREVIEW_ONLY=notchflow draws these): the width at once, the height eased out with the top pinned.
    static func slide(from: NSRect, to: NSRect, t: CGFloat) -> NSRect {
        let u = 1 - (1 - max(0, min(1, t))) * (1 - max(0, min(1, t)))
        let h = from.height + (to.height - from.height) * u, top = from.maxY + (to.maxY - from.maxY) * u
        return NSRect(x: to.minX, y: top - h, width: to.width, height: h)
    }
    /// The close: one short motion, a fade while it rises into the housing (`closeRise` pt); at once under Reduce Motion.
    static let closeTime = 0.14, closeRise: CGFloat = 8
    /// The close `t` of the way through (eased in): its alpha and how far it has risen.
    static func closing(t: CGFloat) -> (alpha: CGFloat, rise: CGFloat)? {
        let u = max(0, min(1, t)) * max(0, min(1, t))
        return (1 - u, closeRise * u)
    }

    private func placeHits(_ frame: NSRect) {
        guard !controls.isEmpty, !previewing, panel?.isVisible == true else { hits?.orderOut(nil); return }
        if hits == nil {
            let h = PassivePanel.make(mouse: true, above: 3)
            h.identifier = OwnChrome.strip
            h.acceptsMouseMovedEvents = true
            h.contentView = hitView
            hits = h
        }
        // each button takes clicks over main's size at most, with main's pad (StripButton.clicks, NotchCaps)
        let u = controls.dropFirst().reduce(controls[0].clicks) { $0.union($1.clicks) }
        hitView.origin = u.origin; hitView.flippedHost = true   // u is y down from the strip's top
        hits?.setFrame(NSRect(x: frame.minX + u.minX, y: frame.maxY - u.maxY, width: u.width, height: u.height), display: true)
        hits?.orderFrontRegardless()
    }

    private func setControls(_ list: [StripButton]) {
        controls.forEach { $0.removeFromSuperview() }
        controls = list; list.forEach { $0.soft = true; view.addSubview($0) }
        hitView.buttons = list
        if list.isEmpty { hits?.orderOut(nil) }
    }
    private func open() {
        hideToken += 1
        if panel == nil { panel = make() }
        if closing, let p = panel {   // a new note while the last one fades: back at once, where it was
            closeGen += 1; closing = false
            NSAnimationContext.runAnimationGroup { ctx in ctx.duration = 0; p.animator().alphaValue = 1; p.animator().setFrame(closeFrom, display: false) }
            p.alphaValue = 1
        }
        pin()
    }
    private func present() { if !previewing { panel?.orderFrontRegardless() } }
    /// One short motion: the notch fades as it rises into the housing (closeTime), then it is ordered out and its alpha
    /// is back for the next open. Under Reduce Motion it goes at once. Nothing keeps running after it.
    /// The close does not wait on the animation alone: with the display asleep or the screen locked AppKit's window
    /// animation does not tick and its completion never comes (9 December 2026: the strip stayed up, "closing", until
    /// the next note). A plain timer ends it at closeTime + closeSlack whatever the display does; whichever comes first
    /// finishes it, the other finds it done.
    static let closeSlack = 0.1
    private func close() {
        layoutGen += 1; hits?.orderOut(nil); c.started = nil
        settle?.invalidate(); settle = nil
        guard let p = panel, p.isVisible, !closing else { return }
        closeGen += 1; let gen = closeGen
        if previewing || still { p.orderOut(nil); p.alphaValue = 1; return }
        closing = true; closeFrom = p.frame
        let done = { [weak self] in
            guard let self, gen == self.closeGen, self.closing else { return }
            // a fade still in flight is replaced (as open() does), so it cannot set the alpha after the order out
            NSAnimationContext.runAnimationGroup { ctx in ctx.duration = 0; p.animator().alphaValue = 1; p.animator().setFrame(self.closeFrom, display: false) }
            p.orderOut(nil); p.alphaValue = 1; p.setFrame(self.closeFrom, display: false); self.closing = false
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = Self.closeTime; ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            p.animator().alphaValue = 0
            p.animator().setFrame(p.frame.offsetBy(dx: 0, dy: Self.closeRise), display: false)
        }, completionHandler: done)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeTime + Self.closeSlack, execute: done)
    }
    private func say(_ label: String) {
        view.setAccessibilityElement(true); view.setAccessibilityRole(.group); view.setAccessibilityLabel(label)
    }
    private func announce(_ text: String) {
        guard !previewing, offscreen == nil else { return }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
    /// The app in front, for "into …" in the foot (not Drafter itself; empty when unknown). It names where the words
    /// would go if Return were pressed now; Talk still decides that when it is pressed.
    private func frontApp() -> String {
        if previewing { return "Notes" }
        guard let a = NSWorkspace.shared.frontmostApplication, a.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return "" }
        return a.localizedName ?? ""
    }
    /// The words and the lines they take once the user stopped (at most `k`; none when they went into the field live).
    private func fit(_ text: String, max k: Int) {
        c.words = text
        c.lines = wordsShow ? view.lineCount(text, max: k) : 0
    }
    /// A note's next state, put in place once: its content first (the words, `setup`), its buttons, then one place().
    private func takePhase(_ p: StripContent.Phase, _ label: String, text: String? = nil, lines k: Int = StripRules.keptLines,
                           controls list: [StripButton] = [], setup: ((inout StripContent) -> Void)? = nil) {
        open(); setControls(list); countdownTimer?.invalidate()
        let keep = c.phase == .listening || c.phase == .piece || c.phase == .finishing || c.phase == .armed
        if !keep { c = StripContent() }
        c.phase = p; c.quiet = false
        if !ComposerView.speakingSize(p) || p == .inserted { c.swell = 0 }
        say(label)
        if let text { fit(text, max: k) } else if ComposerView.speakingSize(p) { c.lines = 0 }
        setup?(&c)
        place()
        present()
    }

    // MARK: a voice note

    func listening() {
        open(); setControls([]); countdownTimer?.invalidate()
        c = StripContent(); meSeen = false
        c.started = Date(); c.clock = previewing ? "0:07" : "0:00"; c.into = frontApp()
        say("Listening")
        place(); present()
    }

    func level(_ pk: Float, them: Float? = nil) {
        // a hidden strip does nothing with the level: no smoothing, no redraw, no clock or app in front (review)
        guard shown || previewing else { heldMe = 0; heldThem = 0; return }
        heldMe = max(heldMe, pk); if let them { heldThem = max(heldThem, them) }
        // the audio's rate of calls stops here (30 a second while the user speaks); Reduce Motion is asked only for the
        // ones drawn (native round)
        guard Date().timeIntervalSince(levelAt) > (c.phase == .recording ? 0.25 : S2Swell.speakEvery) else { return }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        levelAt = Date()
        meSeen = meSeen || heldMe >= 0.004; themSeen = themSeen || heldThem >= 0.004
        if c.phase == .recording {
            c.me = still ? (meSeen ? 0.3 : 0) : Pill.share(heldMe)
            if them != nil { c.them = still ? (themSeen ? 0.3 : 0) : Pill.share(heldThem) }
            view.needsDisplay = true
        } else if c.phase == .listening || c.phase == .piece {
            // the bottom edge: the voice spread over the whole travel (S2Swell.speech), smoothed toward it (fast up, slow
            // down); Reduce Motion: still steps on the meter as before, no smoothing
            let share = Pill.share(heldMe), now = Date()
            let dt = previewing ? S2Swell.speakEvery : min(0.5, now.timeIntervalSince(swellAt))
            swellAt = now
            let was = c.swell, wasStep = c.swellStep, wasStill = c.still
            c.still = still
            if still { c.swellStep = S2Swell.step(c.swellStep, level: share); c.swell = S2Swell.steps[c.swellStep] }
            else { c.swell = S2Swell.smooth(c.swell, toward: S2Swell.speech(share), dt: dt, attack: S2Swell.speakAttack) }
            // silence: once the edge is flat nothing is redrawn (the time still turns once a second)
            let moved = still ? c.swellStep != wasStep || !wasStill : !(c.swell < 0.004 && was < 0.004)
            // the time (and the app in front) change once a second at most
            var tick = false
            if let st = c.started, !previewing {
                let sec = Int(now.timeIntervalSince(st)), clock = String(format: "%d:%02d", sec / 60, sec % 60)
                if clock != c.clock { c.clock = clock; c.into = frontApp(); tick = true }
            }
            if moved || tick { view.redrawLevel(clock: tick, level: moved) }
        }
        heldMe = 0; heldThem = 0
    }

    /// The live words. Empty while the strip is open: a live-mode piece went into the field.
    func draft(_ text: String) {
        guard shown || previewing else { return }
        if text.isEmpty {
            // live mode: a piece went into the field (enter mode has no pieces; an empty draft is noise there)
            if c.phase == .listening, !wordsShow { c.phase = .piece; say("In the field, still listening"); view.needsDisplay = true }
            return
        }
        if c.phase == .piece { c.phase = .listening }
        guard c.phase == .listening else { return }
        c.words = text; view.needsDisplay = true   // the speaking notch never grows with the words
    }

    func langMark(_ mark: String) {
        guard shown || previewing, c.phase == .listening || c.phase == .piece else { return }
        c.lang = mark; say(mark.isEmpty ? "Listening" : "Listening · " + mark); view.needsDisplay = true
    }

    func note(_ text: String?) {
        guard shown || previewing, c.phase == .listening else { return }
        c.quiet = text != nil; c.quietLine = text ?? ""; say(text ?? "Listening"); view.needsDisplay = true
    }

    /// Return while the user speaks: the segment so far is on its way to the field; the new segment's words start fresh, the
    /// level goes on. The line says where it goes.
    func segment(_ line: String) {
        guard shown || previewing, c.phase == .listening || c.phase == .piece else { return }
        bandGen += 1
        c.phase = .listening; c.band = line; c.bandOK = false; c.words = ""   // the room keeps its size
        say(line + ", still listening")
        view.needsDisplay = true
    }

    /// A segment's insert landed (or went to the clipboard). While the user still speaks it is a short mark in the band that
    /// never hides the user's live words; once the note is over it is the usual receipt.
    func segmentDone(ok: Bool, reason: String) {
        guard c.phase == .listening || c.phase == .piece || c.phase == .finishing else { ok ? inserted() : copied(reason); return }
        bandGen += 1; let gen = bandGen
        c.band = ok ? "In the field" : "On the clipboard · " + reason; c.bandOK = ok
        say(c.band + ", still listening"); announce(ok ? "In the field" : "On the clipboard")
        view.needsDisplay = true
        guard !previewing else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + (ok ? 1.5 : 3)) { [weak self] in
            guard let self, gen == self.bandGen else { return }
            self.c.band = ""; self.c.bandOK = false; self.view.needsDisplay = true
        }
    }

    func waking(_ on: Bool) {
        guard c.waking != on, shown || previewing else { return }
        c.waking = on
        if c.phase == .listening { say(on ? "Waking, your words are kept" : "Listening"); view.needsDisplay = true }
    }

    func reading() { finish(insert: false, safety: false) }   // a long recording: its own end hides it

    func finishing(insert: Bool) { finish(insert: insert, safety: true) }

    /// Key up: the speaking notch says "Finishing" in its line (no new size); the edge eases back to flat. `safety`: a
    /// note's strip is never left up, whatever happens to the take (the flow gives up after finishingFor).
    private func finish(insert: Bool, safety: Bool) {
        guard c.phase != .inserted, c.phase != .recording else { return }
        let was = c.phase
        takePhase(.finishing, insert ? "Finishing, then it goes in" : "Finishing") { c in
            if was != .finishing { c.band = ""; c.bandOK = false }
            c.insertNext = insert || (was == .finishing && c.insertNext)
        }
        if was != .finishing { settleSwell() }
        if safety { hide(after: VoiceFlowRules.finishingFor + 5) }
    }

    /// After key up the edge eases back to flat at the speaking rate (S2Swell.release), then the timer stops; at once
    /// under Reduce Motion. Only the swell's and the character's rects are redrawn.
    private func settleSwell() {
        settle?.invalidate(); settle = nil
        if c.still || still { c.swell = 0; c.swellStep = 0; view.redrawLevel(); return }
        guard !previewing, c.swell > 0.01 else { c.swell = 0; return }
        var at = Date()
        settle = Timer.scheduledTimer(withTimeInterval: S2Swell.speakEvery, repeats: true) { [weak self] t in
            guard let self, self.shown, ComposerView.speakingSize(self.c.phase) else { t.invalidate(); self?.settle = nil; return }
            let now = Date()
            self.c.swell = S2Swell.smooth(self.c.swell, toward: 0, dt: now.timeIntervalSince(at)); at = now
            if self.c.swell < 0.01 { self.c.swell = 0; t.invalidate(); self.settle = nil }
            self.view.redrawLevel()
        }
    }

    func held() {
        guard c.phase == .finishing || c.phase == .listening || c.phase == .piece else { return }
        if c.phase != .finishing { takePhase(.finishing, "Finishing"); settleSwell() }
        c.held = true; say("Finishing, press Return again"); announce("Finishing, press Return again")
        view.needsDisplay = true
    }

    func armed(_ text: String) {
        // the words (up to 4 small lines) and the buttons in one place(): the notch grows down once
        takePhase(.armed, "Draft ready. Return inserts it, Escape drops it.", text: text, lines: StripRules.draftLines, controls: draftKeys())
        hide(after: VoiceFlowRules.armedFor + 5)   // safety: the flow keeps it after armedFor; never left up
        announce("Draft ready")
    }

    /// The draft's keys as buttons (as an offer's): a filled Insert (or Copy where there is no field) and a quiet Drop.
    /// A click does what the key does.
    private func draftKeys() -> [StripButton] {
        let go = StripButton(c.button, key: StripRules.key(.ret, tight: true), style: .primary) { Talk.shared.flowEvent(.ret) }
        go.toolTip = c.button + ": Return"
        let drop = StripButton("Drop", key: StripRules.key(.esc), style: .quiet) { Talk.shared.flowEvent(.esc) }
        drop.toolTip = "Drop: Esc. The voice note stays in the journal."
        return [go, drop]
    }

    /// Where a draft goes if the user presses Return now (Talk reads the focused field, at most 4 times a second).
    func target(_ place: String, button: String) {
        guard c.phase == .armed || previewing else { return }
        let relabel = c.button != button
        c.place = place; c.button = button
        say("Draft ready. " + place)
        if relabel, c.phase == .armed { setControls(draftKeys()); self.place() } else { view.needsDisplay = true }
    }

    func kept(_ text: String) {
        takePhase(.kept, "In the journal. Control Option R inserts it again.", text: text, lines: StripRules.keptLines)
        hide(after: VoiceFlowRules.keptFor)
    }

    func landed() { inserted() }

    /// The same notch says it is done ("In the field" in its line, the speaking size), then goes. A strip already
    /// closed (or closing) is not opened again for it.
    func inserted() {
        guard shown || previewing else { return }
        takePhase(.inserted, "In the field", text: "")
        if !previewing { view.drawIn() }
        announce("In the field")
        hide(after: VoiceFlowRules.insertedFor)
    }

    /// The text is on the clipboard (no field took it): the state line and why, under it. The one receipt that opens
    /// the strip when it is closed: the user has to know where the words went.
    func copied(_ reason: String) {
        takePhase(.copied, "On the clipboard. " + reason, text: "") { c in c.reason = reason; c.lines = 1 }
        announce("On the clipboard")
        hide(after: max(3, VoiceFlowRules.shownFor + 1.5))
    }

    // MARK: a long recording or a call

    func recording(call: Bool, seconds: Int, title: String, outline: [String], event: String = "", shots: Int = 0, warning: String? = nil) {
        let first = c.phase != .recording
        open()
        if first {
            c = StripContent(); c.phase = .recording; c.call = call; c.them = call ? 0 : nil
            meSeen = false; themSeen = false
            // Stop stays in reach for the whole recording; a click arms it, a second within 3 s stops (a stray click never
            // ends a call). Plain, not coral: the live dot is the one coral thing.
            let stop = StripButton("Stop & save", key: StripRules.key(.shiftRightOption), style: .plain, confirm: "Click again to stop") { Talk.shared.stopRecording("the strip") }
            stop.toolTip = "Stop & save: ⇧ Right Option"
            setControls([stop])
            announce(call ? "Recording a call" : "Recording")
        }
        c.call = call
        c.time = String(format: "%d:%02d", seconds / 60, seconds % 60)
        c.title = !event.isEmpty ? event : !title.isEmpty ? title : (call ? "Call" : "Long recording")
        c.warning = warning != nil
        c.point = warning ?? outline.first ?? (call ? "Both sides, on this Mac" : "Your microphone, on this Mac")
        if warning != warned { warned = warning; if let warning { announce(warning) } }
        say((call ? "Recording a call, " : "Recording, ") + c.time)
        if first || !shown { place() } else { view.needsDisplay = true }
        present()
    }

    // MARK: offers and messages

    func offer(_ rows: [String], kind: String, side: String = "", controls list: [StripButton], seconds: Double) {
        open(); countdownTimer?.invalidate()
        c = StripContent(); c.phase = .offer; c.rows = Array(rows.prefix(3)); c.kind = kind; c.side = side
        setControls(list)
        place(); present()
        c.countdown = (Date(), seconds)
        let step = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1.0 : 0.1
        if !previewing {
            countdownTimer = Timer.scheduledTimer(withTimeInterval: step, repeats: true) { [weak self] t in
                guard let self, let cd = self.c.countdown, Date().timeIntervalSince(cd.0) < cd.1 else { t.invalidate(); return }
                self.view.needsDisplay = true
            }
        }
        hide(after: seconds)
        let spoken = ([kind] + Array(rows.prefix(3)) + list.map { $0.spoken }).joined(separator: ". ")
        say(spoken); announce(spoken)
    }

    func offerRow(_ i: Int, _ text: String) {
        guard shown || previewing, c.phase == .offer, i < c.rows.count else { return }
        c.rows[i] = text; view.needsDisplay = true
    }

    func hide(after: Double = 0) {
        hideToken += 1; let mine = hideToken
        DispatchQueue.main.asyncAfter(deadline: .now() + after) { [weak self] in
            guard let self, mine == self.hideToken else { return }
            self.countdownTimer?.invalidate(); self.close()
        }
    }

    func show(_ text: String, seconds: Double, lines n: Int = 2) {
        message(text, lines: n, button: nil)
        hide(after: seconds)
    }

    func flash(_ text: String, button: StripButton? = nil) {
        message(text, lines: 2, button: button)
        hide(after: button == nil ? 1.8 : 5)
    }

    private func message(_ text: String, lines n: Int, button: StripButton?) {
        // a message that takes over a voice note's strip (or a voice note's message) stays in the same notch when it fits
        // its line and up to 4 small lines under it: no width jump at the end of a dictation
        let fromVoice = (shown || previewing) && (c.phase == .message ? c.inVoice : c.phase != .recording && c.phase != .offer)
        let clock = c.clock
        open(); countdownTimer?.invalidate()
        c = StripContent(); c.phase = .message
        let t = text.count > 420 ? String(text.prefix(417)) + "…" : text
        c.rows = [t]
        setControls(button.map { [$0] } ?? [])
        if fromVoice {
            let k = view.voiceLines(t)
            if k <= 1 + StripRules.draftLines {
                c.inVoice = true; c.clock = clock; c.lines = k - 1
                place(); say(t); present(); return
            }
        }
        c.lines = 1
        // with the housing: one short line sits in the band beside the mark, a second row only for a longer text
        c.inBand = notch > 0
        place()
        if c.inBand, view.fitsOneLine(t), StripRules.problems(view.layout, mode).isEmpty { say(t); present(); return }
        c.inBand = false
        place()   // one line first, to know the room
        c.lines = min(max(1, n), view.linesNeeded(t))
        if c.lines > 1 { place() }
        say(t)
        present()
    }

    // MARK: preview (made-up text only)

    /// Puts a made-up state on the view without the clock (the preview renders only).
    func previewSet(_ f: (inout StripContent) -> Void) { f(&c); place() }
    /// One made-up level update at the strip's rate (previews).
    func previewLevel(_ pk: Float) { levelAt = .distantPast; heldMe = 0; level(pk) }
    func previewLevels(_ n: Int) {
        for i in 0..<n { levelAt = .distantPast; heldMe = 0; level(Float(0.004 + 0.18 * abs(sin(Double(i) * 0.7) * sin(Double(i) * 0.23)))) }
    }
    func previewStart(notch: CGFloat, bar: CGFloat, screen: CGFloat = 1512, live: Bool = false) {
        previewing = true; previewNotch = notch; previewBar = bar; previewScreen = screen; previewLive = live
        if panel == nil { panel = make() }
    }

    func preview(_ folder: String) throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        previewStart(notch: 200, bar: { if let s = NSScreen.main, s.safeAreaInsets.top > 0 { return s.safeAreaInsets.top }; return 32 }())
        listening(); draft("A made-up note for the strip")
        try UIShots.composerScene(self, folder + "/listening.png")
    }
}

// MARK: the view

/// The notch's black with, in dark, its 1 pt light edge (the hand-over's `--halo`, a 1 px glow): drawn as a thin stroke
/// under the fill rather than a blurred shadow, which cost more than the rest of a level update.
enum S2Notch {
    static func fill(_ cg: CGContext, _ path: CGPath) {
        if let halo = S2Halo.glow(dark: S2Draw.dark) {
            cg.addPath(path); cg.setLineWidth(2 * CGFloat(halo.radius)); cg.setLineJoin(.round)
            cg.setStrokeColor(CGColor(srgbRed: halo.color.r, green: halo.color.g, blue: halo.color.b, alpha: halo.color.a * 0.6))
            cg.strokePath()
        }
        cg.addPath(path); cg.setFillColor(S2Draw.c(.notch).cgColor); cg.fillPath()
    }
}

/// The Soft 2 notch (VSoft2Notch), drawn with y down from the strip's top. Black in both appearances; in dark a 1 pt
/// light glow (the hand-over's `--halo`) keeps it apart from the dark menu bar.
final class ComposerView: NSView {
    nonisolated(unsafe) static var draws = 0   // counted by PREVIEW_ONLY=idle (app/PreviewIdle.swift)
    var c = StripContent()
    var layout = StripRules.layout(.take(lines: 0, level: true), notch: 200, bar: 32)
    /// Previews: draw the character at this moment instead of now.
    var previewTime: Double?
    override var isFlipped: Bool { true }
    init() { super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }

    /// Room around the strip: the small outward curves where a hanging strip meets the top edge; a voice note hangs as
    /// the record notch does, 1 pt in from each side of its panel (no curves, the same width).
    /// A floating capsule keeps 1 pt all round, so the dark edge's outer half is not cut by the panel.
    func inset(_ l: StripLayout) -> NSEdgeInsets {
        l.hangs ? (l.voice ? NSEdgeInsets(top: 0, left: 1, bottom: 0, right: 1) : NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 8)) : NSEdgeInsets(top: 1, left: 1, bottom: 1, right: 1)
    }
    func outer(_ l: StripLayout) -> CGSize {
        let i = inset(l); return CGSize(width: l.size.width + i.left + i.right, height: l.size.height + i.top + i.bottom)
    }
    /// Where the layout's left edge sits in a view `width` wide: centred, so a panel that is still another width never
    /// shows the drawing off-centre or cut at one side.
    func ox(_ width: CGFloat) -> CGFloat { (width - layout.size.width) / 2 }
    /// A layout rect (y down from the strip's top) in this view (also y down, so it stays pinned to the top while the
    /// panel slides), centred across.
    func R(_ r: CGRect) -> NSRect { r.offsetBy(dx: ox(bounds.width), dy: inset(layout).top) }
    /// The phases shown at the speaking size (the state in the speaking line): listening, finishing, "In the field".
    static func speakingSize(_ p: StripContent.Phase) -> Bool { p == .listening || p == .piece || p == .finishing || p == .inserted }

    /// While the panel still grows toward its size, a button below its current bottom edge waits hidden (it would show
    /// on nothing under the black); it shows once the panel reaches it.
    override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); fitButtons() }
    func fitButtons() {
        guard layout.voice else { subviews.forEach { $0.isHidden = false }; return }
        for b in subviews { b.isHidden = b.frame.maxY > bounds.height - layout.edge + 0.5 }
    }

    func drawIn() { needsDisplay = true }   // the character's "done" says it; no extra frames (Soft 2)

    /// What a level update marks to redraw: the swell under the body and the character, apart and never over the words
    /// (StripRules.levelDirty, tested); the time only when its second changes, see redrawLevel.
    var levelDirty: [NSRect] { layout.level == nil ? [bounds] : StripRules.levelDirty(layout).map(R) }
    func redrawLevel(clock: Bool = false, level: Bool = true) {
        guard layout.level != nil else { needsDisplay = true; return }
        if level { levelDirty.forEach { setNeedsDisplay($0) } }
        if clock, let r = layout.count { setNeedsDisplay(R(r)) }
        if clock, let r = layout.foot { setNeedsDisplay(R(r)) }
    }

    // MARK: type

    static let words = S2Type.base   // a message's words
    private var on: NSColor { S2Draw.c(.onNotch) }
    private var on2: NSColor { S2Draw.c(.onNotch2) }

    /// The room one line of words has once the user stops: the voice notch's one width, small type like the speaking
    /// line; at most `k` lines, the start cut ("… " then the newest words).
    private var room: CGFloat { StripRules.wordsWidth(notch: layout.notch.width) - 8 }
    private func shownLines(_ t: String, max k: Int) -> [String] {
        StripRules.lines(t, room: room, max: k) { S2Draw.width($0, ComposerView.speak) }
    }
    /// While the user speaks: one small line, the newest words (StripRules.tail), the newest two a step quieter.
    static let speak = S2Type(size: 12, line: 16, weight: 600), speakTail = S2Type(size: 12, line: 16, weight: 500)
    static let clockType = S2Type(size: 11, line: 14, weight: 700, tabular: true)
    static let keyWords = S2Type(size: 12, line: 16, weight: 600)
    func lineCount(_ t: String, max k: Int = StripRules.maxLines) -> Int { shownLines(t, max: k).count }

    /// The text fits the layout's text rect on one line.
    func fitsOneLine(_ t: String) -> Bool {
        guard let r = layout.text else { return false }
        return S2Draw.width(t, .base) <= r.width
    }
    func linesNeeded(_ t: String) -> Int {
        guard let r = layout.text else { return 1 }
        return S2Draw.lines(t, .base, width: r.width, max: 20)
    }

    /// The state word and the keys for a note's phase.
    private var stateWord: String {
        switch c.phase {
        case .listening: return (!c.band.isEmpty ? c.band : c.quiet ? c.quietLine : c.waking ? "Waking" : "Listening") + langWord
        case .piece: return "In the field · listening" + langWord
        case .finishing: return !c.band.isEmpty ? c.band : "Finishing"
        case .armed: return "Draft ready"
        case .kept: return "In the journal"
        case .inserted: return "In the field"
        case .copied: return "On the clipboard"
        default: return ""
        }
    }
    private var langWord: String { c.lang.isEmpty ? "" : " · " + c.lang }
    /// Key hints: a key, then the verb it does ("↩ insert").
    private var keys: [(String, String)] {
        switch c.phase {
        case .listening, .piece: return [(StripRules.key(.ret, tight: true), "insert"), (StripRules.key(.rightOption, tight: true), "stop")]
        case .finishing: return c.held ? [("↩", "press again")] : c.insertNext ? [("", "goes in next"), ("Esc", "drop")] : [("Esc", "drop")]
        case .armed: return []                      // the buttons say it; the line says where it goes
        case .kept:
            let st = Drafter.shared.settings
            return StripRules.againKey(tap: st.againTap && st.voice, chord: st.againKey).map { [($0, "insert again")] } ?? []
        case .inserted: return [("⌘Z", "undo")]
        case .copied: return [("⌘V", "paste")]
        default: return []
        }
    }
    /// The character for a note's phase (calm in the notch; the hand-over's step 7: listening beside the state word).
    private var charState: S2CharState {
        switch c.phase {
        case .listening: return c.quiet ? (c.quietLine == MicSilenceRules.quietLine ? .idle : .wrong) : c.waking ? .working : .listening
        case .piece: return .listening
        case .finishing: return .working
        case .copied: return .wrong   // the words did not reach a field: on the clipboard instead
        case .armed: return .idle
        case .kept, .inserted: return .done
        default: return .idle
        }
    }

    // MARK: draw

    override func draw(_ dirty: NSRect) { Self.draws += 1;
        let l = layout
        let ground = drawGround(l)
        // a voice note: letters only on the black (while the panel still grows, nothing shows under its edge)
        if l.voice, let cg = NSGraphicsContext.current?.cgContext { cg.addPath(ground); cg.clip() }
        drawMark(l)
        switch c.phase {
        case .recording: drawLong(l)
        case .offer: drawOffer(l)
        case .message: drawMessage(l)
        default: drawTake(l)
        }
    }

    /// How deep the bottom edge swells now: the level while the user speaks (easing back to flat after key up), flat
    /// otherwise.
    private var depth: CGFloat {
        let live = ComposerView.speakingSize(c.phase) && !c.quiet && layout.level != nil
        return live ? S2Swell.depth(c.swell, corner: layout.edge, loud: layout.loud) : layout.edge
    }

    /// The black: flat top against the screen's top edge (a capsule: round top corners), straight sides, then the
    /// bottom edge (S2Swell). One path, filled once.
    func groundPath(_ l: StripLayout) -> CGPath {
        let b = R(l.bounds), w = l.size.width, x0 = b.minX
        // the panel still growing toward this size (place() slides the height): the body ends where the panel does, so
        // the edge rides at its bottom instead of being cut flat
        let body = max(min(l.band, l.body), l.body - max(0, b.maxY - bounds.maxY))
        let p = CGMutablePath()
        if l.edge == 0 {   // a plain capsule (a message on a screen without a housing)
            let r = min(16, b.height / 2)
            p.addRoundedRect(in: b, cornerWidth: r, cornerHeight: r); return p
        }
        if l.hangs { p.addRect(CGRect(x: x0, y: b.minY, width: w, height: body)) }
        else {
            let r = min(max(l.edge, 12), l.body / 2)
            p.move(to: CGPoint(x: x0, y: b.minY + body)); p.addLine(to: CGPoint(x: x0, y: b.minY + r))
            p.addArc(tangent1End: CGPoint(x: x0, y: b.minY), tangent2End: CGPoint(x: x0 + r, y: b.minY), radius: r)
            p.addLine(to: CGPoint(x: x0 + w - r, y: b.minY))
            p.addArc(tangent1End: CGPoint(x: x0 + w, y: b.minY), tangent2End: CGPoint(x: x0 + w, y: b.minY + r), radius: r)
            p.addLine(to: CGPoint(x: x0 + w, y: b.minY + body)); p.closeSubpath()
        }
        // a voice note's bump is narrower and steeper under the centre (S2Swell.tightNear/Far), so its travel reads
        p.addPath(l.voice ? S2Swell.path(width: w, depth: depth, corner: l.edge, top: b.minY + body, near: S2Swell.tightNear, far: S2Swell.tightFar)
                          : S2Swell.path(width: w, depth: depth, corner: l.edge, top: b.minY + body), transform: CGAffineTransform(translationX: x0, y: 0))
        return p
    }

    @discardableResult
    private func drawGround(_ l: StripLayout) -> CGPath {
        let path = groundPath(l)
        guard let cg = NSGraphicsContext.current?.cgContext else { return path }
        S2Notch.fill(cg, path)
        if l.hangs && !l.voice {
            S2Draw.c(.notch).setFill()
            let b = R(l.bounds)
            fillet(corner: NSPoint(x: b.minX, y: b.minY), left: true, f: 8)
            fillet(corner: NSPoint(x: b.maxX, y: b.minY), left: false, f: 8)
        }
        return path
    }
    /// A concave curve outside `corner` along the screen's top edge: the square of side f beside it, less a quarter circle.
    private func fillet(corner p: NSPoint, left: Bool, f: CGFloat) {
        let dx: CGFloat = left ? -f : f
        let path = NSBezierPath()
        path.move(to: NSPoint(x: p.x + dx, y: p.y)); path.line(to: p); path.line(to: NSPoint(x: p.x, y: p.y + f))
        path.appendArc(withCenter: NSPoint(x: p.x + dx, y: p.y + f), radius: f, startAngle: left ? 0 : 180, endAngle: 270, clockwise: left)
        path.close(); path.fill()
    }

    private func drawMark(_ l: StripLayout) {
        let m = R(l.mark)
        guard needsToDraw(m.insetBy(dx: -StripRules.markRoom, dy: -StripRules.markRoom)) else { return }
        switch c.phase {
        case .recording:   // the record dot: an 18 pt halo, a 10 pt dot; a ring when a side is not heard
            let d = NSRect(x: m.midX - 9, y: m.midY - 9, width: 18, height: 18)
            if c.warning {
                on2.setStroke(); let p = NSBezierPath(ovalIn: d.insetBy(dx: 4.75, dy: 4.75)); p.lineWidth = 1.5; p.stroke()
            } else {
                S2Draw.c(.recHalo).setFill(); NSBezierPath(ovalIn: d).fill()
                S2Draw.c(.rec).setFill(); NSBezierPath(ovalIn: d.insetBy(dx: 4, dy: 4)).fill()
            }
        case .offer:   // the kind's chip: a call in the clip colour with a black phone, others on the notch key face
            let call = c.kind == "Call"
            S2Draw.c(call ? .notchClip : .nkcBg).setFill(); NSBezierPath(ovalIn: m).fill()
            TapeDraw.glyph(call ? "phone" : "chat", m.insetBy(dx: 5, dy: 5), color: S2Draw.c(call ? .notchClipGlyph : .onNotch))
        case .message:   // a tick only when it went well; main ticked "Could not save" too
            let tone = UnhappyRules.tone(c.rows.first ?? "")
            if tone == .fine { TapeDraw.glyph("check", l.voice ? m.insetBy(dx: 4, dy: 4) : m, color: on2) }
            else { S2UnhappyDraw.mark(tone == .wrong ? .wrong : .idle, in: l.voice ? m : m.insetBy(dx: -4, dy: -4)) }
        default:
            guard let cg = NSGraphicsContext.current?.cgContext else { return }
            let reduce = c.still || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            let t = previewTime ?? Date().timeIntervalSinceReferenceDate
            // listening: its size follows the voice (1 ... 1.12) in place of the loop; the eye still looks and blinks
            let voice: CGFloat? = (c.phase == .listening || c.phase == .piece) && !c.quiet ? c.swell : nil
            let pose = S2CharMotion.pose(charState, calm: true, size: m.width, t: t, reduceMotion: reduce, voice: voice)
            S2CharCG.draw(cg, in: m, pose: pose, size: m.width, colors: S2CharCG.colors(dark: S2Draw.dark))
        }
    }

    /// A note once the user stopped: the time where it was, the state line (a key hint or where a draft goes at its
    /// right, when they fit), then the words in small lines from the top: the newest 3 in the journal, the draft's 4.
    private func drawTake(_ l: StripLayout) {
        if l.level != nil { drawSpeaking(l); return }
        drawClock(l)
        if let s = l.state, needsToDraw(R(s)) { drawStateLine(R(s)) }
        guard let r0 = l.text else { return }
        let r = R(r0)
        guard needsToDraw(r) else { return }
        let t = ComposerView.speak, h = StripRules.speakLine
        if c.phase == .copied {
            S2Draw.line(c.reason, t, on2, x: r.minX, mid: r.minY + h / 2, width: r.width); return
        }
        let ls = StripRules.lines(c.words, room: r.width - 8, max: max(1, c.lines)) { S2Draw.width($0, t) }
        for (i, s) in ls.enumerated() {
            let mid = r.minY + CGFloat(i) * h + h / 2
            S2Draw.line(s, t, i == 0 && s.hasPrefix("… ") ? on2 : on, x: r.minX, mid: mid, width: r.width)
        }
    }

    /// The time in the right wing (frozen once the user stops: the take's length).
    private func drawClock(_ l: StripLayout) {
        guard let r = l.count, !c.clock.isEmpty, needsToDraw(R(r)) else { return }
        let rr = R(r), w = S2Draw.width(c.clock, ComposerView.clockType)
        S2Draw.line(c.clock, ComposerView.clockType, on2, x: l.hangs ? rr.minX + max(0, (rr.width - w) / 2) : rr.maxX - w, mid: rr.midY)
    }

    /// The one line once the user stopped: the state word left ("In the field" in mint), and at its right what fits:
    /// the keys as small words ("⌘Z undo"), or for a draft where Return puts it. What does not fit is left out (the
    /// keys keep working).
    private func drawStateLine(_ r: NSRect) {
        let t = ComposerView.speak
        let ok = c.phase == .inserted || (c.bandOK && !c.band.isEmpty)
        let sw = S2Draw.line(stateWord, t, ok ? S2Draw.c(.notchClip) : on, x: r.minX, mid: r.midY, width: r.width)
        let right = NSRect(x: r.minX + sw + 12, y: r.minY, width: max(0, r.width - sw - 12), height: r.height)
        if c.phase == .armed { drawInto(right) } else { drawKeys(keys, right) }
    }

    /// While the user speaks: the character (drawMark), the time right of the housing, and one small line: the newest
    /// words cut at the start, the newest two (still changing) a step quieter, the caret after them. Before the first
    /// word, or while the microphone is quiet or waking, the line says so; a segment's short mark takes it for a moment.
    private func drawSpeaking(_ l: StripLayout) {
        drawClock(l)
        guard let r0 = l.text else { return }
        let r = R(r0)
        guard needsToDraw(r) else { return }
        let t = ComposerView.speak
        if !c.band.isEmpty {
            S2Draw.line(c.band, t, c.bandOK ? S2Draw.c(.notchClip) : on, x: r.minX, mid: r.midY, width: r.width); return
        }
        // finishing and "In the field": the same notch says it in its one line
        if c.phase != .listening && c.phase != .piece { drawStateLine(r); return }
        if c.words.isEmpty || c.quiet || c.waking || c.phase == .piece {
            S2Draw.line(stateWord, t, on2, x: r.minX, mid: r.midY, width: r.width); return
        }
        let s = StripRules.tail(c.words, room: r.width - 6) { S2Draw.width($0, t) }
        let tailFrom = StripRules.newestFrom(s, words: 2)
        var x = r.minX
        if tailFrom > 0 { x += S2Draw.line(String(s.prefix(tailFrom)), t, s.hasPrefix("… ") && tailFrom <= 2 ? on2 : on, x: x, mid: r.midY) }
        x += S2Draw.line(String(s.dropFirst(tailFrom)), ComposerView.speakTail, on2, x: x, mid: r.midY)
        // the caret on the notch: 2 pt in the character's eye colour
        S2Draw.c(.lightB).setFill()
        NSBezierPath(roundedRect: NSRect(x: min(x + 1, r.maxX - 2), y: (r.midY - 6.5).rounded(), width: 2, height: 13), xRadius: 1, yRadius: 1).fill()
    }

    /// Where Return puts a draft, right-aligned in `r`: "↳ into Notes", only "Notes" when that is all that fits, or the
    /// reason there is no field ("No text field in Finder", in amber), cut to the room.
    private func drawInto(_ r: NSRect) {
        guard r.width > 20, c.phase == .armed else { return }
        let small = ComposerView.keyWords, bold = S2Type(size: 12, line: 16, weight: 800)
        if !c.place.hasPrefix("→ ") {
            guard !c.place.isEmpty else { return }
            let w = min(r.width, S2Draw.width(c.place, small))
            S2Draw.line(c.place, small, c.button == "Insert" ? on : S2Draw.c(.lightB), x: r.maxX - w, mid: r.midY, width: w); return
        }
        let place = String(c.place.dropFirst(2))
        let pw = S2Draw.width(place, bold), lead = S2Draw.width("↳", small) + 6 + S2Draw.width("into", small) + 4
        if lead + pw <= r.width {
            var x = r.maxX - lead - pw
            x += S2Draw.line("↳", small, on2, x: x, mid: r.midY) + 6
            x += S2Draw.line("into", small, on2, x: x, mid: r.midY) + 4
            S2Draw.line(place, bold, on, x: x, mid: r.midY)
        } else {
            let w = min(r.width, pw)
            S2Draw.line(place, bold, on, x: r.maxX - w, mid: r.midY, width: w)
        }
    }

    /// Keys as small words ("⌘Z undo"): the key in the line's ink, its verb a step quieter, right-aligned in `r`; the
    /// last ones are left out until the rest fit (16 pt high, the speaking line's: no key caps).
    private func drawKeys(_ list: [(String, String)], _ r: NSRect) {
        let gap: CGFloat = 10, inner: CGFloat = 4, key = S2Type(size: 12, line: 16, weight: 700), verb = S2Type(size: 12, line: 16, weight: 500)
        func width(_ k: String, _ v: String) -> CGFloat { (k.isEmpty ? 0 : S2Draw.width(k, key) + inner) + S2Draw.width(v, verb) }
        var shown = list
        while !shown.isEmpty, shown.map({ width($0.0, $0.1) }).reduce(0, +) + gap * CGFloat(shown.count - 1) > r.width { shown.removeLast() }
        var x = r.maxX - (shown.map { width($0.0, $0.1) }.reduce(0, +) + gap * CGFloat(max(0, shown.count - 1)))
        for (k, v) in shown {
            if !k.isEmpty { x += S2Draw.line(k, key, on, x: x, mid: r.midY) + inner }
            x += S2Draw.line(v, verb, on2, x: x, mid: r.midY) + gap
        }
    }

    private func drawLong(_ l: StripLayout) {
        if let s = l.state { S2Draw.line((c.call ? "Call · " : "Recording · ") + c.time, .wingSmall, on, x: R(s).minX, mid: R(s).midY, width: R(s).width) }
        if let t = l.text { S2Draw.line(c.title, ComposerView.title, on, x: R(t).minX, mid: R(t).midY, width: R(t).width) }
        let sides: [(String, CGFloat, NSColor)] = [("me", c.me, on)] + (c.them.map { [("them", $0, on2)] } ?? [])
        for (i, (name, v, col)) in sides.enumerated() where i < l.levels.count {
            let r = R(l.levels[i])
            S2Draw.c(.nkcBg).setFill(); NSBezierPath(roundedRect: r, xRadius: 2, yRadius: 2).fill()
            if v > 0 { col.setFill(); NSBezierPath(roundedRect: NSRect(x: r.minX, y: r.minY, width: max(4, (r.width * v).rounded()), height: r.height), xRadius: 2, yRadius: 2).fill() }
            if i < l.labels.count { S2Draw.line(name, S2Type(size: 12, line: 16, weight: 600), on2, x: R(l.labels[i]).minX, mid: R(l.labels[i]).midY) }
        }
        if let t2 = l.text2 {
            let r = R(t2)
            if c.warning {
                let w: CGFloat = 26
                S2UnhappyDraw.mark(in: NSRect(x: r.minX, y: r.midY - 10, width: 20, height: 20))
                S2Draw.line(c.point, .small, on, x: r.minX + w, mid: r.midY, width: r.width - w)
            } else {
                S2Draw.line(c.point, .small, on2, x: r.minX, mid: r.midY, width: r.width)
            }
        }
    }

    static let title = S2Type(size: 15, line: 20, weight: 700)
    private func drawOffer(_ l: StripLayout) {
        if let s = l.state { S2Draw.line(c.side.isEmpty ? c.kind : c.kind + " · " + c.side, .wingSmall, on, x: R(s).minX, mid: R(s).midY, width: R(s).width) }
        if let t = l.text, let q = c.rows.first { S2Draw.line(q, ComposerView.title, on, x: R(t).minX, mid: R(t).midY, width: R(t).width) }
        if let t2 = l.text2, c.rows.count > 1 { S2Draw.line(c.rows.dropFirst().joined(separator: " · "), S2Type(size: 12, line: 16, weight: 500), on2, x: R(t2).minX, mid: R(t2).midY, width: R(t2).width) }
        if let cd = l.countdown, let (from, secs) = c.countdown {
            let left = max(0, 1 - Date().timeIntervalSince(from) / secs), r = R(cd)
            S2Draw.c(.nkcBg).setFill(); NSBezierPath(roundedRect: r, xRadius: 1, yRadius: 1).fill()
            on2.setFill(); NSBezierPath(roundedRect: NSRect(x: r.minX, y: r.minY, width: (r.width * left).rounded(), height: r.height), xRadius: 1, yRadius: 1).fill()
        }
    }

    /// A message's lines in the voice notch: its one line, then small lines under it (from the start, as many as there
    /// are: message() keeps it here only when they fit).
    func voiceLines(_ t: String) -> Int { voiceSplit(t).count }
    private func voiceSplit(_ t: String) -> [String] {
        StripRules.lines(t, room: room, max: 99) { S2Draw.width($0, ComposerView.speak) }
    }

    private func drawMessage(_ l: StripLayout) {
        if l.voice, let t = c.rows.first {
            drawClock(l)
            let ls = voiceSplit(t), h = StripRules.speakLine
            guard let first = l.level != nil ? l.text : l.state, let line = ls.first else { return }
            S2Draw.line(line, ComposerView.speak, on, x: R(first).minX, mid: R(first).midY, width: R(first).width)
            if let r0 = l.text, l.level == nil {
                for (i, s) in ls.dropFirst().prefix(StripRules.draftLines).enumerated() {
                    S2Draw.line(s, ComposerView.speak, on, x: R(r0).minX, mid: R(r0).minY + CGFloat(i) * h + h / 2, width: R(r0).width)
                }
            }
            return
        }
        guard let r0 = l.text, let t = c.rows.first else { return }
        let r = R(r0)
        if c.lines > 1 { S2Draw.block(t, .base, on, x: r.minX, y: r.minY, width: r.width, max: c.lines) }
        else { S2Draw.line(t, .base, on, x: r.minX, mid: r.midY, width: r.width) }
    }
}

extension UIShots {
    /// The composer on a made-up top of the screen: desktop, menu bar, the housing drawn in black.
    static func composerScene(_ s: ComposerStrip, _ path: String) throws {
        let v = s.view, l = v.layout
        let bad = StripRules.problems(l, s.mode)
        precondition(bad.isEmpty, "composer \(path): \(bad)")
        try notchScene(v, path, notch: l.notch.width, bar: s.previewBar, centre: v.inset(l).left + l.centre,
                       top: l.hangs ? 0 : l.top, floating: !l.hangs)
    }
    /// A strip on a made-up top of the screen: desktop, menu bar, the housing drawn in black, the strip with its
    /// `centre` under the screen's centre and its top `top` below the screen's top edge.
    static func notchScene(_ view: NSView, _ path: String, notch: CGFloat, bar: CGFloat, centre: CGFloat, top: CGFloat, floating: Bool) throws {
        guard let img = bitmap(view) else { return }
        let w = max(820, 2 * max(centre, view.bounds.width - centre) + 80), h = max(view.bounds.height + max(0, top) + 30, bar + 60)
        try picture(NSSize(width: w, height: h), path) { r in
            scene(r, notch: notch, bar: bar)
            img.over(NSRect(x: (w / 2 - centre).rounded(), y: h - top - view.bounds.height, width: view.bounds.width, height: view.bounds.height))
        }
    }
    /// The made-up desktop, menu bar and housing.
    static func scene(_ r: NSRect, notch: CGFloat, bar: CGFloat) {
        let dark = Native.dark, w = r.width, h = r.height
        NSColor.underPageBackgroundColor.setFill(); r.fill()
        NSColor.windowBackgroundColor.withAlphaComponent(0.92).setFill()
        NSRect(x: 0, y: h - bar, width: w, height: bar).fill()
        let menu: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .regular), .foregroundColor: dark ? NSColor.white : NSColor.black]
        ("  Notes    File    Edit    View" as NSString).draw(at: NSPoint(x: 8, y: h - bar + (bar - 16) / 2), withAttributes: menu)
        ("12:40" as NSString).draw(at: NSPoint(x: w - 52, y: h - bar + (bar - 16) / 2), withAttributes: menu)
        if notch > 0 {
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: (w - notch) / 2, y: h - bar, width: notch, height: bar), xRadius: 8, yRadius: 8).fill()
            NSRect(x: (w - notch) / 2, y: h - 10, width: notch, height: 10).fill()
        }
    }
}
