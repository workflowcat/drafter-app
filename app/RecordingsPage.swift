// The Recordings page (owner, 8 December 2026): a place in the sidebar with a full page of every call and long note,
// newest first, grouped by day. It shows what WindowModel already reads (readDocs, the 3 s and 30 s reads, CallDoc):
// no new store, no new file read, no model. A row looks like the Journal's (its chip, title, length, who, time) and the
// whole row opens the recording's page (the Studio); Esc there comes back here. No key of its own: today's app has no
// key for recordings. Rules: app/RecordingsPageRules.swift.
import SwiftUI

struct RecordingsView: View {
    @EnvironmentObject var m: WindowModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let days = RecordingsPageRules.days(m.docs.map(Self.input), now: Date(timeIntervalSince1970: m.preview && m.now > 0 ? m.now : Date().timeIntervalSince1970))
        VStack(alignment: .leading, spacing: 10) {
            PageHeader("Recordings", subtitle: "Every call and long note, newest first", count: m.docs.count)
            if days.isEmpty {
                RecordingsEmpty()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(days) { day in
                            StreamDayHead(title: day.title, count: day.rows.count)
                            ForEach(day.rows) { row in
                                RecordingRow(row: row) { open(row.id) }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 14)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, PageLayout.margin)
        .onAppear { if !m.preview { m.loadDocs() } }
    }

    private func open(_ id: String) {
        guard let d = m.docs.first(where: { $0.id == id }) else { return }
        m.openDoc(d, from: .recordings)
    }

    static func input(_ d: CallDoc) -> RecordingInput {
        RecordingInput(id: d.id, call: d.call, started: d.started.timeIntervalSince1970, secs: d.secs, title: d.title,
                       people: d.people, app: d.app, file: d.file, inPerson: d.inPerson, live: d.live)
    }
}

/// One recording: the Journal row's look at its 34 high, the whole row the click target (the sidebar ruling), hover on
/// the well, never an outline.
struct RecordingRow: View {
    let row: RecordingLine
    let open: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                JournalChip(kind: row.kind).frame(width: 30, height: 20)
                Text(row.title).font(JournalType.row(14, bold: false)).foregroundStyle(S2Ink.ink)
                    .lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 12)
                if !row.length.isEmpty { Text(row.length).font(JournalType.num).foregroundStyle(S2Ink.g2) }
                Text(row.who).font(JournalType.small).foregroundStyle(S2Ink.g2).lineLimit(1)
                    .frame(maxWidth: 200, alignment: .trailing)
                Text(row.when).font(JournalType.num).foregroundStyle(S2Ink.g2).frame(width: 84, alignment: .trailing)
            }
            .frame(height: StreamRow.height)
            .padding(.horizontal, 10)
            .background { if hover { S2RowGround(hover: true, radius: 12) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Open this recording")
        .accessibilityLabel([row.title, row.who, row.when, row.length].filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

/// No recordings yet: the character, still (a working surface, no timer), and how to make one.
struct RecordingsEmpty: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = S2Palette(scheme)
        VStack(spacing: 10) {
            S2Character(state: .idle, size: 56, calm: true, time: S2Character.still)
            Text("No recordings yet").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p[.ink])
            Text("⇧ Right Option starts a call or a long note; Record at the top does too.")
                .font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(p[.g1])
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.top, 90)
        .accessibilityElement(children: .combine)
    }
}
