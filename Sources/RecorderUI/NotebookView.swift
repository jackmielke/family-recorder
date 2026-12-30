import CoreText
import RecorderCore
import SwiftUI

/// The Notebook look: a fountain pen draws the voice on ruled paper, and everything is written by hand.
struct NotebookView: View {
    let r: Recorder
    @State private var open: String?
    @State private var tossing = false
    private var live: Bool { r.phase == .recording || r.phase == .paused || r.phase == .saving }
    private var talking: Bool { r.phase == .recording || r.phase == .paused }

    static let ink = Look.c(0x1B2F7A), soft = Look.c(0x475A99), red = Look.c(0xB3262E), paper = Look.c(0xFCFCFA), rule: CGFloat = 30, margin: CGFloat = 64
    static func hand(_ s: CGFloat, bold: Bool = false) -> Font { .custom(bold ? "Noteworthy-Bold" : "Noteworthy-Light", fixedSize: s) }

    var body: some View {
        VStack(spacing: 0) {
            if live { recording } else { list }
            keys.frame(height: 5 * Self.rule).padding(.leading, Self.margin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .font(Self.hand(17)).foregroundStyle(Self.ink)
        .background(Ruled().ignoresSafeArea(edges: [.horizontal, .bottom]))
        .background(alignment: .leading) { Look.c(0xE58F95).frame(width: 1.5).padding(.leading, Self.margin).ignoresSafeArea() }
        .background(Self.paper.ignoresSafeArea())
        .asksBeforeTossing(r, $tossing)
    }

    // MARK: Recording

    private var recording: some View {
        VStack(spacing: 0) {
            notes
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(clock(r.seconds)).font(Self.hand(30, bold: true)).monospacedDigit()
                Text(status).lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(height: 2 * Self.rule).padding(.leading, Self.margin + 14)
            // taller than its four rules, so the pen can stick out above
            Voice(levels: r.levels, writing: r.phase == .recording).frame(height: 7 * Self.rule).padding(.top, -3 * Self.rule)
                .padding(.leading, Self.margin + 14).allowsHitTesting(false).accessibilityHidden(true)
            GeometryReader { g in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if r.now?.lines.isEmpty != false && r.soft.isEmpty { Written(x: r.phase == .saving ? "Finishing" : "Words appear here as you talk.", color: Self.soft) }
                        Page(all: r.now?.lines ?? [])
                        if !r.soft.isEmpty { Written(x: r.soft, color: Self.soft) }
                    }
                    .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .topLeading)
                    .background(Ruled()).background(Self.paper)       // the paper moves with the words
                }
                .defaultScrollAnchor(.bottom).defaultScrollAnchor(.top, for: .alignment)
            }
        }
    }
    private var status: String {
        switch r.phase {
        case .paused: return "Paused"
        case .saving: return "Saving"
        default: return r.talking == "?" && !r.soft.isEmpty ? "Someone is talking" : r.talking.isEmpty || r.talking == "?" ? "Recording" : "\(r.talking) is talking"
        }
    }

    // MARK: The list

    private var list: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Family Recorder").font(Self.hand(27, bold: true)).fixedSize()
                    .overlay(alignment: .bottom) { Canvas { g, s in g.stroke(Pen.line([CGPoint(x: 2, y: 4), CGPoint(x: s.width, y: 5)], 3, 1.2), with: .color(Self.red), style: Pen.nib(2.4)) }.frame(height: 10).offset(y: 3) }
                Spacer()
                if FamilyTies.on { Button { Here.open(FamilyTies.page) } label: { Text("Open Family Ties").font(Self.hand(15)).underline().contentShape(Rectangle()) }.buttonStyle(.plain) }
            }
            .frame(height: 2 * Self.rule).padding(.leading, Self.margin + 14).padding(.trailing, 20)
            notes
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if r.memos.isEmpty { Written(x: Recorder.empty, color: Self.soft) }
                    ForEach(r.memos) { m in NotebookRow(r: r, m: m, open: open == m.id) { open = open == m.id ? nil : m.id } }
                }
                .padding(.top, Self.rule).background(Ruled()).background(Self.paper)
            }
        }
    }

    /// Sticky notes.
    @ViewBuilder private var notes: some View {
        if r.connected == false && !live {
            sticky(r.connecting ? "Say yes in your browser. The page should show the code \(FamilyTies.code())." : "Connect to Family Ties. You do this once. Until then, recordings wait on this \(Here.device).", r.connecting ? "Open again" : "Connect") { r.connect() }
        }
        if let p = r.problem { sticky(p, "OK") { r.problem = nil } }
        if r.micOff {
            sticky(Here.deaf, "Open Settings") {
                Here.microphoneSettings()
            }
        }
    }
    private func sticky(_ t: String, _ b: String, _ act: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Text(t).font(Self.hand(15)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Button(action: act) {
                Text(b).font(Self.hand(16, bold: true)).foregroundStyle(Self.red).padding(.horizontal, 14).padding(.vertical, 6)
                    .background { Canvas { g, s in g.stroke(Pen.box(CGRect(origin: .zero, size: s).insetBy(dx: 3, dy: 3), 8), with: .color(Self.red), style: Pen.nib(1.8)) } }.contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .padding(12).background(Look.c(0xFFE98A).shadow(.drop(color: .black.opacity(0.22), radius: 4, y: 3)))
        .padding(.leading, Self.margin + 14).padding(.trailing, 20).padding(.vertical, 6)
        .modifier(OnRules())
    }

    // MARK: Buttons

    private var keys: some View {
        HStack(spacing: 26) {
            if live {
                small(r.phase == .paused ? "Resume" : "Pause", r.phase == .paused ? .play : .pause) { r.pause() }
            }
            Button { r.toggle() } label: {
                ZStack {
                    Drawn(what: live ? .stop : .mic).frame(width: 108, height: 108)
                    if r.phase == .saving || r.phase == .starting { ProgressView().controlSize(.small).padding(8).background(Self.paper, in: .circle) }
                }
                .contentShape(Circle())
            }
            .buttonStyle(Press()).recordKey(r)
            if live { small("Throw away", .toss) { tossing = true } }
            else { Text(Here.key.isEmpty ? "Tap to record" : "Click or press\nspace to record").lineSpacing(1) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func small(_ name: String, _ w: Drawn.What, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Drawn(what: w).frame(width: 60, height: 60).contentShape(Circle()) }.buttonStyle(Press()).disabled(!talking).opacity(talking ? 1 : 0.4).help(name).accessibilityLabel(name)
    }
}

/// Rounds the height up to whole rules, so what comes below still sits on them.
private struct OnRules: ViewModifier {
    struct Up: Layout {
        func sizeThatFits(proposal p: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let s = subviews[0].sizeThatFits(ProposedViewSize(width: p.width, height: nil))
            return CGSize(width: p.width ?? s.width, height: ceil(s.height / NotebookView.rule) * NotebookView.rule)
        }
        func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews[0].place(at: CGPoint(x: b.midX, y: b.midY), anchor: .center, proposal: ProposedViewSize(width: b.width, height: nil))
        }
    }
    func body(content: Content) -> some View { Up { content } }
}

/// Paper with blue rules and a red margin.
private struct Ruled: View {
    var body: some View {
        Canvas { g, s in
            var p = Path()
            for y in stride(from: NotebookView.rule - 0.5, to: s.height, by: NotebookView.rule) { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: s.width, y: y)) }
            g.stroke(p, with: .color(Look.c(0xB9D0E6)), lineWidth: 1)
            g.fill(Path(CGRect(x: NotebookView.margin, y: 0, width: 1.5, height: s.height)), with: .color(Look.c(0xE58F95)))
        }
        .accessibilityHidden(true)
    }
}

