// The recording window and the small notch (17 November 2026, the user: the big orange strip "gets in the way of the rest
// of the screen" while a long note or call records; the user wants a window like Granola's with the live notes, and the
// notch small up top). Setting `recordWindow`, on by default.
//   RecordLive    what the window and the notch show, fed by Talk (TalkRecord.swift) and Pill on the main thread
//   RecordWindow  a small native window: time, both sides' level, the live outline (`callNotes`), the live words, the user's
//                 own notes (saved as my-notes.md in the recording folder), Pause, Stop and a pin to keep it on top.
//                 Closing it never stops the recording; the notch opens it again. After Stop it gives way to the
//                 recording's page in the journal. Soft 2 look (build step 13, boards S2Recorder and S2CallStudio): the
//                 lid on top (the notch hanging inside: character, state word, title, clock, its edge swelling with the
//                 louder side), Soft 2 type and colours, the same controls no larger than main's (RecordLookRules,
//                 checked by `PREVIEW_ONLY=record-window`).
//   RecordNotch  a dot and the time beside the camera housing, inside the menu-bar band: it covers no window.
// Push-to-talk keeps the strip (Pill). The window is an ordinary activating window: when the user clicks into it Drafter is
// the front app, so Focus's off-main guard (Focus.offLimits, the calls round) covers it as it covers the main window.
// It is opened without taking focus from the call. It and the notch carry OwnChrome.strip, so screenshots leave them out.
import AppKit
import SwiftUI

/// The values that change many times a minute, each in its own small model so only the view showing it is drawn again
/// (17 November 2026: one model for everything rebuilt the whole window, its segmented control included, 12 times a
/// second for the level meters: Drafter at 116% CPU during a call). RecordPaceRules sets the pace.
/// The levels skip SwiftUI altogether (speed plan item 5, step 3): each value goes straight to its bar's layer.
final class RecordMeter {
    var me: CGFloat = 0 { didSet { meBar?.level = me; lid?.level = max(me, them) } }
    var them: CGFloat = 0 { didSet { themBar?.level = them; lid?.level = max(me, them) } }
    weak var meBar: MeterBarView?, themBar: MeterBarView?
    /// The lid's swelling edge (Soft 2): the louder side, on the same frames as the bars.
    weak var lid: RecordLidView?
}
final class RecordClock: ObservableObject { @Published var seconds = 0 }
final class RecordWords: ObservableObject { @Published var text = "" }
/// The user's own notes, in their own model (18 November 2026, the user: typing there was "jumpy": each key rebuilt the whole
/// window, its segmented control included).
final class RecordNotes: ObservableObject {
    @Published var text = "" { didSet { if text != oldValue { RecordLive.shared.notesChanged() } } }
}
/// Pre-meeting "5-second brief" (Wave 8B), isolated in its own model so async /promises updates,
/// collapse/expand, and the 120 s / live-outline auto-collapse never rebuild the rest of RecordView.
final class RecordBrief: ObservableObject {
    @Published var brief = PreMeetingBrief()
    @Published var isCall = false
    @Published var autoExpired = false
    @Published var hasLiveOutline = false
    @Published var dismissed = false
    @Published var userOverride: Bool? = nil   // nil = automatic, true = user expanded, false = user collapsed

    var visibility: PreMeetingBriefRules.BriefVisibility {
        PreMeetingBriefRules.visibility(
            isCall: isCall,
            secondsRecorded: autoExpired ? PreMeetingBriefRules.autoHideAfterSeconds : 0,
            hasLiveOutline: hasLiveOutline,
            dismissed: dismissed,
            brief: brief,
            userOverride: userOverride
        )
    }

    func reset(isCall c: Bool) {
        if brief != PreMeetingBrief() { brief = PreMeetingBrief() }
        if isCall != c { isCall = c }
        if autoExpired { autoExpired = false }
        if hasLiveOutline { hasLiveOutline = false }
        if dismissed { dismissed = false }
        if userOverride != nil { userOverride = nil }
    }

    /// Syncs call/time/outline flags once a second from RecordLive.update; publishes only on boundary flips.
    func sync(isCall c: Bool, seconds s: Int, hasLiveOutline outlined: Bool) {
        if isCall != c { isCall = c }
        let expired = s >= PreMeetingBriefRules.autoHideAfterSeconds
        if autoExpired != expired { autoExpired = expired }
        if hasLiveOutline != outlined { hasLiveOutline = outlined }
    }

    func expand() { userOverride = true }
    func collapse() { userOverride = false }
    func dismiss() { dismissed = true }
}

final class RecordLive: ObservableObject {
    static let shared = RecordLive()
    enum Pane: Hashable { case notes, words }

    @Published var active = false
    @Published var call = false
    @Published var paused = false
    @Published var title = ""
    @Published var outline: [String] = []
    @Published var warning: String?
    let meter = RecordMeter(), clock = RecordClock(), live = RecordWords()
    /// The window shows: live values are drawn only then (the record bench sets its own).
    static var shows: () -> Bool = { RecordWindow.shared.isOpen || AppWindow.shared.isVisible }   // the journal stream's Record control too
    /// The latest values; they reach the models above only while the window shows (flush), at RecordPaceRules' pace.
    private(set) var secondsNow = 0
    private var wordsNow = "", wordsAt = Date.distantPast
    private var peakMe: Float = 0, peakThem: Float = 0, hasThem = false
    /// The loudest of both sides since the small notch last asked (once a second): its edge swells softly with the room.
    private var roomPeak: Float = 0
    func takeRoomPeak() -> Float { defer { roomPeak = 0 }; return roomPeak }
    private var meterTimer: Timer?
    var seconds: Int {
        get { secondsNow }
        set { secondsNow = newValue; if clock.seconds != newValue { clock.seconds = newValue } }
    }
    var words: String {
        get { wordsNow }
        set { wordsNow = newValue; if live.text != newValue { live.text = newValue } }
    }
    var me: CGFloat { get { meter.me } set { meter.me = newValue } }
    var them: CGFloat { get { meter.them } set { meter.them = newValue } }
    @Published var pane = Pane.notes
    @Published var stopArmed = false
    let mine = RecordNotes()
    let brief = RecordBrief()
    var notes: String { get { mine.text } set { mine.text = newValue } }
    func notesChanged() { saveSoon() }
    @Published var pinned = UserDefaults.standard.bool(forKey: "record.pinned") {
        didSet { if !preview { UserDefaults.standard.set(pinned, forKey: "record.pinned"); RecordWindow.shared.pin(pinned) } }
    }
    private(set) var dir: URL?
    var preview = false
    private var saveGen = 0
    private var briefGen = 0
    static let notesFile = "my-notes.md"

    /// A long note or call began (TalkRecord.startRecordingBar).
    func start(dir d: URL, call c: Bool, participants: [String] = [], eventTitle: String = "") {
        dir = d; call = c; active = true
        seconds = 0; paused = false; title = !eventTitle.isEmpty ? eventTitle : (c ? "Call" : "Note"); outline = []; words = ""; me = 0; them = 0; warning = nil
        peakMe = 0; peakThem = 0; hasThem = false; wordsAt = .distantPast
        pane = .notes; stopArmed = false; notes = ""
        briefGen += 1; let gen = briefGen
        brief.reset(isCall: c)
        RecordNotch.shared.show()
        RecordWindow.shared.open(activate: false)
        log("record window: opened for a \(c ? "call" : "long note")")
        if c && !preview {
            fetchPreMeetingBrief(gen: gen, participants: participants, eventTitle: eventTitle)
        }
    }

    /// Each second, from Pill.recording.
    func update(call c: Bool, seconds s: Int, title t: String, outline o: [String], event: String, warning w: String?) {
        guard active else { return }
        if c != call { call = c }
        secondsNow = s
        if RecordLive.shows(), clock.seconds != s { clock.seconds = s }   // once a second, only while it shows
        let p = Talk.shared.paused
        if p != paused { paused = p }
        let name = !event.isEmpty ? event : !t.isEmpty ? t : (c ? "Call" : "Note")
        if name != title { title = name }
        if o != outline { outline = o }
        if w != warning { warning = w }
        brief.sync(isCall: c, seconds: s, hasLiveOutline: !o.isEmpty)
        RecordNotch.shared.update()
    }

