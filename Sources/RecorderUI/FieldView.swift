import RecorderCore
import SwiftUI

/// The Field recorder look: a grey machine with a speaker grille, a green screen and an orange record key.
struct FieldView: View {
    let r: Recorder
    @State private var open: String?
    @State private var tossing = false
    private var live: Bool { r.phase == .recording || r.phase == .paused || r.phase == .saving }
    private var talking: Bool { r.phase == .recording || r.phase == .paused }

    enum Ink {
        static let screen = Look.c(0x10160F), rim = Look.c(0x2B302B), glow = Look.c(0xC8F7A4), dim = Look.c(0x8FBF74), warm = Look.c(0xFFA37A)
        static let body = Look.c(0x1B1D1E), key = Look.c(0xF2F3F2), keyLow = Look.c(0xA9AEAE), orange = Look.c(0xF04A00), orangeLow = Look.c(0xA43300), onOrange = Look.c(0x1B0A02)
    }
    static func mono(_ s: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: s, weight: w, design: .monospaced) }

    var body: some View {
        VStack(spacing: 14) {
            Grille().frame(height: 62).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                if r.connected == false { connect }
                if let p = r.problem { note(p, "OK") { r.problem = nil } }
                if r.micOff {
                    note(Here.deaf, "Open Settings") {
                        Here.microphoneSettings()
                    }
                }
                if live { recording } else { list }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .foregroundStyle(Ink.glow).tint(Ink.glow)
            .background(Ink.screen).clipShape(.rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.rim, lineWidth: 3))
            keys.padding(.top, 4)
        }
        .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 24)
        .font(Self.mono(14)).foregroundStyle(Ink.body)
        .background(LinearGradient(colors: [Look.c(0xE6E8E7), Look.c(0xCFD3D2)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .asksBeforeTossing(r, $tossing)
    }

    // MARK: The screen

    private var recording: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(clock(r.seconds)).font(Self.mono(42, .medium))
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(r.phase == .paused ? "Paused" : r.phase == .saving ? "Saving" : "Recording").foregroundStyle(Ink.warm)
                    Text(who).lineLimit(1)
                }
                .font(Self.mono(13))
            }
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(r.levels.indices, id: \.self) { i in
                        Rectangle().fill(r.phase == .recording ? Ink.glow : Ink.dim).frame(height: max(3, g.size.height * CGFloat(r.levels[i])))
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 44).accessibilityHidden(true)
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    if r.now?.lines.isEmpty != false && r.soft.isEmpty { Text(r.phase == .saving ? "Finishing" : "Words appear here as you talk.").foregroundStyle(Ink.dim) }
                    Lines(all: r.now?.lines ?? [], accent: Ink.warm, dim: Ink.dim)
                    if !r.soft.isEmpty { Text(r.soft).foregroundStyle(Ink.dim).padding(.leading, 54) }
                }
                .font(Self.mono(15)).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading)
            }
            .defaultScrollAnchor(.bottom).defaultScrollAnchor(.top, for: .alignment)
        }
        .padding(18)
    }
    private var who: String {
        guard r.phase == .recording else { return " " }
        return r.talking == "?" ? (r.soft.isEmpty ? " " : "Someone is talking") : r.talking.isEmpty ? " " : "\(r.talking) is talking"
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Family Recorder").font(Self.mono(17, .medium))
                Spacer()
                if FamilyTies.on { word("Open Family Ties") { Here.open(FamilyTies.page) }.font(Self.mono(12)) }
            }
            .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 12)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if r.memos.isEmpty {
                        Text(Recorder.empty)
                            .foregroundStyle(Ink.dim).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.top, 6)
                    }
                    ForEach(r.memos) { m in FieldRow(r: r, m: m, open: open == m.id) { open = open == m.id ? nil : m.id } }
                }
                .padding(.horizontal, 9).padding(.bottom, 12)
            }
        }
    }

    private var connect: some View {
        note(r.connecting ? "Say yes in your browser. The page should show the code \(FamilyTies.code())." : "Connect to Family Ties. You do this once. Until then, recordings wait on this \(Here.device).",
             r.connecting ? "Open again" : "Connect") { r.connect() }
    }
    private func note(_ t: String, _ b: String, _ act: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Text(t).lineSpacing(2).frame(maxWidth: .infinity, alignment: .leading)
            Button(action: act) { Text(b).fontWeight(.medium).padding(.horizontal, 12).frame(minHeight: 32).background(Ink.screen, in: .rect(cornerRadius: 5)).foregroundStyle(Ink.warm).contentShape(Rectangle()) }.buttonStyle(.plain)
        }
        .font(Self.mono(13)).foregroundStyle(Ink.screen).padding(12).background(Ink.warm)
        .padding(.horizontal, 9).padding(.top, 9)
    }
    private func word(_ t: String, _ act: @escaping () -> Void) -> some View { Button(action: act) { Text(t).underline().contentShape(Rectangle()) }.buttonStyle(.plain) }

    // MARK: The keys

    private var keys: some View {
        HStack(spacing: 12) {
            if live {
                Button { r.pause() } label: { Image(systemName: r.phase == .paused ? "play.fill" : "pause.fill").font(.system(size: 18)) }
                    .buttonStyle(Key()).disabled(!talking).help(r.phase == .paused ? "Resume" : "Pause").accessibilityLabel(r.phase == .paused ? "Resume" : "Pause")
            }
            Button { r.toggle() } label: {
                if r.phase == .saving || r.phase == .starting { ProgressView().controlSize(.small) }
                else if live { Rectangle().frame(width: 26, height: 26) }
                else { Image(systemName: "mic.fill").font(.system(size: 34)) }
            }
            .buttonStyle(Key(face: Ink.orange, low: Ink.orangeLow, ink: Ink.onOrange)).recordKey(r).frame(width: 190)
            if live {
                Button { tossing = true } label: { Image(systemName: "trash").font(.system(size: 18)) }
                    .buttonStyle(Key()).disabled(!talking).help("Throw away").accessibilityLabel("Throw away")
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Record").fontWeight(.semibold)
                    Text(Here.key.isEmpty ? "Press the orange key." : "Press the orange key or space.").fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 6).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(height: 88)
    }
}

