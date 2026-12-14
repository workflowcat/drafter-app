// swiftc -parse-as-library app/DiskRules.swift app/WavFile.swift tests/disk_rules.swift -o app/build/disk-rules-test && app/build/disk-rules-test
// A nearly full disk's words, and the sound file when a write fails part of the way. Made-up sizes and an injected
// failure: the real disk is never filled.
import Foundation

@main struct DiskChecks {
    static func main() throws {
        var bad = 0
        func check(_ ok: Bool, _ what: String) { if !ok { bad += 1; print("FAIL " + what) } }
        let note = DiskRules.rate(call: false), call = DiskRules.rate(call: true)
        check(note == 32_000 && call == 64_000 && DiskRules.rate(call: true, video: true) == 126_500, "bytes a second")
        check(DiskRules.minutes(free: 5_000_000_000, rate: call) == nil, "room: nothing said")
        check(DiskRules.minutes(free: nil, rate: call) == nil, "free space not known: nothing said")
        let edge = call * 3600 + DiskRules.margin
        check(DiskRules.minutes(free: edge, rate: call) == nil && DiskRules.minutes(free: edge - 1, rate: call) == 60, "an hour and the margin is the edge")
        check(DiskRules.minutes(free: 50_080_000, rate: call) == 12, "12 minutes of a call")
        check(DiskRules.minutes(free: 50_080_000, rate: note) == 24, "the same room is twice as long for a note")
        check(DiskRules.minutes(free: 1_000, rate: call) == 0, "never under zero")
        check(DiskRules.full(free: 3_999_999) && !DiskRules.full(free: 4_000_000) && !DiskRules.full(free: nil), "full while a little is left")
        check(DiskRules.low(12) == "Disk almost full: about 12 minutes left", "the words")
        check(DiskRules.low(60).hasSuffix("about an hour left") && DiskRules.low(1).hasSuffix("about a minute left") && DiskRules.low(0).hasSuffix("less than a minute left"), "its ends")
        check(DiskRules.line(side: nil, minutes: nil) == nil && DiskRules.line(side: "quiet", minutes: nil) == "quiet", "no disk line")
        check(DiskRules.line(side: "quiet", minutes: 30) == "quiet" && DiskRules.line(side: "quiet", minutes: 10) == DiskRules.low(10)
              && DiskRules.line(side: nil, minutes: 30) == DiskRules.low(30), "one line: the side first, the disk from ten minutes")
        check(DiskRules.stopped(full: true, clock: "14:32") == "Disk full. Saved up to 14:32.", "the end")
        check(DiskRules.stopped(full: false, clock: "14:32") == "Could not write to the disk. Saved up to 14:32.", "another disk error is not called full")
        let full = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        check(DiskRules.isFull(full) && DiskRules.isFull(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteOutOfSpaceError)), "a full disk's errors")
        check(DiskRules.isFull(NSError(domain: "x", code: 1, userInfo: [NSUnderlyingErrorKey: full])), "under another error")
        check(!DiskRules.isFull(NSError(domain: NSPOSIXErrorDomain, code: Int(EIO))), "a broken disk is not a full one")
        check(DiskRules.dictation(kept: 0, row: true).hasSuffix("was not saved.") && DiskRules.dictation(kept: 12.4, row: true).contains("first 12 s"), "a dictation")
        check(DiskRules.notSaved("Your notes", full: true, waiting: true, they: true) == "Disk full. Your notes could not be saved: they stay here.", "notes waiting")
        check(DiskRules.notSaved("Your edit", full: false, waiting: false) == "Your edit could not be saved: it is on the clipboard.", "an edit on the clipboard")
        check(DiskRules.isFull(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteOutOfSpaceError)) && !DiskRules.notSaved("x", full: false, waiting: true).hasPrefix("Disk"), "only a full disk is called full")
        check(DiskRules.sayAgain(since: 3600) && !DiskRules.sayAgain(since: 3599), "once an hour")

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("disk-rules-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        func size(_ u: URL) -> Int { (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int) ?? -1 }
        // the third chunk finds no room after 101 bytes of it: the file ends on a whole sample, with a right header
        var room = 44 + 6400 + 101
        let filling: WavFile.Put = { h, d in
            let n = min(room, d.count); room -= n
            try h.write(contentsOf: d.prefix(n))
            if n < d.count { throw full }
        }
        let u = dir.appendingPathComponent("a.pcm"), chunk = WavFile.pcm([Float](repeating: 0.25, count: 1600))
        let f = WavFile(u, put: filling)!
        try f.add(chunk); try f.add(chunk)
        var failed = false
        do { try f.add(chunk) } catch { failed = DiskRules.isFull(error) }
        check(failed && f.bytes == 6500 && size(u) == 44 + 6500, "a failed write keeps what got in, to the last whole sample (\(f.bytes), \(size(u)))")
        f.close()
        check(WavFile.isWav(u) && WavFile.finish(u), "finished in place")
        let d = try Data(contentsOf: u)
        check(d.prefix(44) == WavFile.header(bytes: 6500) && d.count == 6544, "its header tells the real length")
        check(WavFile.loud(u, skip: 44) == true && WavFile.loud(u, skip: 44, level: 30000) == false, "loud reads the sound, not the header")
        check(WavFile.loud(dir.appendingPathComponent("none.pcm"), skip: 44) == nil, "a file that cannot be read is not called silent")
        room = 10
        check(WavFile(dir.appendingPathComponent("b.pcm"), put: filling) == nil && size(dir.appendingPathComponent("b.pcm")) == -1, "no room for a header: no file")
        // a dictation knows its length: the header is right before any finish; a partial write is corrected by finish
        let known = dir.appendingPathComponent("c.wav")
        let k = WavFile(known, expect: chunk.count)!
        try k.add(chunk); k.close()
        let kd = try Data(contentsOf: known)
        check(kd.prefix(44) == WavFile.header(bytes: chunk.count), "the known length is in the header without a finish")
        room = 44 + 1001
        let cut = dir.appendingPathComponent("d.wav")
        let c = WavFile(cut, expect: chunk.count, put: filling)!
        do { try c.add(chunk) } catch {}
        c.close()
        let fin = WavFile.finish(cut), cd = try Data(contentsOf: cut)
        check(fin && cd.prefix(44) == WavFile.header(bytes: 1000), "finish puts the real length after a partial write")
        check((WavFile.free(at: dir) ?? 0) > 0 && WavFile.free(at: dir.appendingPathComponent("none")) == nil, "free space")
        print(bad == 0 ? "disk rules ok" : "\(bad) failed"); exit(bad == 0 ? 0 : 1)
    }
}
