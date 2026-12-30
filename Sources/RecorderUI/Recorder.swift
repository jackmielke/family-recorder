import AVFoundation
import Observation
import RecorderCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

@MainActor @Observable
public final class Recorder {
    public enum Phase { case idle, starting, recording, paused, saving }
    public static let shared = Recorder()
    init() {}

    public internal(set) var phase = Phase.idle
    var memos: [Memo] = []
    var now: Memo?                       // the one being recorded
    var soft = ""                        // words that may still change
    var talking = ""                     // who the Mac hears right now: a name, "?" for someone it can't name, or ""
    public internal(set) var seconds = 0.0
    var levels = [Float](repeating: 0, count: 56)
    var problem: String?
    var micOff = false                   // the Mac doesn't let this app hear the microphone
    public var connected: Bool?
    var connecting = false
    var sending: (id: String, part: Double)?
    var failed: [String: String] = [:]
    var playing: String?
    public var picking = false           // the theme picker is open
    var doomed: Memo?                    // the one you are asked about before it is gone for good

    @ObservationIgnored private var sink: Sink?
    @ObservationIgnored private var mic: Microphone?
    @ObservationIgnored private var listening: Task<Words?, Never>?
    @ObservationIgnored private var voices: Voices?
    @ObservationIgnored private var tags: [Int] = []     // which question about voices each line belongs to
    @ObservationIgnored private var asked = 0
    @ObservationIgnored private var pumping = false
    @ObservationIgnored private var awake: NSObjectProtocol?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var ended: Ended?
    public var busy: Bool { phase != .idle }

    // MARK: Start-up

    public func open() async {
        memos = Shelf.load()
        // the Mac or the app stopped in the middle of these: the sound is there, so finish them
        for m in memos where m.state == .recording { await wrapUp(m, complete: false) }
        connected = await FamilyTies.check()
        await pump()
        while true {
            try? await Task.sleep(for: .seconds(connecting ? 3 : 60))
            if connected != true {
                if let c = await FamilyTies.check() { connected = c }
                if connected == true { connecting = false; Here.front() }
            }
            await pump()
        }
    }

    func connect() {
        do { Here.open(try FamilyTies.connectPage()); connecting = true } catch { problem = error.localizedDescription }
        // the loop above may be in its long wait
        Task { while connecting { try? await Task.sleep(for: .seconds(3)); if await FamilyTies.check() == true { connected = true; connecting = false; Here.front(); await pump() } } }
    }

    // MARK: Recording

    public func toggle() {
        switch phase {
        case .idle: Task { await start() }
        case .recording, .paused: Task { await stop() }
        case .starting, .saving: break
        }
    }

    func start() async {
        guard phase == .idle else { return }
        phase = .starting; problem = nil; micOff = false
        halt()
        #if DEBUG
        let fake = ProcessInfo.processInfo.environment["RECORDER_FEED"]
        #else
        let fake: String? = nil
        #endif
        if fake == nil, await !AVCaptureDevice.requestAccess(for: .audio) { micOff = true; phase = .idle; return }
        guard Shelf.freeSpace > 1_000_000_000 else { problem = "Your \(Here.device) has less than 1 GB free. Make some room, then try again."; phase = .idle; return }
        let m = Memo()
        do {
            try Shelf.save(m)
            let s = try Sink(url: Shelf.raw(m))
            #if DEBUG
            let script = ProcessInfo.processInfo.environment["RECORDER_VOICES"].map { URL(fileURLWithPath: $0) }
            #else
            let script = Bundle.main.url(forResource: "voices", withExtension: "py")
            #endif
            voices = Voices(script) { [weak self] said in self?.voice(m.id, said) }
            s.voices = voices
            let mic = Microphone(s, level: { [weak self] v in DispatchQueue.main.async { self?.moved(v) } },
                                 lost: { [weak self] e in MainActor.assumeIsolated { self?.lost(e) } })
            if let fake { feed(fake, s) } else { try mic.start() }
            sink = s; self.mic = mic
        } catch {
            problem = error.localizedDescription; sink?.close(); sink = nil; mic = nil; voices?.quit(); voices = nil
            try? Shelf.trash(m); phase = .idle; return
        }
        now = m; soft = ""; seconds = 0; levels = .init(repeating: 0, count: levels.count)
        awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Recording")
        phase = .recording
        let s = sink!
        listening = Task {
            guard let w = await Words() else { s.listen(nil, nil); return nil }
            do { try await w.live(s) { [weak self] line, words, soft in self?.heard(m.id, line, words, soft) }; return w } catch { s.listen(nil, nil); return nil }
        }
    }

