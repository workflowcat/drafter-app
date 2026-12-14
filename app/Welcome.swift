// The first-run window (cohesion round, 26 November 2026): one short page that walks a new user through what Drafter needs,
// in the order docs/onboarding.md gives. Shown once at the first launch; the menu bar's "Welcome and setup…" opens it again.
// Every step can be skipped; nothing here is required except Accessibility.
import AppKit
import AVFoundation
import EventKit
import SwiftUI

enum Welcome {
    private static var window: NSWindow?
    static var marker: URL { Home.data.appendingPathComponent(".welcomed") }

    /// The permission list Settings and this window share.
    static func permissions(_ s: Settings, preview: Bool = false, accessibility: Bool? = nil, screen: Bool? = nil,
                            calendar: Bool? = nil, systemKey: Bool? = nil) -> [PermissionItem] {
        let mic = preview ? true : AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        return SettingsSearchRules.permissions(
            accessibility: accessibility ?? (preview || Focus.trusted()), microphone: mic,
            screenRecording: screen ?? (preview || Screen.allowed),
            calendar: calendar ?? (preview || EKEventStore.authorizationStatus(for: .event) == .fullAccess),
            voiceOn: s.voice, screenUsed: s.shots || s.screenContext,
            captureSystemKeyOn: systemKey ?? (!preview && Capture.systemKeyOn), captureEnabled: !s.captureKey.isEmpty)
    }

    /// At launch: the real app only, and only until the user has finished or closed it once.
    static func showIfFirstRun() {
        guard CommandLine.arguments.count == 1, !FileManager.default.fileExists(atPath: marker.path) else { return }
        show()
    }

    static func show() {
        if let window { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
        let keys = WelcomeKeys()
        let w = WelcomeWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 720), styleMask: [.titled, .closable],
                         backing: .buffered, defer: false)
        w.title = "Welcome to Drafter"
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: WelcomeView(done: { finish() }, keys: keys))
        w.keys = keys
        w.center()
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
            markDone(); window = nil
        }
        window = w
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    static func finish() { markDone(); window?.close() }
    private static func markDone() { try? Data().write(to: marker) }

    /// Accessibility takes effect after a restart: start a new copy a moment after this one quits.
    static func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        try? p.run()
        NSApp.terminate(nil)
    }

    /// Saves the profile fields into data/drafter.local.json, keeping every other key.
    static func saveUser(name: String, languages: [String], email: String = "", about: String = "") -> Bool {
        var json = LocalConfig.json
        var user = json["user"] as? [String: Any] ?? [:]
        user["name"] = name.trimmingCharacters(in: .whitespaces)
        if !languages.isEmpty { user["languages"] = languages }
        let em = email.trimmingCharacters(in: .whitespaces)
        if !em.isEmpty { user["email"] = em }
        let ab = about.trimmingCharacters(in: .whitespaces)
        if !ab.isEmpty { user["about"] = ab }
        json["user"] = user
        guard let data = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]) else { return false }
        do { try data.write(to: LocalConfig.file, options: .atomic) } catch { return false }
        SnippetRules.initials = SnippetRules.initials(name: name, given: LocalConfig.user("initials"))
        return true
    }
}

struct VoiceModelRow: Identifiable, Equatable {
    let id: String
    let name: String
    let diskGB: Double
    let downloaded: Bool
    let state: String
    let pct: Int
}

/// The window's Return, handed to the view's main button.
final class WelcomeKeys {
    var step: () -> Int = { 1 }
    var press: (() -> Void)?
}

/// Return presses the main button (WelcomeRules.returnPresses). Seen before the fields: they would keep it to themselves.
final class WelcomeWindow: NSWindow {
    var keys: WelcomeKeys?
    override func sendEvent(_ e: NSEvent) {
        if e.type == .keyDown, e.keyCode == 36 || e.keyCode == 76, e.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
           let keys, let press = keys.press {
            let text = firstResponder as? NSTextView
            if WelcomeRules.returnPresses(step: keys.step(), typing: text.map { $0.isFieldEditor ? .line : .box } ?? .none,
                                          composing: text?.hasMarkedText() == true, held: e.isARepeat) { press(); return }
        }
        super.sendEvent(e)
    }
}

