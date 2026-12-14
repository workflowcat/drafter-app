// A full or nearly full disk while Drafter records (12 December 2026): when the strip says so and in which words. A
// recording never loses sound without a word. Numbers in, words out; the writer is app/WavFile.swift. Pure.
// Test: tests/disk_rules.swift.
import Foundation

enum DiskRules {
    /// Bytes a second: 16 kHz mono Int16 for each side, the call's screen video at its average bit rate.
    static let side: Int64 = 32_000, video: Int64 = 62_500
    static func rate(call: Bool, video v: Bool = false) -> Int64 { side * (call ? 2 : 1) + (v ? video : 0) }

    /// Said under an hour of sound plus `margin` (screenshots, the transcript, other apps); a recording stops
    /// while the last `kept` bytes are still free: a disk filled to the end refuses even the 44 bytes that finish the
    /// file (tried on a small image, 12 December 2026), and the transcript and the note need room too.
    static let margin: Int64 = 200_000_000, kept: Int64 = 4_000_000
    static func full(free: Int64?) -> Bool { free.map { $0 < kept } ?? false }
    static let every: Double = 30   // seconds between two looks at the free space

    /// Minutes of sound that still fit, at most 60, or nil while there is room (or the free space is not known).
    static func minutes(free: Int64?, rate: Int64) -> Int? {
        guard let free, rate > 0, free < rate * 3600 + margin else { return nil }
        return min(60, Int(max(0, free - kept) / rate / 60))
    }

    static func low(_ minutes: Int) -> String {
        switch minutes {
        case 55...: return "Disk almost full: about an hour left"
        case 2...: return "Disk almost full: about \(minutes) minutes left"
        case 1: return "Disk almost full: about a minute left"
        default: return "Disk almost full: less than a minute left"
        }
    }

    /// The strip has one line: a side that is not heard goes first, until the disk has ten minutes or less.
    static func line(side: String?, minutes: Int?) -> String? {
        guard let minutes else { return side }
        return side == nil || minutes <= 10 ? low(minutes) : side
    }

    /// A write did not go through: the recording ends here, what is on the disk is kept. `clock`: the time of day.
    static func stopped(full: Bool, clock: String) -> String {
        (full ? "Disk full." : "Could not write to the disk.") + " Saved up to \(clock)."
    }
    static func cannotStart(full: Bool) -> String {
        full ? "Disk full. The recording could not start." : "The recording could not start: its folder cannot be written"
    }
    static let unread = "Disk full. The sound is kept, its text could not be saved. Free some space, then press Read again in Recordings."
    static let unfinished = "Disk full. The sound is kept. Free some space and reopen Drafter to read it."

    /// A dictation whose sound (or journal row) did not fit. The words still go where the user speaks them.
    static func dictation(kept secs: Double, row: Bool) -> String {
        if !row { return "Disk full. This dictation was not saved in the journal." }
        return secs < 1 ? "Disk full. This dictation's sound was not saved." : "Disk full. Saved the first \(Int(secs)) s of this dictation's sound."
    }
    /// The user's own words that did not get to the disk. `waiting`: they stay where he typed them and the next change
    /// tries again; otherwise they go on the clipboard. `they`: the words are plural ("Your notes").
    static func notSaved(_ what: String, full: Bool, waiting: Bool, they: Bool = false) -> String {
        (full ? "Disk full. " : "") + what + " could not be saved: " + (waiting ? (they ? "they stay here." : "it stays here.") : (they ? "they are on the clipboard." : "it is on the clipboard."))
    }

    /// A dictation is short, so a nearly full disk is said at most once an hour, not at every press.
    static func sayAgain(since: Double) -> Bool { since >= 3600 }

    /// The error of a write that found no room (Cocoa's or POSIX's own), not some other trouble with the disk.
    static func isFull(_ e: Error) -> Bool {
        let n = e as NSError
        if n.domain == NSPOSIXErrorDomain { return n.code == Int(ENOSPC) || n.code == Int(EDQUOT) }
        if n.domain == NSCocoaErrorDomain, n.code == NSFileWriteOutOfSpaceError { return true }
        return (n.userInfo[NSUnderlyingErrorKey] as? Error).map(isFull) ?? false
    }
}
