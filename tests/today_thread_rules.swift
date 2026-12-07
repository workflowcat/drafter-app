// swiftc -parse-as-library app/TodayThreadRules.swift tests/today_thread_rules.swift -o app/build/today-thread-test && app/build/today-thread-test
import Foundation

@main struct TodayThreadChecks {
    static func check(_ ok: @autoclosure () -> Bool, _ message: String) {
        if !ok() { print("FAIL: " + message); exit(1) }
    }
    static func main() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/New_York")!
        // DST boundary: this local day has 23 hours.
        let now = ISO8601DateFormatter().date(from: "2026-03-08T18:00:00Z")!
        let start = cal.startOfDay(for: now).timeIntervalSince1970
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!.timeIntervalSince1970
        check(end - start == 23 * 3600, "fixture crosses DST")
        var items = [TodayItem(id: "call", kind: "call", at: start), TodayItem(id: "voice", kind: "spoken", at: start + 1),
            TodayItem(id: "draft", kind: "typed", at: start + 2), TodayItem(id: "clip", kind: "copied", at: end - 1),
            TodayItem(id: "old", kind: "call", at: start - 1), TodayItem(id: "tomorrow", kind: "call", at: end)]
        items.append(items[0])
        let topics = (1...4).map { TodayTopic(id: "t\($0)", title: "Station \($0)", itemIDs: ["draft"], latestAt: start + Double($0)) }
            + [TodayTopic(id: "old", title: "Earlier", itemIDs: ["old"], latestAt: start - 1)]
        let result = TodayThreadRules.summarize(items: items, topics: topics, now: now, calendar: cal)
        check(result.calls == 1 && result.voiceTakes == 1 && result.drafts == 1 && result.clips == 1, "only today; deduplicated")
        check(result.topics.map(\.id) == ["t4", "t3", "t2"], "three active topics by recency")
        check(result.headline == "4 topics · 1 call", "headline grammar: no open promises any more (step 17)")
        let empty = TodayThreadRules.summarize(items: [], topics: topics, now: now, calendar: cal)
        check(empty.headline == "Today's thread" && empty.topics.isEmpty, "quiet empty state")
        print("today thread rules: pass")
    }
}
