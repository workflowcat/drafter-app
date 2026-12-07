// Strip style "composer" (setting stripStyle, the default since 14 November 2026). StripRules.swift says where each
// part goes and why; this file holds the state and draws it. One view draws everything (no text fields).
// The band beside the camera housing says the state (left) and the user's level and the keys (right); the words sit under it,
// large and in the primary text colour, 1 line growing to 4, then the older lines scroll up. In `live` insert mode
// (setting voiceInsert) the words go into the field, so the strip shows the band only: one place where words show.
// Soft 2 (VSoft2Notch, step 7): the black notch in both appearances; the character beside the state word, the live
// words 26/36 with their tentative tail and the caret, the foot ("into Notes", the keys as notch key caps), and the
// bottom edge swelling with the user's level (S2Swell, from the level updates that already arrive; no timer of its own).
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
    private var bandGen = 0
    // the preview: a made-up housing and menu bar, nothing put on screen
    var previewing = false
    var previewNotch: CGFloat?
    var previewBar: CGFloat = 32
    var previewScreen: CGFloat = 1512
    var previewLive: Bool?

    private var c: StripContent { get { view.c } set { view.c = newValue } }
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
        if let previewNotch { return previewNotch }
        guard let s = screen, s.safeAreaInsets.top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea else { return 0 }
        return max(120, s.frame.width - l.width - r.width)
    }
    private var bar: CGFloat {
        if previewing { return previewBar }
        guard let s = screen else { return 24 }
        return s.safeAreaInsets.top > 0 ? s.safeAreaInsets.top : s.frame.maxY - s.visibleFrame.maxY
    }

    var mode: StripMode {
        switch c.phase {
        case .listening, .piece, .finishing, .armed, .kept, .inserted, .copied:
            return .take(lines: c.lines, level: c.phase == .listening || c.phase == .piece, buttons: c.phase == .armed && !controls.isEmpty)
        case .recording: return .long(call: c.call)
        case .offer: return .offer(rows: min(2, c.rows.count))
        case .message: return .message(lines: c.lines, button: !controls.isEmpty, inBand: c.inBand)
        }
    }

    /// Lays the strip out for what it shows now and puts it in place; a new size slides (0.2 s), pinned to its top.
    private func place() {
        let bw = controls.isEmpty ? 0 : controls.reduce(CGFloat(-8)) { $0 + $1.frame.width + 8 }
        let sw = previewing ? previewScreen : (screen?.frame.width ?? 1512)
        let l = StripRules.layout(mode, notch: notch, bar: bar, screen: sw, buttons: bw)
        view.layout = l
        let size = view.outer(l)
        let cur = previewing || panel?.isVisible != true ? size : (panel?.frame.size ?? size)
        view.frame = NSRect(origin: .zero, size: cur)
        var x = l.buttons?.minX ?? 0
        for b in controls {
            if let r = l.buttons { b.setFrameOrigin(NSPoint(x: view.inset(l).left + x, y: view.inset(l).top + r.minY)) }
            b.autoresizingMask = [.maxYMargin]   // the view runs y down: pinned to the top while the panel slides
            x += b.frame.width + 8
        }
        guard let p = panel else { return }
        let s = screen
        let midX = previewing ? 0 : (s?.frame.midX ?? 0)
        let topY: CGFloat = previewing ? 0 : {
            guard let s else { return 0 }
            return l.hangs ? s.frame.maxY : s.visibleFrame.maxY - (l.top - bar)
        }()
        let target = NSRect(x: midX - view.inset(l).left - l.centre, y: topY - size.height, width: size.width, height: size.height)
        layoutGen += 1; let gen = layoutGen
        if previewing { view.needsDisplay = true; return }
        if p.isVisible, p.frame.size != target.size, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            hits?.orderOut(nil)
            NSAnimationContext.runAnimationGroup({ ctx in ctx.duration = 0.2; ctx.timingFunction = CAMediaTimingFunction(name: .easeOut); p.animator().setFrame(target, display: true) },
                                                 completionHandler: { [weak self] in
                                                     guard let self, gen == self.layoutGen else { return }
                                                     self.placeHits(target)
                                                 })
        } else {
            if p.frame != target { p.setFrame(target, display: true) }
            DispatchQueue.main.async { [weak self] in
                guard let self, gen == self.layoutGen else { return }
                self.placeHits(target)
            }
        }
        view.needsDisplay = true
    }

    /// The panel's frame `t` (0...1) of the way through a size change from `from` to `to`, as place() animates it
    /// (PREVIEW_ONLY=notchflow draws these): the whole frame slides together, eased out.
    static func slide(from: NSRect, to: NSRect, t: CGFloat) -> NSRect {
        let u = 1 - (1 - max(0, min(1, t))) * (1 - max(0, min(1, t)))
        func m(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * u }
        return NSRect(x: m(from.minX, to.minX), y: m(from.minY, to.minY), width: m(from.width, to.width), height: m(from.height, to.height))
    }
    /// The close `t` of the way through: its alpha and how far it has risen; nil when it goes at once (as now).
    static func closing(t: CGFloat) -> (alpha: CGFloat, rise: CGFloat)? { nil }

    private func placeHits(_ frame: NSRect) {
        guard !controls.isEmpty, !previewing, panel?.isVisible == true else { hits?.orderOut(nil); return }
        if hits == nil {
            let h = PassivePanel.make(mouse: true, above: 3)
            h.identifier = OwnChrome.strip
            h.acceptsMouseMovedEvents = true
            h.contentView = hitView
            hits = h
        }
        let u = controls.dropFirst().reduce(controls[0].frame) { $0.union($1.frame) }.insetBy(dx: -4, dy: -3)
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
        pin()
    }
    private func present() { if !previewing { panel?.orderFrontRegardless() } }
    private func close() { layoutGen += 1; panel?.orderOut(nil); hits?.orderOut(nil); c.started = nil }
    private func say(_ label: String) {
        view.setAccessibilityElement(true); view.setAccessibilityRole(.group); view.setAccessibilityLabel(label)
    }
    private func announce(_ text: String) {
        guard !previewing else { return }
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
    /// The lines the words need now (a note grows, never shrinks while it lasts).
    private func fit(_ text: String, grow: Bool = true) {
        c.words = text
        let n = wordsShow ? view.lineCount(text) : 0
        let before = c.lines
        c.lines = grow ? max(c.lines, n) : n
        if c.lines != before { place() } else { view.needsDisplay = true }
    }
    private func takePhase(_ p: StripContent.Phase, _ label: String, text: String? = nil) {
        open(); setControls([]); countdownTimer?.invalidate()
        let keep = c.phase == .listening || c.phase == .piece || c.phase == .finishing || c.phase == .armed
        if !keep { c = StripContent() }
        c.phase = p; c.quiet = false
        say(label)
        if let text { c.lines = 0; c.words = ""; fit(text, grow: false) } else { place() }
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
        guard panel?.isVisible == true || previewing else { heldMe = 0; heldThem = 0; return }
        heldMe = max(heldMe, pk); if let them { heldThem = max(heldThem, them) }
        // the audio's rate of calls stops here; Reduce Motion is asked only for the ones drawn (native round)
        guard Date().timeIntervalSince(levelAt) > (c.phase == .recording ? 0.25 : 0.08) else { return }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        levelAt = Date()
        meSeen = meSeen || heldMe >= 0.004; themSeen = themSeen || heldThem >= 0.004
        if c.phase == .recording {
            c.me = still ? (meSeen ? 0.3 : 0) : Pill.share(heldMe)
            if them != nil { c.them = still ? (themSeen ? 0.3 : 0) : Pill.share(heldThem) }
            view.needsDisplay = true
        } else if c.phase == .listening || c.phase == .piece {
            // the bottom edge: smoothed toward the level (fast up, slow down); Reduce Motion: still steps, no smoothing
            let share = Pill.share(heldMe), now = Date()
            let dt = previewing ? 0.08 : min(0.5, now.timeIntervalSince(swellAt))
            swellAt = now
            c.still = still
            if still { c.swellStep = S2Swell.step(c.swellStep, level: share); c.swell = S2Swell.steps[c.swellStep] }
            else { c.swell = S2Swell.smooth(c.swell, toward: share, dt: dt) }
            // the time (and the app in front) change once a second at most
            var tick = false
            if let st = c.started, !previewing {
                let sec = Int(now.timeIntervalSince(st)), clock = String(format: "%d:%02d", sec / 60, sec % 60)
                if clock != c.clock { c.clock = clock; c.into = frontApp(); tick = true }
            }
            view.redrawLevel(clock: tick)
        }
        heldMe = 0; heldThem = 0
    }

    /// The live words. Empty while the strip is open: a live-mode piece went into the field.
    func draft(_ text: String) {
        guard panel?.isVisible == true || previewing else { return }
        if text.isEmpty {
            // live mode: a piece went into the field (enter mode has no pieces; an empty draft is noise there)
            if c.phase == .listening, !wordsShow { c.phase = .piece; say("In the field, still listening"); view.needsDisplay = true }
            return
        }
        if c.phase == .piece { c.phase = .listening }
        guard c.phase == .listening else { return }
        fit(text)
    }

    func langMark(_ mark: String) {
        guard panel?.isVisible == true || previewing, c.phase == .listening || c.phase == .piece else { return }
        c.lang = mark; say(mark.isEmpty ? "Listening" : "Listening · " + mark); view.needsDisplay = true
    }

    func note(_ text: String?) {
        guard panel?.isVisible == true || previewing, c.phase == .listening else { return }
        c.quiet = text != nil; say(text == nil ? "Listening" : "No microphone signal"); view.needsDisplay = true
    }

    /// Return while the user speaks: the segment so far is on its way to the field; the new segment's words start fresh, the
    /// level goes on. The line says where it goes.
    func segment(_ line: String) {
        guard panel?.isVisible == true || previewing, c.phase == .listening || c.phase == .piece else { return }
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
        guard c.waking != on, panel?.isVisible == true || previewing else { return }
        c.waking = on
        if c.phase == .listening { say(on ? "Waking, your words are kept" : "Listening"); view.needsDisplay = true }
    }

    func reading() { finishing(insert: false) }

    func finishing(insert: Bool) {
        guard c.phase != .inserted, c.phase != .recording else { return }
        let was = c.phase
        takePhase(.finishing, insert ? "Finishing, then it goes in" : "Finishing")
        if was != .finishing { c.band = ""; c.bandOK = false }
        c.insertNext = insert || (was == .finishing && c.insertNext)
        view.needsDisplay = true
    }

    func held() {
        guard c.phase == .finishing || c.phase == .listening || c.phase == .piece else { return }
        if c.phase != .finishing { takePhase(.finishing, "Finishing") }
        c.held = true; say("Finishing, press Return again"); announce("Finishing, press Return again")
        view.needsDisplay = true
    }

    func armed(_ text: String) {
        takePhase(.armed, "Draft ready. Return inserts it, Escape drops it.", text: text)
        draftKeys()
        announce("Draft ready")
    }

    /// The draft's keys as buttons (as an offer's): a filled Insert (or Copy where there is no field) and a quiet Drop.
    /// A click does what the key does.
    private func draftKeys() {
        let go = StripButton(c.button, key: StripRules.key(.ret, tight: true), style: .primary) { Talk.shared.flowEvent(.ret) }
        go.toolTip = c.button + ": Return"
        let drop = StripButton("Drop", key: StripRules.key(.esc), style: .quiet) { Talk.shared.flowEvent(.esc) }
        drop.toolTip = "Drop: Esc. The voice note stays in the journal."
        setControls([go, drop])
        place()
    }

    /// Where a draft goes if the user presses Return now (Talk reads the focused field, at most 4 times a second).
    func target(_ place: String, button: String) {
        guard c.phase == .armed || previewing else { return }
        let relabel = c.button != button
        c.place = place; c.button = button
        say("Draft ready. " + place)
        if relabel, c.phase == .armed { draftKeys() } else { view.needsDisplay = true }
    }

    func kept(_ text: String) {
        takePhase(.kept, "In the journal. Control Option R inserts it again.", text: text)
        hide(after: VoiceFlowRules.keptFor)
    }

    func landed() { inserted() }

    func inserted() {
        guard panel?.isVisible == true || previewing else { return }
        takePhase(.inserted, "In the field")
        c.lines = 0; c.words = ""; place()
        if !previewing { view.drawIn() }
        announce("In the field")
        hide(after: VoiceFlowRules.shownFor)
    }

    func copied(_ reason: String) {
        takePhase(.copied, "On the clipboard. " + reason)
        c.reason = reason; c.lines = 1; c.words = ""; place()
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
        if first || panel?.isVisible != true { place() } else { view.needsDisplay = true }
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
        guard panel?.isVisible == true || previewing, c.phase == .offer, i < c.rows.count else { return }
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
        open(); countdownTimer?.invalidate()
        c = StripContent(); c.phase = .message
        let t = text.count > 420 ? String(text.prefix(417)) + "…" : text
        c.rows = [t]
        setControls(button.map { [$0] } ?? [])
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

    /// Room around the strip: the small outward curves where a hanging strip meets the top edge.
    /// A floating capsule keeps 1 pt all round, so the dark edge's outer half is not cut by the panel.
    func inset(_ l: StripLayout) -> NSEdgeInsets { l.hangs ? NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 8) : NSEdgeInsets(top: 1, left: 1, bottom: 1, right: 1) }
    func outer(_ l: StripLayout) -> CGSize {
        let i = inset(l); return CGSize(width: l.size.width + i.left + i.right, height: l.size.height + i.top + i.bottom)
    }
    /// A layout rect (y down from the strip's top) in this view (also y down, so it stays pinned to the top while the
    /// panel slides).
    func R(_ r: CGRect) -> NSRect { r.offsetBy(dx: inset(layout).left, dy: inset(layout).top) }

    func drawIn() { needsDisplay = true }   // the character's "done" says it; no extra frames (Soft 2)

    /// What a level update marks to redraw: the swell under the body and the character, apart and never over the words
    /// (StripRules.levelDirty, tested); the time only when its second changes, see redrawLevel.
    var levelDirty: [NSRect] { layout.level == nil ? [bounds] : StripRules.levelDirty(layout).map(R) }
    func redrawLevel(clock: Bool = false) {
        guard layout.level != nil else { needsDisplay = true; return }
        levelDirty.forEach { setNeedsDisplay($0) }
        if clock, let r = layout.count { setNeedsDisplay(R(r)) }
        if clock, let r = layout.foot { setNeedsDisplay(R(r)) }
    }

    // MARK: type

    static let words = S2Type.base   // a note's words once the user stops, in lines of 20 (as before Soft 2)
    private var on: NSColor { S2Draw.c(.onNotch) }
    private var on2: NSColor { S2Draw.c(.onNotch2) }

    /// The room one line of words has once the user stops (lines are counted for it while the user speaks, so the
    /// note's size is ready when the words stop).
    private var room: CGFloat { StripRules.wordsWidth(notch: layout.notch.width) - 8 }
    private func shownLines(_ t: String) -> [String] {
        StripRules.lines(t, room: room) { S2Draw.width($0, ComposerView.words) }
    }
    /// While the user speaks: one small line, the newest words (StripRules.tail), the newest two a step quieter.
    static let speak = S2Type(size: 12, line: 16, weight: 600), speakTail = S2Type(size: 12, line: 16, weight: 500)
    static let clockType = S2Type(size: 11, line: 14, weight: 700, tabular: true)
    static let keyWords = S2Type(size: 12, line: 16, weight: 600)
    func lineCount(_ t: String) -> Int { shownLines(t).count }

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
        case .listening: return (!c.band.isEmpty ? c.band : c.quiet ? "No microphone signal" : c.waking ? "Waking" : "Listening") + langWord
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
        case .armed: return []                      // the buttons in the foot say it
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
        case .listening: return c.quiet ? .idle : c.waking ? .working : .listening
        case .piece: return .listening
        case .finishing: return .working
        case .armed, .copied: return .idle
        case .kept, .inserted: return .done
        default: return .idle
        }
    }

    // MARK: draw

    override func draw(_ dirty: NSRect) { Self.draws += 1;
        let l = layout
        drawGround(l)
        drawMark(l)
        switch c.phase {
        case .recording: drawLong(l)
        case .offer: drawOffer(l)
        case .message: drawMessage(l)
        default: drawTake(l)
        }
    }

    /// How deep the bottom edge swells now: the level while the user speaks, flat otherwise.
    private var depth: CGFloat {
        let live = (c.phase == .listening || c.phase == .piece) && !c.quiet && layout.level != nil
        return live ? S2Swell.depth(c.swell, corner: layout.edge, loud: StripRules.speakLoud) : layout.edge
    }

    /// The black: flat top against the screen's top edge (a capsule: round top corners), straight sides, then the
    /// bottom edge (S2Swell). One path, filled once.
    func groundPath(_ l: StripLayout) -> CGPath {
        let b = R(l.bounds), w = l.size.width, x0 = b.minX
        let p = CGMutablePath()
        if l.edge == 0 {   // a plain capsule (a message on a screen without a housing)
            let r = min(16, b.height / 2)
            p.addRoundedRect(in: b, cornerWidth: r, cornerHeight: r); return p
        }
        if l.hangs { p.addRect(CGRect(x: x0, y: b.minY, width: w, height: l.body)) }
        else {
            let r = min(max(l.edge, 12), l.body / 2)
            p.move(to: CGPoint(x: x0, y: b.minY + l.body)); p.addLine(to: CGPoint(x: x0, y: b.minY + r))
            p.addArc(tangent1End: CGPoint(x: x0, y: b.minY), tangent2End: CGPoint(x: x0 + r, y: b.minY), radius: r)
            p.addLine(to: CGPoint(x: x0 + w - r, y: b.minY))
            p.addArc(tangent1End: CGPoint(x: x0 + w, y: b.minY), tangent2End: CGPoint(x: x0 + w, y: b.minY + r), radius: r)
            p.addLine(to: CGPoint(x: x0 + w, y: b.minY + l.body)); p.closeSubpath()
        }
        p.addPath(S2Swell.path(width: w, depth: depth, corner: l.edge, top: b.minY + l.body), transform: CGAffineTransform(translationX: x0, y: 0))
        return p
    }

    private func drawGround(_ l: StripLayout) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        let path = groundPath(l)
        S2Notch.fill(cg, path)
        if l.hangs {
            S2Draw.c(.notch).setFill()
            let b = R(l.bounds)
            fillet(corner: NSPoint(x: b.minX, y: b.minY), left: true, f: 8)
            fillet(corner: NSPoint(x: b.maxX, y: b.minY), left: false, f: 8)
        }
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
        case .message: TapeDraw.glyph("check", m, color: on2)
        default:
            guard let cg = NSGraphicsContext.current?.cgContext else { return }
            let reduce = c.still || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            let t = previewTime ?? Date().timeIntervalSinceReferenceDate
            let pose = S2CharMotion.pose(charState, calm: true, size: m.width, t: t, reduceMotion: reduce)
            S2CharCG.draw(cg, in: m, pose: pose, size: m.width, colors: S2CharCG.colors(dark: S2Draw.dark))
        }
    }

    private func drawTake(_ l: StripLayout) {
        if l.level != nil { drawSpeaking(l); return }
        if let s = l.state, needsToDraw(R(s)) {
            let col = c.bandOK && c.phase == .finishing ? S2Draw.c(.notchClip) : on
            S2Draw.line(stateWord, .wingSmall, col, x: R(s).minX, mid: R(s).midY, width: R(s).width)
        }
        if let f = l.foot, needsToDraw(R(f)) { drawInto(R(f)) }
        if let h = l.hints, needsToDraw(R(h)) { drawKeys(keys, R(h)) }
        guard let r0 = l.text else { return }
        let r = R(r0)
        guard needsToDraw(r) else { return }
        let t = ComposerView.words
        if c.phase == .copied {
            S2Draw.line(c.reason, t, on, x: r.minX, mid: r.minY + StripRules.line / 2, width: r.width); return
        }
        let ls = StripRules.lines(c.words, room: r.width - 8) { S2Draw.width($0, t) }
        guard !ls.isEmpty else { return }
        let n = ls.count, top = r.minY + r.height - CGFloat(n) * StripRules.line
        for (i, s) in ls.enumerated() {
            let mid = top + CGFloat(i) * StripRules.line + StripRules.line / 2
            S2Draw.line(s, t, i == 0 && s.hasPrefix("… ") ? on2 : on, x: r.minX, mid: mid, width: r.width)
        }
    }

    /// While the user speaks: the character (drawMark), the time right of the housing, and one small line: the newest
    /// words cut at the start, the newest two (still changing) a step quieter, the caret after them. Before the first
    /// word, or while the microphone is quiet or waking, the line says so; a segment's short mark takes it for a moment.
    private func drawSpeaking(_ l: StripLayout) {
        if let r = l.count, !c.clock.isEmpty, needsToDraw(R(r)) {
            let rr = R(r), w = S2Draw.width(c.clock, ComposerView.clockType)
            S2Draw.line(c.clock, ComposerView.clockType, on2, x: l.hangs ? rr.minX + max(0, (rr.width - w) / 2) : rr.maxX - w, mid: rr.midY)
        }
        guard let r0 = l.text else { return }
        let r = R(r0)
        guard needsToDraw(r) else { return }
        let t = ComposerView.speak
        if !c.band.isEmpty {
            S2Draw.line(c.band, t, c.bandOK ? S2Draw.c(.notchClip) : on, x: r.minX, mid: r.midY, width: r.width); return
        }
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

    /// The foot's left: "↳ into Notes" (the app in front while the user speaks), or where Return puts a draft.
    private func drawInto(_ r: NSRect) {
        var place = "", plain = ""
        switch c.phase {
        case .listening, .piece: place = c.into
        case .armed: if c.place.hasPrefix("→ ") { place = String(c.place.dropFirst(2)) } else { plain = c.place }
        default: break
        }
        if !plain.isEmpty {
            S2Draw.line(plain, ComposerView.keyWords, c.button == "Insert" ? on : S2Draw.c(.lightB), x: r.minX, mid: r.midY, width: r.width); return
        }
        guard !place.isEmpty else { return }
        var x = r.minX
        x += S2Draw.line("↳", ComposerView.keyWords, on2, x: x, mid: r.midY) + 6
        x += S2Draw.line("into", ComposerView.keyWords, on2, x: x, mid: r.midY) + 4
        S2Draw.line(place, S2Type(size: 12, line: 16, weight: 800), on, x: x, mid: r.midY, width: r.maxX - x)
    }

    /// Notch key caps with their words, right-aligned in `r`.
    private func drawKeys(_ list: [(String, String)], _ r: NSRect) {
        let gap: CGFloat = 12, inner: CGFloat = 5
        func width(_ k: String, _ v: String) -> CGFloat { (k.isEmpty ? 0 : S2Draw.capWidth(k, .notchSmall) + inner) + S2Draw.width(v, ComposerView.keyWords) }
        var shown = list
        while !shown.isEmpty, shown.map({ width($0.0, $0.1) }).reduce(0, +) + gap * CGFloat(shown.count - 1) > r.width { shown.removeLast() }
        var x = r.maxX - (shown.map { width($0.0, $0.1) }.reduce(0, +) + gap * CGFloat(max(0, shown.count - 1)))
        for (k, v) in shown {
            if !k.isEmpty { x += S2Draw.keyCap(k, x: x, mid: r.midY + 1, .notchSmall) + inner }
            x += S2Draw.line(v, ComposerView.keyWords, on2, x: x, mid: r.midY) + gap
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
                let w = S2Draw.line("⚠ ", .small, S2Draw.c(.lightB), x: r.minX, mid: r.midY)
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

    private func drawMessage(_ l: StripLayout) {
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