    /// The user's and the other side's level, per audio buffer: only kept (the loudest since the last frame); the meter timer
    /// draws it at 15 frames a second while the window shows, and nothing runs while it is hidden.
    func level(_ pk: Float, them t: Float?) {
        guard active else { return }
        peakMe = max(peakMe, pk)
        if let t { peakThem = max(peakThem, t); hasThem = true }
        roomPeak = max(roomPeak, pk, t ?? 0)
    }

    /// The live words so far (the mix of both sides in a call), the last part only; drawn at most 4 times a second,
    /// only when they changed and the window shows.
    func heard(_ text: String) {
        guard active else { return }
        let t = text.count > 6000 ? "…" + String(text.suffix(6000)) : text
        wordsNow = t
        guard RecordLive.shows(),
              RecordPaceRules.wordsDue(changed: t != live.text, since: Date().timeIntervalSince(wordsAt)) else { return }
        wordsAt = Date(); live.text = t
    }

    /// The window shows (again): the latest time and words at once, and the meters' timer runs until it hides.
    func flush() {
        guard active else { return }
        if clock.seconds != secondsNow { clock.seconds = secondsNow }
        if live.text != wordsNow { live.text = wordsNow; wordsAt = Date() }
        guard meterTimer == nil, !preview else { return }
        let t = Timer(timeInterval: RecordPaceRules.levelInterval, repeats: true) { [weak self] t in
            guard let self, self.active, RecordLive.shows() else {
                t.invalidate(); self?.meterTimer = nil
                if let s = self { s.meter.me = 0; s.meter.them = 0 }
                return
            }
            let me = CGFloat(Pill.share(self.peakMe)), them = self.hasThem ? CGFloat(Pill.share(self.peakThem)) : 0
            self.peakMe = 0; self.peakThem = 0
            if RecordPaceRules.levelMoved(Double(self.meter.me), Double(me)) { self.meter.me = me }
            if RecordPaceRules.levelMoved(Double(self.meter.them), Double(them)) { self.meter.them = them }
        }
        RunLoop.main.add(t, forMode: .common)
        meterTimer = t
    }

    func togglePause() {
        guard active, !preview else { return }
        Talk.shared.setPaused(!Talk.shared.paused)
        paused = Talk.shared.paused
        RecordNotch.shared.update()
    }

    /// Stop needs a second click within 3 s: a stray click never ends a call.
    func stopClicked() {
        guard active else { return }
        if !stopArmed {
            stopArmed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.stopArmed = false }
            return
        }
        stopArmed = false
        if !preview { Talk.shared.stopRecording("the recording window") }
    }

    /// The recording ended (or never really began): the notch goes, and an open window gives way to the journal page.
    func stopped() {
        guard active else { return }
        active = false
        briefGen += 1
        brief.reset(isCall: false)
        meterTimer?.invalidate(); meterTimer = nil
        saveNow()
        RecordNotch.shared.hide()
        let wasOpen = RecordWindow.shared.isOpen
        RecordWindow.shared.close()
        guard let d = dir, FileManager.default.fileExists(atPath: d.path) else { return }
        log("record window: recording ended, \(wasOpen ? "its page opens in the journal" : "the window was closed")")
        guard wasOpen else { return }
        DispatchQueue.main.async {
            AppWindow.shared.show()
            let doc = CallDoc.load(d, notes: CallDoc.notesIndex(Home.data.appendingPathComponent("notes")))
            AppWindow.shared.model.openDoc(doc)
            AppWindow.shared.model.loadDocs()
        }
    }

    private func fetchPreMeetingBrief(gen: Int, participants: [String], eventTitle: String) {
        let query = PreMeetingBriefRules.queryText(eventTitle: eventTitle, participants: participants)
        guard !query.isEmpty else { return }
        Engine.shared.get("/promises", timeout: 4) { [weak self] j in
            let rows = j?["promises"] as? [[String: Any]]
            let parsed = PreMeetingBriefRules.parsePrepResponse(nil, promises: rows, participants: participants)
            guard !parsed.isEmpty else { return }
            DispatchQueue.main.async {
                guard let self, self.active, self.call, self.briefGen == gen else { return }
                self.brief.brief = parsed
            }
        }
    }

    // MARK: the user's own notes, in the recording folder

    private func saveSoon() {
        guard !preview, active else { return }
        saveGen += 1; let g = saveGen
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in if self?.saveGen == g { self?.saveNow() } }
    }
    private func saveNow() {
        guard !preview, let d = dir, FileManager.default.fileExists(atPath: d.path) else { return }
        let url = d.appendingPathComponent(RecordLive.notesFile)
        let t = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { try? FileManager.default.removeItem(at: url) } else { try? (t + "\n").write(to: url, atomically: true, encoding: .utf8) }
    }

    static func clock(_ s: Int) -> String { s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60) }
}

// MARK: the window

final class RecordWindow: NSObject, NSWindowDelegate {
    static let shared = RecordWindow()
    private var window: NSWindow?
    static let size = NSSize(width: 360, height: 560)
    var isOpen: Bool { window?.isVisible == true }

    private func make() -> NSWindow {
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: RecordWindow.size),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        w.title = "Recording"; w.isReleasedWhenClosed = false; w.delegate = self
        w.backgroundColor = NSColor(name: nil) { a in   // Soft 2 paper, light or dark with the window
            let v = S2Token.paper.rgba(dark: a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
            return NSColor(srgbRed: v.r, green: v.g, blue: v.b, alpha: v.a)
        }
        w.minSize = NSSize(width: 300, height: 400)
        w.identifier = OwnChrome.strip   // left out of the recording's own screenshots and of captures
        w.contentViewController = NSHostingController(rootView: RecordView(m: RecordLive.shared))
        w.setContentSize(RecordWindow.size)
        // it keeps its place; the first time it sits at the top right of the screen, under the menu bar
        if !w.setFrameUsingName("DrafterRecordWindow"), let v = NSScreen.main?.visibleFrame {
            w.setFrameOrigin(NSPoint(x: v.maxX - w.frame.width - 16, y: v.maxY - w.frame.height - 12))
        }
        w.setFrameAutosaveName("DrafterRecordWindow")
        return w
    }

    /// activate: false at the start (the call app keeps the keyboard); true from the notch.
    func open(activate: Bool) {
        if window == nil { window = make() }
        guard let w = window else { return }
        pin(RecordLive.shared.pinned)
        if activate { NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil) } else { w.orderFrontRegardless() }
        RecordLive.shared.flush()
    }

    func pin(_ on: Bool) {
        window?.level = on ? .floating : .normal
        window?.collectionBehavior = on ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.fullScreenAuxiliary]
    }

    func close() { window?.orderOut(nil) }

    func windowDidDeminiaturize(_ n: Notification) { RecordLive.shared.flush() }

    func windowWillClose(_ n: Notification) {
        if RecordLive.shared.active { log("record window: closed, the recording goes on") }
    }
}

