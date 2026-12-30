import AppKit
import RecorderUI
import SwiftUI

/// The widget's window: above other windows, on every desktop, and it doesn't take the keyboard from the app you are in.
@MainActor @Observable
final class Floating {
    static let shared = Floating()
    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored let spot = RecorderWidget.Spot()
    /// Opens the app's own window. SwiftUI only hands this out inside a view.
    @ObservationIgnored var main: () -> Void = {}
    private(set) var on = false
    private static let slot = "widget"

    /// At launch: there, unless you put it away.
    func start() { UserDefaults.standard.register(defaults: [Self.slot: true]); set(UserDefaults.standard.bool(forKey: Self.slot)) }
    func set(_ v: Bool) {
        on = v; UserDefaults.standard.set(v, forKey: Self.slot)
        if v { (panel ?? make()).orderFrontRegardless() } else { panel?.orderOut(nil) }
    }
    var number: Int { panel?.windowNumber ?? 0 }

    private func make() -> NSPanel {
        let p = Quiet(contentRect: CGRect(origin: .zero, size: WidgetSize.now.window), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .floating; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false; p.isExcludedFromWindowsMenu = true
        p.title = "Family Recorder widget"
        p.contentView = Hosting(rootView: RecorderWidget(r: .shared, spot: spot, show: { [weak self] in self?.main(); NSApp.activate() }, hide: { [weak self] in self?.set(false) }))
        // where dictation widgets usually are: bottom middle, just above the Dock
        if let s = NSScreen.main?.visibleFrame { p.setFrameOrigin(CGPoint(x: s.midX - p.frame.width / 2, y: s.minY)) }
        p.setFrameAutosaveName("pill")          // where you dragged it last
        p.held = { [weak self] v in if !v { self?.settle() } }
        panel = p; spot.fit = { [weak self] in self?.fit() }; fit()
        // a screen can go away, and the Dock can move
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.settle() } }
        return p
    }
    /// After another size is picked: the edge it sits at stays where it is.
    private func fit() {
        guard let p = panel else { return }
        let s = WidgetSize.now.window, f = p.frame
        let x = spot.at.horizontal == .leading ? f.minX : spot.at.horizontal == .trailing ? f.maxX - s.width : f.midX - s.width / 2
        p.setFrame(CGRect(x: x, y: spot.at.vertical == .top ? f.maxY - s.height : f.minY, width: s.width, height: s.height), display: true); settle()
    }
    /// Keeps the whole pill on the screen, and lets the pill sit on the side that is nearest to an edge.
    func settle() {
        guard let p = panel else { return }
        let mid = CGPoint(x: p.frame.midX, y: p.frame.midY)
        guard let s = (NSScreen.screens.first { $0.frame.contains(mid) } ?? NSScreen.main)?.visibleFrame else { return }
        let gap = WidgetSize.now.room - 6, area = s.insetBy(dx: -gap, dy: -gap)         // 6 from the edge
        let x = min(max(p.frame.minX, area.minX), area.maxX - p.frame.width), y = min(max(p.frame.minY, area.minY), area.maxY - p.frame.height)
        p.setFrameOrigin(CGPoint(x: x, y: y))
        spot.at = Alignment(horizontal: x < s.minX + 40 ? .leading : x + p.frame.width > s.maxX - 40 ? .trailing : .center, vertical: y + p.frame.height / 2 > s.midY ? .top : .bottom)
    }
    /// Dragged from anywhere, also from its buttons; a press that turns into a drag is no click.
    private final class Quiet: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
        var held: (Bool) -> Void = { _ in }
        private var from: NSPoint?, moving = false
        override func sendEvent(_ e: NSEvent) {
            switch e.type {
            case .leftMouseDown: from = e.locationInWindow; moving = false
            case .leftMouseDragged:
                guard let from else { break }
                let d = CGSize(width: e.locationInWindow.x - from.x, height: e.locationInWindow.y - from.y)
                if !moving, hypot(d.width, d.height) > 4 { moving = true; held(true) }
                if moving { setFrameOrigin(NSPoint(x: frame.minX + d.width, y: frame.minY + d.height)); return }
            case .leftMouseUp:
                defer { from = nil; if moving { moving = false; held(false) } }
                // let go far away, for the button that was under it
                if moving, let up = NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: -999, y: -999), modifierFlags: [], timestamp: e.timestamp, windowNumber: windowNumber, context: nil, eventNumber: e.eventNumber, clickCount: 1, pressure: 0) { super.sendEvent(up); return }
            default: break
            }
            super.sendEvent(e)
        }
    }
    /// The first click already counts.
    private final class Hosting: NSHostingView<RecorderWidget> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }
}
