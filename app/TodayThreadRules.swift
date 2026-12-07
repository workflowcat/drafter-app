// Pure snapshots: no journal store, disk, network, or screen access.
import Foundation

struct TodayItem: Equatable {
    let id: String
    let kind: String
    let at: Double
}
struct TodayTopic: Identifiable, Equatable {
    let id: String
    let title: String
    let itemIDs: [String]
    let latestAt: Double
}
struct TodayDigest: Equatable {
    let headline: String
    let calls: Int
    let voiceTakes: Int
    let drafts: Int
    let clips: Int
    let topics: [TodayTopic]
}
// Open promises (TodayPromise, the past-due count, parsePromises) left with the to-do list (owner, 7 December 2026, step 17).

enum TodayThreadRules {
    static func summarize(items: [TodayItem], topics: [TodayTopic],
                          now: Date = Date(), calendar: Calendar = .current) -> TodayDigest {
        let start = calendar.startOfDay(for: now).timeIntervalSince1970
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!.timeIntervalSince1970
        var ids = Set<String>(), counts: [String: Int] = [:]
        for item in items where item.at.isFinite && item.at >= start && item.at < end {
            if ids.insert(item.id).inserted { counts[item.kind, default: 0] += 1 }
        }
        var topicIDs = Set<String>()
        let active = topics.filter { !$0.title.isEmpty && !ids.isDisjoint(with: $0.itemIDs) }
            .sorted { $0.latestAt != $1.latestAt ? $0.latestAt > $1.latestAt : $0.id < $1.id }
            .filter { topicIDs.insert($0.id).inserted }
        let calls = counts["call", default: 0], voice = counts["spoken", default: 0]
        let drafts = counts["typed", default: 0] + counts["draft", default: 0], clips = counts["copied", default: 0]
        let headline = [(active.count, "topic"), (calls, "call")]
            .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }.joined(separator: " · ")
        return TodayDigest(headline: headline.isEmpty ? "Today's thread" : headline,
                           calls: calls, voiceTakes: voice, drafts: drafts, clips: clips,
                           topics: Array(active.prefix(3)))
    }
}