/// Soft 2 (build step 13, boards S2Recorder and S2CallStudio): the notch's lid hangs inside the window's top with the
/// character, the state word, the title and the clock, its bottom edge swelling with both sides' level; under it the
/// level bars and the pin, the brief and the live outline where main shows them, "Heard so far", "My notes" on a host
/// card, and the foot with "Closing this window never stops it.", Pause and Stop. Every control, word and action is
/// main's; none is larger than main's (RecordPreview's target check).
struct RecordView: View {
    @ObservedObject var m: RecordLive
    @State private var pinHover = false
    @State private var outlineRows: [Int: CGRect] = [:]   // each outline row's frame in the list, for whole lines
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let p = S2Palette(scheme)
        VStack(alignment: .leading, spacing: 0) {
            RecordLidBlock(m: m)
            header
                .padding(.horizontal, 18).padding(.top, 2).padding(.bottom, 6)
            RecordBriefCard(b: m.brief)
            // the switch shows once there are notes to switch to; until then the live words (18 November 2026: an
            // empty Notes tab that "doesn't really work")
            if !m.outline.isEmpty {
                RecordPaneSwitch(pane: $m.pane)
                    .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 2)
            }
            Group { if m.pane == .notes, !m.outline.isEmpty { outline } else { transcript } }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()   // a long outline scrolls under its own edge, never over My notes
            mine
            controls
                .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 14)
        }
        .background(p[.paper])
        .foregroundStyle(p[.ink])
        .frame(minWidth: 300, minHeight: 400)
    }

    /// Both sides' level and the pin (main's 26 pt button), then a warning when there is one.
    private var header: some View {
        let p = S2Palette(scheme)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                RecordMeters(v: m.meter, call: m.call, paused: m.paused)
                Spacer(minLength: 4)
                Button { m.pinned.toggle() } label: {
                    Image(systemName: m.pinned ? "pin.fill" : "pin")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p[m.pinned ? .ink : pinHover ? .ink : .g2])
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(p[m.pinned ? .selT : pinHover ? .well : .paper]))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .onHover { pinHover = $0 }
                .help(m.pinned ? "Kept on top · click to let it go behind" : "Keep on top")
                .accessibilityLabel(m.pinned ? "Unpin the window" : "Keep the window on top")
            }
            if let w = m.warning {
                HStack(alignment: .center, spacing: 8) {
                    Circle().fill(p[.cVoice]).frame(width: 7, height: 7).accessibilityHidden(true)
                    Text(w).s2Type(.small).foregroundStyle(p[.ink])
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(p[.host]))
            }
        }
    }

    /// The live outline main shows during a call (`callNotes`; a "→ " line is a to-do). Restyled only: whether it stays
    /// is the owner's (hand-over 9.9, step 17).
    private var outline: some View {
        let p = S2Palette(scheme)
        return GeometryReader { g in
        // the list ends on its last whole line (RecordLookRules.wholeLines): never a half line above My notes
        let rows = m.outline.indices.compactMap { outlineRows[$0] }.map { (top: $0.minY, height: $0.height) }
        let cut = RecordLookRules.wholeLines(rows: rows, line: S2Type.row.line, room: g.size.height)
        let allFit = rows.count == m.outline.count && (rows.last.map { $0.top + $0.height <= g.size.height + 0.5 } ?? true)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                S2Label(RecordLookRules.outlineLabel).padding(.leading, -12).padding(.bottom, -6)
                ForEach(Array(m.outline.enumerated()), id: \.offset) { i, line in
                    let todo = line.hasPrefix("→ ")
                    HStack(alignment: .top, spacing: 10) {
                        if todo {
                            RoundedRectangle(cornerRadius: 4).strokeBorder(p[.g1], lineWidth: 1.5)
                                .frame(width: 12, height: 12).padding(.top, 5).accessibilityHidden(true)
                        } else {
                            Circle().fill(p[.g2]).frame(width: 6, height: 6).padding(.top, 8).accessibilityHidden(true)
                        }
                        Text(todo ? String(line.dropFirst(2)) : line)
                            .s2Type(.row).foregroundStyle(p[.ink])
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .background(GeometryReader { r in
                        Color.clear.preference(key: RecordRowsKey.self, value: [i: r.frame(in: .named("record-outline"))])
                    })
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .coordinateSpace(name: "record-outline")
        }
        .frame(height: allFit || rows.isEmpty ? g.size.height : cut.bottom)
        .clipped()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onPreferenceChange(RecordRowsKey.self) { outlineRows = $0 }
        }
    }

    private var transcript: some View { RecordTranscript(w: m.live) }

    private var mine: some View { RecordMine(n: m.mine).padding(.horizontal, 12) }

    /// The foot: the closing hint, Pause (plain) and Stop (the main button), no larger than main's large buttons.
    private var controls: some View {
        let p = S2Palette(scheme)
        let hint = Text(RecordLookRules.closingHint).s2Type(.small).foregroundStyle(p[.g2])
            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        // the armed Stop ("Click again to stop") is wide: the hint moves above the buttons rather than being cut
        return VStack(alignment: .leading, spacing: 6) {
            if m.stopArmed { hint }
            HStack(spacing: 10) {
                if !m.stopArmed { hint }
                Spacer(minLength: 4)
                RecordPauseButton(m: m)
                RecordStopButton(m: m)
            }
        }
    }
}

/// A foot button of the record window: a pill on its ledge, at most main's large button's height (28 pt).
struct RecordFootStyle: ButtonStyle {
    let main: Bool
    static let height: CGFloat = 28
    func makeBody(configuration: Configuration) -> some View { Face(main: main, pressed: configuration.isPressed, label: configuration.label) }
    struct Face<L: View>: View {
        let main: Bool, pressed: Bool, label: L
        @Environment(\.colorScheme) private var scheme
        var body: some View {
            let p = S2Palette(scheme), ledge: S2Ledge = main ? .main : .plain
            label.font(Soft2.font(.button)).foregroundStyle(p[main ? .onMain : .ink]).lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: RecordFootStyle.height)
                .background(Capsule(style: .continuous).fill(p[main ? .main : .well]).offset(y: pressed ? ledge.rest - ledge.pressed : 0))
                .background(Capsule(style: .continuous).fill(p[ledge.color]).offset(y: ledge.rest))
                .contentShape(Capsule())
                .fixedSize()
        }
    }
}

struct RecordPauseButton: View {
    @ObservedObject var m: RecordLive
    var body: some View {
        Button { m.togglePause() } label: {
            HStack(spacing: 6) {
                Image(systemName: m.paused ? "play.fill" : "pause.fill").font(.system(size: 11, weight: .bold))
                Text(RecordLookRules.pauseWord(paused: m.paused))
            }
        }
        .buttonStyle(RecordFootStyle(main: false))
        .accessibilityLabel(m.paused ? "Resume recording" : "Pause recording")
    }
}

struct RecordStopButton: View {
    @ObservedObject var m: RecordLive
    var body: some View {
        Button { m.stopClicked() } label: {
            HStack(spacing: 6) {
                Image(systemName: "stop.fill").font(.system(size: 10, weight: .bold))
                Text(RecordLookRules.stopWord(armed: m.stopArmed))
            }
        }
        .buttonStyle(RecordFootStyle(main: true))
        .help("Stop and save · also ⇧ Right Option")
        .accessibilityLabel(m.stopArmed ? "Click again to stop recording" : "Stop recording")
    }
}

