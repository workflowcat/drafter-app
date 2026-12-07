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

    /// Set while the bench draws the Journal's rows and day heads as main drew them (`StreamRowMain`,
    /// `StreamDayHeadMain`): the same-run baseline the Soft 2 scroll step is held to. Never set in the app.
    static var reference = false

    /// The Journal page on about 2,000 made-up rows (320 made-up days; every day unfolded, all rows drawn as the user scrolls):
    /// what one scroll step of 400 pt costs through the whole list, what one keystroke in the search field costs (the
    /// field's text set, then the page laid out and drawn), and what one keystroke in an open row's editor costs.
    /// Scrolling runs in alternating passes in one window, the rows and day heads drawn as main drew them and in Soft 2,
    /// three times each (five each when the first six are more than 5% apart, as on a busy machine); it fails when Soft 2
    /// is still more than 5% over main's: the median of each Soft 2 pass against the main pass beside it (scroll round,
    /// 7 December 2026). The open row's editor keystroke is held to main's the same way. Made-up rows only; numbers only.
    static func journal(dark: Bool) throws {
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
        func median(_ a: [Double]) -> Double { let s = a.sorted(); return s.isEmpty ? 0 : s[s.count / 2] }
        func p90(_ a: [Double]) -> Double { let s = a.sorted(); return s.isEmpty ? 0 : s[min(s.count - 1, Int(Double(s.count) * 0.9))] }
        func scrolls(_ v: NSView) -> [NSScrollView] { ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(scrolls) }
        // one window off every screen holding the page; a pass with the other drawing builds the page anew in it (the
        // root's identity changes), so no earlier page stays alive to be updated. One frame as the window would show it:
        // SwiftUI's updates, layout, display, the layer tree committed
        let flag = BenchFlag()
        let host = NSHostingView(rootView: BenchRoot(flag: flag, dark: dark).environmentObject(model))
        let w = PreviewKeyWindow(contentRect: NSRect(x: -9000, y: -9000, width: 1280, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = host; host.frame = NSRect(x: 0, y: 0, width: 1280, height: 900); model.width = 1280
        w.orderFrontRegardless()
        model.show(.tape)
        func frame() { for _ in 0..<2 { RunLoop.current.run(until: Date().addingTimeInterval(0.001)); host.layoutSubtreeIfNeeded(); host.displayIfNeeded(); CATransaction.flush() } }
        func use(main: Bool) {
            reference = main; flag.main = main
            for _ in 0..<5 { settle(host); RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
        }
        // scrolling: the list's scroll view (the tallest one), stepped 400 pt down to the end
        func scrollPass(main: Bool) -> (steps: [Double], tall: CGFloat) {
            use(main: main)
            guard let sv = scrolls(host).max(by: { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }) else { return ([], 0) }
            var steps: [Double] = [], y: CGFloat = 0
            for _ in 0..<400 {
                let next = min((sv.documentView?.frame.height ?? 0) - sv.contentView.bounds.height, y + 400)
                if next <= y { break }
                y = next
                let t = CACurrentMediaTime()
                sv.contentView.scroll(to: NSPoint(x: 0, y: y)); sv.reflectScrolledClipView(sv.contentView)
                frame()
                steps.append((CACurrentMediaTime() - t) * 1000)
            }
            return (steps, sv.documentView?.frame.height ?? 0)
        }
        var mainPasses: [Double] = [], soft2Passes: [Double] = [], soft2Steps: [Double] = [], tall: CGFloat = 0
        for main in [true, false, false, true, true, false] {   // A B B A A B: a slow drift through the run weighs on both alike
            let p = scrollPass(main: main)
            if main { mainPasses.append(median(p.steps)) } else { soft2Passes.append(median(p.steps)); soft2Steps += p.steps; tall = p.tall }
        }
        use(main: false)
        // each Soft 2 pass against the main pass next to it (A B, B A, A B ...), the median of those: a drift of the
        // machine's load through the run falls on both of a pair alike
        func over() -> Double {
            let r = zip(soft2Passes, mainPasses).compactMap { $1 > 0 ? ($0 / $1 - 1) * 100 : nil }.sorted()
            return r.isEmpty ? 0 : r.count % 2 == 1 ? r[r.count / 2] : (r[r.count / 2 - 1] + r[r.count / 2]) / 2
        }
        if over() > 5 {   // a busy moment of the machine: four more passes (B A A B) before it counts
            for main in [false, true, true, false] {
                let p = scrollPass(main: main)
                if main { mainPasses.append(median(p.steps)) } else { soft2Passes.append(median(p.steps)); soft2Steps += p.steps; tall = p.tall }
            }
        }
        let mainMed = median(mainPasses), soft2Med = median(soft2Passes), over = over()
        func list(_ a: [Double]) -> String { a.map { String(format: "%.2f", $0) }.joined(separator: " ") }
        print(String(format: "journal bench (%@): %d rows · scroll step 400 pt: median %.2f ms, p90 %.2f ms, %d steps, list %.0f pt tall",
                     dark ? "dark" : "light", model.rows.count, soft2Med, p90(soft2Steps), soft2Steps.count / soft2Passes.count, tall))
        print(String(format: "journal bench (%@): scroll step, Soft 2 vs main's drawing in the same run: %.2f vs %.2f ms (%+.1f%% pass by pass; passes Soft 2 %@, main %@)",
                     dark ? "dark" : "light", soft2Med, mainMed, over, list(soft2Passes), list(mainPasses)))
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
        // at its end a letter at a time and deleted, two rounds a pass; each keystroke = the draft set + one layout and
        // draw. Alternating passes like the scroll's: the rows and the editor's box as main drew them, and in Soft 2
        // (the open row's other insides are the same in both); held to 5% the same way (editor round, 7 December 2026)
        frame()
        var editOver = 0.0
        if let it = model.rows.prefix(40).first(where: { $0.doc == nil && !model.hasAudio($0) && !StreamRow.hasPicture($0) && !$0.current.isEmpty }) {
            model.choose(it.id); model.edit()
            let base = model.draft
            func editPass(main: Bool) -> [Double] {
                use(main: main)
                for _ in 0..<5 { frame(); RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }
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
                    RunLoop.current.run(until: Date().addingTimeInterval(0.2))
                }
                return edits
            }
            var mainEdit: [Double] = [], soft2Edit: [Double] = [], soft2Keys: [Double] = []
            func run(_ order: [Bool]) {
                for main in order {
                    let e = editPass(main: main)
                    if main { mainEdit.append(median(e)) } else { soft2Edit.append(median(e)); soft2Keys += e }
                }
            }
            func editOverNow() -> Double {
                let r = zip(soft2Edit, mainEdit).compactMap { $1 > 0 ? ($0 / $1 - 1) * 100 : nil }.sorted()
                return r.isEmpty ? 0 : r.count % 2 == 1 ? r[r.count / 2] : (r[r.count / 2 - 1] + r[r.count / 2]) / 2
            }
            run([true, false, false, true, true, false])
            if editOverNow() > 5 { run([false, true, true, false]) }
            editOver = editOverNow()
            use(main: false)
            print(String(format: "journal bench (%@): keystroke in the open row's editor: median %.2f ms, p90 %.2f ms, %d keys",
                         dark ? "dark" : "light", median(soft2Edit), p90(soft2Keys), soft2Keys.count / max(1, soft2Edit.count)))
            print(String(format: "journal bench (%@): editor keystroke, Soft 2 vs main's drawing in the same run: %.2f vs %.2f ms (%+.1f%% pass by pass; passes Soft 2 %@, main %@)",
                         dark ? "dark" : "light", median(soft2Edit), median(mainEdit), editOver, list(soft2Edit), list(mainEdit)))
            model.cancelEdit()
        } else { print("journal bench: no text row to edit") }
        w.orderOut(nil)
        if over > 5 {
            throw NSError(domain: "Preview", code: 7, userInfo: [NSLocalizedDescriptionKey: String(format: "the Journal scrolls %.1f%% slower than main's drawing (more than 5%%)", over)])
        }
        if editOver > 5 {
            throw NSError(domain: "Preview", code: 7, userInfo: [NSLocalizedDescriptionKey: String(format: "a keystroke in the open row's editor is %.1f%% slower than main's drawing (more than 5%%)", editOver)])
        }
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

/// A Journal row as main drew it (origin/main's StreamRow: the plain kind symbol, the system font, one rounded
/// rectangle behind it), for the bench's same-run baseline only. The words come from the Soft 2 row's own helpers.
struct StreamRowMain: View {
    @EnvironmentObject var m: WindowModel
    let r: StreamRow
    @State private var hover = false
    var body: some View {
        let it = r.it, open = r.open
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: Native.symbolName(JournalMeta.glyph(it.kindId))).font(.system(size: 13))
                    .foregroundStyle(Color(nsColor: Native.series(JournalMeta.series(it.kindId))))
                    .frame(width: 30, height: 20).scaleEffect(r.density == 0 && !open ? 0.8 : 1)
                Text(open ? r.title : r.oneLine).font(NativeFont.text(r.density == 0 && !open ? 13 : 14, open ? .semibold : .regular)).foregroundStyle(UIInk.ink)
                    .lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 12)
                if it.change != nil, !open { Image(systemName: "pencil").font(.system(size: 10)).foregroundStyle(UIInk.faint).help("Changed by you; the original is kept") }
                if it.pinned { Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(UIInk.faint).help("Pinned") }
                if let len = r.length { Text(len).font(NativeFont.num(12)).foregroundStyle(UIInk.faint) }
                HStack(spacing: 4) {
                    if let i = AppIcons.icon(it.app) { Image(nsImage: i).resizable().frame(width: 14, height: 14) }
                    Text(it.app).font(NativeFont.text(12)).foregroundStyle(UIInk.faint).lineLimit(1)
                }.frame(maxWidth: 120, alignment: .trailing)
                Text(r.time).font(NativeFont.num(12)).foregroundStyle(UIInk.faint).frame(width: r.dated ? 84 : 38, alignment: .trailing)
            }
            .frame(height: r.rowHeight)
            if open { StreamOpen(it: it, st: r.st).padding(.leading, 40).padding(.bottom, 12).padding(.top, 2) }
        }
        .padding(.horizontal, 10)
        .background {
            RoundedRectangle(cornerRadius: open ? 12 : 8)
                .fill(open ? Color(nsColor: Native.lift) : r.picked ? UIInk.blue.opacity(0.10) : r.chosen ? UIInk.pick : hover ? UIInk.hover : .clear)
                .shadow(color: .black.opacity(open ? (Native.dark ? 0.4 : 0.10) : 0), radius: 14, y: 5)
        }
        .overlay {
            if open { RoundedRectangle(cornerRadius: 12).strokeBorder(Color(nsColor: Native.glassEdge), lineWidth: 0.5) }
            else if r.picked { RoundedRectangle(cornerRadius: 8).strokeBorder(UIInk.blue.opacity(0.5), lineWidth: 1) }
        }
        .padding(.vertical, open ? 6 : 0)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { }
        .contextMenu { RowMenu(it: it) }
        .accessibilityElement(children: open ? .contain : .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A day head as main drew it, for the bench's same-run baseline only.
struct StreamDayHeadMain: View {
    let title: String
    let count: Int
    var fold: (() -> Void)? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).font(NativeFont.text(12, .semibold)).foregroundStyle(UIInk.muted)
            Text("\(count)").font(NativeFont.num(11)).foregroundStyle(UIInk.faint)
            Spacer()
            if let fold {
                Button(action: fold) { Image(systemName: "chevron.up").font(.system(size: 10, weight: .semibold)) }
                    .buttonStyle(.borderless).foregroundStyle(UIInk.faint).help("Fold this day into its summary")
            }
        }
        .padding(.horizontal, 12).padding(.top, 18).padding(.bottom, 6)
        .background(UIInk.paper)
    }
}

/// The journal bench's switch between main's drawing and Soft 2: a change builds the page anew.
final class BenchFlag: ObservableObject { @Published var main = false }
struct BenchRoot: View {
    @ObservedObject var flag: BenchFlag
    let dark: Bool
    var body: some View {
        WindowView(titlebar: true).id(flag.main).environment(\.colorScheme, dark ? .dark : .light)
    }
}

/// The open row's editor box as main drew it (a paper face, a blue ring while typing), for the journal bench's
/// baseline only (`StreamBench.reference`).
struct TextEditorBoxMain: View {
    @Binding var text: String
    let height: CGFloat
    @FocusState private var focused: Bool
    var body: some View {
        TextEditor(text: $text)
            .font(NativeFont.text(14)).scrollContentBackground(.hidden)
            .padding(6).frame(height: height)
            .background(RoundedRectangle(cornerRadius: 6).fill(UIInk.paper))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? UIInk.blue.opacity(0.6) : UIInk.line, lineWidth: focused ? 1 : 0.5) }
            .focused($focused)
            .onAppear { DispatchQueue.main.async { focused = true } }
            .accessibilityLabel("Edit the text")
    }
}
