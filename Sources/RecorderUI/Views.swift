import RecorderCore
import SwiftUI

/// The family site's colors: cream paper, deep green, a rust accent.
enum Look {
    static func c(_ v: UInt32) -> Color { Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
    static let paper = c(0xF5EFE3), paper2 = c(0xEFE6D4), card = c(0xFFFAF1), ink = c(0x22201B), dim = c(0x6D6658), line = c(0xE0D4BF), green = c(0x23473B), rust = c(0xB5451B)
}

/// The look of the family site.
struct PaperView: View {
    let r: Recorder
    @State private var open: String?
    @State private var tossing = false
    private var live: Bool { r.phase == .recording || r.phase == .paused || r.phase == .saving }

    var body: some View {
        VStack(spacing: 0) {
            header
            if r.connected == false { connect }
            if let p = r.problem { note(p) { r.problem = nil } }
            if r.micOff {
                note(Here.deaf, "Open Settings") {
                    Here.microphoneSettings()
                }
            }
            deck
            if live { transcript } else { list }
        }
        .background(Look.paper.ignoresSafeArea())
        .foregroundStyle(Look.ink)
        .tint(Look.green)
        .asksBeforeTossing(r, $tossing)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Family Recorder").font(.system(size: 22, weight: .semibold, design: .serif)).foregroundStyle(Look.green)
            Spacer()
            if FamilyTies.on { Button("Open Family Ties") { Here.open(FamilyTies.page) }.buttonStyle(.plain).foregroundStyle(Look.green).underline().help("Open your recordings on the family site") }
        }
        .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 10)
    }

    private var connect: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(r.connecting ? "Say yes in your browser" : "Connect to Family Ties").font(.headline)
                Text(r.connecting ? "The page should show the code \(FamilyTies.code())." : "You do this once. Until then, recordings wait on this \(Here.device).").font(.callout).foregroundStyle(Look.dim)
            }
            Spacer(minLength: 0)
            Button(r.connecting ? "Open again" : "Connect") { r.connect() }.buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding(14).background(Look.card, in: .rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Look.line))
        .padding(.horizontal, 22).padding(.bottom, 8)
    }

    private func note(_ t: String, _ b: String = "OK", _ act: @escaping () -> Void) -> some View {
        HStack { Text(t).font(.callout); Spacer(); Button(b, action: act) }
            .padding(12).background(Look.rust.opacity(0.12), in: .rect(cornerRadius: 12)).padding(.horizontal, 22).padding(.bottom, 8)
    }

    private var deck: some View {
        VStack(spacing: 14) {
            Text(clock(live ? r.seconds : 0)).font(.system(size: 46, weight: .medium, design: .serif)).monospacedDigit()
                .foregroundStyle(live ? Look.ink : Look.dim.opacity(0.6))
            HStack(spacing: 3) {
                ForEach(r.levels.indices, id: \.self) { i in
                    Capsule().fill(r.phase == .recording ? Look.rust : Look.line).frame(width: 3, height: 4 + 36 * CGFloat(live ? r.levels[i] : 0))
                }
            }
            .frame(height: 42).accessibilityHidden(true)
            HStack(spacing: 26) {
                side(r.phase == .paused ? "play.fill" : "pause.fill", r.phase == .paused ? "Resume" : "Pause") { r.pause() }
                Button { r.toggle() } label: {
                    ZStack {
                        Circle().fill(Look.rust).frame(width: 84, height: 84)
                        if r.phase == .saving || r.phase == .starting { ProgressView().controlSize(.small).tint(.white) }
                        else if live { RoundedRectangle(cornerRadius: 6).fill(Look.card).frame(width: 28, height: 28) }
                        else { Image(systemName: "mic.fill").font(.system(size: 32)).foregroundStyle(Look.card) }
                    }
                    .contentShape(Circle())
                }
                .buttonStyle(.plain).recordKey(r)
                side("trash", "Throw away") { tossing = true }
            }
            Text(hint).font(.callout).foregroundStyle(Look.dim)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 20)
        .background(Look.card, in: .rect(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Look.line))
        .padding(.horizontal, 22)
    }
    private var hint: String {
        switch r.phase {
        case .idle: return Here.press
        case .starting: return "Starting"
        case .recording:
            if !r.talking.isEmpty, r.talking != "?" { return "\(r.talking) is talking" }
            // a noise is not a someone; words are
            if r.talking == "?", !r.soft.isEmpty { return "Someone is talking" }
            return Here.stop
        case .paused: return "Paused"
        case .saving: return "Saving"
        }
    }
    private func side(_ icon: String, _ name: String, _ act: @escaping () -> Void) -> some View {
        let on = r.phase == .recording || r.phase == .paused
        return Button(action: act) {
            Image(systemName: icon).font(.system(size: 17)).frame(width: 46, height: 46).background(Look.paper2, in: .circle).contentShape(Circle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name).opacity(on ? 1 : 0).disabled(!on)
    }

    private var transcript: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if r.now?.lines.isEmpty != false && r.soft.isEmpty {
                    Text(r.phase == .saving ? "Finishing" : "Words appear here as you talk.").foregroundStyle(Look.dim)
                }
                Lines(all: r.now?.lines ?? [])
                if !r.soft.isEmpty { Text(r.soft).foregroundStyle(Look.dim).padding(.leading, 54) }
            }
            .font(.system(size: 16)).frame(maxWidth: .infinity, alignment: .leading).padding(22)
        }
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.top, for: .alignment)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if r.memos.isEmpty {
                    Text(Recorder.empty)
                        .multilineTextAlignment(.center).foregroundStyle(Look.dim).padding(.horizontal, 30).padding(.top, 40)
                }
                ForEach(r.memos) { m in MemoRow(r: r, m: m, open: open == m.id) { open = open == m.id ? nil : m.id } }
            }
            .padding(22)
        }
    }
}

