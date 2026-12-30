import RecorderCore
import SwiftUI

/// Pencil sketch: a tape machine drawn on graph paper. Its reels turn and its needle jumps with the voice.
struct PencilView: View {
    let r: Recorder
    @State private var tossing = false
    static let lead = Look.c(0x3B3F45), sheet = Look.c(0xF3F7F3), red = Look.c(0xC0392F), pale = Look.c(0x565C63)
    static func font(_ s: CGFloat, _ b: Bool) -> Font { .custom("BradleyHandITCTT-Bold", fixedSize: s) }
    private let s = Style(ink: lead, dim: pale, accent: red, font: font, size: 18)

    var body: some View {
        GeometryReader { g in
            let wide = min(g.size.width - 44, g.size.height * (r.live ? 0.62 : 0.56))
            VStack(alignment: .leading, spacing: 12) {
                if r.live {
                    machine(wide)
                    HStack(alignment: .firstTextBaseline) { Text(clock(r.seconds)).font(Self.font(34, true)).monospacedDigit(); Spacer(); Text(r.doing).font(Self.font(18, true)) }
                    Notes(r: r, s: s, back: Look.c(0xFFE98A), ink: Self.lead, round: 3)
                    Said(r: r, s: s)
                    HStack(spacing: 30) {
                        Button { r.pause() } label: { Drawn(what: r.phase == .paused ? .play : .pause, ink: Self.lead).frame(width: 62, height: 62) }
                            .buttonStyle(Press()).disabled(!r.talkable).opacity(r.talkable ? 1 : 0.4).accessibilityLabel(r.phase == .paused ? "Resume" : "Pause")
                        key(96)
                        Button { tossing = true } label: { Drawn(what: .toss, ink: Self.lead).frame(width: 62, height: 62) }
                            .buttonStyle(Press()).disabled(!r.talkable).opacity(r.talkable ? 1 : 0.4).accessibilityLabel("Throw away")
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Text("Family Recorder").font(Self.font(30, true))
                    Notes(r: r, s: s, back: Look.c(0xFFE98A), ink: Self.lead, round: 3)
                    Shelved(r: r, s: s, gap: 14) { _, on in Drawn(what: on ? .halt : .play, ink: Self.lead).frame(width: 46, height: 46) }
                    machine(wide)
                    HStack(spacing: 18) { key(200); Text(Here.key.isEmpty ? "Press the red key to record." : "Press the red key or space to record.").font(Self.font(17, true)).fixedSize(horizontal: false, vertical: true) }
                }
            }
            .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 16)
        }
        .foregroundStyle(Self.lead)
        .background { Graph().ignoresSafeArea() }
        .asksBeforeTossing(r, $tossing)
    }

    private func key(_ w: CGFloat) -> some View {
        Button { r.toggle() } label: {
            ZStack {
                Canvas { g, s in
                    let b = CGRect(origin: .zero, size: s).insetBy(dx: 5, dy: 5)
                    g.stroke(Pen.fill(b, 31, 5.5), with: .color(Self.red.opacity(0.85)), style: Pen.nib(3))
                    g.stroke(Pen.box(b, 35), with: .color(Self.red), style: Pen.nib(2.7))
                }
                if r.live {
                    Canvas { g, s in let b = CGRect(origin: .zero, size: s).insetBy(dx: 2, dy: 2); g.fill(Path(b), with: .color(Self.sheet)); g.stroke(Pen.box(b, 33), with: .color(Self.lead), style: Pen.nib(2.4)) }.frame(width: 36, height: 36)
                } else {
                    Canvas { g, s in let c = CGPoint(x: s.width / 2, y: s.width / 2); g.fill(Path(ellipseIn: CGRect(origin: .zero, size: s).insetBy(dx: 3, dy: 3)), with: .color(Self.sheet)); g.stroke(Pen.ring(c, s.width / 2 - 3, 44), with: .color(Self.lead), style: Pen.nib(1.8)) }.frame(width: 68, height: 68)
                    Drawn(what: .mic, ink: Self.lead, bare: true).frame(width: 70, height: 70)
                }
                if r.waiting { ProgressView().controlSize(.small).padding(8).background(Self.sheet, in: .circle) }
            }
            .frame(width: w, height: 92)
        }
        .buttonStyle(Press()).recordKey(r)
    }