/// Notes or Transcript (main's segmented control), as two pills in a well; no larger than main's control.
struct RecordPaneSwitch: View {
    @Binding var pane: RecordLive.Pane
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        HStack(spacing: 2) {
            ForEach([(RecordLive.Pane.notes, "Notes"), (.words, "Transcript")], id: \.1) { (v, word) in
                Button { pane = v } label: {
                    Text(word).font(Soft2.font(S2Type(size: 13, line: 16, weight: pane == v ? 700 : 600)))
                        .foregroundStyle(p[pane == v ? .ink : .g1])
                        .padding(.horizontal, 12).frame(height: 20)
                        .background(Capsule().fill(p[pane == v ? .paper : .well]))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(pane == v ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(p[.well]))
        .fixedSize()
        .accessibilityLabel("Recording pane")
    }
}

/// The lid with its content: the swell view under the character, the state word, the title and the clock.
struct RecordLidBlock: View {
    @ObservedObject var m: RecordLive
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme), r = RecordLookRules.self
        ZStack(alignment: .top) {
            RecordLid(meter: m.meter, paused: m.paused)
                .frame(height: r.lidBody + r.lidRoom)
            HStack(alignment: .center, spacing: 12) {
                // still (no animation timer for the whole recording): listening, calm, as the board; idle when paused
                S2Character(state: m.paused ? .idle : .listening, size: 40, calm: true, reduceMotion: true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(RecordLookRules.stateWord(paused: m.paused))
                        .font(Soft2.font(S2Type(size: 18, line: 24, weight: 800))).foregroundStyle(p[.onNotch])
                    Text(m.title).s2Type(.small).foregroundStyle(p[.onNotch2]).lineLimit(1).truncationMode(.tail)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(m.title + (m.paused ? ", paused" : ", recording"))
                Spacer(minLength: 6)
                RecordTime(c: m.clock, paused: m.paused)
            }
            .padding(.horizontal, 18)
            .frame(height: r.lidBody)
        }
        .padding(.horizontal, r.lidInset).padding(.top, r.lidInset)   // the swell's whole room is kept: it never covers the bars
    }
}

/// The lid's black ground (S2Notch's colour, a 1 pt light edge in dark as the notch): round top corners, straight
/// sides, the bottom edge swelling with the louder side (S2Swell through RecordLookRules). Its level arrives from the
/// meter timer (15 a second while the window shows, as main's bars); nothing runs while it is hidden.
struct RecordLid: NSViewRepresentable {
    let meter: RecordMeter
    let paused: Bool
    func makeNSView(context: Context) -> RecordLidView {
        let v = RecordLidView(); meter.lid = v; v.paused = paused
        v.prime(max(meter.me, meter.them))   // a window opened mid-recording starts at the room's level, not flat
        return v
    }
    func updateNSView(_ v: RecordLidView, context: Context) { meter.lid = v; v.paused = paused }
}

final class RecordLidView: NSView {
    nonisolated(unsafe) static var draws = 0   // counted by PREVIEW_ONLY=idle (app/PreviewIdle.swift)
    var paused = false { didSet { if paused != oldValue { level = 0; needsDisplay = true } } }
    /// The louder side's level 0...1, set by RecordMeter.
    var level: CGFloat = 0 {
        didSet {
            let now = Date(), dt = now.timeIntervalSince(at); at = now
            let next = RecordLookRules.swell(swell, step: &step, level: level, dt: min(dt, 0.25), paused: paused,
                                             reduce: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            if RecordLookRules.moved(next, swell) || (next == 0) != (swell == 0) { swell = next; needsDisplay = true } else { swell = next }
        }
    }
    private(set) var swell: CGFloat = 0
    private var step = 0, at = Date()
    /// Sets the edge straight to a level (no smoothing): a new lid, and the offscreen preview.
    func prime(_ level: CGFloat) {
        let l = level.isFinite ? min(max(level, 0), 1) : 0
        swell = paused ? 0 : l; step = 0; at = Date(); needsDisplay = true
    }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }   // drawing only: clicks go to the window below it
    override func viewDidChangeEffectiveAppearance() { needsDisplay = true }

    func path() -> CGPath {
        let r = RecordLookRules.self, w = bounds.width, body = r.lidBody, c = r.lidCorner
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: body)); p.addLine(to: CGPoint(x: 0, y: c))
        p.addArc(tangent1End: CGPoint(x: 0, y: 0), tangent2End: CGPoint(x: c, y: 0), radius: c)
        p.addLine(to: CGPoint(x: w - c, y: 0))
        p.addArc(tangent1End: CGPoint(x: w, y: 0), tangent2End: CGPoint(x: w, y: c), radius: c)
        p.addLine(to: CGPoint(x: w, y: body)); p.closeSubpath()
        p.addPath(S2Swell.path(width: w, depth: r.depth(swell), corner: r.lidEdge, top: body))
        return p
    }
    override func draw(_ dirty: NSRect) { Self.draws += 1;
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        S2Notch.fill(cg, path())
    }
}

/// Pre-meeting "5-second brief" card (Wave 8B), drawn independently of meters, clock, words and notes. Restyled only:
/// its "open promises" are to-dos, whether they stay is the owner's (hand-over 9.9, step 17). Every button keeps main's
/// frame (Show brief 22 high, the x 18 and 20, the chevron 20).
struct RecordBriefCard: View {
    @ObservedObject var b: RecordBrief
    @State private var toggleHover = false
    @State private var dismissHover = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let p = S2Palette(scheme)
        switch b.visibility {
        case .hidden:
            EmptyView()
        case .collapsed:
            HStack(spacing: 6) {
                Button { b.expand() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                        Text("Show brief").font(Soft2.font(S2Type(size: 11, line: 14, weight: 700)))
                    }
                    .foregroundStyle(p[toggleHover ? .ink : .g1])
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(Capsule().fill(p[toggleHover ? .host2 : .well]))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { toggleHover = $0 }
                .help("Show pre-meeting brief")
                .accessibilityLabel("Show pre-meeting brief")

                Button { b.dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                        .foregroundStyle(p[dismissHover ? .ink : .g2])
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(p[dismissHover ? .well : .paper]))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .onHover { dismissHover = $0 }
                .help("Dismiss brief")
                .accessibilityLabel("Dismiss pre-meeting brief")

                Spacer()
            }
            .padding(.horizontal, 18).padding(.top, 4).padding(.bottom, 2)
        case .expanded:
            let items = PreMeetingBriefRules.displayItems(for: b.brief)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 6) {
                    Image(systemName: "calendar").font(.system(size: 11, weight: .semibold)).foregroundStyle(p[.g1])
                    Text(PreMeetingBriefRules.headerTitle(for: b.brief))
                        .s2Type(.label).foregroundStyle(p[.g2])
                        .lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 4)
                    Button { b.collapse() } label: {
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                            .foregroundStyle(p[toggleHover ? .ink : .g2])
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(p[toggleHover ? .well : .host]))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .onHover { toggleHover = $0 }
                    .help("Collapse brief")
                    .accessibilityLabel("Collapse pre-meeting brief")

                    Button { b.dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                            .foregroundStyle(p[dismissHover ? .ink : .g2])
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(p[dismissHover ? .well : .host]))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .onHover { dismissHover = $0 }
                    .help("Dismiss brief")
                    .accessibilityLabel("Dismiss pre-meeting brief")
                }

                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .top, spacing: 8) {
                            if item.kind == .promise {
                                RoundedRectangle(cornerRadius: 3).strokeBorder(p[.g1], lineWidth: 1.3)
                                    .frame(width: 10, height: 10).padding(.top, 4).accessibilityHidden(true)
                            } else {
                                Circle().fill(p[item.isPrimary ? .g1 : .g2]).frame(width: 5, height: 5)
                                    .padding(.top, 7).accessibilityHidden(true)
                            }
                            Text(item.text)
                                .font(Soft2.font(S2Type(size: 13, line: 18, weight: item.kind == .promise ? 600 : 500)))
                                .foregroundStyle(p[item.isPrimary ? .ink : .g1])
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(p[.host]))
            .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 4)
        }
    }
}

/// The user's own notes ("My notes", `.s2p-` host card), drawn alone as the user types; the hint sits over the box and
/// never moves it. Main's free text, saved as my-notes.md; the board's time per note is not built (new behaviour).
struct RecordMine: View {
    @ObservedObject var n: RecordNotes
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        VStack(alignment: .leading, spacing: 2) {
            S2Label(RecordLookRules.notesLabel).padding(.leading, -4).padding(.bottom, -4).accessibilityHidden(true)
            TextEditor(text: $n.text)
                .font(Soft2.font(S2Type(size: 15, line: 22, weight: 600)))
                .foregroundStyle(p[.ink])
                .scrollContentBackground(.hidden)
                .accessibilityLabel("Your notes")
                .overlay(alignment: .topLeading) {
                    Text("Type your own notes here")
                        .font(Soft2.font(S2Type(size: 15, line: 22, weight: 500)))
                        .foregroundStyle(p[.g2])
                        .padding(.leading, 5)
                        .opacity(n.text.isEmpty ? 1 : 0)
                        .allowsHitTesting(false)
                }
                .padding(.horizontal, 6).padding(.vertical, 6)
                .frame(height: 92)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(p[.paper]))
        }
        .padding(.horizontal, 10).padding(.top, 2).padding(.bottom, 10)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(p[.host]))
    }
}

/// The time, drawn alone once a second: the board's big clock (`.s2p-clock`), made to fit a narrow window.
struct RecordTime: View {
    @ObservedObject var c: RecordClock
    let paused: Bool
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Text(RecordLive.clock(c.seconds))
            .font(Soft2.font(S2Type(size: 44, line: 48, weight: 800, tabular: true)))
            .monospacedDigit()
            .minimumScaleFactor(0.6).lineLimit(1)
            .foregroundStyle(S2Palette(scheme)[paused ? .onNotch2 : .onNotch])
            .accessibilityLabel("Time recorded \(RecordLive.clock(c.seconds))")
    }
}

