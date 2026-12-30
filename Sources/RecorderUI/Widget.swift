#if os(macOS)
import RecorderCore
import SwiftUI

/// How big the widget is. Picked with a right click, or in the View menu.
public enum WidgetSize: String, CaseIterable, Identifiable {
    case tiny = "Tiny", pill = "Pill", card = "Card"
    public static let slot = "widgetSize"
    public static var now: WidgetSize { UserDefaults.standard.string(forKey: slot).flatMap(WidgetSize.init) ?? .tiny }
    public var id: String { rawValue }
    /// The biggest it gets, and the room around it for its shadow. The window has this size; what is empty lets clicks through.
    func body(_ edge: WidgetEdge) -> CGSize { self == .card ? CGSize(width: 258, height: 85) : edge.side ? CGSize(width: 24, height: 72) : CGSize(width: 72, height: 24) }
    public var room: CGFloat { self == .card ? 20 : 12 }
    public var window: CGSize { let b = body(.now); return CGSize(width: b.width + 2 * room, height: b.height + 2 * room) }
}
/// The widget always rests on an edge of the screen. On the left and right Tiny and Pill stand upright, on the top and bottom they lie down.
public enum WidgetEdge: String, CaseIterable, Identifiable {
    case right = "Right", left = "Left", bottom = "Bottom", top = "Top"
    public static let slot = "widgetEdge"
    public static var now: WidgetEdge { UserDefaults.standard.string(forKey: slot).flatMap(WidgetEdge.init) ?? .right }
    public var id: String { rawValue }
    public var side: Bool { self == .left || self == .right }
    /// Where the pill sits while it is smaller than its window.
    var at: Alignment { switch self { case .right: .trailing; case .left: .leading; case .bottom: .bottom; case .top: .top } }
}

/// The recorder in small, to leave on the screen. Tiny and Pill are one pill, laid out like the one of Wispr Flow and as small as the one of Granola. A click starts a recording.
/// Away from the pointer, Tiny is about three cursors long, with the voice moving in it while it records. Under the
/// pointer it opens, and Pill always is: pause, the time and done, from left to right or from top to bottom. Card is the whole theme in 258 by 85.
public struct RecorderWidget: View {
    let r: Recorder, spot: Spot, show: () -> Void, hide: () -> Void
    @AppStorage(Theme.slot) private var theme = Theme.field
    @AppStorage(WidgetSize.slot) private var size = WidgetSize.tiny
    @AppStorage(WidgetEdge.slot) private var edge = WidgetEdge.right
    #if DEBUG
    @State private var over = ProcessInfo.processInfo.environment["RECORDER_OVER"] != nil        // as if the pointer were on it
    #else
    @State private var over = false
    #endif
    /// `fit` puts the window right after another size or edge is picked.
    @MainActor public final class Spot { public var fit: () -> Void = {}; public init() {} }

    /// `show` opens the whole app, `hide` puts the widget away.
    public init(r: Recorder, spot: Spot, show: @escaping () -> Void, hide: @escaping () -> Void) { self.r = r; self.spot = spot; self.show = show; self.hide = hide }

    private var up: Bool { edge.side }
    private var whole: CGSize { size.body(edge) }
    /// A size given as it is lying down.
    private func turned(_ w: CGFloat, _ h: CGFloat) -> CGSize { up ? CGSize(width: h, height: w) : CGSize(width: w, height: h) }
    private func row<V: View>(_ gap: CGFloat, @ViewBuilder _ what: () -> V) -> some View { (up ? AnyLayout(VStackLayout(spacing: gap)) : AnyLayout(HStackLayout(spacing: gap)))(what) }

    /// Something only the window can explain.
    private var stuck: Bool { r.micOff || r.problem != nil }

