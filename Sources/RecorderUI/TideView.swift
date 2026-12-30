import RecorderCore
import SwiftUI

/// Tide: a low sun over the sea, and the sea rises with the voice.
struct TideView: View {
    let r: Recorder
    @State private var tossing = false
    static let deep = Look.c(0x1D444E), foam = Look.c(0xF6EBDC), sun = Look.c(0xD9583B)
    static func font(_ s: CGFloat, _ b: Bool) -> Font { .custom(b ? "AvenirNext-DemiBold" : "AvenirNext-Medium", fixedSize: s) }
    private let s = Style(ink: foam, dim: Look.c(0xB9D3CF), accent: Look.c(0xF2B891), font: font)

    var body: some View {
        GeometryReader { g in
            let sea = min(370, g.size.height * 0.56)
            VStack(spacing: 0) {
                ZStack {
                    VStack(spacing: 0) {
                        if !r.live { Text("Family Recorder").font(Self.font(27, true)).foregroundStyle(Look.c(0x1D3A42)).padding(.top, 6) }
                        Spacer(minLength: 0)
                    }
                    Button { r.toggle() } label: {
                        Circle().fill(Self.sun).overlay { Sign(r: r, ink: Look.c(0xFFF4E6)) }
                            .frame(width: 112, height: 112).padding(12).background(Self.sun.opacity(0.22), in: .circle).contentShape(Circle())
                    }
                    .buttonStyle(Press()).recordKey(r).offset(y: r.live ? -sea * 0.14 : -sea * 0.06)
                }
                .frame(height: sea).frame(maxWidth: .infinity)
                VStack(spacing: 14) {
                    Notes(r: r, s: s, back: Self.foam, ink: Self.deep)
                    if r.live {
                        HStack {
                            side(false) { r.pause() }
                            Spacer()
                            VStack(spacing: 0) { Text(clock(r.seconds)).font(Self.font(30, true)).monospacedDigit(); Text(r.doing).font(Self.font(15, false)).foregroundStyle(s.dim) }
                            Spacer()
                            side(true) { tossing = true }
                        }
                        Said(r: r, s: s)
                    } else {
                        Text(Here.press).font(Self.font(15, false)).foregroundStyle(s.dim)
                        Shelved(r: r, s: s) { _, on in
                            Image(systemName: on ? "stop.fill" : "play.fill").foregroundStyle(Self.foam).frame(width: 44, height: 44).background(Look.c(0x417379), in: .circle)
                        }
                    }
                }
                .foregroundStyle(Self.foam).padding(.horizontal, 24).padding(.bottom, 12)
            }
            .background(alignment: .top) { Moving(r: r) { t, v in Sea(t: t, v: v, line: sea + g.safeAreaInsets.top) }.ignoresSafeArea().accessibilityHidden(true) }
        }
        .background(Self.deep.ignoresSafeArea())
        .asksBeforeTossing(r, $tossing)
    }
    private func side(_ toss: Bool, _ act: @escaping () -> Void) -> some View {
        Side(r: r, toss: toss, act: act) { Image(systemName: $0).font(.system(size: 17)).foregroundStyle(Self.deep).frame(width: 48, height: 48).background(Self.foam, in: .circle) }
    }

    struct Sea: View {
        let t: Double, v: CGFloat, line: CGFloat
        private static let water: [UInt32] = [0x9DBAB3, 0x6B9A99, 0x417379, 0x1D444E]
        var body: some View {
            Canvas { g, s in
                let low = line
                g.fill(Path(CGRect(x: 0, y: 0, width: s.width, height: low)), with: .color(Look.c(0xEFCFAE)))
                g.fill(Path(CGRect(x: 0, y: low * 0.42, width: s.width, height: low)), with: .color(Look.c(0xEAB98F)))
                for (i, c) in Self.water.enumerated() {
                    let d = Double(i), high: CGFloat = 5 + v * 15, chop: CGFloat = v * 7
                    let top: CGFloat = low * (0.66 + 0.105 * CGFloat(i)) - v * 16
                    let slow = 0.016 + 0.004 * d, from = d * 1.9 + t * (0.9 - d * 0.13), quick = d - t * 1.7
                    var p = Path(); p.move(to: CGPoint(x: 0, y: s.height))
                    for x in stride(from: 0, through: s.width + 6, by: 6) {
                        let a = CGFloat(sin(Double(x) * slow + from)), b = CGFloat(sin(Double(x) * 0.041 + quick))
                        p.addLine(to: CGPoint(x: x, y: top + a * high + b * chop))
                    }
                    p.addLine(to: CGPoint(x: s.width + 6, y: s.height)); p.closeSubpath()
                    g.fill(p, with: .color(Look.c(c)))
                }
            }
        }
    }
}