    /// A sound file instead of the microphone, for trying out the whole app (debug builds only).
    private func feed(_ path: String, _ s: Sink) {
        Task {
            guard let f = try? AVAudioFile(forReading: URL(fileURLWithPath: path)), let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 2048) else { return }
            while f.framePosition < f.length, (try? f.read(into: b)) != nil, b.frameLength > 0 {
                moved(s.take(b)); try? await Task.sleep(for: .seconds(Double(b.frameLength) / f.processingFormat.sampleRate))
            }
        }
    }

    private func heard(_ id: String, _ line: Memo.Line?, _ words: [Voices.Word], _ soft: String) {
        guard now?.id == id else { return }
        self.soft = soft
        guard var line else { return }
        if voices == nil, now!.lines.contains(where: { $0.p != nil }) { line.p = "" }
        // the words show at once; the names follow a moment later
        now!.lines.append(line); asked += 1; tags.append(asked)
        voices?.ask(asked, words)
        try? Shelf.save(now!)
    }
    private func voice(_ id: String, _ said: Voices.Said) {
        guard now?.id == id else { return }
        switch said {
        case .ready: break
        case .now(let who): talking = who
        case .gone:
            voices = nil; talking = ""
            // without this, lines it never answered for would seem to be the last named person's
            if now!.lines.contains(where: { $0.p != nil }) { for i in now!.lines.indices where now!.lines[i].p == nil { now!.lines[i].p = "" } }
        case .lines(let n, let lines):
            guard !lines.isEmpty, let i = tags.firstIndex(of: n) else { return }
            now!.lines.replaceSubrange(i...i, with: lines)
            tags.replaceSubrange(i...i, with: lines.map { _ in n })
            try? Shelf.save(now!)
        }
    }
    private func moved(_ v: Float) {
        guard phase == .recording, let sink else { return }
        levels.removeFirst(); levels.append(v)
        seconds = sink.seconds
        if let e = sink.failure { problem = "Recording stopped: \(e.localizedDescription) What came before is saved."; Task { await stop() } }
    }
    private func lost(_ e: Error) { phase = .paused; problem = "The microphone went away, so this is paused. \(e.localizedDescription)" }

    public func pause() {
        if phase == .recording { mic?.stop(); phase = .paused; talking = "" }
        else if phase == .paused { do { try mic?.start(); phase = .recording; problem = nil } catch { problem = error.localizedDescription } }
    }

    public func stop() async {
        guard phase == .recording || phase == .paused, let s = sink else { return }
        phase = .saving
        #if os(iOS)
        // the phone may be locked right after this; finishing and sending get the time iOS gives
        let time = UIApplication.shared.beginBackgroundTask()
        defer { Task { await pump(); UIApplication.shared.endBackgroundTask(time) } }
        #endif
        mic?.stop(); s.close()
        seconds = s.seconds
        let words = await listening?.value
        let complete = await words?.finish() ?? false
        // the last names; they take a moment, and the recording doesn't depend on them
        let v = voices; v?.close()
        for _ in 0..<40 where voices != nil { try? await Task.sleep(for: .milliseconds(100)) }
        if voices != nil { v?.quit() }
        let m = now!
        clear()
        await wrapUp(m, complete: complete)
        phase = .idle
        Task { await pump() }
    }

    /// Throw this one away. It goes to the Trash, not into thin air.
    func discard() async {
        guard phase == .recording || phase == .paused, let m = now else { return }
        phase = .saving
        mic?.stop(); sink?.close(); voices?.quit()
        _ = await listening?.value?.finish()
        clear()
        do { try Shelf.trash(m) } catch { problem = error.localizedDescription }
        phase = .idle
    }
    private func clear() {
        now = nil; soft = ""; talking = ""; voices = nil; tags = []; sink = nil; mic = nil; listening = nil
        if let awake { ProcessInfo.processInfo.endActivity(awake) }; awake = nil
    }

    private func wrapUp(_ old: Memo, complete: Bool) async {
        var m = old
        do {
            m.seconds = try await Task.detached { try Pack.finish(old) }.value
            m.state = .ready
            try Shelf.save(m)
            // nobody listened along, or not to the end: write it down from the file
            if !complete, let l = try? await Words.file(Shelf.sound(m)), !l.isEmpty { m.lines = l; try? Shelf.save(m) }
        } catch CaptureError.empty { try? Shelf.trash(m); memos.removeAll { $0.id == m.id }; problem = CaptureError.empty.errorDescription; return }
        catch { problem = "Could not finish that recording. \(error.localizedDescription)" }
        put(m)
    }
    private func put(_ m: Memo) {
        if let i = memos.firstIndex(where: { $0.id == m.id }) { memos[i] = m } else { memos.append(m); memos.sort { $0.made > $1.made } }
    }

    // MARK: Sending

    func pump() async {
        guard !pumping, connected == true else { return }
        pumping = true; defer { pumping = false; sending = nil }
        while let m = memos.last(where: { $0.state == .ready && failed[$0.id] == nil }) {
            sending = (m.id, 0)
            do {
                try await FamilyTies.send(m) { [weak self] n, part in
                    guard let self, let i = self.memos.firstIndex(where: { $0.id == m.id }) else { return }
                    self.memos[i].piecesSent = n; try? Shelf.save(self.memos[i]); self.sending = (m.id, part)
                }
                if let i = memos.firstIndex(where: { $0.id == m.id }) { memos[i].state = .sent; try? Shelf.save(memos[i]) }
            } catch SendError.notConnected { connected = false; return }
            catch let e as URLError { _ = e; return }             // offline: the next round tries again
            catch SendError.server(500...) { return }
            catch { failed[m.id] = error.localizedDescription }
        }
    }
    func retry(_ m: Memo) { failed[m.id] = nil; Task { await pump() } }

    // MARK: The list

    func play(_ m: Memo) {
        if playing == m.id { halt(); return }
        halt()
        do {
            #if os(iOS)
            try AVAudioSession.sharedInstance().setCategory(.playback); try AVAudioSession.sharedInstance().setActive(true)
            #endif
            let p = try AVAudioPlayer(contentsOf: Shelf.sound(m)), e = Ended { [weak self] in self?.halt() }
            p.delegate = e; player = p; ended = e
            p.play(); playing = m.id
        } catch { problem = error.localizedDescription }
    }
    func halt() { player?.stop(); player = nil; ended = nil; playing = nil }
    /// The Mac has a Trash to get things back from. The iPhone doesn't, so there it asks first.
    func remove(_ m: Memo) {
        #if os(macOS)
        trash(m)
        #else
        doomed = m
        #endif
    }
    func trash(_ m: Memo) {
        guard sending?.id != m.id else { return }
        if playing == m.id { halt() }
        do { try Shelf.trash(m); memos.removeAll { $0.id == m.id } } catch { problem = error.localizedDescription }
    }
}

private final class Ended: NSObject, AVAudioPlayerDelegate {
    let done: @MainActor () -> Void
    init(_ done: @escaping @MainActor () -> Void) { self.done = done }
    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully: Bool) { Task { @MainActor in done() } }
}