    public var body: some View {
        Group { if size == .card { card } else { pill } }
        .onHover { over = $0 }
        .contextMenu {
            Button("Open Family Recorder", action: show)
            Picker("Size", selection: $size) { ForEach(WidgetSize.allCases) { Text($0.rawValue).tag($0) } }
            Picker("Edge", selection: $edge) { ForEach(WidgetEdge.allCases) { Text($0.rawValue).tag($0) } }
            Picker("Theme", selection: $theme) { ForEach(Theme.allCases) { Text($0.rawValue).tag($0) } }
            Divider()
            Button("Hide Widget", action: hide)
        }
        .frame(width: whole.width, height: whole.height, alignment: edge.at)
        .padding(size.room)
        .onChange(of: size) { spot.fit() }.onChange(of: edge) { spot.fit() }
        .animation(.smooth(duration: 0.2), value: r.busy).animation(.smooth(duration: 0.15), value: over)
        .preferredColorScheme(.light)
    }
    private var pill: some View {
        let c = theme.pill
        return Group {
            if !r.busy { idle(c) } else if over || size == .pill { running(c) } else { closed(c) }
        }
        .background { c.back }.clipShape(.capsule).overlay(Capsule().strokeBorder(c.ink.opacity(0.35), lineWidth: 1)).contentShape(Capsule())
        .shadow(color: .black.opacity(0.28), radius: 3, y: 1.5)
    }
    private var card: some View {
        theme.small(r).environment(\.sample, true)         // no keys: space belongs to the window
            .frame(width: 340, height: 112).scaleEffect(0.76).frame(width: whole.width, height: whole.height)
            .clipShape(.rect(cornerRadius: 15)).overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.black.opacity(0.14))).contentShape(.rect(cornerRadius: 15))
            .shadow(color: .black.opacity(0.3), radius: 9, y: 5)
            .overlay(alignment: .topLeading) { if over { corner("xmark", "Hide the widget", hide).offset(x: -8, y: -8) } }
            .overlay(alignment: .topTrailing) { if over { corner("arrow.up.left.and.arrow.down.right", "Open Family Recorder", show).offset(x: 8, y: -8) } }
    }
    private func corner(_ icon: String, _ name: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: icon).font(.system(size: 8, weight: .bold)).foregroundStyle(theme.button.ink).frame(width: 20, height: 20)
                .background(theme.button.back, in: .circle).overlay(Circle().strokeBorder(theme.button.ink.opacity(0.25))).contentShape(Circle())
        }
        .buttonStyle(Press()).help(name).accessibilityLabel(name)
    }

    private func idle(_ c: Theme.Look4) -> some View {
        Button { if stuck { show() } else { r.toggle() } } label: {
            Group {
                if stuck { Image(systemName: "exclamationmark").font(.system(size: over ? 12 : 9, weight: .bold)).foregroundStyle(c.accent) }
                else if over { Image(systemName: "mic.fill").font(.system(size: 11)).foregroundStyle(c.accent) }
                else { bars([2.5, 4, 6, 4, 2.5], c.ink) }
            }
            .frame(over ? turned(40, 22) : turned(up ? 34 : 28, up ? 10 : 11)).contentShape(Capsule())
        }
        .buttonStyle(Press()).help(stuck ? "Open the app to see a problem" : "Record").accessibilityLabel(stuck ? "Open the app to see a problem" : "Record")
    }

    /// Recording, and nobody is pointing at it.
    private func closed(_ c: Theme.Look4) -> some View {
        Button { over = true } label: {
            Group {
                if r.waiting { ProgressView().controlSize(.mini).scaleEffect(0.7).tint(c.ink) }
                else if stuck { Image(systemName: "exclamationmark").font(.system(size: 9, weight: .bold)).foregroundStyle(c.accent) }
                else if r.phase == .paused { Image(systemName: "pause.fill").font(.system(size: 8)).foregroundStyle(c.accent) }
                else { row(3) { Circle().fill(c.accent).frame(width: 5, height: 5); bars(r.levels.suffix(4).map { 2 + 7 * CGFloat($0) }, c.ink) } }
            }
            .frame(turned(36, 13)).contentShape(Capsule())
        }
        .buttonStyle(Press()).help(r.doing).accessibilityLabel("\(r.doing), \(clock(r.seconds))").accessibilityHint("Shows the buttons")
    }

    private func running(_ c: Theme.Look4) -> some View {
        let paused = r.phase == .paused
        return row(0) {
            key(paused ? "play.fill" : "pause.fill", paused ? "Go on" : "Pause", c.ink, back: c.ink.opacity(0.16)) { r.pause() }
            Button(action: show) {
                Group {
                    if r.waiting { ProgressView().controlSize(.mini).tint(c.ink) }
                    else if stuck { Image(systemName: "exclamationmark").font(.system(size: 12, weight: .bold)).foregroundStyle(c.accent) }
                    else if up, over || paused || size == .tiny {
                        // minutes above seconds: side by side they would be too small to read
                        VStack(spacing: 0) { Text(String(Int(r.seconds) / 60)).frame(height: 12); Text(String(format: "%02d", Int(r.seconds) % 60)).frame(height: 12) }
                            .font(c.font).monospacedDigit().lineLimit(1).fixedSize().foregroundStyle(c.ink)
                    }
                    else if over || paused || size == .tiny { Text(String(format: "%d:%02d", Int(r.seconds) / 60, Int(r.seconds) % 60)).font(c.font).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(c.ink) }
                    else { bars(r.levels.suffix(7).map { 2 + 11 * CGFloat($0) }, c.ink) }
                }
                .frame(turned(30, 24)).contentShape(Rectangle())
            }
            .buttonStyle(Press()).help(stuck ? "Open the app to see a problem" : r.doing).accessibilityLabel("\(r.doing), \(clock(r.seconds)). Open the app")
            key("checkmark", "Done, save it", c.tick, back: c.accent) { Task { await r.stop() } }
        }
        .padding(up ? .vertical : .horizontal, 3).frame(width: whole.width, height: whole.height)
    }
    private func key(_ icon: String, _ name: String, _ ink: Color, back: Color, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: icon).font(.system(size: 8, weight: .bold)).foregroundStyle(ink).frame(width: 18, height: 18).background(back, in: .circle).frame(turned(18, 24)).contentShape(Rectangle())
        }
        .buttonStyle(Press()).disabled(!r.talkable).help(name).accessibilityLabel(name)
    }
    private func bars(_ h: [CGFloat], _ ink: Color) -> some View {
        row(2) { ForEach(h.indices, id: \.self) { Capsule().fill(ink).frame(turned(2, h[$0])) } }.accessibilityHidden(true)
    }
}

