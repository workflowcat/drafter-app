// What a chip runs when the user takes it, the shared EventKit store and the free-slot search (snippets and smart fields
// read it). Actions were cut (owner, 7 December 2026, Soft 2 step 17): the calendar and reminder chips, the action files'
// /act, and the /pending long-poll jobs are gone; nothing here makes an event or a reminder any more.
import AppKit
import EventKit

/// Runs what a chip shows: a replacement, a snippet, a quick start, a check's fix, a pause rewrite.
enum Actions {
    static let store = EKEventStore()

    static func run(_ a: [String: Any]) {
        guard let r = a["run"] as? [String: Any], let kind = r["kind"] as? String else { return }
        switch kind {
        case "replaceSelection":
            Talk.shared.replaceSelection(r["old"] as? String ?? "", with: r["new"] as? String ?? "")
        case "replace":
            Focus.replace(r["old"] as? String ?? "", with: r["new"] as? String ?? "") { ok in
                if !ok { Ghost.shared.flash("Text changed; replacement cancelled") }
                log("voice better text " + (ok ? "paste or AX replacement requested" : "not replaced"))
            }
        case "expand":   // a snippet chip (engine/snippets.py)
            Snippets.expand(old: r["old"] as? String ?? "", new: r["new"] as? String ?? "", key: r["key"] as? String ?? "", expected: Keys.shared.spot)
        case "avail.typed": Availability.runTyped(r)                 // "I'm free " + slots, read again now (app/Availability.swift)
        case "open": Presets.open(r, expected: Keys.shared.spot)   // a quick start (app/Presets.swift)
        case "proofread": Proof.apply()                              // the reader check's Fix chip (app/Proof.swift)
        case "reader.note": Ghost.shared.hide()                      // the reader's "they asked about" chip: Tab puts it away
        case "pauseRewrite": PauseRewrite.apply()                    // Claude's rewrite after a pause (app/PauseRewrite.swift)
        default: log("chip: \(kind) runs nothing (actions were cut)")
        }
    }

    /// Free time in the user's own calendars (all of them, busy events only), working hours, weekdays, from 15 min from now,
    /// on quarter hours, spread out: up to `count` (default 3) slots of `minutes`. nil + reason when the calendar
    /// cannot be read; never invented slots.
    static func freeSlots(_ r: [String: Any], _ done: @escaping ([(start: String, end: String, chip: String)]?, String?) -> Void) {
        log("free slots: asked, calendar access \(EKEventStore.authorizationStatus(for: .event).rawValue)")
        store.requestFullAccessToEvents { ok, _ in
            DispatchQueue.main.async {
                guard ok else { log("free slots: no calendar access"); done(nil, "Cannot check the calendar: access needed in System Settings › Privacy › Calendars"); return }
                let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
                let cal = Calendar.current
                let d0 = f.date(from: String((r["from"] as? String ?? "").prefix(10))) ?? Date()
                let d1 = f.date(from: String((r["to"] as? String ?? "").prefix(10))) ?? d0
                let minutes = r["minutes"] as? Int ?? 30, want = r["count"] as? Int ?? 3
                func hm(_ s: Any?, _ def: Int) -> Int { let p = (s as? String ?? "").split(separator: ":").compactMap { Int($0) }; return p.count == 2 ? p[0] * 60 + p[1] : def }
                let early = hm(r["earliest"], 9 * 60), late = hm(r["latest"], 19 * 60)
                let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: d1))!
                let chosen = Meeting.calendars()
                let busy = chosen?.isEmpty == true ? [] : store.events(matching: store.predicateForEvents(withStart: cal.startOfDay(for: d0), end: end, calendars: chosen))
                    .filter { !$0.isAllDay && $0.availability != .free }
                var slots: [Date] = []
                var day = cal.startOfDay(for: d0)
                let now = Date().addingTimeInterval(15 * 60)
                while day < end, slots.count < want {
                    if !cal.isDateInWeekend(day) {
                        var t = max(day.addingTimeInterval(Double(early) * 60), now)
                        let q = cal.component(.minute, from: t) % 15; if q != 0 { t = t.addingTimeInterval(Double(15 - q) * 60) }
                        t = cal.date(bySetting: .second, value: 0, of: t) ?? t
                        let stop = day.addingTimeInterval(Double(late) * 60)
                        while t.addingTimeInterval(Double(minutes) * 60) <= stop, slots.count < want {
                            let e = t.addingTimeInterval(Double(minutes) * 60)
                            if let clash = busy.first(where: { $0.startDate < e && $0.endDate > t }) { t = clash.endDate; continue }
                            slots.append(t); t = e.addingTimeInterval(Double(max(60, minutes)) * 60)
                        }
                    }
                    day = cal.date(byAdding: .day, value: 1, to: day)!
                }
                let show = DateFormatter(); show.locale = Locale(identifier: "uk_UA"); show.dateFormat = "EEE d.MM, HH:mm"
                let tf = DateFormatter(); tf.dateFormat = "HH:mm"
                let out = DateFormatter(); out.locale = Locale(identifier: "en_US_POSIX"); out.dateFormat = "yyyy-MM-dd'T'HH:mm"
                let title = r["title"] as? String ?? "Meeting"
                done(slots.map { s in
                    let e = s.addingTimeInterval(Double(minutes) * 60)
                    return (out.string(from: s), out.string(from: e), "\(title) · \(show.string(from: s))–\(tf.string(from: e)) (free)")
                }, nil)
            }
        }
    }
}
