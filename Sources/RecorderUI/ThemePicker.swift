import RecorderCore
import SwiftUI

/// All themes side by side, each one the real app in small, recording a made-up conversation.
struct ThemePicker: View {
    let chosen: Theme
    /// nil: keep the one there was
    let done: (Theme?) -> Void
    @State private var at: Theme?
    @State private var sample = Recorder.sample()
    @Environment(\.accessibilityReduceMotion) private var still

    init(chosen: Theme, done: @escaping (Theme?) -> Void) { self.chosen = chosen; self.done = done }
    private var here: Theme { at ?? chosen }
    private static let full = CGSize(width: 400, height: 640)

    var body: some View {
        GeometryReader { g in
            let k = min((g.size.width - 104) / Self.full.width, (g.size.height - 190) / Self.full.height), w = Self.full.width * k, h = Self.full.height * k
            VStack(spacing: 0) {
                Text("Themes").font(.system(size: 22, weight: .semibold)).frame(height: 44)
                Spacer(minLength: 0)
                ScrollViewReader { to in ScrollView(.horizontal) {
                    LazyHStack(spacing: 18) {
                        ForEach(Theme.allCases) { t in
                            Button { if t == here { done(t) } else { go(t) } } label: { card(t, k) }
                                .buttonStyle(Press()).accessibilityLabel(t.rawValue).accessibilityAddTraits(t == chosen ? .isSelected : [])
                                .id(t).scrollTransition(.interactive, axis: .horizontal) { [still] c, p in
                                    c.scaleEffect(1 - abs(p.value) * 0.12, anchor: p.value < 0 ? .trailing : .leading)
                                        .rotation3DEffect(.degrees(still ? 0 : p.value * -18), axis: (0, 1, 0), anchor: p.value < 0 ? .trailing : .leading, perspective: 0.6)
                                }
                        }
                    }
                    .scrollTargetLayout().padding(.horizontal, (g.size.width - w) / 2)
                }
                .scrollTargetBehavior(Middle(step: w + 18)).scrollPosition(id: $at, anchor: .center).scrollIndicators(.hidden).scrollClipDisabled()
                .frame(height: h)
                .task { to.scrollTo(chosen, anchor: .center) } }        // the position alone moves only when it changes
                Spacer(minLength: 0)
                VStack(spacing: 3) {
                    Text(here.rawValue).font(.system(size: 20, weight: .semibold))
                    Text(here.line).font(.system(size: 15)).opacity(0.85)
                }
                .id(here).transition(.opacity)
                HStack(spacing: 14) {
                    arrow("chevron.left", "Previous theme", -1).keyboardShortcut(.leftArrow, modifiers: [])
                    Button { done(here) } label: {
                        Text(here == chosen ? "Keep this one" : "Use this one").font(.system(size: 16, weight: .semibold)).foregroundStyle(Look.ink).frame(width: 156, height: 44).background(.white, in: .capsule).contentShape(Capsule())
                    }
                    .buttonStyle(Press()).keyboardShortcut(.defaultAction)
                    arrow("chevron.right", "Next theme", 1).keyboardShortcut(.rightArrow, modifiers: [])
                }
                .padding(.top, 12).padding(.bottom, 20)
            }
            .foregroundStyle(.white).frame(maxWidth: .infinity)
        }
        .background { here.wall.ignoresSafeArea() }
        .animation(.smooth(duration: 0.4), value: here)
        .background { Button("Close") { done(nil) }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
        .task { await sample.act() }
    }

    private func card(_ t: Theme, _ k: CGFloat) -> some View {
        t.view(sample).environment(\.sample, true).safeAreaPadding(.top, 14)
            .frame(width: Self.full.width, height: Self.full.height).background(t.back)
            .allowsHitTesting(false).accessibilityHidden(true)
            .clipShape(.rect(cornerRadius: 26))
            .scaleEffect(k).frame(width: Self.full.width * k, height: Self.full.height * k)
            .shadow(color: .black.opacity(0.35), radius: 16, y: 10)
            .overlay(alignment: .topTrailing) {
                if t == chosen { Image(systemName: "checkmark.circle.fill").font(.system(size: 26)).symbolRenderingMode(.palette).foregroundStyle(t.wall, .white).padding(-8) }
            }
    }
    private func go(_ t: Theme) { withAnimation(.smooth(duration: 0.4)) { at = t } }
    private func arrow(_ icon: String, _ name: String, _ by: Int) -> some View {
        let all = Theme.allCases, i = all.firstIndex(of: here)! + by, ok = all.indices.contains(i)
        return Button { if ok { go(all[i]) } } label: { Image(systemName: icon).font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44).background(.white.opacity(0.18), in: .circle).contentShape(Circle()) }
            .buttonStyle(Press()).disabled(!ok).opacity(ok ? 1 : 0.3).accessibilityLabel(name)
    }
}

/// Stops with a card in the middle. The first card is in the middle at 0, so every stop is a whole number of steps.
private struct Middle: ScrollTargetBehavior {
    let step: CGFloat
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let from = (context.originalTarget.rect.minX / step).rounded(), to = (target.rect.minX / step).rounded()
        // one swipe, one or two cards: a hard flick shouldn't run past them all
        target.rect.origin.x = max(0, min(max(to, from - 2), from + 2)) * step
        target.anchor = nil
    }
}

extension Theme {
    /// What shows above the top of the small picture, where the window's title bar would be.
    var back: Color {
        switch self {
        case .field: return Look.c(0xE6E8E7)
        case .notebook: return NotebookView.paper
        case .tide: return Look.c(0xEFCFAE)
        case .player: return Look.c(0xD8A748)
        case .pencil: return PencilView.sheet
        case .radio: return Look.c(0x5E341E)
        case .paper: return Look.paper
        }
    }
}

extension Recorder {
    /// A recorder that only pretends. The words are made up; nothing is recorded, kept or sent.
    static func sample() -> Recorder {
        let r = Recorder()
        r.phase = .recording; r.connected = true; r.seconds = 21
        var m = Memo(); m.lines = [.init(a: 2, x: "The pipes froze that winter, so everybody slept in the kitchen.", p: "Rose"), .init(a: 9, x: "Dad kept the stove going all night.", p: "Walt")]
        r.now = m; r.soft = "My favorite was the one about the"; r.talking = "Walt"
        for i in r.levels.indices { r.levels[i] = Recorder.pretend(Double(i)) }
        return r
    }
    private static func pretend(_ t: Double) -> Float { Float(max(0.04, min(1, 0.42 + 0.3 * sin(t * 0.33) + 0.26 * sin(t * 1.9) * sin(t * 0.21)))) }
    func act() async {
        var t = Double(levels.count)
        while !Task.isCancelled {
            levels.removeFirst(); levels.append(Self.pretend(t)); t += 1; seconds += 0.085
            try? await Task.sleep(for: .milliseconds(85))
        }
    }
}
