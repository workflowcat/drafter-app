// The stream's numbers on the user's own rows (review 25 November 2026, Gemini Carbon: a real-data check before release would
// have caught the 1,365-row topic). `--stream-bench`: loads the journal as the window does, then prints counts, sizes and
// times only, never a word of the user's. `--stream-bench --sample` runs on the preview's made-up rows instead (for tests and
// agents, who never read data/). Draws the stream in a window off every screen to time each zoom step as the user sees it.
// Never writes data/, never starts an engine or a hook; run it from any built copy.
import AppKit
import SwiftUI

enum StreamBench {
    static func run(sample: Bool) {
        let app = NSApplication.shared; app.setActivationPolicy(.prohibited)
        let model = WindowModel()
        let t0 = Date()
        if sample {
            model.preview = true
            let now = TapeBuild.cal.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: 12))!.timeIntervalSince1970
            model.now = now
            UIShots.sampleTape(model, now: now, days: 420, perDay: 12)
            model.rebuildTape()
        } else {
            model.reload()
        }
        // wait for the build and its tags (both off the main thread)
        let limit = Date().addingTimeInterval(90)
        while Date() < limit && (model.rows.isEmpty || model.lines.isEmpty || !model.journal.missing.isEmpty) {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        out("load", ms(t0), "rows \(model.rows.count) lines \(model.lines.count)")
        guard !model.rows.isEmpty else { print("stream-bench: no rows"); exit(1) }

        // cards per level, cold (no cache)
        for lv in [StreamZoomRules.Level.sessions, .days, .weeks] {
            model.stream.cardCache = nil
            let saved = model.stream.zoom; model.stream.zoom = lv
            let t = Date(); let c = model.zoomCards
            out("cards " + lv.name.lowercased(), ms(t), "\(c.count) cards, biggest \(c.map(\.ids.count).max() ?? 0) rows")
            model.stream.zoom = saved
        }
        do {
            var t = Date()
            var items: [StreamZoomRules.Item] = []
            for l in model.lines where l.item >= 0 && l.item < model.rows.count {
                let it = model.rows[l.item]
                items.append(.init(id: it.id, at: it.at, kind: it.kindId, app: it.app, line: it.doc?.title ?? (it.shown.isEmpty ? it.current : it.shown)))
            }
            out("cards: rows to items", ms(t), "")
            items.sort { $0.at > $1.at }
            t = Date(); _ = StreamZoomRules.cards(items, level: .weeks); out("cards: rules weeks", ms(t), "")
            t = Date(); for it in items { _ = StreamZoomRules.summary(it.line) }; out("cards: summary all", ms(t), "")
        }
        // topics and the day lines (worked out off the main thread in the window; timed here as one pass each)
        let inputs = model.lines.compactMap { l in l.item >= 0 && l.item < model.rows.count ? model.streamTopicInput(model.rows[l.item]) : nil }
        var t = Date(); let tp = StreamGroupRules.topics(inputs)
        let sizes = tp.topics.map(\.itemIds.count).sorted(by: >)
        let loose = Double(tp.loose.count) / Double(max(1, inputs.count)) * 100
        let tagged = tp.topics.filter { $0.primaryTag != nil }.count
        out("topics", ms(t), "\(tp.topics.count) topics (\(tagged) by a tag), biggest \(sizes.prefix(5).map(String.init).joined(separator: " ")), loose \(Int(loose))%")
        if let big = tp.topics.max(by: { $0.itemIds.count < $1.itemIds.count }) {
            // what holds the biggest together, as numbers: its kinds, whether a tag names it and how many rows carry that tag
            let tagRows = big.primaryTag.map { tg in inputs.filter { $0.tags.contains(tg) }.count } ?? 0
            let ids = Set(big.itemIds)
            let withTags = inputs.filter { ids.contains($0.id) && !$0.tags.isEmpty }.count
            out("biggest topic", 0, "\(big.subtitle); by a tag: \(big.primaryTag != nil), tag on \(tagRows) rows; \(withTags) of its rows have any tag")
            var tagCount: [String: Int] = [:]
            for i in inputs { for k in Set(i.tags.map { $0.kind + ":" + $0.name.lowercased() }) { tagCount[k, default: 0] += 1 } }
            out("tags by rows", 0, tagCount.values.sorted(by: >).prefix(8).map(String.init).joined(separator: " "))
        }
        t = Date()
        var byDay: [String: [TopicInput]] = [:]
        for i in inputs { byDay[StreamZoomRules.dayKey(i.at, cal: .current), default: []].append(i) }
        var named = 0
        for (_, items) in byDay where !StreamGroupRules.dayTopics(items).isEmpty { named += 1 }
        out("day lines", ms(t), "\(byDay.count) days, \(named) with a topic")

        // drawn: each step as the user takes it, rows -> weeks -> rows, then the topics view
        let host = NSHostingView(rootView: WindowView(titlebar: true).environmentObject(model))
        let w = PreviewKeyWindow(contentRect: NSRect(x: -9000, y: -9000, width: 1100, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = host; host.frame = NSRect(x: 0, y: 0, width: 1100, height: 900); model.width = 1100
        w.orderFrontRegardless()
        func draw(_ what: String, _ change: () -> Void) {
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            let t = Date()
            change()
            settle(host)
            out("draw " + what, ms(t), "")
        }
        model.stream.byTopic = false
        model.stream.zoom = .normal
        draw("rows (first)") {}
        model.stream.cardCache = nil
        for (a, b) in [(StreamZoomRules.Level.normal, StreamZoomRules.Level.sessions), (.sessions, .days), (.days, .weeks), (.weeks, .days), (.days, .sessions), (.sessions, .normal),
                       (.normal, .compact), (.compact, .detailed), (.detailed, .normal)] {
            draw("\(a.name.lowercased()) -> \(b.name.lowercased())") { model.zoom(by: b.rawValue - a.rawValue) }
        }
        draw("topics on") { model.stream.byTopic = true }
        draw("topics off") { model.stream.byTopic = false }
        w.orderOut(nil)
        exit(0)
    }

    /// The Journal page on about 2,000 made-up rows (320 made-up days; every day unfolded, all rows drawn as the user scrolls):
    /// what one keystroke in the search field costs (the field's text set, then the page laid out and drawn), and what
    /// one scroll step of 400 pt costs through the whole list, and what one keystroke in an open row's editor costs.
    /// Made-up rows only; prints numbers only (Soft 2 Journal steps one and two: no per-keystroke cost added, scrolling
    /// no slower).
    static func journal(dark: Bool) {
        let model = WindowModel(); model.preview = true
        let now = TapeBuild.cal.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: 12))!.timeIntervalSince1970
        model.now = now
        UIShots.sampleTape(model, now: now, days: 320, perDay: 12)
        model.rebuildTape()
        let limit = Date().addingTimeInterval(60)
        while Date() < limit && (model.rows.isEmpty || model.lines.isEmpty) { RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        model.stream.limit = 4000
        model.stream.openedDays = Set(model.rows.map { StreamZoomRules.dayKey($0.at, cal: .current) })
        let host = NSHostingView(rootView: WindowView(titlebar: true).environmentObject(model).environment(\.colorScheme, dark ? .dark : .light))
        let w = PreviewKeyWindow(contentRect: NSRect(x: -9000, y: -9000, width: 1280, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = host; host.frame = NSRect(x: 0, y: 0, width: 1280, height: 900); model.width = 1280
        w.orderFrontRegardless()
        model.show(.tape)
        for _ in 0..<5 { settle(host); RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
        // one frame as the window would show it: SwiftUI's updates, layout, display, the layer tree committed
        func frame() { for _ in 0..<2 { RunLoop.current.run(until: Date().addingTimeInterval(0.001)); host.layoutSubtreeIfNeeded(); host.displayIfNeeded(); CATransaction.flush() } }
        func median(_ a: [Double]) -> Double { let s = a.sorted(); return s.isEmpty ? 0 : s[s.count / 2] }
        func p90(_ a: [Double]) -> Double { let s = a.sorted(); return s.isEmpty ? 0 : s[min(s.count - 1, Int(Double(s.count) * 0.9))] }
        // scrolling: the list's scroll view (the tallest one), stepped 400 pt down to the end and back to the top
        func scrolls(_ v: NSView) -> [NSScrollView] { ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(scrolls) }
        var steps: [Double] = []
        if let sv = scrolls(host).max(by: { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }) {
            var y: CGFloat = 0
            for pass in 0..<1 {
                for _ in 0..<400 {
                    let maxY = (sv.documentView?.frame.height ?? 0) - sv.contentView.bounds.height
                    let next = pass == 0 ? min(maxY, y + 400) : max(0, y - 400)
                    if next == y { break }
                    y = next
                    let t = CACurrentMediaTime()
                    sv.contentView.scroll(to: NSPoint(x: 0, y: y)); sv.reflectScrolledClipView(sv.contentView)
                    frame()
                    steps.append((CACurrentMediaTime() - t) * 1000)
                }
            }
            print(String(format: "journal bench (%@): %d rows · scroll step 400 pt: median %.2f ms, p90 %.2f ms, %d steps, list %.0f pt tall",
                         dark ? "dark" : "light", model.rows.count, median(steps), p90(steps), steps.count, sv.documentView?.frame.height ?? 0))
        } else { print("journal bench: no scroll view") }
        // typing: "made-up plan" a letter at a time, then deleted, two rounds; each keystroke = the text set + one layout and draw
        var keys: [Double] = []
        let word = "made-up plan"
        for _ in 0..<2 {
            var cur = ""
            for ch in word {
                cur.append(ch)
                let t = CACurrentMediaTime(); model.query = cur; frame(); keys.append((CACurrentMediaTime() - t) * 1000)
            }
            while !cur.isEmpty {
                cur.removeLast()
                let t = CACurrentMediaTime(); model.query = cur; frame(); keys.append((CACurrentMediaTime() - t) * 1000)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        print(String(format: "journal bench (%@): keystroke in the search field: median %.2f ms, p90 %.2f ms, %d keys",
                     dark ? "dark" : "light", median(keys), p90(keys), keys.count))
        // the open row's editor: a made-up text row near the top opened and in its editor (E), then "made-up plan" typed
        // at its end a letter at a time and deleted, two rounds; each keystroke = the draft set + one layout and draw
        if let sv = scrolls(host).max(by: { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }) {
            sv.contentView.scroll(to: .zero); sv.reflectScrolledClipView(sv.contentView)
        }
        frame()
        if let it = model.rows.prefix(40).first(where: { $0.doc == nil && !model.hasAudio($0) && !StreamRow.hasPicture($0) && !$0.current.isEmpty }) {
            model.choose(it.id); model.edit()
            for _ in 0..<5 { frame(); RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }
            let base = model.draft
            var edits: [Double] = []
            for _ in 0..<2 {
                var cur = base
                for ch in " " + word {
                    cur.append(ch)
                    let t = CACurrentMediaTime(); model.draft = cur; frame(); edits.append((CACurrentMediaTime() - t) * 1000)
                }
                while cur.count > base.count {
                    cur.removeLast()
                    let t = CACurrentMediaTime(); model.draft = cur; frame(); edits.append((CACurrentMediaTime() - t) * 1000)
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            }
            print(String(format: "journal bench (%@): keystroke in the open row's editor: median %.2f ms, p90 %.2f ms, %d keys",
                         dark ? "dark" : "light", median(edits), p90(edits), edits.count))
            model.cancelEdit()
        } else { print("journal bench: no text row to edit") }
        w.orderOut(nil)
    }

    /// Runs SwiftUI's pending updates and draws once.
    static func settle(_ host: NSView) {
        for _ in 0..<3 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.001))
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
        }
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) { host.cacheDisplay(in: host.bounds, to: rep) }
    }
    static func ms(_ t: Date) -> Int { Int(Date().timeIntervalSince(t) * 1000) }
    static func out(_ what: String, _ ms: Int, _ note: String) {
        print(what.padding(toLength: 26, withPad: " ", startingAt: 0) + String(format: "%6d ms", ms) + (note.isEmpty ? "" : "  " + note))
        fflush(stdout)
    }
}