/// Both sides' level: SwiftUI lays the row out once; the bars' layers move at up to 15 frames a second (MeterBarView).
struct RecordMeters: View {
    let v: RecordMeter
    let call: Bool, paused: Bool
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 14) {
            meter("You", "mic", v.me)
            if call { meter("Them", "waveform", v.them) }
        }
    }
    private func meter(_ who: String, _ symbol: String, _ level: CGFloat) -> some View {
        let p = S2Palette(scheme)
        return HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(p[paused ? .g2 : .g1])
            Text(who).s2Type(.small).foregroundStyle(p[.g1])
            MeterBar(meter: v, them: who == "Them", paused: paused, who: who).frame(height: 6)
        }
    }
}

/// One level bar as a layer-backed view: a track and a fill whose width is set without SwiftUI and without animation.
struct MeterBar: NSViewRepresentable {
    let meter: RecordMeter, them: Bool, paused: Bool, who: String
    func makeNSView(context: Context) -> MeterBarView {
        let b = MeterBarView(); b.who = who
        if them { meter.themBar = b } else { meter.meBar = b }
        return b
    }
    func updateNSView(_ b: MeterBarView, context: Context) {
        if them { meter.themBar = b } else { meter.meBar = b }
        b.paused = paused; b.level = them ? meter.them : meter.me
    }
}

final class MeterBarView: NSView {
    nonisolated(unsafe) static var draws = 0   // counted by PREVIEW_ONLY=idle (app/PreviewIdle.swift)
    private let track = CALayer(), fill = CALayer()
    var who = ""
    var level: CGFloat = 0 { didSet { if level != oldValue { place() } } }
    var paused = false { didSet { if paused != oldValue { tint() } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(track); layer?.addSublayer(fill)
        for l in [track, fill] { l.actions = ["bounds": NSNull(), "position": NSNull(), "frame": NSNull(), "backgroundColor": NSNull(), "cornerRadius": NSNull()] }
        setAccessibilityElement(true); setAccessibilityRole(.levelIndicator)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { tint() }
    override func layout() { super.layout(); place() }
    override func viewDidChangeEffectiveAppearance() { tint() }
    override func accessibilityLabel() -> String? { "\(who) level" }
    override func accessibilityValue() -> Any? { "\(Int(level * 100)) percent" }

    private func place() {
        Self.draws += 1
        let b = bounds, r = b.height / 2
        track.frame = b; track.cornerRadius = r
        fill.frame = CGRect(x: 0, y: 0, width: min(b.width, max(6, b.width * level)), height: b.height); fill.cornerRadius = r
    }
    private func tint() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            track.backgroundColor = S2Draw.c(.well).cgColor
            fill.backgroundColor = S2Draw.c(paused ? .g2 : .ok).cgColor
        }
    }
}

/// The live words ("Heard so far"), drawn alone when they change (at most 4 times a second).
struct RecordTranscript: View {
    @ObservedObject var w: RecordWords
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        GeometryReader { g in
        // newest words at the bottom; when they run long the view is cut to whole lines, so the top line is whole too
        let cut = RecordLookRules.wordsHeight(content: content, room: g.size.height, line: Self.type.line, fixed: 9)
        ScrollViewReader { r in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    S2Label(RecordLookRules.heardLabel).padding(.leading, -12).padding(.bottom, -2)
                    Text(w.text.isEmpty ? "Words show here as they are heard." : w.text)
                        .s2Type(Self.type)
                        .foregroundStyle(p[w.text.isEmpty ? .g2 : .ink])
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.horizontal, 18).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GeometryReader { c in Color.clear.preference(key: RecordWordsHeightKey.self, value: c.size.height) })
            }
            .onChange(of: w.text) { _, _ in r.scrollTo("end", anchor: .bottom) }
            .onChange(of: cut.height) { _, _ in r.scrollTo("end", anchor: .bottom) }
            .onAppear { r.scrollTo("end", anchor: .bottom) }
        }
        .frame(height: cut.height)
        .clipped()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onPreferenceChange(RecordWordsHeightKey.self) { content = $0 }
        }
    }
    static let type = S2Type(size: 16, line: 24, weight: 500)
    @State private var content: CGFloat = 0
}

/// Each outline row's frame in its list (RecordView.outline), and the live words' whole height (RecordTranscript).
struct RecordRowsKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) { value.merge(nextValue()) { $1 } }
}
struct RecordWordsHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
// MARK: the notch

final class RecordNotch {
    static let shared = RecordNotch()
    private var panel: NSPanel?
    let view = NotchView()
    /// Clicks: the drawing panel never takes the mouse (its painted edge and the offer's body pass clicks to the app
    /// under them); these clear panels take them only over the notch's band, or the offer's Record and Esc.
    private let bandHit = NotchHit(), recordHit = NotchHit(), closeHit = NotchHit()
    private var hitScreen = CGRect.zero, hitNotch: CGFloat = 0, hitBar: CGFloat = 0

    private func make() -> NSPanel {
        let p = PassivePanel.make(mouse: false)
        p.identifier = OwnChrome.strip
        p.contentView = view
        return p
    }
    /// Puts the click areas where the panel shows what takes a click now (none while it is hidden).
    private func syncHits() {
        guard let p = panel, p.isVisible else { bandHit.hide(); recordHit.hide(); closeHit.hide(); return }
        if offering {
            bandHit.hide()
            let r = offerView.controlRects()
            recordHit.show(NotchPlace.onScreen(r.record.insetBy(dx: -4, dy: -4), panel: p.frame)) { Offer.accept() }
            closeHit.show(NotchPlace.onScreen(r.close.insetBy(dx: -4, dy: -4), panel: p.frame)) { Offer.dismiss("click") }
        } else {
            recordHit.hide(); closeHit.hide()
            bandHit.show(NotchPlace.hit(screen: hitScreen, notch: hitNotch, bar: hitBar)) { [weak self] in
                if self?.view.progress != nil { AppWindow.shared.show() } else { RecordWindow.shared.open(activate: true) }
            }
        }
    }

    func show() {
        if panel == nil { panel = make() }
        offering = false; panel?.contentView = view
        view.progress = nil; spin?.invalidate(); spin = nil   // a recording takes the notch from a file's progress
        place(); update()
        panel?.orderFrontRegardless(); syncHits()
    }
    func hide() { offering = false; panel?.orderOut(nil); syncHits() }

    // MARK: the record offer from the notch (17 November 2026: a call start offers to record at once, small)

    let offerView = NotchOfferView()
    private(set) var offering = false
    private var offerGen = 0

    /// The call offer hangs from the notch: the question, who, Record (⇧ Right Option or a click) and ✕ (Esc). Offer holds the action.
    func offer(_ question: String, _ detail: String, seconds: Double) {
        if panel == nil { panel = make() }
        guard !RecordLive.shared.active else { return }   // a recording shows its time there; no offer over it
        offering = true
        offerView.question = question; offerView.detail = detail; offerView.ends = Date().addingTimeInterval(seconds)
        panel?.contentView = offerView
        guard let s = NSScreen.main ?? NSScreen.screens.first else { return }
        let (notch, bar) = RecordNotch.housing(s)
        offerView.notch = notch; offerView.bar = NotchPlace.offerBand(bar: bar, notch: notch)
        let f = NotchPlace.offer(screen: s.frame, notch: notch, bar: bar)
        panel?.setFrame(f, display: true)
        offerView.frame = NSRect(origin: .zero, size: f.size)
        offerView.needsDisplay = true
        let key = KeyRules.callOfferKey(voice: Drafter.shared.settings.voice)   // keys round three: never Tab
        offerView.setAccessibilityLabel(question + ". " + detail + ". Record" + (key.isEmpty ? "" : ", shift right option") + ". Dismiss, escape.")
        panel?.orderFrontRegardless(); syncHits()
        NSAccessibility.post(element: offerView, notification: .announcementRequested,
                             userInfo: [.announcement: question, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        offerGen += 1; let g = offerGen
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in if self?.offerGen == g { self?.endOffer() } }
    }
    func offerDetail(_ text: String) { guard offering else { return }; offerView.detail = text; offerView.needsDisplay = true }
    func endOffer() {
        guard offering else { return }
        offering = false
        if RecordLive.shared.active { show() } else { panel?.orderOut(nil); syncHits() }
    }

    // MARK: a file being transcribed (FileTranscribe): a ring with the percent while it converts, a turning arc while
    // it is read. A recording going on keeps the notch; the strip then says it instead.

    private var spin: Timer?
    func progress(_ name: String, _ f: Double?, more: Int) {
        if panel == nil { panel = make() }
        let tip = (f.map { String(format: "Converting %@: %.0f%%", name, $0 * 100) } ?? "Reading \(name)…") + (more > 0 ? " · \(more) more waiting" : "") + " · click to open Drafter"
        guard !RecordLive.shared.active, !offering else { Pill.shared.show(tip, seconds: 4); return }
        view.progress = f ?? -1; view.toolTip = tip
        view.time = f.map { String(format: "%.0f%%", $0 * 100) } ?? "…"
        view.setAccessibilityLabel(tip)
        if panel?.contentView !== view || panel?.isVisible != true { panel?.contentView = view; place(); panel?.orderFrontRegardless(); syncHits() }
        if f == nil, spin == nil {
            spin = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                guard let v = self?.view, v.progress != nil else { return }
                v.turn += 0.12; v.needsDisplay = true
            }
        } else if f != nil { spin?.invalidate(); spin = nil }
        view.needsDisplay = true
    }
    func endProgress() {
        spin?.invalidate(); spin = nil
        guard view.progress != nil else { return }
        view.progress = nil
        if RecordLive.shared.active { update() } else if !offering { panel?.orderOut(nil); syncHits() }
    }

