// PREVIEW_ONLY=idle: what a surface costs while nothing happens (idle round, 7 December 2026: the sidebar's character
// ran a display-rate timer for as long as the main window lived and laid the whole window out on every tick, 25-50% CPU
// with nothing going on). Opens each surface in a window off every screen with made-up content, lets the run loop run
// for a few seconds and counts what it did: the hosting view's layout passes for a SwiftUI window, draws for an AppKit
// view. Fails when an idle surface does more than a handful. Counting starts after a short settle, so a page switch's
// own passes are not counted; a page whose switch animates for longer than the settle shows up here (the sidebar
// pill's spring did: about 20,000 passes in a second). Never reads data/; prints numbers only.
import AppKit
import SwiftUI

/// A hosting view that counts its layout passes (each one is SwiftUI updating and laying out the window).
final class CountingHost<C: View>: NSHostingView<C> {
    var layouts = 0
    override func layout() { layouts += 1; super.layout() }
}

enum IdleCheck {
    /// Layout passes or draws allowed in the counted seconds: a stray one after settling, never a steady tick.
    static let limit = 5
    static let seconds = 3.0

    static func run(dark: Bool) throws {
        let scheme: ColorScheme = dark ? .dark : .light
        var counts: [(String, Int)] = []
        func idle(_ settle: () -> Void, _ count: () -> Int, reset: () -> Void) -> Int {
            settle(); RunLoop.current.run(until: Date().addingTimeInterval(0.8))
            reset()
            RunLoop.current.run(until: Date().addingTimeInterval(seconds))
            return count()
        }
        func window(_ view: NSView, _ size: NSSize) -> NSWindow {
            let w = PreviewKeyWindow(contentRect: NSRect(x: -9000, y: -9000, width: size.width, height: size.height), styleMask: [.borderless], backing: .buffered, defer: false)
            w.contentView = view; view.frame = NSRect(origin: .zero, size: size)
            w.orderFrontRegardless()
            return w
        }

        // the main window, on each page, with made-up rows
        let model = WindowModel(); model.preview = true
        let now = TapeBuild.cal.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: 12))!.timeIntervalSince1970
        model.now = now
        UIShots.sampleTape(model, now: now, days: 20, perDay: 12)
        model.rebuildTape()
        let until = Date().addingTimeInterval(30)
        while Date() < until && (model.rows.isEmpty || model.lines.isEmpty) { RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }
        let host = CountingHost(rootView: WindowView(titlebar: true).environmentObject(model).environment(\.colorScheme, scheme))
        let w = window(host, NSSize(width: 1280, height: 860)); model.width = 1280
        let pages: [(String, WindowModel.Page)] = [("Journal", .tape), ("Names", .names), ("Links", .links), ("Screen", .screen),
                                                    ("Words", .dictionary), ("Snippets", .shortcuts), ("Settings", .settings), ("Help", .help)]
        for (name, page) in pages {
            counts.append(("main window, \(name): layout passes", idle({ model.page = page }, { host.layouts }, reset: { host.layouts = 0 })))
        }
        model.page = .tape
        w.orderOut(nil); w.contentView = nil

        // the recording window, paused
        let m = RecordLive.shared
        m.preview = true; m.active = true; m.call = true; m.seconds = 754; m.title = "Made-up call"
        m.outline = ["A made-up point"]; m.words = "Made-up words of a call."; m.me = 0; m.them = 0
        m.paused = true; m.pinned = false; m.stopArmed = false; m.warning = nil
        let rhost = CountingHost(rootView: RecordView(m: m).environment(\.colorScheme, scheme))
        let rw = window(rhost, RecordWindow.size)
        var lid0 = 0, meter0 = 0
        counts.append(("recording window, paused: layout passes", idle({}, { rhost.layouts }, reset: {
            rhost.layouts = 0; lid0 = RecordLidView.draws; meter0 = MeterBarView.draws
        })))
        counts.append(("recording window, paused: lid and meter draws", RecordLidView.draws - lid0 + MeterBarView.draws - meter0))
        rw.orderOut(nil); rw.contentView = nil

        // the record notch, paused: the recording's once-a-second update keeps coming, the time stands still
        let notch = RecordNotch.shared.view
        let nw = window(notch, NSSize(width: 320, height: 40))
        var ticks: Timer?
        let n = idle({ RecordNotch.shared.update() }, { NotchView.draws }, reset: {
            NotchView.draws = 0
            ticks = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in RecordNotch.shared.update() }
        })
        ticks?.invalidate()
        counts.append(("record notch, paused (updated each second): draws", n))
        nw.orderOut(nil); nw.contentView = nil
        m.active = false; m.paused = false

        // a moving character (Welcome, empty states) in a window that is not key or not on screen: its clock waits
        let chost = CountingHost(rootView: S2Character(state: .idle, size: 48, reduceMotion: false).environment(\.colorScheme, scheme))
        let cw = NSWindow(contentRect: NSRect(x: -9000, y: -9000, width: 80, height: 80), styleMask: [.borderless], backing: .buffered, defer: false)
        cw.contentView = chost; cw.orderFrontRegardless()
        counts.append(("moving character, window not key or not shown: layout passes", idle({}, { chost.layouts }, reset: { chost.layouts = 0 })))
        cw.orderOut(nil); cw.contentView = nil

        // the voice strip when nobody speaks: closed, so nothing may draw
        let s0 = ComposerView.draws
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
        counts.append(("voice strip, not speaking: draws", ComposerView.draws - s0))

        // the voice strip for real (a panel off every screen, not a preview): a note into silence, where the edge is flat
        // and only the time may turn once a second; then a take's end, its receipt and its close (the fade up into the
        // housing): afterwards nothing may draw and nothing may keep running
        let comp = ComposerStrip.shared
        comp.offscreen = NSRect(x: -9000, y: -9000, width: 1512, height: 982); comp.previewNotch = 185; comp.previewBar = 38
        var audio: Timer?
        comp.listening()
        counts.append(("voice strip, speaking into silence: draws", idle({}, { ComposerView.draws }, reset: {
            ComposerView.draws = 0
            audio = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { _ in comp.level(0.0004) }   // the audio's rate
        })))
        audio?.invalidate()
        var loud = 0
        audio = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { _ in loud += 1; comp.level(Float(0.05 + 0.4 * abs(sin(Double(loud) * 0.05)))) }
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        audio?.invalidate()
        comp.finishing(insert: true); RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        comp.inserted(); RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        let before = comp.panelFrame
        comp.hide(after: 0); RunLoop.current.run(until: Date().addingTimeInterval(0.07))
        let mid = (comp.panelAlpha, comp.panelFrame)
        print(String(format: "idle (%@): voice strip close, halfway: alpha %.2f, risen %.1f pt", dark ? "dark" : "light", mid.0, mid.1.minY - before.minY))
        counts.append(("voice strip, after a take closed: draws", idle({}, { ComposerView.draws }, reset: { ComposerView.draws = 0 })))
        counts.append(("voice strip, after a take closed: still running (fade, settle, panel)", comp.busy ? limit + 1 : 0))
        comp.offscreen = nil

        let tag = dark ? "dark" : "light"
        for (what, k) in counts { print(String(format: "idle (%@): %@ in %.0f s: %d%@", tag, what, seconds, k, k > limit ? "  TOO MANY" : "")) }
        let bad = counts.filter { $0.1 > limit }
        if !bad.isEmpty {
            throw NSError(domain: "Preview", code: 9, userInfo: [NSLocalizedDescriptionKey: "idle surfaces keep working: " + bad.map { "\($0.0) \($0.1)" }.joined(separator: ", ")])
        }
    }
}