/// The words, with a name wherever someone else starts talking.
struct Lines: View {
    let all: [Memo.Line]
    var accent = Look.green, dim = Look.dim
    var body: some View {
        ForEach(all.indices, id: \.self) { i in LineView(l: all[i], name: Lines.name(all, i), accent: accent, dim: dim) }
    }
    static func name(_ all: [Memo.Line], _ i: Int) -> String? {
        guard let p = all[i].p, i == 0 || all[i - 1].p != p else { return nil }
        return p.isEmpty ? "Someone" : p
    }
    static func text(_ all: [Memo.Line]) -> String {
        all.indices.map { (name(all, $0).map { $0 + ": " } ?? "") + all[$0].x }.joined(separator: "\n")
    }
}

struct LineView: View {
    let l: Memo.Line
    var name: String?
    var accent = Look.green, dim = Look.dim
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(clock(l.a)).font(.caption).monospacedDigit().foregroundStyle(dim).frame(width: 44, alignment: .trailing)
            VStack(alignment: .leading, spacing: 1) {
                if let name { Text(name).fontWeight(.semibold).foregroundStyle(l.p == "" ? dim : accent) }
                Text(l.x).textSelection(.enabled)
            }
        }
    }
}

struct MemoRow: View {
    let r: Recorder, m: Memo, open: Bool, toggle: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button { r.play(m) } label: {
                    Image(systemName: r.playing == m.id ? "stop.fill" : "play.fill").frame(width: 38, height: 38).background(Look.paper2, in: .circle).contentShape(Circle())
                }
                .buttonStyle(.plain).disabled(m.state == .recording || r.busy).accessibilityLabel(r.playing == m.id ? "Stop" : "Play")
                Button(action: toggle) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.made.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())).font(.system(size: 16, weight: .semibold, design: .serif))
                            Text(m.words.isEmpty ? "No words" : m.words).lineLimit(1).font(.callout).foregroundStyle(Look.dim)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) { Text(clock(m.seconds)).monospacedDigit().font(.callout); status }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(open ? "Hides the words" : "Shows the words")
            }
            if open {
                Divider()
                if let f = r.failed[m.id] { HStack { Text(f).foregroundStyle(Look.rust); Spacer(); Button("Try again") { r.retry(m) } }.font(.callout) }
                Lines(all: m.lines)
                if m.state == .sent { Text("Your Mac adds names, a title and a summary on Family Ties.").font(.caption).foregroundStyle(Look.dim) }
                HStack {
                    Button("Copy words") { Here.copy(Lines.text(m.lines)) }.disabled(m.lines.isEmpty)
                    Button("Show file") { Here.show(Shelf.sound(m)) }
                    Spacer()
                    Button("Remove") { r.remove(m) }.disabled(r.sending?.id == m.id).help(Recorder.removing(m))
                }
            }
        }
        .padding(14).background(Look.card, in: .rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Look.line))
    }
    @ViewBuilder private var status: some View {
        if r.failed[m.id] != nil { Label("Not sent", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Look.rust).font(.caption) }
        else if m.state == .sent { Label("On Family Ties", systemImage: "checkmark").foregroundStyle(Look.green).font(.caption) }
        else if let s = r.sending, s.id == m.id { Text("Sending \(Int(s.part * 100))%").foregroundStyle(Look.dim).font(.caption) }
        else { Text(FamilyTies.on ? "Waiting to send" : "On this \(Here.device)").foregroundStyle(Look.dim).font(.caption) }
    }
}
