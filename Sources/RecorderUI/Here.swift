import RecorderCore
import SwiftUI
#if os(macOS)
import AppKit
#else
import AVFoundation
import UIKit
#endif

/// What is different between the Mac and the iPhone.
@MainActor enum Here {
    #if os(macOS)
    static let device = "Mac", press = "Click or press space to record", stop = "Click or press space to stop and save", key = "or space"
    static let deaf = "macOS isn't letting this app hear the microphone.", bin = "Move to Trash"
    static func open(_ u: URL) { NSWorkspace.shared.open(u) }
    static func copy(_ s: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string) }
    static func show(_ u: URL) { NSWorkspace.shared.activateFileViewerSelecting([u]) }
    static func microphoneSettings() { open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!) }
    static func front() { NSApp.activate() }
    #else
    static let device = "iPhone", press = "Tap to record", stop = "Tap to stop and save", key = ""
    static let deaf = "This app isn't allowed to use the microphone.", bin = "Delete"
    static func open(_ u: URL) { UIApplication.shared.open(u) }
    static func copy(_ s: String) { UIPasteboard.general.string = s }
    static func show(_ u: URL) {
        var top = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        while let next = top?.presentedViewController { top = next }
        top?.present(UIActivityViewController(activityItems: [u], applicationActivities: nil), animated: true)
    }
    static func microphoneSettings() { open(URL(string: UIApplication.openSettingsURLString)!) }
    static func front() {}
    #endif
}

// MARK: What every look says and does the same way

struct Notice: Identifiable { let id: Int, text: String, button: String, act: () -> Void }

extension Recorder {
    var live: Bool { phase == .recording || phase == .paused || phase == .saving }
    var talkable: Bool { phase == .recording || phase == .paused }
    var waiting: Bool { phase == .saving || phase == .starting }

    var notices: [Notice] {
        var n: [Notice] = []
        if connected == false && !live {
            n.append(.init(id: 0, text: connecting ? "Say yes in your browser. The page should show the code \(FamilyTies.code())." : "Connect to Family Ties. You do this once. Until then, recordings wait on this \(Here.device).",
                           button: connecting ? "Open again" : "Connect") { self.connect() })
        }
        if let p = problem { n.append(.init(id: 1, text: p, button: "OK") { self.problem = nil }) }
        if micOff { n.append(.init(id: 2, text: Here.deaf, button: "Open Settings") { Here.microphoneSettings() }) }
        return n
    }
    /// What is going on, in a few words.
    var doing: String {
        switch phase {
        case .paused: return "Paused"
        case .saving: return "Saving"
        // a noise is not a someone; words are
        default: return talking == "?" && !soft.isEmpty ? "Someone is talking" : talking.isEmpty || talking == "?" ? "Recording" : "\(talking) is talking"
        }
    }
    func status(_ m: Memo) -> String {
        if failed[m.id] != nil { return "Not sent" }
        if m.state == .sent { return "Sent" }
        if !FamilyTies.on { return "On this \(Here.device)" }
        if let s = sending, s.id == m.id { return "Sending \(Int(s.part * 100))%" }
        return "Waiting"
    }
    /// How loud it was lately, for drawings that move with the voice.
    var loud: CGFloat { phase == .recording ? CGFloat(levels.suffix(10).reduce(0, +)) / 10 : 0 }

    static let empty = "Your recordings will be here. " + (FamilyTies.on ? "Each one goes to Family Ties by itself, where only you can hear it until you share it." : "They stay on this \(Here.device).")
    static func removing(_ m: Memo) -> String {
        !FamilyTies.on ? "This is the only copy." : m.state == .sent ? "It goes from this \(Here.device). The one on Family Ties stays." : "It hasn't been sent to Family Ties yet, so this is the only copy."
    }
}
extension Memo { var when: String { made.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()) } }

extension EnvironmentValues {
    /// A small picture of the app in the theme picker: it looks alive but takes no keys.
    @Entry var sample = false
}
private struct SpaceKey: ViewModifier {
    @Environment(\.sample) private var sample
    func body(content: Content) -> some View { if sample { content } else { content.keyboardShortcut(.space, modifiers: []) } }
}
extension View {
    /// The big button: record, or stop and save.
    func recordKey(_ r: Recorder) -> some View {
        modifier(SpaceKey()).disabled(r.waiting).help(r.live ? "Stop and save" : "Record").accessibilityLabel(r.live ? "Stop and save" : "Start recording")
    }
    /// Asks before a recording is thrown away.
    func asksBeforeTossing(_ r: Recorder, _ tossing: Binding<Bool>) -> some View {
        confirmationDialog("Throw this recording away?", isPresented: tossing) {
            Button(Here.bin, role: .destructive) { Task { await r.discard() } }
        } message: { Text(FamilyTies.on ? "It won't be sent to Family Ties." : "Nothing of it is kept.") }
    }
}

struct Press: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.contentShape(Rectangle()).scaleEffect(c.isPressed ? 0.94 : 1) } }

public func clock(_ s: Double) -> String {
    let s = Int(s)
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}