struct WelcomeView: View {
    let done: () -> Void
    var keys: WelcomeKeys? = nil
    /// Previews and the idle check: made-up state only, no calls to an engine (one may be running on this Mac).
    var preview = false
    /// Previews only: the step shown open.
    var previewStep: Int? = nil
    @State private var tick = 0
    @State private var name = LocalConfig.user("name")
    @State private var email = LocalConfig.user("email")
    @State private var about = LocalConfig.user("about")
    @State private var languages = ((LocalConfig.json["user"] as? [String: Any])?["languages"] as? [String] ?? ["en"]).joined(separator: ", ")
    @State private var saved = ""
    /// The profile fields as last written (or as read when the window opened): Next saves them when they changed.
    @State private var kept: [String]? = nil
    private var fields: [String] { [name, email, about, languages] }
    @State private var voice = Drafter.shared.settings.voice
    @State private var voiceModels: [VoiceModelRow] = []
    @State private var loginItem = LoginItem.enabled
    @State private var loginNote = ""
    @State private var sandboxText = ""
    @State private var nameDone = !LocalConfig.user("name").trimmingCharacters(in: .whitespaces).isEmpty
    @State private var picked: Int? = nil   // a step the user opened by its title
    @State private var lastSeen = ""
    /// Rebuild B: the step you are on lifts and opens (the first one not done, or the one picked); done steps fade, the
    /// rest wait folded to their titles.
    private var doneFlags: [Bool] {
        [item("accessibility")?.ok == true, nameDone, voice && item("microphone")?.ok == true,
         item("screen")?.ok == true && item("calendar")?.ok == true, Drafter.shared.settings.connect.connected, false]
    }
    private var current: Int { picked ?? ((doneFlags.firstIndex(of: false) ?? 5) + 1) }
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    private var items: [PermissionItem] { _ = tick; return Welcome.permissions(Drafter.shared.settings) }
    private func item(_ id: String) -> PermissionItem? { items.first { $0.id == id } }
    private var engineReady: Bool { _ = tick; return Engine.shared.ready }
    private var engineInfo: String { _ = tick; return Engine.shared.info }
    private var allVoiceReady: Bool { !voiceModels.isEmpty && voiceModels.allSatisfy(\.downloaded) }
    private var voiceDownloading: Bool { voiceModels.contains { $0.state == "downloading" } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // Soft 2 (hand-over step 16, board S2Welcome): the character saying hi, full and moving (Welcome is
                // where it may), on the moving-character rule: at most 15 frames a second, only while this window is
                // shown and key, still under Reduce Motion (app/Soft2Char.swift)
                HStack(alignment: .top, spacing: 18) {
                    S2Character(state: .idle, size: WelcomeLook.character)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Welcome to Drafter").s2Type(.welcome).foregroundStyle(S2Ink.ink)
                        Text("Grey text at the caret from a small model on this Mac, voice on Right Option, and notes from your calls. Your text stays on this Mac unless you connect a model.")
                            .s2Type(.small).foregroundStyle(S2Ink.g1).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            if engineReady {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(S2Ink.ok)
                                Text("Local engine ready · \(engineInfo)").font(NativeFont.text(12)).foregroundStyle(S2Ink.g1)
                            } else {
                                if InspectorRules.engineFailed(engineInfo) { S2UnhappyMark() } else { ProgressView().controlSize(.small) }
                                Text("Engine: \(engineInfo)").font(NativeFont.text(12)).foregroundStyle(S2Ink.g1)
                            }
                        }.padding(.top, 2)
                    }
                }
                .padding(.bottom, 6)
                step(1, "Allow Accessibility", done: item("accessibility")?.ok == true) {
                    Text("Drafter reads the field you type in and puts text into it. macOS asks once; quit and reopen Drafter after allowing it.")
                    HStack(spacing: 8) {
                        if let p = item("accessibility"), !p.ok {
                            Button("Open Accessibility") { Focus.trusted(prompt: true) }.buttonStyle(.borderedProminent)
                                .overlay { S2MainFace(word: "Open Accessibility") }
                            Button("Reopen Drafter") { Welcome.relaunch() }
                        } else { ready }
                    }
                }
                step(2, "Your profile", done: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
                    Text("Used for your lines in calls, the ;mail shortcut, and better suggestions. Saved locally on this Mac.")
                    S2PageField(placeholder: "Your name", text: $name).frame(maxWidth: 340)
                    S2PageField(placeholder: "Email (optional, seeds ;mail)", text: $email).frame(maxWidth: 340)
                    S2PageField(placeholder: "Short role or context (optional)", text: $about).frame(maxWidth: 340)
                    S2PageField(placeholder: "Languages, e.g. en, uk", text: $languages).frame(maxWidth: 340)
                    HStack(spacing: 8) {
                        Button("Save") { if saveProfile() { picked = nil } }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        if !saved.isEmpty { S2Notice(saved).foregroundStyle(S2Ink.g1) }
                    }
                }
                step(3, "Voice on Right Option", done: voice && item("microphone")?.ok == true) {
                    Text("Hold Right Option and speak; let go, then press ↵ to put the words in. Local voice models run entirely on this Mac.")
                    if !voiceModels.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(voiceModels) { vm in
                                HStack(spacing: 8) {
                                    Text(vm.name).font(NativeFont.text(12))
                                    Spacer()
                                    if vm.downloaded {
                                        Label("Ready", systemImage: "checkmark.circle.fill")
                                            .font(NativeFont.text(11)).foregroundStyle(S2Ink.ok)
                                    } else if vm.state == "downloading" {
                                        ProgressView(value: Double(vm.pct), total: 100).frame(width: 72)
                                        Text("\(vm.pct)%").font(NativeFont.mono(11)).foregroundStyle(S2Ink.g1)
                                        Button("Cancel") { cancelVoiceDownload(vm.id) }.controlSize(.small)
                                    } else {
                                        Button("Download (\(String(format: "%.1f", vm.diskGB)) GB)") { startVoiceDownload(vm.id) }.controlSize(.small)
                                    }
                                }
                            }
                            if !allVoiceReady && !voiceDownloading {
                                Button("Download all voice models") { startVoiceDownload("all") }.controlSize(.small)
                            }
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(S2Ink.well))
                    }
                    HStack(spacing: 8) {
                        Toggle("Voice on Right Option", isOn: $voice).toggleStyle(.switch)
                            .onChange(of: voice) { _, on in
                                let st = Drafter.shared.change { $0.voice = on }
                                if st.voice {
                                    VoiceEngine.shared.preload()
                                    AVCaptureDevice.requestAccess(for: .audio) { _ in DispatchQueue.main.async { tick += 1 } }
                                } else { Talk.shared.cancel(); VoiceEngine.shared.stop() }
                            }
                        if voice, let p = item("microphone"), !p.ok { openButton(p) }
                    }
                }
                step(4, "Calls and calendars", done: item("screen")?.ok == true && item("calendar")?.ok == true, optional: true) {
                    Text("Screen & System Audio Recording hears the other side of a call and keeps screenshots while recording. Calendars name your meetings and offer notes before a call. Both stay on this Mac.")
                    HStack(spacing: 8) {
                        if let p = item("screen") { p.ok ? AnyView(Text("Screen recording ready").foregroundStyle(S2Ink.g1)) : AnyView(openButton(p)) }
                        if let p = item("calendar") {
                            p.ok ? AnyView(Text("Calendars ready").foregroundStyle(S2Ink.g1))
                                 : AnyView(Button("Allow Calendars") { Actions.store.requestFullAccessToEvents { _, _ in DispatchQueue.main.async { tick += 1 } } })
                        }
                    }
                }
                step(5, "Connect a model", done: Drafter.shared.settings.connect.connected, optional: true) {
                    Text("Optional: connect Claude or an OpenAI-compatible server for bigger rewrites and call summaries. Every cloud switch stays off until you enable it.")
                    ConnectSection(m: AppWindow.shared.model)
                }
                step(6, "Try it and start at login", done: false) {
                    Text("Type a sentence below and pause to see grey ghost text (Tab takes a word, ⇧Tab takes all), or hold Right Option to dictate.")
                    TextEditor(text: $sandboxText)
                        .font(NativeFont.text(13)).scrollContentBackground(.hidden)
                        .frame(height: 68)
                        .padding(6)
                        .background(S2WellBox(radius: 10))
                    Toggle("Start Drafter at login", isOn: $loginItem).toggleStyle(.switch)
                        .onChange(of: loginItem) { _, on in
                            loginNote = LoginItem.set(on) ?? (on ? "Drafter will open automatically when you sign in." : "")
                            loginItem = LoginItem.enabled || (on && LoginItem.requiresApproval)
                        }
                    if !loginNote.isEmpty {
                        S2Notice(loginNote).font(NativeFont.text(12)).foregroundStyle(S2Ink.g1)
                    }
                }
                HStack {
                    Text("Open this again from the menu bar: Welcome and setup…").font(NativeFont.text(12)).foregroundStyle(S2Ink.g1)
                    Spacer()
                    WelcomeDone(word: WelcomeRules.word(step: current)) { press() }   // main's one-key pill (HudPill's go end), on the Soft 2 main face
                }.padding(.top, 12)
            }
            .padding(24).font(NativeFont.text(13)).foregroundStyle(S2Ink.ink)
            .background(S2PaneGround(radius: 26))   // Soft 2: the window's face on its ledge, on the desk
            .padding(20)
        }
        .background { S2Ink.paper.ignoresSafeArea() }
        .frame(width: 620, height: 760)
        .onAppear { keys?.step = { current }; keys?.press = { press() }; lastSeen = seen(); if kept == nil { kept = fields }; if let n = previewStep { picked = n }; refreshVoiceModels() }
        .onReceive(timer) { _ in
            // asks again every 2 s, but draws again only when an answer changed (idle round: a tick every 2 s laid
            // the whole window out with nothing new to show)
            let now = seen()
            if now != lastSeen { lastSeen = now; tick += 1 }
            if voiceDownloading || voiceModels.isEmpty { refreshVoiceModels() }
        }
    }

    /// The main button: the next step (a changed profile is saved first, as Save does), Done on the last one.
    private func press() {
        switch WelcomeRules.press(step: current, edited: kept.map { $0 != fields } ?? false, name: name) {
        case .go(let n): picked = n
        case .saveThenGo(let n): if saveProfile() { picked = n }
        case .needsName: saved = "Add your name to save this."
        case .finish: done()
        }
    }

    private func saveProfile() -> Bool {
        let langs = languages.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        let ok = Welcome.saveUser(name: name, languages: langs, email: email, about: about)
        saved = ok ? "Saved" : "Could not save. Check that data/ can be written."
        if ok { nameDone = true; kept = fields }
        return ok
    }

    private func refreshVoiceModels() {
        guard !preview else { return }
        Engine.shared.get("/voice/models") { j in
            guard let list = j?["models"] as? [[String: Any]] else { return }
            let rows = list.compactMap { m -> VoiceModelRow? in
                guard let id = m["id"] as? String, let name = m["name"] as? String else { return nil }
                let dl = m["download"] as? [String: Any] ?? [:]
                return VoiceModelRow(
                    id: id, name: name, diskGB: m["disk_gb"] as? Double ?? 0,
                    downloaded: m["downloaded"] as? Bool ?? false,
                    state: dl["state"] as? String ?? "none",
                    pct: dl["pct"] as? Int ?? 0
                )
            }
            DispatchQueue.main.async { if self.voiceModels != rows { self.voiceModels = rows } }
        }
    }

    private func startVoiceDownload(_ id: String) {
        Engine.shared.post("/voice/models/download", ["id": id], timeout: 10) { _ in
            DispatchQueue.main.async { self.refreshVoiceModels() }
        }
    }

    private func cancelVoiceDownload(_ id: String) {
        Engine.shared.post("/voice/models/cancel", ["id": id], timeout: 5) { _ in
            DispatchQueue.main.async { self.refreshVoiceModels() }
        }
    }

    /// What the 2 s tick looks at: the permissions, the engine and the connected model, as one string.
    private func seen() -> String {
        let p = Welcome.permissions(Drafter.shared.settings).map { "\($0.id)\($0.ok)" }.joined(separator: ",")
        return p + "|\(Engine.shared.ready)|\(Engine.shared.info)|\(Drafter.shared.settings.connect.connected)"
    }

    private var ready: some View {
        Label("Ready", systemImage: "checkmark.circle.fill").foregroundStyle(S2Ink.ok)
    }

    private func openButton(_ p: PermissionItem) -> some View {
        Button(p.actionLabel) { if let u = URL(string: p.settingsURL) { NSWorkspace.shared.open(u) } }
    }

    private func step<C: View>(_ n: Int, _ title: String, done: Bool, optional: Bool = false, @ViewBuilder _ content: () -> C) -> some View {
        let on = n == current
        return HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle().fill(on ? S2Ink.solid : done ? S2Ink.ok : S2Ink.well).frame(width: 24, height: 24)
                if done && !on { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(S2Ink.onSolid) }
                else { Text("\(n)").font(JournalType.num).foregroundStyle(on ? S2Ink.onSolid : S2Ink.g1) }
            }.accessibilityLabel(done ? "Step \(n), done" : on ? "Step \(n), current" : "Step \(n)")
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(title).font(on ? JournalType.title14b : JournalType.title13).foregroundStyle(on ? S2Ink.ink : S2Ink.g1)
                    if optional { Text("optional").font(NativeFont.text(11)).foregroundStyle(S2Ink.g2) }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 24)
                .contentShape(Rectangle())
                .onTapGesture { if !on { picked = n } }
                .accessibilityAddTraits(on ? [] : .isButton)
                if on { content().foregroundStyle(S2Ink.ink).fixedSize(horizontal: false, vertical: true).transition(.opacity) }
            }
        }
        .padding(.horizontal, on ? 16 : 6).padding(.vertical, on ? 14 : 4)
        .background {
            // the step you are on: lifted on the selection tint with its ledge (board .s2p-step-now), never an outline
            if on {
                let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                ZStack { shape.fill(S2Ink.selS).offset(y: 4); shape.fill(S2Ink.selT) }
            }
        }
        .opacity(done && !on ? 0.55 : 1)
        .animation(.easeOut(duration: Native.motion("fold")), value: on)
    }
}