/// Words that sit on the rules, with the time in the margin.
private struct Written: View {
    var time: String?, name: String?
    let x: String
    var color = NotebookView.ink
    private static let high: CGFloat = { let f = CTFontCreateWithName("Noteworthy-Light" as CFString, 17, nil); return ceil(CTFontGetAscent(f) + CTFontGetDescent(f) + CTFontGetLeading(f)) }()
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(time ?? "").font(NotebookView.hand(13)).foregroundStyle(NotebookView.soft).frame(width: NotebookView.margin - 8, alignment: .trailing).padding(.trailing, 22)
            if let name { Text("\(Text(name + ":").font(NotebookView.hand(17, bold: true)).foregroundStyle(NotebookView.red)) \(x)") } else { Text(x) }
        }
        .font(NotebookView.hand(17)).foregroundStyle(color).lineSpacing(NotebookView.rule - Self.high)
        .padding(.bottom, NotebookView.rule - Self.high).padding(.trailing, 20)
        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }
}

private struct Page: View {
    let all: [Memo.Line]
    var body: some View { ForEach(all.indices, id: \.self) { i in Written(time: clock(all[i].a), name: Lines.name(all, i), x: all[i].x) } }
}

private struct NotebookRow: View {
    let r: Recorder, m: Memo, open: Bool, toggle: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button { r.play(m) } label: { Drawn(what: r.playing == m.id ? .halt : .play).frame(width: 44, height: 44).contentShape(Circle()) }
                    .buttonStyle(Press()).disabled(m.state == .recording || r.busy).frame(width: NotebookView.margin).padding(.trailing, 14)
                    .accessibilityLabel(r.playing == m.id ? "Stop" : "Play")
                Button(action: toggle) {
                    VStack(spacing: 0) {
                        HStack { Text(m.made.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())).font(NotebookView.hand(17, bold: true)); Spacer(); Text(clock(m.seconds)) }.frame(height: NotebookView.rule)
                        HStack { Text(m.words.isEmpty ? "No words" : m.words); Spacer(); Text(status).foregroundStyle(r.failed[m.id] == nil ? NotebookView.soft : NotebookView.red).fixedSize() }
                            .font(NotebookView.hand(15)).foregroundStyle(NotebookView.soft).frame(height: NotebookView.rule)
                    }
                    .lineLimit(1).padding(.trailing, 20).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(open ? "Hides the words" : "Shows the words")
            }
            if open {
                if let f = r.failed[m.id] { Written(x: f, color: NotebookView.red) }
                Page(all: m.lines)
                HStack(spacing: 16) {
                    if r.failed[m.id] != nil { act("Try again") { r.retry(m) } }
                    act("Copy words") { Here.copy(Lines.text(m.lines)) }.disabled(m.lines.isEmpty)
                    act("Show file") { Here.show(Shelf.sound(m)) }
                    Spacer(minLength: 0)
                    act("Remove") { r.remove(m) }.disabled(r.sending?.id == m.id)
                        .help(Recorder.removing(m))
                }
                .font(NotebookView.hand(15, bold: true)).frame(height: NotebookView.rule).padding(.leading, NotebookView.margin + 14).padding(.trailing, 20)
            }
            Color.clear.frame(height: NotebookView.rule)
        }
    }
    private func act(_ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Text(t).underline().contentShape(Rectangle()) }.buttonStyle(.plain) }
    private var status: String {
        if r.failed[m.id] != nil { return "Not sent" }
        if m.state == .sent { return "Sent" }
        if let s = r.sending, s.id == m.id { return "Sending \(Int(s.part * 100))%" }
        return FamilyTies.on ? "Waiting" : "On this \(Here.device)"
    }
}

