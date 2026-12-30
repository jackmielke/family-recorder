import RecorderCore
import SwiftUI

/// Night radio: a wooden set with a lit dial. The needle counts the seconds.
struct RadioView: View {
    let r: Recorder
    @State private var tossing = false
    static let bark = Look.c(0x3A1D10), red = Look.c(0xA31C0C)
    static func font(_ s: CGFloat, _ b: Bool) -> Font { .custom(b ? "Futura-Bold" : "Futura-Medium", fixedSize: b ? s * 0.94 : s) }
    private let s = Style(ink: Look.c(0xFBE6C4), dim: Look.c(0xD9B684), accent: Look.c(0xFFC164), font: font, size: 16.5)

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Glass()
                if r.live { Bars(levels: r.levels) }
                GeometryReader { g in
                    Rectangle().fill(Self.red).frame(width: 3).padding(.vertical, 8)
                        .offset(x: 18 + (g.size.width - 36) * (r.live ? r.seconds.truncatingRemainder(dividingBy: 60) / 60 : 0) - 1.5)
                }
            }
            .frame(height: r.live ? 122 : 78).padding(7).background(Look.c(0x1F0F08), in: .rect(cornerRadius: 13)).accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline) {
                Text(r.live ? r.doing : "Family Recorder").font(Self.font(r.live ? 18 : 25, false))
                Spacer()
                if r.live { Text(clock(r.seconds)).font(Self.font(22, false)).monospacedDigit() }
            }
            Notes(r: r, s: s, back: Look.c(0xF0B14E), ink: Self.bark)
            Group {
                if r.live { Said(r: r, s: s) }
                else {
                    Shelved(r: r, s: s) { _, on in Image(systemName: on ? "stop.fill" : "play.fill").font(.system(size: 14)).foregroundStyle(Self.bark).frame(width: 42, height: 42).background(Ivory(deep: 3)).padding(.bottom, 3) }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Cloth()).clipShape(.rect(cornerRadius: 10))
            HStack(spacing: 34) {
                if r.live { side(false) { r.pause() } }
                Button { r.toggle() } label: { Sign(r: r, ink: Self.red, size: 38).frame(width: 96, height: 96).background(Ivory(deep: 6)) }.buttonStyle(Press()).recordKey(r)
                if r.live { side(true) { tossing = true } }
            }
            .padding(.top, 4)
            if !r.live { Text(Here.press).font(Self.font(16, false)).padding(.top, 2) }
        }
        .foregroundStyle(s.ink).padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 24)
        .background { Wood().ignoresSafeArea() }
        .asksBeforeTossing(r, $tossing)
    }
    private func side(_ toss: Bool, _ act: @escaping () -> Void) -> some View {
        Side(r: r, toss: toss, act: act) { Image(systemName: $0).font(.system(size: 18)).foregroundStyle(Self.bark).frame(width: 54, height: 54).background(Ivory(deep: 5)) }
    }

    struct Ivory: View {
        let deep: CGFloat
        var body: some View {
            Circle().fill(RadialGradient(colors: [Look.c(0xFFF6E0), Look.c(0xDCC59B)], center: UnitPoint(x: 0.4, y: 0.3), startRadius: 0, endRadius: 70))
                .background { Circle().fill(Look.c(0x8F7748)).offset(y: deep).shadow(color: .black.opacity(0.4), radius: 6, y: 5) }
        }
    }
    struct Wood: View {
        var body: some View {
            Canvas { g, s in
                g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(Gradient(colors: [Look.c(0x5E341E), Look.c(0x3A1D10)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height)))
                var h = Pen.Hand(s: 41), x: CGFloat = 0
                while x < s.width {
                    let sway = h.next(4), w = 1.5 + abs(h.next(1.5)), dark = h.next(1) > -0.4
                    var p = Path(); p.move(to: CGPoint(x: x, y: 0))
                    p.addCurve(to: CGPoint(x: x + sway, y: s.height), control1: CGPoint(x: x + sway + 3, y: s.height * 0.3), control2: CGPoint(x: x - sway, y: s.height * 0.7))
                    g.stroke(p, with: .color(dark ? .black.opacity(0.13) : Look.c(0xFFBE78).opacity(0.06)), lineWidth: w)
                    x += 5 + abs(h.next(5))
                }
            }
            .accessibilityHidden(true)
        }
    }
    private struct Cloth: View {
        var body: some View {
            Canvas { g, s in
                g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Look.c(0x2A160C)))
                for y in stride(from: 0, to: s.height, by: 4) { g.fill(Path(CGRect(x: 0, y: y, width: s.width, height: 1)), with: .color(Look.c(0xFFD296).opacity(0.07))) }
                g.fill(Path(CGRect(x: 0, y: 0, width: s.width, height: 9)), with: .linearGradient(Gradient(colors: [.black.opacity(0.4), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: 9)))
            }
        }
    }
    struct Glass: View {
        var body: some View {
            Canvas { g, s in
                g.fill(Path(roundedRect: CGRect(origin: .zero, size: s), cornerRadius: 8), with: .radialGradient(Gradient(colors: [Look.c(0xFFCF7A), Look.c(0xD98A2B)]), center: CGPoint(x: s.width / 2, y: s.height / 2), startRadius: 0, endRadius: s.width * 0.6))
                let y: CGFloat = 38
                for i in 0...60 {
                    let x = 18 + (s.width - 36) * CGFloat(i) / 60, big = i % 10 == 0
                    g.fill(Path(CGRect(x: x - (big ? 1 : 0.6), y: y, width: big ? 2 : 1.2, height: big ? 16 : i % 5 == 0 ? 10 : 6)), with: .color(RadioView.bark))
                    if big { g.draw(Text("\(i)").font(RadioView.font(14, false)).foregroundStyle(RadioView.bark), at: CGPoint(x: x, y: y - 14)) }
                }
            }
        }
    }
    struct Bars: View {
        let levels: [Float]
        var body: some View {
            Canvas { g, s in
                let step = (s.width - 36) / CGFloat(levels.count - 1), mid = s.height * 0.77
                var p = Path()
                for (i, v) in levels.enumerated() { let x = 18 + CGFloat(i) * step, h = 1 + CGFloat(v) * 18; p.move(to: CGPoint(x: x, y: mid - h)); p.addLine(to: CGPoint(x: x, y: mid + h)) }
                g.stroke(p, with: .color(RadioView.bark), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        }
    }
}
