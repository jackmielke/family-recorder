import RecorderCore
import SwiftUI

/// Long player: a big record that turns while recording, with the voice cut into its outer groove.
struct PlayerView: View {
    let r: Recorder
    @State private var tossing = false
    static let ink = Look.c(0x241A12), cream = Look.c(0xFFF1D6), label = Look.c(0xB7402A), back = Look.c(0xD8A748)
    static func font(_ s: CGFloat, _ b: Bool) -> Font { .custom(b ? "AvenirNextCondensed-Bold" : "AvenirNextCondensed-Medium", fixedSize: s) }
    private let s = Style(ink: ink, dim: Look.c(0x5C431C), accent: Look.c(0x7A2415), font: font, size: 18)

    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width * 0.96, g.size.height * 0.66), idle = min(g.size.width * 0.86, g.size.height * 0.6)
            if r.live {
                ZStack(alignment: .topLeading) {
                    disc(d).offset(x: g.size.width - d * 0.8, y: -d * 0.17)
                    VStack(alignment: .leading, spacing: 12) {
                        side(false) { r.pause() }
                        side(true) { tossing = true }
                    }
                    .padding(.top, 12).padding(.leading, 24)
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: d * 0.6).allowsHitTesting(false)
                        Text(clock(r.seconds)).font(Self.font(62, true)).monospacedDigit().frame(height: 62)
                        Text(r.doing).font(Self.font(19, false)).padding(.bottom, 14)
                        Notes(r: r, s: s, back: Self.ink, ink: Self.cream, round: 6)
                        Said(r: r, s: s)
                    }
                    .padding(.horizontal, 24).padding(.bottom, 12)
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Family Recorder").font(Self.font(40, true)).frame(height: 44)
                    Notes(r: r, s: s, back: Self.ink, ink: Self.cream, round: 6)
                    Shelved(r: r, s: s) { m, on in Sleeve(m: m, on: on) }
                }
                .padding(.horizontal, 24).padding(.bottom, idle * 0.7).frame(maxHeight: .infinity, alignment: .top)
                .overlay(alignment: .bottom) { disc(idle).offset(y: idle * 0.33) }
            }
        }
        .foregroundStyle(Self.ink).background(Self.back.ignoresSafeArea())
        .asksBeforeTossing(r, $tossing)
    }
    private func disc(_ d: CGFloat) -> some View {
        ZStack {
            Vinyl().allowsHitTesting(false)
            Moving(r: r) { t, _ in Cut(levels: r.live ? r.levels : []).rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 6) * 60)) }.allowsHitTesting(false)
            Button { r.toggle() } label: {
                Circle().fill(Self.label).overlay { Sign(r: r, ink: Self.cream) }.contentShape(Circle())
            }
            .buttonStyle(Press()).recordKey(r).frame(width: d * 0.32, height: d * 0.32)
        }
        .frame(width: d, height: d)
    }
    private func side(_ toss: Bool, _ act: @escaping () -> Void) -> some View {
        Side(r: r, toss: toss, act: act) { Image(systemName: $0).font(.system(size: 17)).foregroundStyle(Self.cream).frame(width: 50, height: 50).background(Self.ink, in: .circle) }
    }

    /// The record itself, with light that stays where it is.
    struct Vinyl: View {
        var body: some View {
            Canvas { g, s in
                let c = s.width / 2, at = CGPoint(x: c, y: c)
                func ring(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c - r, y: c - r, width: 2 * r, height: 2 * r)) }
                g.fill(ring(c), with: .color(Look.c(0x1F1B1A)))
                let step: [CGFloat] = s.width > 150 ? [3, 4, 4, 9, 3, 4, 3, 4, 4, 3, 9, 4] : [4]
                var R = c - 6, k = 0
                while R > c * 0.36 { g.stroke(ring(R), with: .color(Look.c([0x35302E, 0x2B2624, 0x453E3B][k * 7 % 3])), lineWidth: 1.2); R -= step[k % step.count]; k += 1 }
                for (a, w, o) in [(-112.0, 26.0, 0.10), (62.0, 24.0, 0.08)] {
                    var p = Path(); p.move(to: at); p.addArc(center: at, radius: c, startAngle: .degrees(a), endAngle: .degrees(a + w), clockwise: false); p.closeSubpath()
                    g.fill(p, with: .color(.white.opacity(o)))
                }
            }
        }
    }
    /// The last seconds of sound, as the groove being cut.
    struct Cut: View {
        let levels: [Float]
        var body: some View {
            Canvas { g, s in
                guard levels.contains(where: { $0 > 0 }) else { return }
                let c = s.width / 2, n = levels.count
                var p = Path()
                for i in 0...(n * 6) {
                    let v = CGFloat(levels[min(n - 1, i / 6)]), t = Double(i) / Double(n * 6) * 5.2 - .pi / 2
                    let R = c * 0.76 + (i % 2 == 0 ? 1 : -1) * v * v * c * 0.12
                    let q = CGPoint(x: c + R * CGFloat(cos(t)), y: c + R * CGFloat(sin(t)))
                    if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                }
                g.stroke(p, with: .color(Look.c(0xE9B957)), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
            }
        }
    }
    /// Each recording has its own cover, always the same one.
    private struct Sleeve: View {
        let m: Memo, on: Bool
        var body: some View {
            let k = Int(m.id.prefix(4), radix: 16) ?? 0
            ZStack(alignment: .leading) {
                Vinyl().frame(width: 58, height: 58).overlay(Circle().fill(PlayerView.back).frame(width: 18, height: 18)).offset(x: on ? 34 : 22)
                Canvas { g, s in
                    let w = s.width, sets: [[UInt32]] = [[0x2F5D62, 0xE9D9B4, 0xB7402A], [0xB7402A, 0xE9D9B4, 0x241A12], [0xE9D9B4, 0x4C5A34, 0xB7402A], [0x241A12, 0xD9583B, 0xE9D9B4]]
                    let c = sets[k / 4 % 4].map { GraphicsContext.Shading.color(Look.c($0)) }
                    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: (x - r) * w, y: (y - r) * w, width: 2 * r * w, height: 2 * r * w)) }
                    func box(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat) -> Path { Path(CGRect(x: x * w, y: y * w, width: a * w, height: b * w)) }
                    g.fill(box(0, 0, 1, 1), with: c[0])
                    switch k % 4 {
                    case 0: g.fill(dot(0.5, 0.5, 0.35), with: c[1]); g.fill(dot(0.5, 0.65, 0.19), with: c[2])
                    case 1: for (y, h) in [(0.7, 0.3), (0.54, 0.1), (0.38, 0.08), (0.25, 0.05)] { g.fill(box(0, y, 1, h), with: c[1]) }
                    case 2: g.fill(box(0, 0, 0.5, 0.5), with: c[1]); g.fill(box(0.5, 0.5, 0.5, 0.5), with: c[1]); g.fill(dot(0.75, 0.25, 0.16), with: c[2])
                    default: for (i, r) in [0.46, 0.34, 0.22, 0.1].enumerated() { g.fill(dot(0.5, 1, r * 1.8), with: c[i % 2 == 0 ? 1 : 0]) }
                    }
                }
                .frame(width: 60, height: 60).shadow(color: .black.opacity(0.35), radius: 3, x: 2)
                Image(systemName: on ? "stop.fill" : "play.fill").font(.system(size: 12)).foregroundStyle(PlayerView.cream).frame(width: 28, height: 28).background(PlayerView.ink, in: .circle).offset(x: 16)
            }
            .frame(width: 92, height: 62, alignment: .leading)
        }
    }
}