// MARK: Drawing

/// Lines by hand: never quite straight, and the same every time for the same seed.
enum Pen {
    struct Hand { var s: UInt64
        mutating func next(_ j: CGFloat) -> CGFloat { s = s &* 6364136223846793005 &+ 1442695040888963407; return (CGFloat(s >> 40) / CGFloat(1 << 24) * 2 - 1) * j } }
    static func nib(_ w: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }

    static func line(_ pts: [CGPoint], _ seed: UInt64, _ j: CGFloat = 0.7) -> Path {
        var h = Hand(s: seed &* 7919 &+ 13), q: [CGPoint] = []
        for (a, b) in zip(pts, pts.dropFirst()) {
            let n = max(1, Int(hypot(b.x - a.x, b.y - a.y) / 14))
            for k in 0..<n { let t = CGFloat(k) / CGFloat(n); q.append(CGPoint(x: a.x + (b.x - a.x) * t + h.next(j), y: a.y + (b.y - a.y) * t + h.next(j))) }
        }
        if let e = pts.last { q.append(e) }
        return smooth(q)
    }
    static func smooth(_ q: [CGPoint]) -> Path {
        var p = Path(); guard let f = q.first, let e = q.last else { return p }
        p.move(to: f)
        for (a, b) in zip(q.dropFirst(), q.dropFirst(2)) { p.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a) }
        p.addLine(to: e)
        return p
    }
    static func box(_ r: CGRect, _ seed: UInt64) -> Path {
        var p = Path(); let c = [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY)]
        for i in 0..<4 { p.addPath(line([c[i], c[i + 1]], seed + UInt64(i))) }
        return p
    }
    static func ring(_ c: CGPoint, _ r: CGFloat, _ seed: UInt64, turns: CGFloat = 1.08, j: CGFloat = 0.03) -> Path {
        var h = Hand(s: seed &* 104729 &+ 7); let a0 = h.next(3), f = h.next(3), k = h.next(3)
        return smooth((0...Int(48 * turns)).map { i in
            let t = CGFloat(i) / 48 * 2 * .pi
            return CGPoint(x: c.x + r * (1 + j * sin(t * 2 + f) + t * 0.004) * cos(t + a0), y: c.y + r * (1 + j * sin(t * 2 + k) + t * 0.004) * sin(t + a0))
        })
    }
    static func fill(_ r: CGRect, _ seed: UInt64, _ step: CGFloat) -> Path {
        var h = Hand(s: seed), p = Path(), t: CGFloat = 0, k = 0
        p.move(to: r.origin)
        while t < r.width + r.height {
            let a = CGPoint(x: r.minX + min(t, r.width), y: r.minY + max(0, t - r.width)), b = CGPoint(x: r.minX + max(0, t - r.height), y: r.minY + min(t, r.height))
            for q in k % 2 == 0 ? [a, b] : [b, a] { p.addLine(to: CGPoint(x: q.x + h.next(0.9), y: q.y + h.next(0.9))) }
            t += step; k += 1
        }
        return p
    }
}

