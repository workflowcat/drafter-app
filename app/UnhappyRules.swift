// The unhappy states (hand-over step 18, board S2Unhappy): which of the app's short messages say that something did not
// work, which say there is nothing, and how the character stands for each. Pure: the words stay where they are said,
// this only reads them. Test: tests/unhappy_rules.swift.
import Foundation

enum UnhappyRules {
    /// wrong: it did not work (the character went wrong). nothing: there is nothing to show or act on (it looks
    /// around). fine: everything else (a tick, or no mark).
    enum Tone: Equatable { case wrong, nothing, fine }

    private static let wrong = [
        "could not", "cannot", "disk full", "disk almost full", "not saved", "shot.png is gone", "is not ready yet", "finish the voice take first", "not recorded", "not copied", "not loaded", "no mic signal", "no microphone", "no speech found",
        "timed out", "no final transcript", "needs screen recording", "access is off", "no calendar access", "no text field",
        "немає поля для тексту", "is not on this mac", "did not come up", "did not start", "picture is gone", "no audio",
        "has changed", "selection changed", "text changed", "field changed", "changed elsewhere", "is off while",
        "no longer available", "not answering", "gave no answer", "not audio or video", "no claude cli", "voice stopped", "secure input or", "takes no picture",
    ]
    private static let nothing = ["no ", "nothing ", "heard nothing", "only a text has parts"]

    /// Reads a message's own words only: what stands after ": " or inside quotes can be the user's text or the system's.
    static func tone(_ message: String) -> Tone {
        var head = message
        if let r = head.range(of: ": ") { head = String(head[..<r.lowerBound]) }
        if let q = head.firstIndex(where: { "“«\"".contains($0) }) { head = String(head[..<q]) }
        guard head.count <= 120 else { return .fine }   // a long text shown in the notch is never a receipt
        let t = head.lowercased()
        if wrong.contains(where: t.contains) { return .wrong }
        if nothing.contains(where: t.hasPrefix) { return .nothing }
        return .fine
    }

    /// The still moment each state is drawn at, in seconds of its own loop: idle looks to the side, went wrong leans
    /// with its drop out, asleep breathes its "z z". One drawing, no clock.
    static func moment(_ s: S2CharState) -> Double {
        switch s {
        case .idle: return 1.2
        case .wrong: return 0.9
        case .asleep: return 1.2
        default: return 0
        }
    }

    /// The character's sizes (the board's): a first empty page 64, nothing found 48, an error beside its words 24.
    static let pageSize: Double = 64, foundSize: Double = 48, markSize: Double = 24
}
