// The last deck put, in again (insert reliability, 6 December 2026): Right Option twice (or `againKey`) puts the newer
// of the last voice take and the last deck put in at the caret (InsertOutcomeRules.again; Quick.voiceAgain is the one
// door). The deck is held in memory only, for InsertOutcomeRules.shotKept s, and goes in by the same rules as ↵ on the
// deck: by the kind of the app in front, a short wait for a field, never under secure input, into a password field
// or a skipped app (there: the clipboard, and the strip says so). No Return anywhere.
import AppKit
import Carbon

enum ShotAgain {
    private struct Last { let pack: ShotPack; let pngs: [Data]; let urls: [URL]; let path: String; let md: String; let at: Double }
    private static var last: Last?
    /// An "again" put is waiting for a field or pasting (the deck's ↵ waits for it, and it for the deck).
    private(set) static var busy = false

    /// ↵ on the deck (Insert all): this deck is the one "again" puts in, whether it landed or not.
    static func remember(pack: ShotPack, pngs: [Data], urls: [URL], path: String, md: String) {
        let at = Date().timeIntervalSince1970
        last = Last(pack: pack, pngs: pngs, urls: urls, path: path, md: md, at: at)
        // the pictures are not held past their time
        DispatchQueue.main.asyncAfter(deadline: .now() + InsertOutcomeRules.shotKept + 1) { if last?.at == at { last = nil } }
    }
    /// When the deck that can go in again was put (nil: none, or too old).
    static var at: Double? {
        guard let l = last, InsertOutcomeRules.shotFresh(at: l.at, now: Date().timeIntervalSince1970) else { return nil }
        return l.at
    }

    /// `from`: the app in front at the key press (read before anything else ran).
    static func put(from: NSRunningApplication? = nil) {
        guard let l = last, at != nil else { Pill.shared.flash("No screenshot put yet"); log("shot again: none"); return }
        guard !busy, !ShotSend.inFlight, !CaptureNote.shared.inserting else { Pill.shared.flash("Still inserting…"); log("shot again: an insert is running, press ignored"); return }
        busy = true
        let t0 = Date()
        var said = false
        // the app in front at the press is the target for the whole wait: one that takes the front later never gets it
        let target = from ?? Capture.keyApp(), bundle = target?.bundleIdentifier ?? ""
        func look() {
            let way = ShotPack.fieldWay(bundle: bundle, ai: Keys.aiApps)
            let why = way == .terminal ? (Capture.terminalTarget(target) ? nil : "terminal not in front") : Capture.targetWhyNot(target)
            let put = l.pack.fieldPut(way, path: l.path, md: l.md)
            let steps = DeckRules.steps(captions: l.pack.captions, agent: way == .agent, pictures: put.picture,
                                        agentText: way == .other ? "" : (put.text ?? ""))
            let clip = { put.picture ? ShotSend.clipboard(l.pngs, urls: l.urls, text: put.text ?? "") : History.copy(put.text ?? "") }
            let el = Date().timeIntervalSince(t0), waited = Int(el * 1000)
            let fail = { (detail: String, cause: InsertOutcomeRules.Cause, pasted: Int) in
                busy = false
                clip()
                Pill.shared.flash(cause == .secureInput ? "Secure input or a password field · the screenshot is on the clipboard"
                                  : cause == .noField ? "No text field · the screenshot is on the clipboard, ⌘V to paste"
                                  : "The screenshot is on the clipboard · ⌘V to paste")
                log(InsertOutcomeRules.line(who: "shot again", cause: cause, to: bundle, front: Capture.keyApp()?.bundleIdentifier,
                                            step: pasted, steps: steps.count, waitedMs: waited, detail: detail))
            }
            switch InsertOutcomeRules.next(why: why, secure: IsSecureEventInputEnabled(), never: InsertRules.neverInto(bundle), elapsed: el) {
            case .again:
                if !said { said = true; Pill.shared.show("Waiting for a text field…", seconds: InsertOutcomeRules.waitFor + 0.5) }
                DispatchQueue.main.asyncAfter(deadline: .now() + InsertOutcomeRules.waitStep) { look() }
            case .giveUp(let c): fail(why ?? "", c, 0)
            case .go:
                if said { Pill.shared.hide() }
                let before = PutBack.before(target)
                var keySoon: Int32?
                ShotSend.paste(steps: steps, pngs: l.pngs, urls: l.urls, pasted: {
                    DispatchQueue.main.asyncAfter(deadline: .now() + InsertOutcomeRules.soon) { keySoon = Capture.keyPid() }
                }, stopped: { n, secure in
                    fail("stopped before paste \(n + 1)", InsertOutcomeRules.stopped(secure: secure), n)
                }) {
                    PutBack.check(target, windowsBefore: before, who: "shot again", after: 0,
                                  field: way == .terminal ? { Capture.terminalTarget(target) } : nil, keySoon: { keySoon }, steps: steps.count,
                                  clip: clip, failed: { busy = false }, ok: {
                        busy = false
                        log("shot again: put in (\(way)) to \(bundle.isEmpty ? "?" : bundle), \(l.pngs.count) pictures, \(put.text?.count ?? 0) chars, waited \(waited) ms")
                    })
                }
            }
        }
        look()
    }
}