struct Drawn: View {
    enum What { case play, halt, pause, toss, stop, mic }
    let what: What
    var ink = NotebookView.ink
    var bare = false            // without the ring around it
    var body: some View {
        Canvas { g, s in
            let w = s.width, c = CGPoint(x: w / 2, y: w / 2), ink = GraphicsContext.Shading.color(ink), red = GraphicsContext.Shading.color(NotebookView.red)
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * w, y: y * w) }
            func draw(_ pts: [CGPoint], _ n: UInt64, _ width: CGFloat = 2) { g.stroke(Pen.line(pts, n, 0.4), with: ink, style: Pen.nib(width)) }
            if !bare { switch what {
            case .stop, .mic: g.stroke(Pen.ring(c, w * 0.43, 21, turns: what == .mic ? 3.05 : 2.05), with: red, style: Pen.nib(2.4))
            default: g.stroke(Pen.ring(c, w * 0.42, 5), with: ink, style: Pen.nib(2))
            } }
            switch what {
            case .play:
                var t = Path(); t.move(to: p(0.4, 0.31)); t.addLine(to: p(0.41, 0.69)); t.addLine(to: p(0.71, 0.5)); t.addLine(to: p(0.385, 0.315))
                g.stroke(t, with: ink, style: Pen.nib(2))
            case .halt: g.stroke(Pen.box(CGRect(x: w * 0.36, y: w * 0.36, width: w * 0.28, height: w * 0.28), 4), with: ink, style: Pen.nib(2))
            case .pause: draw([p(0.41, 0.34), p(0.41, 0.66)], 1, 4); draw([p(0.59, 0.34), p(0.59, 0.66)], 2, 4)
            case .toss:
                draw([p(0.31, 0.37), p(0.69, 0.36)], 3); draw([p(0.43, 0.36), p(0.44, 0.29), p(0.56, 0.29), p(0.57, 0.36)], 4)
                draw([p(0.35, 0.38), p(0.39, 0.71)], 5); draw([p(0.39, 0.71), p(0.61, 0.71)], 6); draw([p(0.61, 0.71), p(0.65, 0.38)], 7); draw([p(0.5, 0.46), p(0.5, 0.62)], 8)
            case .stop:
                let q = CGRect(x: w * 0.34, y: w * 0.34, width: w * 0.32, height: w * 0.32)
                g.stroke(Pen.fill(q, 9, 4.2), with: red, style: Pen.nib(2.6)); g.stroke(Pen.box(q, 7), with: red, style: Pen.nib(2.4))
            case .mic:
                g.stroke(Path(roundedRect: CGRect(x: w * 0.415, y: w * 0.26, width: w * 0.17, height: w * 0.29), cornerRadius: w * 0.085), with: ink, style: Pen.nib(2.6))
                g.stroke(Pen.smooth((0...10).map { let t = .pi - CGFloat($0) / 10 * .pi; return CGPoint(x: w * (0.5 + 0.155 * cos(t)), y: w * (0.48 + 0.155 * sin(t))) }), with: ink, style: Pen.nib(2.6))
                draw([p(0.5, 0.64), p(0.5, 0.73)], 13, 2.6); draw([p(0.42, 0.735), p(0.585, 0.73)], 14, 2.6)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The voice as a pen stroke. The paper moves; the pen stays and nods along.
struct Voice: View {
    let levels: [Float], writing: Bool
    var body: some View {
        Canvas { g, s in
            let tip = s.width - 86, high = 4 * NotebookView.rule, mid = s.height - high / 2 + 8, n = 28, step = tip / CGFloat(n)
            let l = levels.suffix(n * 2).map { CGFloat($0) }
            var p = Path(); p.move(to: CGPoint(x: 0, y: mid))
            for i in 0..<n where i * 2 + 1 < l.count {
                let v = max(l[i * 2], l[i * 2 + 1]) * high * 0.4 + 1, x = CGFloat(i) * step
                p.addCurve(to: CGPoint(x: x + step * 0.55, y: mid), control1: CGPoint(x: x + step * 0.3, y: mid - v * 1.3), control2: CGPoint(x: x + step * 0.7, y: mid - v * 1.3))
                p.addCurve(to: CGPoint(x: x + step, y: mid), control1: CGPoint(x: x + step * 0.4, y: mid + v * 1.2), control2: CGPoint(x: x + step * 0.75, y: mid + v * 1.2))
            }
            g.stroke(p, with: .color(NotebookView.ink), style: Pen.nib(2))
            g.translateBy(x: tip + (writing ? 0 : 5), y: mid - (writing ? 0 : 9)); g.rotate(by: .degrees(-52 + (writing ? Double(l.last ?? 0) * 7 : 0)))
            var nib = Path(); nib.move(to: .zero); nib.addLine(to: CGPoint(x: 20, y: -8.5)); nib.addQuadCurve(to: CGPoint(x: 37, y: -9), control: CGPoint(x: 29, y: -10.5))
            nib.addLine(to: CGPoint(x: 37, y: 9)); nib.addQuadCurve(to: CGPoint(x: 20, y: 8.5), control: CGPoint(x: 29, y: 10.5)); nib.closeSubpath()
            g.fill(nib, with: .color(Look.c(0xD9B45B)))
            g.stroke(Path { $0.move(to: CGPoint(x: 2, y: 0)); $0.addLine(to: CGPoint(x: 23, y: 0)) }, with: .color(Look.c(0x4A3410)), lineWidth: 1.3)
            g.fill(Path(ellipseIn: CGRect(x: 22, y: -2, width: 4, height: 4)), with: .color(Look.c(0x4A3410)))
            g.fill(Path(CGRect(x: 36, y: -10, width: 16, height: 20)), with: .color(Look.c(0x22262E)))
            g.fill(Path(roundedRect: CGRect(x: 52, y: -12, width: 170, height: 24), cornerRadius: 4), with: .color(Look.c(0xA3272E)))
            g.stroke(Path { $0.move(to: CGPoint(x: 58, y: -7)); $0.addLine(to: CGPoint(x: 210, y: -7)) }, with: .color(.white.opacity(0.35)), style: Pen.nib(2.4))
        }
    }
}