/// A key that goes down when pressed.
struct Key: ButtonStyle {
    var face = FieldView.Ink.key, low = FieldView.Ink.keyLow, ink = FieldView.Ink.body
    func makeBody(configuration c: Configuration) -> some View {
        let y: CGFloat = c.isPressed ? 4 : 0
        return c.label.foregroundStyle(ink).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(face, in: .rect(cornerRadius: 10)).offset(y: y)
            .background(RoundedRectangle(cornerRadius: 10).fill(low).offset(y: 4).shadow(color: .black.opacity(c.isPressed ? 0.1 : 0.25), radius: 5, y: 5))
            .contentShape(Rectangle())
    }
}

private struct Grille: View {
    var body: some View {
        Canvas { g, s in
            let n = Int(s.width / 12), left = (s.width - CGFloat(n - 1) * 12) / 2
            for x in 0..<max(n, 1) { for y in 0..<Int(s.height / 12) { g.fill(Path(ellipseIn: CGRect(x: left + CGFloat(x) * 12 - 2.8, y: CGFloat(y) * 12 + 3, width: 5.6, height: 5.6)), with: .color(Look.c(0x3B3F42))) } }
        }
    }
}

private struct FieldRow: View {
    let r: Recorder, m: Memo, open: Bool, toggle: () -> Void
    private var ink: Color { open ? FieldView.Ink.screen : FieldView.Ink.glow }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 4) {
                Button { r.play(m) } label: { Image(systemName: r.playing == m.id ? "stop.fill" : "play.fill").font(.system(size: 13)).frame(width: 30, height: 40).contentShape(Rectangle()) }
                    .buttonStyle(.plain).disabled(m.state == .recording || r.busy).accessibilityLabel(r.playing == m.id ? "Stop" : "Play")
                Button(action: toggle) {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(m.made.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())).font(FieldView.mono(15))
                            Text(m.words.isEmpty ? "No words" : m.words).font(FieldView.mono(12))
                        }
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .trailing, spacing: 3) { Text(clock(m.seconds)).font(FieldView.mono(15)); Text(status).font(FieldView.mono(12)) }.fixedSize()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(open ? "Hides the words" : "Shows the words")
            }
            if open {
                if let f = r.failed[m.id] { HStack { Text(f); Spacer(); act("Try again") { r.retry(m) } }.font(FieldView.mono(12)) }
                VStack(alignment: .leading, spacing: 8) { Lines(all: m.lines, accent: ink, dim: ink) }.font(FieldView.mono(13))
                if m.state == .sent { Text("Your Mac adds names, a title and a summary on Family Ties.").font(FieldView.mono(12)) }
                HStack(spacing: 16) {
                    act("Copy words") { Here.copy(Lines.text(m.lines)) }.disabled(m.lines.isEmpty)
                    act("Show file") { Here.show(Shelf.sound(m)) }
                    Spacer(minLength: 0)
                    act("Remove") { r.remove(m) }.disabled(r.sending?.id == m.id)
                        .help(Recorder.removing(m))
                }
                .font(FieldView.mono(12, .medium))
            }
        }
        .foregroundStyle(ink).padding(.vertical, 11).padding(.horizontal, 9)
        .background(open ? FieldView.Ink.glow : .clear)
    }
    private func act(_ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Text(t).underline().frame(minHeight: 26).contentShape(Rectangle()) }.buttonStyle(.plain) }
    private var status: String {
        if r.failed[m.id] != nil { return "Not sent" }
        if m.state == .sent { return "Sent" }
        if let s = r.sending, s.id == m.id { return "Sending \(Int(s.part * 100))%" }
        return FamilyTies.on ? "Waiting" : "On this \(Here.device)"
    }
}
