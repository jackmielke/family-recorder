import RecorderCore
import SwiftUI

public enum Theme: String, CaseIterable, Identifiable {
    case field = "Field Recorder", notebook = "Notebook", tide = "Tide", player = "Long Player", pencil = "Pencil Sketch", radio = "Night Radio", paper = "Family Ties"
    public var id: String { rawValue }
    /// Where the choice is kept.
    public static let slot = "recorderTheme"

    /// The wall behind it in the picker, and the button that opens the picker.
    var wall: Color {
        switch self {
        case .field: return Look.c(0xC4481A)
        case .notebook: return Look.c(0x39454A)
        case .tide: return Look.c(0xA5663C)
        case .player: return Look.c(0x2F4A46)
        case .pencil: return Look.c(0x6F7F86)
        case .radio: return Look.c(0x1C1A26)
        case .paper: return Look.c(0x23473B)
        }
    }
    var button: (ink: Color, back: Color) {
        switch self {
        case .field: return (Look.c(0x1B1D1E), Look.c(0xF2F3F2))
        case .notebook: return (NotebookView.ink, NotebookView.paper)
        case .tide: return (Look.c(0x1D3A42), Look.c(0xF6EBDC))
        case .player: return (Look.c(0xFFF1D6), Look.c(0x241A12))
        case .pencil: return (PencilView.lead, PencilView.sheet)
        case .radio: return (Look.c(0x3A1D10), Look.c(0xF1DFB9))
        case .paper: return (Look.green, Look.card)
        }
    }
    var line: String {
        switch self {
        case .field: return "A grey machine with an orange key"
        case .notebook: return "A fountain pen writes your voice down"
        case .tide: return "The sea rises when you talk"
        case .player: return "Your voice is cut into the record"
        case .pencil: return "A tape machine on graph paper"
        case .radio: return "A wooden radio, lit from inside"
        case .paper: return "The colors of the family site"
        }
    }
    @MainActor @ViewBuilder func view(_ r: Recorder) -> some View {
        switch self {
        case .field: FieldView(r: r)
        case .notebook: NotebookView(r: r)
        case .tide: TideView(r: r)
        case .player: PlayerView(r: r)
        case .pencil: PencilView(r: r)
        case .radio: RadioView(r: r)
        case .paper: PaperView(r: r)
        }
    }
}

/// The whole recorder: the chosen theme, or the screen where it is chosen.
public struct RecorderScreen: View {
    @Bindable var r: Recorder
    @AppStorage(Theme.slot) private var theme = Theme.field
    private let clock: ((Bool) -> Void)?
    private var dark: Bool { r.picking || theme == .radio }
    /// `clock`: told whether the background is dark, because on the iPhone only the app itself can set the color of the clock at the top.
    public init(r: Recorder, clock: ((Bool) -> Void)? = nil) { self.r = r; self.clock = clock }

    public var body: some View {
        ZStack {
            if r.picking {
                ThemePicker(chosen: theme) { t in
                    if let t { theme = t }
                    withAnimation(.smooth(duration: 0.35)) { r.picking = false }
                }
                .transition(.opacity)
            } else {
                theme.view(r).transition(.opacity.combined(with: .scale(scale: 0.94)))
                    #if os(macOS)
                    .overlay(alignment: .topTrailing) { brush.padding(.trailing, 12).padding(.top, 9).ignoresSafeArea() }
                    #else
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { brush } }
                    #endif
            }
        }
        #if os(macOS)
        .preferredColorScheme(.light)
        #else
        .environment(\.colorScheme, .light)
        .onAppear { clock?(dark) }.onChange(of: dark) { clock?(dark) }
        #endif
        .confirmationDialog("Remove this recording?", isPresented: Binding { r.doomed != nil } set: { if !$0 { r.doomed = nil } }, presenting: r.doomed) { m in
            Button("Remove", role: .destructive) { r.trash(m) }
        } message: { m in
            Text(Recorder.removing(m))
        }
    }
    private var brush: some View {
        Button { withAnimation(.smooth(duration: 0.35)) { r.picking = true } } label: {
            #if os(macOS)
            Image(systemName: "paintbrush.fill").font(.system(size: 12)).foregroundStyle(theme.button.ink).frame(width: 28, height: 28)
                .background(theme.button.back, in: .circle).overlay(Circle().strokeBorder(theme.button.ink.opacity(0.25))).contentShape(Circle())
            #else
            Image(systemName: "paintbrush").foregroundStyle(theme == .radio || theme == .player ? theme.button.back : theme.button.ink)
            #endif
        }
        #if os(macOS)
        .buttonStyle(.plain)
        #endif
        .help("Themes").accessibilityLabel("Themes")
    }
}