private extension View { func frame(_ s: CGSize) -> some View { frame(width: s.width, height: s.height) } }

extension Theme {
    /// `tick` is drawn on `accent`.
    typealias Look4 = (back: AnyView, ink: Color, accent: Color, tick: Color, font: Font)
    @MainActor var pill: Look4 {
        switch self {
        case .field: return (AnyView(FieldView.Ink.screen), FieldView.Ink.glow, FieldView.Ink.orange, FieldView.Ink.onOrange, FieldView.mono(11, .medium))
        case .notebook: return (AnyView(NotebookView.paper), NotebookView.ink, NotebookView.red, .white, NotebookView.hand(12, bold: true))
        case .tide: return (AnyView(TideView.deep), TideView.foam, TideView.sun, .white, TideView.font(11.5, true))
        case .player: return (AnyView(PlayerView.back), PlayerView.ink, PlayerView.label, .white, PlayerView.font(13.5, true))
        case .pencil: return (AnyView(PencilView.Graph()), PencilView.lead, PencilView.red, .white, PencilView.font(13, true))
        case .radio: return (AnyView(RadioView.Wood()), Look.c(0xFFD48A), Look.c(0xFFD48A), Look.c(0x3A1D12), RadioView.font(11, false))
        case .paper: return (AnyView(Look.card), Look.green, Look.rust, .white, .system(size: 11.5, weight: .medium, design: .serif))
        }
    }
}

extension Recorder {
    /// One short line for the widget. What needs more words is in the window.
    var brief: String {
        if live { return problem == nil ? doing : "Paused, open the app" }
        if phase == .starting { return "Starting" }
        if micOff { return "Can't hear the microphone" }
        if problem != nil { return "Open the app to see a problem" }
        if connected == false { return "Not connected to Family Ties" }
        if let s = sending { return "Sending \(Int(s.part * 100))%" }
        return "Click to record"
    }
}