/// Welcome's Soft 2 numbers (board S2Welcome).
enum WelcomeLook {
    /// The character saying hi: the full version, moving (Welcome is where it may).
    static let character: CGFloat = 96
}

/// The main button at the foot, Next or Done (app/WelcomeRules.swift): main's one-key pill (`HudPill`'s go end: the word and its key cap, 24 high) at main's size, on the
/// Soft 2 main face (`--main`, words and cap on `--on-main`). The window sends ↵ here (WelcomeWindow).
struct WelcomeDone: View {
    let word: String
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        Button(action: action) {
            HStack(spacing: 6) {
                Text(word).font(.system(size: 12, weight: .bold, design: .rounded))
                Text("↵").font(.system(size: 11, weight: .bold, design: .rounded))
                    .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                    .background(RoundedRectangle(cornerRadius: Panel.key, style: .continuous).fill(p[.mainKc]))
                    .foregroundStyle(p[.kcOnFg]).accessibilityLabel("key ↵")
            }
            .foregroundStyle(p[.onMain]).padding(.leading, 10).padding(.trailing, 6).frame(height: 24)
            .background {
                Capsule().fill(p[.mainLedge]).offset(y: 2)
                Capsule().fill(p[.main])
            }
        }
        .buttonStyle(.plain)
    }
}
