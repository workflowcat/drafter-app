// What one can do with a thing found in a text (detect round, 15 November 2026). `actions(for:)` is plain data: a
// name (an imperative verb, the app's word list), a suggested key for the reader, whether it is built. `run` does it
// through the system handlers: no calendar or contacts permission, no network. Add to Calendar (an .ics file) and Remind me
// were cut with Actions (owner, 7 December 2026, Soft 2 step 17); a date offers Copy ISO date. Nothing here logs a found value.
// Rules: app/DetectRules.swift. Tests: tests/detect_rules.swift. Notes: docs/rounds/2026-11-15-detect.md.
import AppKit

struct DetectAction: Equatable {
    let id: String       // stable id for the views and the tests
    let name: String     // imperative: "Open", "Copy link", "Add to Calendar"
    let key: String      // suggested key in the reader while the found thing has focus
    var built = true     // false: listed so the views can show it greyed; `run` does nothing
}

/// What an action needs beyond the found thing: the item's whole text (calendar notes, the sentence around a date),
/// the page title a clip carries, and the item's source link (where an issue reference opens).
struct DetectContext {
    var text = ""
    var title = ""
    var sourceLink: String? = nil
    var exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
}

enum DetectActions {
    // keys in the reader while a found thing has focus (letters are free there: E is Edit only on the item)
    static let open = "↵", copy = "C", copy2 = "⇧C", reveal = "F"   // K and R were Add to Calendar and Remind me: free

    static func actions(for f: Found, context: DetectContext = DetectContext()) -> [DetectAction] {
        if f.sensitive { return [DetectAction(id: "copy", name: "Copy", key: copy)] }
        switch f.kind {
        case .link:
            return [DetectAction(id: "open", name: "Open", key: open), DetectAction(id: "copy", name: "Copy link", key: copy),
                    DetectAction(id: "markdown", name: "Copy as Markdown", key: copy2)]
        case .email:
            return [DetectAction(id: "compose", name: "Write", key: open), DetectAction(id: "copy", name: "Copy address", key: copy)]
        case .phone:
            return [DetectAction(id: "call", name: "Call", key: open), DetectAction(id: "copy", name: "Copy number", key: copy)]
        case .date, .dateRange:
            return [DetectAction(id: "iso", name: "Copy ISO date", key: copy)]
        case .address:
            return [DetectAction(id: "maps", name: "Show on map", key: open), DetectAction(id: "copy", name: "Copy address", key: copy)]
        case .money:
            return [DetectAction(id: "number", name: "Copy amount", key: copy), DetectAction(id: "copy", name: "Copy with currency", key: copy2)]
        case .path:
            var a: [DetectAction] = []
            if !f.bare && context.exists(f.value) { a.append(DetectAction(id: "reveal", name: "Show in Finder", key: reveal)) }
            a.append(DetectAction(id: "copy", name: "Copy path", key: copy))
            return a
        case .command, .code:
            return [DetectAction(id: "copy", name: "Copy", key: copy)]
        case .issue:
            var a: [DetectAction] = []
            if refURL(f, source: context.sourceLink, text: context.text) != nil { a.append(DetectAction(id: "open", name: "Open", key: open)) }
            a.append(DetectAction(id: "copy", name: "Copy", key: copy))
            return a
        case .iban, .tracking, .ip, .version, .color:
            return [DetectAction(id: "copy", name: "Copy", key: copy)]
        case .oneTimeCode, .card:
            return [DetectAction(id: "copy", name: "Copy", key: copy)]
        }
    }

    /// The text an action puts on the clipboard (nil: the action does not copy).
    static func copyText(_ id: String, _ f: Found, context: DetectContext = DetectContext()) -> String? {
        switch id {
        case "copy":
            switch f.kind {
            case .money: return f.words.trimmingCharacters(in: .whitespaces)
            case .phone: return f.value
            case .path: return f.bare ? f.value : f.words
            default: return f.value
            }
        case "markdown": return ClipRules.markdown(f.value, title: context.title)
        case "iso": return f.value
        case "number": return f.amount.map(Detect.moneyText) ?? f.value
        default: return nil
        }
    }

    /// Where an issue reference opens: the host of the item's source link, or of a link of a known tracker in the
    /// same text. GitHub: owner/repo#N (or #N with a repo link); Jira: PROJ-N; Linear: TEAM-N. Else nil (copy only).
    static func refURL(_ f: Found, source: String?, text: String = "") -> URL? {
        var hosts: [URL] = []
        if let s = source, let u = URL(string: s), u.host != nil { hosts.append(u) }
        if !text.isEmpty {
            for x in Detect.scan(text, written: Date()) where x.kind == .link { if let u = URL(string: x.value) { hosts.append(u) } }
        }
        for u in hosts {
            guard let h = u.host?.lowercased() else { continue }
            let parts = u.path.split(separator: "/").map(String.init)
            if h == "github.com" {
                if f.value.contains("/"), let hashI = f.value.firstIndex(of: "#") {
                    return URL(string: "https://github.com/\(f.value[..<hashI])/issues/\(f.value[f.value.index(after: hashI)...])")
                }
                if f.value.hasPrefix("#"), parts.count >= 2 {
                    return URL(string: "https://github.com/\(parts[0])/\(parts[1])/issues/\(f.value.dropFirst())")
                }
            }
            if h.hasSuffix(".atlassian.net"), !f.value.contains("/"), !f.value.hasPrefix("#") {
                return URL(string: "https://\(h)/browse/\(f.value)")
            }
            if h == "linear.app", parts.count >= 1, !f.value.contains("/"), !f.value.hasPrefix("#") {
                return URL(string: "https://linear.app/\(parts[0])/issue/\(f.value)")
            }
        }
        return nil
    }

    // MARK: - running

    /// Runs an action. Returns false when it could not (not built, nothing to open). Never logs the value.
    @discardableResult
    static func run(_ a: DetectAction, on f: Found, context: DetectContext = DetectContext()) -> Bool {
        guard a.built else { return false }
        if let t = copyText(a.id, f, context: context) {
            let pb = NSPasteboard.general
            pb.clearContents()
            if f.sensitive { pb.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) }
            return pb.setString(t, forType: .string)
        }
        let ws = NSWorkspace.shared
        switch a.id {
        case "open":
            if f.kind == .issue { guard let u = refURL(f, source: context.sourceLink, text: context.text) else { return false }; return ws.open(u) }
            guard let u = URL(string: f.value) else { return false }
            return ws.open(u)
        case "compose":
            guard let u = URL(string: "mailto:" + (f.value.addingPercentEncoding(withAllowedCharacters: .urlUserAllowed) ?? f.value)) else { return false }
            return ws.open(u)
        case "call":
            guard let u = URL(string: "tel:" + f.value.filter { $0 == "+" || $0.isNumber }) else { return false }
            return ws.open(u)
        case "maps":
            var c = URLComponents(string: "maps://")!; c.queryItems = [URLQueryItem(name: "q", value: f.value)]
            guard let u = c.url else { return false }
            return ws.open(u)
        case "reveal":
            guard context.exists(f.value) else { return false }
            ws.activateFileViewerSelecting([URL(fileURLWithPath: f.value)])
            return true
        default:
            return false
        }
    }
}
