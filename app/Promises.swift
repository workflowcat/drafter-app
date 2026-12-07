import AppKit
import SwiftUI

/// Promises (2026-11-17, engine/promises.py): promises the user made while typing ("I'll send the deck tomorrow",
/// "завтра скину договір"). The window's Shortcuts page lists the open ones with Done and Drop.

/// The window's "Open promises" list (Shortcuts page): what · who or app · due, Done and Drop.
struct PromisesSection: View {
    var preview = false
    @State private var rows: [[String: Any]] = []
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !rows.isEmpty {
                S2PagePane {   // Soft 2 (step 15): restyled only; on the cuts list (a to-do surface), its logic kept
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            S2PageLabel(title: "Open Promises", count: rows.count)
                            Spacer()
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(rows.indices, id: \.self) { i in
                                row(rows[i])
                                    .padding(.vertical, 6)
                                    .overlay(alignment: .top) {
                                        if i > 0 { Rectangle().fill(S2Palette(scheme)[.line]).frame(height: 2) }
                                    }
                            }
                        }
                    }
                }
            } else {
                // Zero-height anchor ensures .onAppear fires even before promises are fetched.
                Color.clear.frame(height: 0)
            }
        }
        .onAppear(perform: load)
    }

    private func row(_ r: [String: Any]) -> some View {
        let id = r["id"] as? String ?? ""
        let what = (r["what"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (r["phrase"] as? String ?? "")
        let who = (r["who"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (r["app"] as? String ?? "")
        let due = Date(timeIntervalSince1970: r["due"] as? Double ?? 0)
        let overdue = r["overdue"] as? Bool ?? false
        let p = S2Palette(scheme)
        return HStack(spacing: 8) {
            Text(what).s2Type(.row).foregroundStyle(p[.ink]).lineLimit(1)
            if !who.isEmpty { Text("· " + who).s2Type(.small).foregroundStyle(p[.g2]).lineLimit(1) }
            Text("· " + PromisesSection.relative(due)).s2Type(.time).foregroundStyle(p[overdue ? .main : .g2])
            Spacer()
            S2PagePill(title: "Done", glyph: "check", enabled: !preview) { act("/promises/done", id) }
            S2PageWord(title: "Drop", enabled: !preview, pad: 6) { act("/promises/drop", id) }
        }
    }

    static func relative(_ d: Date) -> String {
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .short
        return f.localizedString(for: d, relativeTo: Date())
    }

    private func act(_ path: String, _ id: String) {
        Engine.shared.post(path, ["id": id]) { _ in load() }
    }

    private func load() {
        if preview {
            rows = [["id": "p1", "what": "the deck", "who": "Alex", "due": Date().timeIntervalSince1970 + 3600, "overdue": false]]
            return
        }
        Engine.shared.get("/promises") { j in rows = (j?["promises"] as? [[String: Any]]) ?? [] }
    }
}