    static func housing(_ s: NSScreen) -> (notch: CGFloat, bar: CGFloat) {
        if s.safeAreaInsets.top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            return (max(120, s.frame.width - l.width - r.width), s.safeAreaInsets.top)
        }
        return (0, max(22, s.frame.maxY - s.visibleFrame.maxY))
    }

    private func place() {
        guard let s = NSScreen.main ?? NSScreen.screens.first else { return }
        var notch: CGFloat = 0, bar = s.frame.maxY - s.visibleFrame.maxY
        if s.safeAreaInsets.top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            notch = max(120, s.frame.width - l.width - r.width); bar = s.safeAreaInsets.top
        }
        view.notch = notch; view.bar = max(bar, 22)
        hitScreen = s.frame; hitNotch = notch; hitBar = max(bar, 22)
        let f = NotchPlace.frame(screen: s.frame, notch: notch, bar: max(bar, 22))
        panel?.setFrame(f, display: true)
        view.frame = NSRect(origin: .zero, size: f.size)
    }

    func update() {
        let m = RecordLive.shared
        let before = (view.time, view.paused, view.warn, view.swellStep)
        view.time = RecordLive.clock(m.seconds); view.paused = m.paused; view.warn = m.warning != nil
        // the edge swells softly with the room, stepped once a second (flat under Reduce Motion or while paused)
        let room = Pill.share(m.takeRoomPeak())
        view.swellStep = m.paused || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : S2Swell.step(view.swellStep, level: room)
        // drawn again only when what it shows changed (idle round: paused, the time stands and nothing redraws)
        guard (view.time, view.paused, view.warn, view.swellStep) != before else { return }
        view.toolTip = "\(m.title) · \(view.time)\(m.paused ? " · paused" : "") · click to open"
        view.setAccessibilityLabel("Recording \(view.time), open the recording window")
        view.needsDisplay = true
    }
}

/// The small record notch (Soft 2, VSoft2Notch "Recording"): the housing's black widened by a wing each side, the
/// record dot (an 18 pt halo, a 10 pt dot) left, the time right, and a soft edge under it that swells with the room.
/// In dark a 1 pt light glow keeps it apart from the dark menu bar.
final class NotchView: NSView {
    nonisolated(unsafe) static var draws = 0   // counted by PREVIEW_ONLY=idle (app/PreviewIdle.swift)
    var notch: CGFloat = 0, bar: CGFloat = 32
    var time = "0:00", paused = false, warn = false
    var progress: Double?      // a file being transcribed: 0...1 converting, -1 reading (turning arc)
    var turn: CGFloat = 0
    var swellStep = 0          // the room's level as a still step (S2Swell.step), from update() once a second
    override var isFlipped: Bool { true }   // clicks come through RecordNotch's band hit panel, not this view's panel
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityPerformPress() -> Bool { RecordWindow.shared.open(activate: true); return true }

    override func draw(_ r: NSRect) { Self.draws += 1;
        let b = bounds
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        let path: CGPath
        if notch > 0 {   // flat top, straight sides, the soft edge under the band
            let band = min(bar, b.height), edge = NotchPlace.edgeCorner
            let depth = progress == nil ? S2Swell.depth(S2Swell.steps[swellStep], corner: edge, loud: NotchPlace.edgeLoud) : edge
            // 1 pt in from the sides, so the dark edge's outer half is not cut by the panel
            let p = CGMutablePath(); p.addRect(CGRect(x: 1, y: 0, width: b.width - 2, height: band))
            p.addPath(S2Swell.path(width: b.width - 2, depth: depth, corner: edge, top: band), transform: CGAffineTransform(translationX: 1, y: 0))
            path = p
        } else {
            path = CGPath(roundedRect: b.insetBy(dx: 1, dy: 1), cornerWidth: (b.height - 2) / 2, cornerHeight: (b.height - 2) / 2, transform: nil)
        }
        S2Notch.fill(cg, path)
        let on = S2Draw.c(.onNotch), on2 = S2Draw.c(.onNotch2)
        let wing = notch > 0 ? NotchPlace.wing : b.width
        let cy = notch > 0 ? min(bar, b.height) / 2 : b.midY
        let cx = notch > 0 ? wing / 2 : 14
        if let f = progress {   // a ring: the track, then the done part (or a turning quarter while it is read)
            let track = NSBezierPath(); track.appendArc(withCenter: NSPoint(x: cx, y: cy), radius: 5.5, startAngle: 0, endAngle: 360)
            track.lineWidth = 2; S2Draw.c(.nkcBg).setStroke(); track.stroke()
            let arc = NSBezierPath()
            let from: CGFloat = f < 0 ? -90 + turn * 57.3 : -90, to: CGFloat = f < 0 ? from + 100 : -90 + CGFloat(max(0.02, f)) * 360
            arc.appendArc(withCenter: NSPoint(x: cx, y: cy), radius: 5.5, startAngle: from, endAngle: to, clockwise: false)
            arc.lineWidth = 2; arc.lineCapStyle = .round; on.setStroke(); arc.stroke()
        } else if paused {
            on2.setFill()
            NSRect(x: cx - 4, y: cy - 4.5, width: 3, height: 9).fill(); NSRect(x: cx + 1, y: cy - 4.5, width: 3, height: 9).fill()
        } else {   // the record dot (14, its dot 8, as before Soft 2); a side not heard: the dot in the character's amber
            let small = notch > 0 ? CGFloat(0.78) : 0.78
            let d = NSRect(x: cx - 9 * small, y: cy - 9 * small, width: 18 * small, height: 18 * small)
            if !warn { S2Draw.c(.recHalo).setFill(); NSBezierPath(ovalIn: d).fill() }
            S2Draw.c(warn ? .lightB : .rec).setFill(); NSBezierPath(ovalIn: d.insetBy(dx: 4 * small, dy: 4 * small)).fill()
        }
        let type = S2Type(size: 12, line: 16, weight: 700, tabular: true)
        let tw = S2Draw.width(time, type)
        let x = notch > 0 ? b.maxX - 1 - min(wing - 6, (wing + tw) / 2) : b.maxX - 10 - tw
        S2Draw.line(time, type, paused ? on2 : on, x: x, mid: cy)
    }
}