extension Theme {
    @MainActor @ViewBuilder func small(_ r: Recorder) -> some View {
        switch self {
        case .field: SmallField(r: r)
        case .notebook: SmallNotebook(r: r)
        case .tide: SmallTide(r: r)
        case .player: SmallPlayer(r: r)
        case .pencil: SmallPencil(r: r)
        case .radio: SmallRadio(r: r)
        case .paper: SmallPaper(r: r)
        }
    }
}

/// The time while recording, the app's name otherwise, with what is going on below.
private struct Told: View {
    let r: Recorder, big: Font, name: Font, line: Font, dim: Color
    var gap: CGFloat = 0
    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            if r.live { Text(clock(r.seconds)).font(big).monospacedDigit() } else { Text("Family Recorder").font(name) }
            Text(r.brief).font(line).foregroundStyle(dim).minimumScaleFactor(0.8)
        }
        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
    }
}
private struct Go<F: View>: View {
    let r: Recorder
    @ViewBuilder let face: F
    var body: some View { Button { r.toggle() } label: { face }.buttonStyle(Press()).recordKey(r) }
}
private struct Hold<F: View>: View {
    let r: Recorder
    @ViewBuilder let face: (String) -> F
    var body: some View { if r.live { Side(r: r, toss: false, act: { r.pause() }, face: face) } }
}

private struct SmallField: View {
    let r: Recorder
    private typealias Ink = FieldView.Ink
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Told(r: r, big: FieldView.mono(26, .medium), name: FieldView.mono(15, .medium), line: FieldView.mono(12), dim: r.live ? Ink.warm : Ink.dim, gap: 1)
                if r.live {
                    HStack(spacing: 2) { ForEach(r.levels.indices.suffix(36), id: \.self) { i in Rectangle().fill(r.phase == .recording ? Ink.glow : Ink.dim).frame(height: max(2, 22 * CGFloat(r.levels[i]))) } }.frame(height: 22).accessibilityHidden(true)
                }
            }
            .foregroundStyle(Ink.glow).padding(.horizontal, 12).frame(maxHeight: .infinity)
            .background(Ink.screen, in: .rect(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Ink.rim, lineWidth: 2.5))
            VStack(spacing: 10) {
                Button { r.toggle() } label: {
                    if r.waiting { ProgressView().controlSize(.small) } else if r.live { Rectangle().frame(width: 17, height: 17) } else { Image(systemName: "mic.fill").font(.system(size: 26)) }
                }
                .buttonStyle(Key(face: Ink.orange, low: Ink.orangeLow, ink: Ink.onOrange)).recordKey(r)
                if r.live {
                    Button { r.pause() } label: { Image(systemName: r.phase == .paused ? "play.fill" : "pause.fill").font(.system(size: 13)) }
                        .buttonStyle(Key()).disabled(!r.talkable).frame(height: 28).help(r.phase == .paused ? "Resume" : "Pause").accessibilityLabel(r.phase == .paused ? "Resume" : "Pause")
                }
            }
            .frame(width: 82).padding(.bottom, 4)
        }
        .padding(12).background(LinearGradient(colors: [Look.c(0xE6E8E7), Look.c(0xCFD3D2)], startPoint: .top, endPoint: .bottom))
    }
}

