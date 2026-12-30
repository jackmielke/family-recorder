import RecorderCore
import SwiftUI

/// Colors and letters of a look, for the parts that work the same in each.
struct Style {
    var ink, dim, accent: Color
    var font: (CGFloat, Bool) -> Font
    var size: CGFloat = 17
}

/// What was said so far, kept at the last words.
struct Said: View {
    let r: Recorder, s: Style
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                if r.now?.lines.isEmpty != false && r.soft.isEmpty { Text(r.phase == .saving ? "Finishing" : "Words appear here as you talk.").foregroundStyle(s.dim) }
                Talk(all: r.now?.lines ?? [], s: s)
                if !r.soft.isEmpty { Text(r.soft).foregroundStyle(s.dim) }
            }
            .font(s.font(s.size, false)).foregroundStyle(s.ink).frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(.bottom).defaultScrollAnchor(.top, for: .alignment).scrollIndicators(.hidden)
    }
}
struct Talk: View {
    let all: [Memo.Line], s: Style
    var body: some View {
        ForEach(all.indices, id: \.self) { i in
            VStack(alignment: .leading, spacing: 1) {
                if let n = Lines.name(all, i) { Text(n).font(s.font(s.size - 2, true)).foregroundStyle(all[i].p == "" ? s.dim : s.accent) }
                Text(all[i].x).textSelection(.enabled)
            }
        }
    }
}

/// The recordings. `play` draws what stands in front of each one: (recording, is it playing).
struct Shelved<P: View>: View {
    let r: Recorder, s: Style
    var gap: CGFloat = 18
    @ViewBuilder let play: (Memo, Bool) -> P
    @State private var open: String?
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: gap) {
                if r.memos.isEmpty { Text(Recorder.empty).font(s.font(s.size, false)).foregroundStyle(s.dim).fixedSize(horizontal: false, vertical: true) }
                ForEach(r.memos) { m in row(m) }
                if FamilyTies.on { act("Open Family Ties") { Here.open(FamilyTies.page) }.font(s.font(s.size - 3, false)).foregroundStyle(s.dim) }
            }
            .foregroundStyle(s.ink).padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
    }
    private func row(_ m: Memo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Button { r.play(m) } label: { play(m, r.playing == m.id) }.buttonStyle(Press()).disabled(m.state == .recording || r.busy).accessibilityLabel(r.playing == m.id ? "Stop" : "Play")
                Button { withAnimation(.smooth(duration: 0.25)) { open = open == m.id ? nil : m.id } } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(m.when).font(s.font(s.size, true))
                            Text(m.words.isEmpty ? "No words" : m.words).font(s.font(s.size - 3, false)).foregroundStyle(s.dim)
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(clock(m.seconds)).font(s.font(s.size, false))
                            Text(r.status(m)).font(s.font(s.size - 3, false)).foregroundStyle(r.failed[m.id] == nil ? s.dim : s.accent)
                        }
                        .fixedSize()
                    }
                    .lineLimit(1).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(open == m.id ? "Hides the words" : "Shows the words")
            }
            if open == m.id {
                if let f = r.failed[m.id] { Text(f).foregroundStyle(s.accent) }
                Talk(all: m.lines, s: Style(ink: s.ink, dim: s.dim, accent: s.accent, font: s.font, size: s.size - 1)).font(s.font(s.size - 1, false))
                HStack(spacing: 16) {
                    if r.failed[m.id] != nil { act("Try again") { r.retry(m) } }
                    act("Copy words") { Here.copy(Lines.text(m.lines)) }.disabled(m.lines.isEmpty)
                    act(Here.key.isEmpty ? "Share file" : "Show file") { Here.show(Shelf.sound(m)) }
                    Spacer(minLength: 0)
                    act("Remove") { r.remove(m) }.disabled(r.sending?.id == m.id)
                }
                .font(s.font(s.size - 3, true))
            }
        }
    }
    private func act(_ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Text(t).underline().frame(minHeight: 28).contentShape(Rectangle()) }.buttonStyle(.plain) }
}

/// Things you have to know or do.
struct Notes: View {
    let r: Recorder, s: Style, back: Color, ink: Color
    var round: CGFloat = 10
    var body: some View {
        ForEach(r.notices) { n in
            HStack(spacing: 12) {
                Text(n.text).font(s.font(s.size - 2, false)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Button(action: n.act) { Text(n.button).font(s.font(s.size - 2, true)).foregroundStyle(back).padding(.horizontal, 12).frame(minHeight: 32).background(ink, in: .rect(cornerRadius: round * 0.7)).contentShape(Rectangle()) }.buttonStyle(.plain)
            }
            .foregroundStyle(ink).padding(12).background(back, in: .rect(cornerRadius: round))
        }
    }
}

/// What a round button shows.
struct Sign: View {
    let r: Recorder, ink: Color
    var size: CGFloat = 42
    var body: some View {
        if r.waiting { ProgressView().controlSize(.small).tint(ink) }
        else if r.live { RoundedRectangle(cornerRadius: 5).fill(ink).frame(width: size * 0.68, height: size * 0.68) }
        else { Image(systemName: "mic.fill").font(.system(size: size)).foregroundStyle(ink) }
    }
}

/// Pause and throw away.
struct Side<B: View>: View {
    let r: Recorder, toss: Bool, act: () -> Void
    @ViewBuilder let face: (String) -> B
    var body: some View {
        let name = toss ? "Throw away" : r.phase == .paused ? "Resume" : "Pause"
        Button(action: act) { face(toss ? "trash.fill" : r.phase == .paused ? "play.fill" : "pause.fill") }
            .buttonStyle(Press()).disabled(!r.talkable).opacity(r.talkable ? 1 : 0.4).help(name).accessibilityLabel(name)
    }
}

/// Time that only runs while recording, for things that move: seconds, and how loud it is.
struct Moving<V: View>: View {
    let r: Recorder
    @ViewBuilder let draw: (Double, CGFloat) -> V
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: r.phase != .recording || still)) { t in
            draw(still ? 0 : r.phase == .recording ? t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400) : 0, r.loud)
        }
    }
}