/// The record offer under the notch (Soft 2, VSoft2Notch "Call offer"): calm and flat. The top row beside the housing:
/// the call's chip and "Call" left, the Esc cap right (a click dismisses, as Esc does); under it the question and who
/// on the left, one main button "Record" with its key on the right.
final class NotchOfferView: NSView {
    var notch: CGFloat = 0, bar: CGFloat = 32
    var question = "", detail = ""
    var ends = Date()
    var previewKey: String?    // previews: the key as it shows with voice on (made-up settings have it off)
    override var isFlipped: Bool { true }   // clicks come through RecordNotch's hit panels over Record and Esc only
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    var key: String { previewKey ?? KeyRules.callOfferKey(voice: Drafter.shared.settings.voice) }   // keys round three: Tab never records
    /// The row's middle: under the top row beside the housing; without a housing the one row's middle.
    private var rowMid: CGFloat { notch > 0 ? bar + NotchPlace.offerRow / 2 : bounds.height / 2 }
    private var flat: Bool { notch == 0 }
    /// Where the Record button and the Esc cap take clicks, in this view (y down): over what is drawn, never larger
    /// than main's Record and ✕ (NotchPlace.hitArea); RecordNotch adds main's 4 pt around both.
    func controlRects() -> (record: NSRect, close: NSRect) {
        let d = drawnRects(), main = Self.mainSizes(key: key)
        return (NotchPlace.hitArea(drawn: d.record, main: main.record), NotchPlace.hitArea(drawn: d.close, main: main.close))
    }
    /// Main's (pre-Soft 2) Record and ✕ for this key: Record's words at 12.5 semibold, the key at 11, + 22; ✕ 24 by 24.
    static func mainSizes(key: String) -> (record: CGSize, close: CGSize) {
        let rec = NSMutableAttributedString(string: "Record", attributes: [.font: NSFont.systemFont(ofSize: 12.5, weight: .semibold)])
        if !key.isEmpty { rec.append(NSAttributedString(string: "  " + key, attributes: [.font: NSFont.systemFont(ofSize: 11)])) }
        return (CGSize(width: ceil(rec.size().width) + NotchPlace.mainRecordPad, height: NotchPlace.mainRecordHeight), NotchPlace.mainClose)
    }
    static let word = S2Type(size: 13, line: 16, weight: 700), question = S2Type(size: 14, line: 18, weight: 700)
    static let detailType = S2Type(size: 12, line: 16, weight: 500)
    /// The Record button (26 high, as before Soft 2) and the small Esc cap as drawn, in this view (y down). With a
    /// housing the Esc cap sits in the top row; without one at the row's right end, Record left of it.
    func drawnRects() -> (record: NSRect, close: NSRect) {
        let b = bounds, escW = S2Draw.capWidth("Esc", .notchSmall), h: CGFloat = 26, ch: CGFloat = 18
        let capW = key.isEmpty ? 0 : S2Draw.capWidth(key, .notchSmall) + 8
        let bw = 12 + S2Draw.width("Record", Self.word) + capW + 10
        let escMid = flat ? rowMid : bar / 2
        let close = NSRect(x: b.maxX - 14 - escW, y: (escMid - ch / 2 - 1).rounded(), width: escW, height: ch)
        let right = flat ? close.minX - 10 : b.maxX - 14
        return (NSRect(x: right - bw, y: (rowMid - h / 2 - 1.5).rounded(), width: bw, height: h), close)
    }

    override func draw(_ r: NSRect) {
        let b = bounds, top = bar, edge = NotchPlace.offerEdge
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        // 1 pt in from the sides (and all round a floating one), so the dark edge's outer half is not cut by the panel
        let p = CGMutablePath(), w = b.width - 2
        if flat {
            p.addPath(CGPath(roundedRect: b.insetBy(dx: 1, dy: 1), cornerWidth: 14, cornerHeight: 14, transform: nil))
        } else {
            let body = b.height - edge
            p.addRect(CGRect(x: 1, y: 0, width: w, height: body))
            p.addPath(S2Swell.path(width: w, depth: edge, corner: edge, top: body), transform: CGAffineTransform(translationX: 1, y: 0))   // calm: flat
        }
        S2Notch.fill(cg, p)
        let on = S2Draw.c(.onNotch), on2 = S2Draw.c(.onNotch2)
        let (recordRect, closeRect) = drawnRects()
        // the call chip; with a housing in the top row beside "Call", without one at the row's start
        let mid = flat ? rowMid : top / 2
        let chip = NSRect(x: 14, y: mid - 10, width: 20, height: 20)
        S2Draw.c(.notchClip).setFill(); NSBezierPath(ovalIn: chip).fill()
        TapeDraw.glyph("phone", chip.insetBy(dx: 4.5, dy: 4.5), color: S2Draw.c(.notchClipGlyph))
        if !flat { S2Draw.line("Call", Self.word, on, x: chip.maxX + 7, mid: mid) }
        S2Draw.keyCap("Esc", x: closeRect.minX, mid: closeRect.midY + 1, .notchSmall)
        // Record (its ledge on the notch is the darker #5e1a0d) right; the question and who left of it
        let key = self.key, h = recordRect.height
        S2Draw.ledged(recordRect, radius: h / 2, face: S2Draw.c(.main), ledge: 3, ledgeColor: S2Draw.c(.notchMainLedge))
        S2Draw.line("Record", Self.word, S2Draw.c(.onMain), x: recordRect.minX + 12, mid: recordRect.midY)
        if !key.isEmpty { S2Draw.keyCap(key, x: recordRect.maxX - 10 - S2Draw.capWidth(key, .notchSmall), mid: recordRect.midY + 1, .notchSmall) }
        let tx: CGFloat = flat ? chip.maxX + 10 : 18, tw = recordRect.minX - 12 - tx
        S2Draw.line(question, Self.question, on, x: tx, mid: rowMid - 8, width: tw)
        S2Draw.line(detail, Self.detailType, on2, x: tx, mid: rowMid + 9, width: tw)
    }
}

// MARK: preview (made-up text only)