private struct SmallNotebook: View {
    let r: Recorder
    var body: some View {
        HStack(spacing: 8) {
            Go(r: r) {
                ZStack {
                    Drawn(what: r.live ? .stop : .mic).frame(width: 74, height: 74)
                    if r.waiting { ProgressView().controlSize(.small).padding(6).background(NotebookView.paper, in: .circle) }
                }
                .contentShape(Circle())
            }
            .frame(width: 84)
            Told(r: r, big: NotebookView.hand(25, bold: true), name: NotebookView.hand(20, bold: true), line: NotebookView.hand(15), dim: NotebookView.soft, gap: -3)
                .frame(maxHeight: .infinity, alignment: r.live ? .bottom : .center).padding(.bottom, r.live ? 6 : 0)
                .overlay(alignment: .topLeading) {
                    if r.live { Voice(levels: r.levels, writing: r.phase == .recording).frame(width: 400, height: 210).scaleEffect(0.4, anchor: .topLeading).frame(width: 160, height: 84, alignment: .topLeading).offset(y: -35).allowsHitTesting(false).accessibilityHidden(true) }
                }
            Hold(r: r) { Drawn(what: $0 == "play.fill" ? .play : .pause).frame(width: 46, height: 46).contentShape(Circle()) }.frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 9)
        }
        .foregroundStyle(NotebookView.ink).padding(.trailing, 12)
        .background {
            Canvas { g, s in
                g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(NotebookView.paper))
                for y in stride(from: 21.5, to: s.height, by: 22) { g.fill(Path(CGRect(x: 0, y: y, width: s.width, height: 1)), with: .color(Look.c(0xB9D0E6))) }
                g.fill(Path(CGRect(x: 86, y: 0, width: 1.5, height: s.height)), with: .color(Look.c(0xE58F95)))
            }
        }
    }
}

private struct SmallTide: View {
    let r: Recorder
    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            Go(r: r) {
                Circle().fill(TideView.sun).overlay { Sign(r: r, ink: Look.c(0xFFF4E6), size: 27) }.frame(width: 64, height: 64)
                    .padding(6).background(TideView.sun.opacity(0.22), in: .circle).contentShape(Circle())
            }
            .frame(maxHeight: .infinity)
            Told(r: r, big: TideView.font(25, true), name: TideView.font(18, true), line: TideView.font(13, false), dim: Look.c(0xD3E5E1), gap: -2)
            Hold(r: r) { Image(systemName: $0).font(.system(size: 13)).foregroundStyle(TideView.deep).frame(width: 36, height: 36).background(TideView.foam, in: .circle) }.padding(.bottom, 3)
        }
        .foregroundStyle(TideView.foam).padding(.horizontal, 16).padding(.bottom, 10)
        .background { Moving(r: r) { t, v in TideView.Sea(t: t, v: v * 0.55, line: 50) }.accessibilityHidden(true) }
    }
}

private struct SmallPlayer: View {
    let r: Recorder
    var body: some View {
        HStack(spacing: 14) {
            Color.clear.frame(width: 128)
            Told(r: r, big: PlayerView.font(42, true), name: PlayerView.font(23, true), line: PlayerView.font(15, false), dim: Look.c(0x4E3714), gap: r.live ? -7 : -1)
            Hold(r: r) { Image(systemName: $0).font(.system(size: 13)).foregroundStyle(PlayerView.cream).frame(width: 38, height: 38).background(PlayerView.ink, in: .circle) }
        }
        .foregroundStyle(PlayerView.ink).padding(.trailing, 16).frame(maxHeight: .infinity)
        .background(alignment: .leading) {
            ZStack {
                PlayerView.Vinyl()
                Moving(r: r) { t, _ in PlayerView.Cut(levels: r.live ? r.levels : []).rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 6) * 60)) }
                Go(r: r) { Circle().fill(PlayerView.label).overlay { Sign(r: r, ink: PlayerView.cream, size: 25) }.contentShape(Circle()) }.frame(width: 58, height: 58)
            }
            .frame(width: 164, height: 164).offset(x: -30)
        }
        .background(PlayerView.back)
    }
}

