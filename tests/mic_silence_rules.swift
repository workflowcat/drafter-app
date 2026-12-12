// swiftc -parse-as-library app/MicSilenceRules.swift tests/mic_silence_rules.swift -o app/build/mic-silence-test && app/build/mic-silence-test
import Foundation

@main struct MicSilenceTest {
    static func main() {
        var failed = 0
        func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("FAIL:", what) } }
        typealias R = MicSilenceRules
        check(R.verdict(peak: 0.2, delivered: 24000) == .sound, "speech: sound")
        check(R.verdict(peak: 0, delivered: 24000) == .quiet, "samples arrive, all zeros: a quiet room, not a dead microphone")
        check(R.verdict(peak: 0.0019, delivered: 1) == .quiet, "just under the line with samples: quiet")
        check(R.verdict(peak: 0, delivered: 0) == .dead, "no sample at all: dead")
        check(R.verdict(peak: 0.002, delivered: 0) == .sound, "the pre-roll held sound: sound")
        check(R.quietAt > R.lookAt, "the quiet line comes later than the dead one")
        check(R.endFlash(peak: 0, delivered: 0, segmentsSent: 0) == "No mic signal", "ended with no samples")
        check(R.endFlash(peak: 0, delivered: 9000, segmentsSent: 0) == "Heard nothing", "ended quiet")
        check(R.endFlash(peak: 0.3, delivered: 9000, segmentsSent: 0) == nil, "ended after sound: nothing to say")
        check(R.endFlash(peak: 0, delivered: 0, segmentsSent: 2) == nil, "segments went in: nothing to say")
        if failed == 0 { print("mic silence rules: all checks passed") } else { print("\(failed) failed"); exit(1) }
    }
}