enum RecordPreview {
    static func run(_ folder: String, dark: Bool, windowOnly: Bool = false) throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let tag = dark ? "dark" : "light"
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        NSApp.appearance = appearance
        let m = RecordLive.shared
        m.preview = true; m.active = true; m.call = true; m.seconds = 754; m.title = "Design review: recording window"
        m.outline = ["The notch shrinks to a dot and the time while recording", "Live notes sit in a small window beside the call",
                     "→ Check both themes before the release"]
        m.words = "So the strip should stay small at the top. The window keeps the notes, and you can still type your own beside them. Closing it never stops the call."
        m.me = 0.62; m.them = 0.41; m.notes = "Ask about the pin\nSend the render"
        m.paused = false; m.pinned = false; m.stopArmed = false; m.warning = nil
        m.brief.reset(isCall: true)
        func shot(_ name: String) throws {
            let host = NSHostingView(rootView: RecordView(m: m).environment(\.colorScheme, dark ? .dark : .light))
            host.appearance = appearance
            host.frame = NSRect(origin: .zero, size: RecordWindow.size)
            let bg = NSView(frame: host.frame); bg.wantsLayer = true; bg.appearance = appearance
            appearance?.performAsCurrentDrawingAppearance {
                bg.layer?.backgroundColor = S2Draw.c(.paper).cgColor
            }
            bg.addSubview(host)
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            // the lid's edge at the room's level, as it settles under the meter timer
            m.meter.lid?.prime(max(m.meter.me, m.meter.them))
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            try UIShots.save(bg, folder + "/" + name + "-" + tag + ".png")
        }
        if windowOnly { try targetCheck(m, appearance: appearance) }
        m.pane = .notes; try shot("record-notes")
        if windowOnly { try shot("record-window") }
        m.pane = .words; m.warning = "Not hearing the other side yet"; m.paused = false; try shot("record-transcript")
        m.warning = nil; m.paused = true; m.pane = .notes; m.pinned = true; m.stopArmed = true; try shot("record-paused")
        // synthetic pre-meeting brief (early in the call, before live outline notes arrive)
        m.paused = false; m.pinned = false; m.stopArmed = false; m.warning = nil
        m.seconds = 24; m.outline = []; m.pane = .words; m.title = "Weekly sync"
        m.brief.reset(isCall: true)
        m.brief.brief = PreMeetingBrief(
            participants: ["Mila Synthetic", "Sava"],
            lines: [
                "Mila Synthetic — Product Lead · Atlas · last met 18 Nov",
                "Last call: agreed on two-column layout for onboarding",
                "Sava — Engineering · reviewing release checklist"
            ],
            promises: ["Send updated rollout timeline · Mila Synthetic"],
            recentTopics: ["Atlas onboarding layout"]
        )
        try shot("record-brief")
        m.brief.reset(isCall: false)
        if windowOnly {
            // a long note (no other side, no outline): the lid loud, then quiet; and a call with nothing heard yet
            m.call = false; m.title = "Site walk, made-up"; m.seconds = 768; m.outline = []; m.pane = .words
            m.words = "Okay, the north end first. The fence is new since last week. Count the posts on this side, I think there are twelve."
            m.notes = "north side for the crane\nnew fence, ask who put it up"
            m.me = 0.95; m.them = 0; try shot("record-note-loud")
            m.me = 0; try shot("record-note-quiet")
            m.call = true; m.title = "Weekly sync"; m.seconds = 5; m.words = ""; m.notes = ""; m.me = 0.3; m.them = 0.5
            try shot("record-call-start")
            m.active = false; m.preview = false; return
        }
        // the notch: a made-up housing 200 wide in a 32 tall menu bar, and the capsule on a screen without one
        // the notch: recording, then a file converting (42%) and being read (turning arc)
        for (name, notch, prog) in [("notch", CGFloat(200), Double?.none), ("notch-none", 0, nil),
                                    ("notch-file", 200, 0.42), ("notch-file-reading", 200, -1)] {
            let screen = NSRect(x: 0, y: 0, width: 520, height: 60), bar: CGFloat = 32
            let scene = NSView(frame: screen); scene.wantsLayer = true
            scene.layer?.backgroundColor = (dark ? NSColor(white: 0.12, alpha: 1) : NSColor(white: 0.92, alpha: 1)).cgColor
            let menu = NSView(frame: NSRect(x: 0, y: screen.maxY - bar, width: screen.width, height: bar)); menu.wantsLayer = true
            menu.layer?.backgroundColor = (dark ? NSColor(white: 0.2, alpha: 1) : NSColor(white: 0.85, alpha: 1)).cgColor
            scene.addSubview(menu)
            let v = NotchView(frame: NotchPlace.frame(screen: screen, notch: notch, bar: bar))
            v.notch = notch; v.bar = bar; v.swellStep = prog == nil ? 1 : 0; v.time = prog.map { $0 < 0 ? "…" : String(format: "%.0f%%", $0 * 100) } ?? "12:34"; v.paused = false
            v.progress = prog; v.turn = 1.2
            scene.addSubview(v)
            try UIShots.save(scene, folder + "/" + name + "-" + tag + ".png")
        }
        for (name, notch) in [("offer", CGFloat(200)), ("offer-none", 0)] {
            let screen = NSRect(x: 0, y: 0, width: 620, height: 190), bar: CGFloat = 32
            let scene = NSView(frame: screen); scene.wantsLayer = true
            scene.layer?.backgroundColor = (dark ? NSColor(white: 0.12, alpha: 1) : NSColor(white: 0.92, alpha: 1)).cgColor
            let menu = NSView(frame: NSRect(x: 0, y: screen.maxY - bar, width: screen.width, height: bar)); menu.wantsLayer = true
            menu.layer?.backgroundColor = (dark ? NSColor(white: 0.2, alpha: 1) : NSColor(white: 0.85, alpha: 1)).cgColor
            scene.addSubview(menu)
            let v = NotchOfferView(frame: NotchPlace.offer(screen: screen, notch: notch, bar: bar))
            v.notch = notch; v.bar = NotchPlace.offerBand(bar: bar, notch: notch); v.question = "Record «Weekly sync»?"; v.detail = "Microsoft Teams · with Mila Synthetic, Sava"
            scene.addSubview(v)
            try UIShots.save(scene, folder + "/" + name + "-" + tag + ".png")
            try offerTargetCheck(v, name)
        }
        m.active = false; m.preview = false
    }

    /// The call offer's Record and Esc take clicks over no more than main's Record and ✕, with the key shown and
    /// without (voice on and off). Fails the preview run otherwise.
    static func offerTargetCheck(_ v: NotchOfferView, _ name: String) throws {
        let keep = v.previewKey
        var seen: [String] = [], bigger: [String] = []
        func s(_ z: CGSize) -> String { "\(Int(z.width.rounded()))x\(Int(z.height.rounded()))" }
        for key in ["", KeyRules.callOfferKey(voice: true)] {
            v.previewKey = key
            let hit = v.controlRects(), drawn = v.drawnRects(), main = NotchOfferView.mainSizes(key: key)
            let tag = key.isEmpty ? "" : " " + key
            seen.append("Record\(tag) drawn \(s(drawn.record.size)) clicks \(s(hit.record.size)) (main \(s(main.record)))")
            seen.append("Esc drawn \(s(drawn.close.size)) clicks \(s(hit.close.size)) (main \(s(main.close)))")
            if !RecordLookRules.noLarger(hit.record.size, than: main.record) { bigger.append("Record\(tag)") }
            if !RecordLookRules.noLarger(hit.close.size, than: main.close) { bigger.append("Esc") }
        }
        v.previewKey = keep
        print("offer targets (\(name), each + 4 pt around as main): " + seen.joined(separator: "; "))
        if !bigger.isEmpty { throw NSError(domain: "Preview", code: 5, userInfo: [NSLocalizedDescriptionKey: "call offer click areas larger than main's: \(bigger)"]) }
    }

    /// Every control of the record window against main's (the same words, symbols and native styles main draws): none
    /// wider or taller (RecordLookRules.noLarger). Fails the preview run otherwise.
    static func targetCheck(_ m: RecordLive, appearance: NSAppearance?) throws {
        func size<V: View>(_ v: V) -> CGSize {
            let h = NSHostingView(rootView: v); h.appearance = appearance; h.layoutSubtreeIfNeeded(); return h.fittingSize
        }
        var seen: [String] = [], bigger: [String] = []
        func compare(_ what: String, _ new: CGSize, _ main: CGSize) {
            let line = "\(what) \(Int(new.width.rounded()))x\(Int(new.height.rounded())) (main \(Int(main.width.rounded()))x\(Int(main.height.rounded())))"
            seen.append(line); if !RecordLookRules.noLarger(new, than: main) { bigger.append(line) }
        }
        let keep = (m.paused, m.stopArmed, m.pane)
        for paused in [false, true] {
            m.paused = paused
            let main = size(Button {} label: { Label(paused ? "Resume" : "Pause", systemImage: paused ? "play.fill" : "pause.fill") }
                .buttonStyle(.bordered).controlSize(.large))
            compare(RecordLookRules.pauseWord(paused: paused), size(RecordPauseButton(m: m)), main)
        }
        for armed in [false, true] {
            m.stopArmed = armed
            let main = size(Button(role: .destructive) {} label: { Label(armed ? "Click again to stop" : "Stop", systemImage: "stop.fill") }
                .buttonStyle(.borderedProminent).tint(Color(nsColor: .systemRed)).controlSize(.large))
            compare(RecordLookRules.stopWord(armed: armed), size(RecordStopButton(m: m)), main)
        }
        var pane = RecordLive.Pane.notes
        let binding = Binding(get: { pane }, set: { pane = $0 })
        let mainSwitch = size(SwiftUI.Picker("Recording pane", selection: binding) {
            Text("Notes").tag(RecordLive.Pane.notes); Text("Transcript").tag(RecordLive.Pane.words)
        }.pickerStyle(.segmented).labelsHidden())
        compare("Notes | Transcript", size(RecordPaneSwitch(pane: binding)), mainSwitch)
        // the pin and the brief's buttons keep main's frames (26, 22 high, 18, 20, 20): fixed in the code, listed here
        seen.append("pin 26x26, Show brief 22 high, its x 18x18, collapse and x 20x20: main's frames")
        m.paused = keep.0; m.stopArmed = keep.1; m.pane = keep.2
        print("record targets: " + seen.joined(separator: "; "))
        if !bigger.isEmpty { throw NSError(domain: "Preview", code: 4, userInfo: [NSLocalizedDescriptionKey: "record window controls larger than main's: \(bigger)"]) }
    }
}