private struct SmallPencil: View {
    let r: Recorder
    var body: some View {
        HStack(spacing: 12) {
            PencilView(r: r).machine(152).frame(width: 152)
            VStack(alignment: .leading, spacing: 6) {
                Told(r: r, big: PencilView.font(24, true), name: PencilView.font(18, true), line: PencilView.font(13, true), dim: PencilView.pale, gap: 1)
                HStack(spacing: 8) {
                    Go(r: r) {
                        ZStack {
                            Canvas { g, s in
                                let b = CGRect(origin: .zero, size: s).insetBy(dx: 3, dy: 3)
                                g.stroke(Pen.fill(b, 31, 4), with: .color(PencilView.red.opacity(0.85)), style: Pen.nib(2.2)); g.stroke(Pen.box(b, 35), with: .color(PencilView.red), style: Pen.nib(2))
                            }
                            if r.live { Canvas { g, s in let b = CGRect(origin: .zero, size: s).insetBy(dx: 1.5, dy: 1.5); g.fill(Path(b), with: .color(PencilView.sheet)); g.stroke(Pen.box(b, 33), with: .color(PencilView.lead), style: Pen.nib(1.8)) }.frame(width: 19, height: 19) }
                            else { Circle().fill(PencilView.sheet).frame(width: 34, height: 34); Drawn(what: .mic, ink: PencilView.lead, bare: true).frame(width: 40, height: 40) }
                            if r.waiting { ProgressView().controlSize(.small).padding(3).background(PencilView.sheet, in: .circle) }
                        }
                        .frame(width: r.live ? 72 : 120, height: 44)
                    }
                    Hold(r: r) { Drawn(what: $0 == "play.fill" ? .play : .pause, ink: PencilView.lead).frame(width: 44, height: 44).contentShape(Circle()) }
                }
            }
        }
        .foregroundStyle(PencilView.lead).padding(.horizontal, 12).frame(maxHeight: .infinity).background { PencilView.Graph() }
    }
}

private struct SmallRadio: View {
    let r: Recorder
    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 5) {
                ZStack {
                    RadioView.Glass()
                    if r.live { RadioView.Bars(levels: r.levels) }
                    Rectangle().fill(RadioView.red).frame(width: 4).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                        .offset(x: 18 + 284 * (r.live ? r.seconds.truncatingRemainder(dividingBy: 60) / 60 : 0) - 2)
                }
                .frame(width: 320, height: 104).scaleEffect(0.6).frame(width: 192, height: 62.4).padding(4).background(Look.c(0x1F0F08), in: .rect(cornerRadius: 8)).accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(r.brief).font(RadioView.font(13, false)).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    if r.live { Text(clock(r.seconds)).font(RadioView.font(16, false)).monospacedDigit().fixedSize() }
                }
                .lineLimit(1).frame(width: 198)
            }
            HStack(spacing: 8) {
                Hold(r: r) { Image(systemName: $0).font(.system(size: 13)).foregroundStyle(RadioView.bark).frame(width: 34, height: 34).background(RadioView.Ivory(deep: 3)) }
                Go(r: r) { Sign(r: r, ink: RadioView.red, size: 24).frame(width: 58, height: 58).background(RadioView.Ivory(deep: 4)) }
            }
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Look.c(0xFBE6C4)).padding(.leading, 13).padding(.trailing, 12).frame(maxHeight: .infinity).background { RadioView.Wood() }
    }
}

private struct SmallPaper: View {
    let r: Recorder
    var body: some View {
        HStack(spacing: 14) {
            Go(r: r) { Circle().fill(Look.rust).overlay { Sign(r: r, ink: Look.card, size: 26) }.frame(width: 66, height: 66).contentShape(Circle()) }
            VStack(alignment: .leading, spacing: 5) {
                Told(r: r, big: .system(size: 27, weight: .medium, design: .serif), name: .system(size: 19, weight: .semibold, design: .serif), line: .system(size: 13), dim: Look.dim, gap: 1)
                if r.live { HStack(spacing: 2.5) { ForEach(r.levels.indices.suffix(30), id: \.self) { i in Capsule().fill(r.phase == .recording ? Look.rust : Look.line).frame(width: 2.5, height: 3 + 19 * CGFloat(r.levels[i])) } }.frame(height: 22).accessibilityHidden(true) }
            }
            Hold(r: r) { Image(systemName: $0).font(.system(size: 14)).frame(width: 40, height: 40).background(Look.paper2, in: .circle) }
        }
        .foregroundStyle(r.live ? Look.ink : Look.green).padding(.horizontal, 18).frame(maxHeight: .infinity).background(Look.card)
    }
}
#endif
