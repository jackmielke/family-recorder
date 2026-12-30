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
        if let s = NSScreen.main?.visibleFrame { p.setFrameOrigin(CGPoint(x: s.midX - p.frame.width / 2, y: s.midY - p.frame.height / 2)) }
        p.setFrameAutosaveName("pill")          // where you dragged it last
        p.held = { [weak self] v in if !v { self?.dropped() } }
        panel = p; spot.fit = { [weak self] in self?.fit() }; settle()
        // a screen can go away, and the Dock can move
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.settle() } }
        return p
    }
    /// Another size or edge was picked. One it wasn't lying along yet: to the middle of that edge.
    private func fit() {
        if let p = panel, let s = screen(p), WidgetSize.now != .card, p.frame.width != p.frame.height, (p.frame.height > p.frame.width) != WidgetEdge.now.side {
            p.setFrameOrigin(CGPoint(x: s.midX - p.frame.width / 2, y: s.midY - p.frame.height / 2))
        }
        settle()
    }
    /// Let go after a drag: it goes to the nearest edge and turns to fit it.
    private func dropped() {
        guard let p = panel, let s = screen(p) else { return }
        let c = CGPoint(x: p.frame.midX, y: p.frame.midY)
        let far: [(WidgetEdge, CGFloat)] = [(.right, s.maxX - c.x), (.left, c.x - s.minX), (.bottom, c.y - s.minY), (.top, s.maxY - c.y)]
        UserDefaults.standard.set(far.min { $0.1 < $1.1 }!.0.rawValue, forKey: WidgetEdge.slot)
        settle()
    }
    private func screen(_ p: NSPanel) -> CGRect? {
        let c = CGPoint(x: p.frame.midX, y: p.frame.midY)
        return (NSScreen.screens.first { $0.frame.contains(c) } ?? NSScreen.main)?.visibleFrame
    }
    /// Puts it on its edge, all of it on the screen, as near as can be to where it was.
    func settle() {
        guard let p = panel, let s = screen(p) else { return }
        let edge = WidgetEdge.now, size = WidgetSize.now.window, gap = WidgetSize.now.room - 3          // 3 from the edge
        let area = s.insetBy(dx: -gap, dy: -gap), was = CGPoint(x: p.frame.midX, y: p.frame.midY)
        var o = CGPoint(x: min(max(was.x - size.width / 2, area.minX), area.maxX - size.width), y: min(max(was.y - size.height / 2, area.minY), area.maxY - size.height))
        switch edge {
        case .right: o.x = area.maxX - size.width
        case .left: o.x = area.minX
        case .bottom: o.y = area.minY
        case .top: o.y = area.maxY - size.height
        }
        p.setFrame(CGRect(origin: o, size: size), display: true)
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
