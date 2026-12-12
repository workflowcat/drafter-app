// A dictation with no sound: is the microphone dead, or has nobody spoken yet? A quiet room, and macOS's own noise gate
// (exact zeros until someone speaks), both deliver samples. Only a microphone that gave no sample at all is called dead;
// a quiet room gets a softer line, later. Pure. Test: tests/mic_silence_rules.swift.
import Foundation

enum MicSilenceRules {
    static let quietPeak: Float = 0.002
    static let lookAt = 1.5      // seconds after the press: a dead microphone is said now
    static let quietAt = 4.0     // a quiet room only now
    static let deadLine = "No microphone signal", quietLine = "Can't hear you yet"

    enum Verdict: Equatable { case sound, quiet, dead }
    /// `delivered`: samples the microphone gave since the press (the pre-roll is not counted).
    static func verdict(peak: Float, delivered: Int) -> Verdict {
        if peak >= quietPeak { return .sound }
        return delivered == 0 ? .dead : .quiet
    }

    /// The strip's last word for a take that ends with nothing to put in. Nil: nothing to say.
    static func endFlash(peak: Float, delivered: Int, segmentsSent: Int) -> String? {
        guard segmentsSent == 0 else { return nil }
        switch verdict(peak: peak, delivered: delivered) {
        case .sound: return nil
        case .dead: return "No mic signal"
        case .quiet: return "Heard nothing"
        }
    }
}
