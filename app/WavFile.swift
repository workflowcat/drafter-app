// The sound file a recording or a dictation is written to: 16 kHz mono Int16 WAV, its 44-byte header first, so closing
// it needs no second copy (a copy needs the recording's whole size again, 12 December 2026: on a full disk that copy
// failed and the only original was deleted after it). Every write is checked: one that fails leaves the file at its last
// whole sample and throws. Foundation only. Tests: tests/disk_rules.swift, tests/test_call_tape.py.
import Foundation

final class WavFile {
    typealias Put = (FileHandle, Data) throws -> Void
    static let headerSize = 44
    private let h: FileHandle
    private let put: Put
    private(set) var bytes = 0          // sound on the disk, without the header
    var seconds: Double { Double(bytes) / 32000 }

    /// nil when the file cannot be made or has no room even for its header. `expect`: the sound's length when it is known
    /// before the write (a dictation), so the header is right even when the finish cannot run; finish corrects it after
    /// a partial write (review, 14 December 2026).
    init?(_ url: URL, expect: Int = 0, put: @escaping Put = { try $0.write(contentsOf: $1) }) {
        guard FileManager.default.createFile(atPath: url.path, contents: nil), let f = try? FileHandle(forUpdating: url) else { return nil }
        h = f; self.put = put
        do { try put(f, WavFile.header(bytes: expect)) } catch { try? f.close(); try? FileManager.default.removeItem(at: url); return nil }
    }

    func add(_ d: Data) throws {
        do { try put(h, d); bytes += d.count }
        catch {
            // part of it may be there: kept, to the last whole sample
            if let end = try? h.seekToEnd() {
                bytes = max(0, Int(end) - WavFile.headerSize) & ~1
                try? h.truncate(atOffset: UInt64(WavFile.headerSize + bytes))
            }
            throw error
        }
    }

    func close() { try? h.synchronize(); try? h.close() }

    static func pcm(_ s: [Float]) -> Data {
        var a = s.map { Int16(max(-1, min(1, $0)) * 32767).littleEndian }
        return Data(bytes: &a, count: a.count * 2)
    }

    static func header(bytes: Int) -> Data {
        let n = UInt32(clamping: bytes)
        var d = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(Data("RIFF".utf8)); u32(n > UInt32.max - 36 ? UInt32.max : 36 + n); d.append(Data("WAVEfmt ".utf8))
        u32(16); u16(1); u16(1); u32(16000); u32(32000); u16(2); u16(16)
        d.append(Data("data".utf8)); u32(n)
        return d
    }

    /// Does the file start with a WAV header? (A recording left by an older Drafter is bare samples.)
    static func isWav(_ url: URL) -> Bool {
        guard let f = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? f.close() }
        guard let d = try? f.read(upToCount: headerSize), d.count == headerSize else { return false }
        return d.prefix(4) == Data("RIFF".utf8) && d[8..<12] == Data("WAVE".utf8)
    }

    /// The real length into the header, from the file's own size (a crash leaves the header at 0). In place.
    static func finish(_ url: URL) -> Bool {
        guard let f = try? FileHandle(forUpdating: url) else { return false }
        defer { try? f.close() }
        do {
            let size = Int(try f.seekToEnd())
            guard size >= headerSize else { return false }
            let sound = (size - headerSize) & ~1
            if headerSize + sound != size { try f.truncate(atOffset: UInt64(headerSize + sound)) }
            try f.seek(toOffset: 0); try f.write(contentsOf: header(bytes: sound)); try f.synchronize()
            return true
        } catch { return false }
    }

    /// Any sample over `level` (an other side that stayed silent is not kept).
    /// nil: the file could not be read, so nobody knows (never taken for silence: the caller keeps it).
    static func loud(_ url: URL, skip: Int, level: Int32 = 300) -> Bool? {
        guard let d = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        guard d.count > skip else { return false }
        return d.withUnsafeBytes { UnsafeRawBufferPointer(rebasing: $0[skip...]).bindMemory(to: Int16.self).contains { abs(Int32($0)) > level } }
    }

    /// Bytes free where `url` is written, or nil when that cannot be read.
    static func free(at url: URL) -> Int64? {
        var s = statfs()
        return statfs(url.path, &s) == 0 ? Int64(clamping: UInt64(s.f_bavail) * UInt64(s.f_bsize)) : nil
    }
}