    /// Drawn in a space of 412 by 236. What doesn't move is drawn once.
    func machine(_ w: CGFloat) -> some View {
        let k = w / 412
        return ZStack(alignment: .topLeading) {
            Case()
            Moving(r: r) { t, v in
                ZStack(alignment: .topLeading) {
                    Reel(seed: 0).rotationEffect(.degrees(-t.truncatingRemainder(dividingBy: 5) * 72)).position(x: 116, y: 96)
                    Reel(seed: 1).rotationEffect(.degrees(-t.truncatingRemainder(dividingBy: 4) * 90)).position(x: 296, y: 96)
                    Capsule().fill(Self.red).frame(width: 2.4, height: 21).offset(y: -10.5).rotationEffect(.degrees(-56 + Double(min(1, v * 1.3)) * 112)).position(x: 348, y: 198)
                        .animation(.smooth(duration: 0.12), value: v)
                }
            }
        }
        .frame(width: 412, height: 236).scaleEffect(k, anchor: .topLeading).frame(width: w, height: 236 * k, alignment: .topLeading)
        .frame(maxWidth: .infinity).accessibilityHidden(true)
    }
    private struct Case: View {
        var body: some View {
            Canvas { g, _ in
                let ink = GraphicsContext.Shading.color(PencilView.lead), thin = GraphicsContext.Shading.color(Look.c(0x7D838A))
                func box(_ r: CGRect, _ n: UInt64, _ w: CGFloat) {
                    g.stroke(Pen.box(r, n), with: ink, style: Pen.nib(w)); g.stroke(Pen.line([CGPoint(x: r.minX - 2, y: r.minY + 1), CGPoint(x: r.maxX + 3, y: r.minY - 1)], n + 50), with: ink, style: Pen.nib(w * 0.5))
                }
                g.stroke(Pen.fill(CGRect(x: 30, y: 214, width: 352, height: 16), 77, 7), with: thin, style: Pen.nib(1.3))
                g.fill(Path(CGRect(x: 20, y: 20, width: 372, height: 194)), with: .color(PencilView.sheet))
                box(CGRect(x: 20, y: 20, width: 372, height: 194), 1, 2.8)
                for (i, (x, R)) in [(116.0, 62.0), (296.0, 44.0)].enumerated() {
                    let c = CGPoint(x: x, y: 96), n = UInt64(i)
                    g.stroke(Pen.ring(c, 64, 60 + n, turns: 1.15, j: 0.012), with: ink, style: Pen.nib(2.2)); g.stroke(Pen.ring(c, R, 70 + n, j: 0.012), with: ink, style: Pen.nib(1.4))
                    for j in 0..<5 where R - 5 - Double(j) * 6 > 16 { g.stroke(Pen.ring(c, R - 5 - Double(j) * 6, 80 + n * 9 + UInt64(j), turns: 1, j: 0.01), with: thin, style: Pen.nib(1)) }
                }
                g.stroke(Pen.line([CGPoint(x: 140, y: 155), CGPoint(x: 180, y: 176), CGPoint(x: 232, y: 176), CGPoint(x: 270, y: 132)], 5), with: ink, style: Pen.nib(1.8))
                box(CGRect(x: 184, y: 166, width: 44, height: 24), 15, 2); g.stroke(Pen.fill(CGRect(x: 187, y: 169, width: 38, height: 18), 6, 5), with: thin, style: Pen.nib(1.4))
                box(CGRect(x: 318, y: 172, width: 60, height: 28), 16, 1.6)
                for j in 0..<7 {
                    let t = Double.pi * (1.15 + Double(j) * 0.117)
                    g.stroke(Path { $0.move(to: CGPoint(x: 348 + 24 * cos(t), y: 198 + 22 * sin(t))); $0.addLine(to: CGPoint(x: 348 + 19 * cos(t), y: 198 + 17 * sin(t))) }, with: ink, style: Pen.nib(1.1))
                }
            }
        }
    }
    private struct Reel: View {
        let seed: UInt64
        var body: some View {
            Canvas { g, s in
                let c = CGPoint(x: 34, y: 34), ink = GraphicsContext.Shading.color(PencilView.lead)
                g.fill(Path(ellipseIn: CGRect(x: 21, y: 21, width: 26, height: 26)), with: .color(PencilView.sheet)); g.stroke(Pen.ring(c, 13, 90 + seed, j: 0.02), with: ink, style: Pen.nib(2))
                for j in 0..<3 {
                    let t = Double(j) * 2.094 + 0.4 + Double(seed) * 0.3
                    g.stroke(Pen.line([CGPoint(x: 34 + 15 * cos(t), y: 34 + 15 * sin(t)), CGPoint(x: 34 + 30 * cos(t), y: 34 + 30 * sin(t))], UInt64(j) + seed * 5, 0.4), with: ink, style: Pen.nib(3.6))
                }
            }
            .frame(width: 68, height: 68)
        }
    }
    struct Graph: View {
        var body: some View {
            Canvas { g, s in
                g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(PencilView.sheet))
                var p = Path()
                for x in stride(from: 0.5, to: s.width, by: 20) { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: s.height)) }
                for y in stride(from: 0.5, to: s.height, by: 20) { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: s.width, y: y)) }
                g.stroke(p, with: .color(Look.c(0xCFDFD6)), lineWidth: 1)
            }
            .accessibilityHidden(true)
        }
    }
}
