import SwiftUI

// Its open promises (a store polling /promises every 30 s, Done and Drop) left with the to-do list (owner, 7 December
// 2026, step 17); the topics, counts and Tidy stay.
struct TodayThreadView: View {
    @EnvironmentObject var m: WindowModel
    let items: [TodayItem]
    let topics: [TodayTopic]
    let openTopic: (TodayTopic) -> Void
    @AppStorage("drafter.todayThread.collapsed") private var collapsed = false
    @State private var tidy = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { clock in
            let digest = TodayThreadRules.summarize(items: items, topics: topics, now: clock.date)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Button { collapsed.toggle() } label: {
                        HStack(spacing: 6) {
                            Glyph(collapsed ? "chevron-right" : "chevron-down", size: 12)
                            Text(digest.headline).font(NativeFont.text(12, .medium)).lineLimit(1)
                        }.frame(height: 32).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(collapsed ? "Expand today's thread" : "Collapse today's thread")
                        .accessibilityLabel("Today's thread, " + digest.headline)
                        .accessibilityValue(collapsed ? "Collapsed" : "Expanded")
                    Spacer(minLength: 0)
                    Button("Tidy") { tidy = true }.controlSize(.small)
                }
                if !collapsed {
                    VStack(alignment: .leading, spacing: 8) {
                        if !digest.topics.isEmpty {
                            FlowRow(spacing: 6) {
                                ForEach(digest.topics) { topic in
                                    Button { openTopic(topic) } label: {
                                        Text(topic.title).font(NativeFont.text(12)).lineLimit(1)
                                            .padding(.horizontal, 8).frame(height: 28)
                                            .background(Capsule().fill(UIInk.soft))
                                    }.buttonStyle(.plain).help("Open topic in Journal")
                                }
                            }
                        }
                        let activity = [(digest.voiceTakes, "voice notes"), (digest.drafts, "drafts"), (digest.clips, "clips")]
                            .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " · ")
                        if !activity.isEmpty { Text(activity).font(NativeFont.text(11)).foregroundStyle(UIInk.muted) }
                    }.padding(.bottom, 10)
                }
            }.padding(.horizontal, 12)
                .background(UIInk.well)
                .overlay(alignment: .bottom) { Rectangle().fill(UIInk.line).frame(height: 0.5) }
        }
        .sheet(isPresented: $tidy) { TopicTidyView().environmentObject(m) }
    }
}
