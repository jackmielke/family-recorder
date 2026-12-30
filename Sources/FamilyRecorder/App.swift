import AppKit
import RecorderCore
import RecorderUI
import SwiftUI

@main
struct FamilyRecorderApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    @AppStorage(Theme.slot) private var look = Theme.field
    @AppStorage(WidgetSize.slot) private var size = WidgetSize.tiny
    private let r = Recorder.shared

    var body: some Scene {
        Window("Family Recorder", id: "main") { RecorderScreen(r: r).frame(minWidth: 400, minHeight: 520).modifier(Opens()) }
            .defaultSize(width: 460, height: 680)
            .windowResizability(.contentMinSize)
            .windowStyle(.hiddenTitleBar)
            .commands {
                CommandGroup(before: .toolbar) {
                    Toggle("Recording Widget", isOn: Binding { Floating.shared.on } set: { Floating.shared.set($0) }).keyboardShortcut("r", modifiers: [.command, .shift])
                    Picker("Widget Size", selection: $size) { ForEach(WidgetSize.allCases) { Text($0.rawValue).tag($0) } }
                    Button("Themes…") { r.picking.toggle() }.keyboardShortcut("t")
                    Picker("Theme", selection: $look) { ForEach(Theme.allCases, id: \.self) { Text($0.rawValue) } }
                    Divider()
                }
                CommandMenu("Recording") {
                    Button(r.phase == .recording || r.phase == .paused ? "Stop and Save" : "Start Recording") { r.toggle() }.keyboardShortcut("r")
                    Button(r.phase == .paused ? "Resume" : "Pause") { r.pause() }.keyboardShortcut("p").disabled(r.phase != .recording && r.phase != .paused)
                    if FamilyTies.on { Divider(); Button("Open Family Ties") { NSWorkspace.shared.open(FamilyTies.page) } }
                }
            }
        MenuBarExtra { BarMenu(r: r) } label: {
            if r.phase == .recording || r.phase == .paused { Image(systemName: r.phase == .paused ? "pause.circle" : "record.circle.fill"); Text(clock(r.seconds)) }
            else { Image(systemName: "waveform") }
        }
    }
}

private struct BarMenu: View {
    let r: Recorder
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button(r.phase == .recording || r.phase == .paused ? "Stop and Save" : "Start Recording") { r.toggle() }
        if r.phase == .recording || r.phase == .paused { Button(r.phase == .paused ? "Resume" : "Pause") { r.pause() } }
        Divider()
        Toggle("Recording Widget", isOn: Binding { Floating.shared.on } set: { Floating.shared.set($0) })
        Button("Show Window") { openWindow(id: "main"); NSApp.activate() }
        if FamilyTies.on { Button("Open Family Ties") { NSWorkspace.shared.open(FamilyTies.page) } }
        Divider()
        Button("Quit") { NSApp.terminate(nil) }
    }
}

/// Lets the widget open this window again after it was closed.
private struct Opens: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    func body(content: Content) -> some View { content.onAppear { Floating.shared.main = { openWindow(id: "main") } } }
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        Task { await Recorder.shared.open() }
        Floating.shared.start()
        #if DEBUG
        if let d = ProcessInfo.processInfo.environment["RECORDER_SNAP"] { Task { await walk(d) } }
        #endif
    }
    #if DEBUG
    /// Goes through the app by itself and saves a picture of each step.
    @MainActor private func walk(_ dir: String) async {
        let r = Recorder.shared
        func snap(_ name: String) {
            guard let v = NSApp.windows.first(where: { $0.contentView != nil && $0.frame.height > 300 })?.contentView, let b = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
            v.cacheDisplay(in: v.bounds, to: b)
            try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/" + name + ".png"))
        }
        /// Real pictures of the widget, taken from outside: `win N name` asks for one.
        func small(_ name: String) async { if ProcessInfo.processInfo.environment["RECORDER_WIDGET"] != nil { print("win", Floating.shared.number, name); fflush(stdout); await rest(1.5) } }
        func rest(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        if let k = ProcessInfo.processInfo.environment["RECORDER_SIZE"]?.split(separator: "x").compactMap({ Double($0) }), k.count == 2 {
            await rest(1); NSApp.windows.first { $0.frame.height > 300 }?.setContentSize(NSSize(width: k[0], height: k[1]))
        }
        if ProcessInfo.processInfo.environment["RECORDER_WIDGET"] == "click" { await clicks(); NSApp.terminate(nil); return }
        await rest(3); snap("1-list"); await small("w1")
        r.toggle(); await rest(8); snap("2-recording"); await small("w2")
        r.toggle(); await rest(0.3); snap("3-saving")
        while r.busy { await rest(0.2) }
        await rest(3); snap("4-after")
        r.connected = false; await rest(0.5); snap("5-connect")
        if ProcessInfo.processInfo.environment["RECORDER_PICK"] != nil { r.picking = true; await rest(2); snap("6-themes")
            // left up for a moment, because only a picture of the real window has the depth in it
            print("window", NSApp.windows.first { $0.frame.height > 300 }?.windowNumber ?? 0); fflush(stdout); await rest(12) }
        NSApp.terminate(nil)
    }
    /// Uses the widget as a mouse would, without the mouse. 
    @MainActor private func clicks() async {
        let r = Recorder.shared, f = Floating.shared
        func rest(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        func click(_ x: Double, _ y: Double) async {
            guard let w = NSApp.windows.first(where: { $0.windowNumber == f.number }) else { print("no widget"); return }
            for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                w.sendEvent(NSEvent.mouseEvent(with: t, location: NSPoint(x: x, y: w.frame.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
                await rest(0.1)
            }
        }
        await rest(3); setvbuf(stdout, nil, _IONBF, 0); print("active", NSApp.isActive, "phase", r.phase)
        await click(48, 28); await rest(3); print("record", r.phase, "active", NSApp.isActive)
        await click(24, 24); await rest(0.5); print("pause", r.phase)
        await click(24, 24); await rest(1); print("resume", r.phase)
        func big() -> Bool { NSApp.windows.contains { $0.isVisible && $0.frame.height > 300 } }
        NSApp.windows.first { $0.frame.height > 300 }?.close(); await rest(0.5)
        print("window open", big()); await click(48, 24); for _ in 0..<50 where !big() { await rest(0.1) }; print("after a click on the voice", big(), r.phase)
        await click(72, 24); while r.busy { await rest(0.2) }; print("done", r.phase)
        for z in WidgetSize.allCases.reversed() {
            UserDefaults.standard.set(z.rawValue, forKey: WidgetSize.slot); await rest(0.6)
            print("size", z.rawValue, NSApp.windows.first { $0.windowNumber == f.number }?.frame ?? .zero, "wants", z.window)
        }
        f.set(false); await rest(0.5); print("widget after hide", f.on, NSApp.windows.first { $0.windowNumber == f.number }?.isVisible ?? false)
        f.set(true); await rest(0.5); print("shown again", f.on, "at", NSApp.windows.first { $0.windowNumber == f.number }?.frame ?? .zero); 
        // once from the background, once from its lower edge; neither may record
        for (x, y) in [(48.0, 26.0), (40.0, 32.0)] {
            guard let w = NSApp.windows.first(where: { $0.windowNumber == f.number }) else { return }
            let was = w.frame.origin, at = NSPoint(x: x, y: w.frame.height - y)
            func send(_ t: NSEvent.EventType, _ d: Double) async {        // d: how far the pointer is from where it went down, on the screen
                let p = NSPoint(x: at.x - d - (w.frame.minX - was.x), y: at.y - d - (w.frame.minY - was.y))
                w.sendEvent(NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!); await rest(0.1)
            }
            await send(.leftMouseDown, 0); for d in [2.0, 20, 60, 100] { await send(.leftMouseDragged, d) }; await send(.leftMouseUp, 100); await rest(0.5)
            print("dragged by", w.frame.minX - was.x, w.frame.minY - was.y, "phase", r.phase)
        }
        for (x, y) in [(-5000.0, 5000.0), (5000, 5000), (5000, -5000), (300, -5000)] { guard let w = NSApp.windows.first(where: { $0.windowNumber == f.number }) else { return }; w.setFrameOrigin(NSPoint(x: x, y: y)); f.settle(); print("settled", w.frame.origin, f.spot.at) }
    }
    #endif
    /// Quitting while recording saves it first.
    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        let r = Recorder.shared
        guard r.busy else { return .terminateNow }
        Task { await r.stop(); while r.busy { try? await Task.sleep(for: .seconds(0.1)) }; app.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }
}
