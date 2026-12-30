import AVFoundation
import Speech

public enum CaptureError: LocalizedError {
    case noMicrophone, noFormat, empty, interrupted
    public var errorDescription: String? {
        switch self {
        case .noMicrophone: return "No microphone found. Connect one, then try again."
        case .noFormat: return "This microphone can't be used."
        case .interrupted: return "A call or another app needed it."
        case .empty: return "There's no sound in that recording."
        }
    }
}

/// Turns whatever a microphone gives into one fixed format, so the microphone can change halfway through.
final class Reshaper {
    let to: AVAudioFormat
    private var conv: AVAudioConverter?
    init(_ to: AVAudioFormat) { self.to = to }

    func callAsFunction(_ b: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if b.format == to { return b }
        if conv?.inputFormat != b.format { conv = AVAudioConverter(from: b.format, to: to) }
        guard let conv else { return nil }
        let room = AVAudioFrameCount(Double(b.frameLength) * to.sampleRate / b.format.sampleRate) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: room) else { return nil }
        var given = false, err: NSError?
        conv.convert(to: out, error: &err) { _, status in
            if given { status.pointee = .noDataNow; return nil }
            given = true; status.pointee = .haveData; return b
        }
        return err == nil && out.frameLength > 0 ? out : nil
    }
}

/// Where sound goes: the file on disk, and the speech model listening along.
public final class Sink {
    public static let rate = 48_000.0
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var toFile: Reshaper
    private var toWords: Reshaper?
    private var words: AsyncStream<AnalyzerInput>.Continuation?
    private var frames: AVAudioFramePosition = 0
    private var broken: Error?
    /// Set before the first sound.
    public var voices: Voices?

    public init(url: URL) throws {
        let f = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: Sink.rate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false], commonFormat: .pcmFormatFloat32, interleaved: false)
        file = f
        toFile = Reshaper(f.processingFormat)
    }

    /// The speech model starts a moment later than the microphone. `early` holds what was said until then.
    private var early: [AVAudioPCMBuffer] = []
    private var waiting = true
    /// false when the recording was over before the model was ready
    @discardableResult public func listen(_ format: AVAudioFormat?, _ to: AsyncStream<AnalyzerInput>.Continuation?) -> Bool {
        lock.withLock {
            waiting = false
            guard file != nil else { to?.finish(); return false }
            if let format, let to { toWords = Reshaper(format); words = to; early.forEach(hand) }
            early = []
            return true
        }
    }
    private func hand(_ b: AVAudioPCMBuffer) { if let b = toWords?(b) { words?.yield(AnalyzerInput(buffer: b)) } }

    /// Takes one buffer and answers how loud it was, 0 to 1.
    @discardableResult public func take(_ b: AVAudioPCMBuffer) -> Float {
        lock.withLock {
            guard let file, let out = toFile(b) else { return 0 }
            do { try file.write(from: out) } catch { broken = broken ?? error; return 0 }
            frames += AVAudioFramePosition(out.frameLength)
            // the speech model gets a copy, because the microphone reuses its buffers
            if waiting || voices != nil, let c = copy(out) { voices?.hear(c); if waiting { early.append(c) } }
            if !waiting { hand(out) }
            var sum: Float = 0
            let p = out.floatChannelData![0]
            for i in 0..<Int(out.frameLength) { sum += p[i] * p[i] }
            let db = 10 * log10(max(sum / Float(max(out.frameLength, 1)), 1e-9))
            return min(1, max(0, (db + 55) / 45))
        }
    }
    private func copy(_ b: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let c = AVAudioPCMBuffer(pcmFormat: b.format, frameCapacity: b.frameLength) else { return nil }
        c.frameLength = b.frameLength
        memcpy(c.floatChannelData![0], b.floatChannelData![0], Int(b.frameLength) * MemoryLayout<Float>.size)
        return c
    }

    public var seconds: Double { lock.withLock { Double(frames) / Sink.rate } }
    /// Set when the disk stopped taking sound.
    public var failure: Error? { lock.withLock { broken } }
    public func close() { lock.withLock { file?.close(); file = nil; words?.finish(); words = nil; voices = nil; waiting = false; early = [] } }
}

/// The microphone. It follows the Mac's sound input, also when that changes while recording.
public final class Microphone {
    private let engine = AVAudioEngine()
    private let sink: Sink
    private let level: (Float) -> Void
    private let lost: (Error) -> Void
    private var watcher, caller: NSObjectProtocol?
    private var on = false

    public init(_ sink: Sink, level: @escaping (Float) -> Void, lost: @escaping (Error) -> Void) {
        self.sink = sink; self.level = level; self.lost = lost
        watcher = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in self?.changed() }
        #if os(iOS)
        caller = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, self.on, n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue else { return }
            self.stop(); self.lost(CaptureError.interrupted)
        }
        #endif
    }
    deinit { for w in [watcher, caller].compactMap({ $0 }) { NotificationCenter.default.removeObserver(w) } }

    public func start() throws {
        #if os(iOS)
        // the built-in microphone hears a whole room; a headset's only its wearer, and at phone quality
        try AVAudioSession.sharedInstance().setCategory(.record)
        try AVAudioSession.sharedInstance().setActive(true)
        #endif
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        let f = input.outputFormat(forBus: 0)
        guard f.channelCount > 0, f.sampleRate > 0 else { throw CaptureError.noMicrophone }
        input.installTap(onBus: 0, bufferSize: 4096, format: f) { [sink, level] b, _ in level(sink.take(b)) }
        engine.prepare()
        try engine.start()
        on = true
    }
    public func stop() {
        on = false
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
    private func changed() {
        guard on else { return }
        // a headset takes a moment before it can be used
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.on else { return }
            self.engine.stop()
            do { try self.start() } catch { self.stop(); self.lost(error) }
        }
    }
}

public enum Pack {
    /// recording.caf becomes recording.m4a, and only then does the big one go. Answers the length in seconds.
    public static func finish(_ m: Memo) throws -> Double {
        let raw = Shelf.raw(m), out = Shelf.sound(m), part = Shelf.folder(m).appendingPathComponent("part.m4a")
        let fm = FileManager.default
        if fm.fileExists(atPath: raw.path) {
            try? fm.removeItem(at: part)
            let from = try AVAudioFile(forReading: raw)
            guard from.length > 0 else { throw CaptureError.empty }
            let to = try AVAudioFile(forWriting: part, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: Sink.rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000])
            guard let b = AVAudioPCMBuffer(pcmFormat: from.processingFormat, frameCapacity: 65_536) else { throw CaptureError.noFormat }
            while from.framePosition < from.length { try from.read(into: b); if b.frameLength == 0 { break }; try to.write(from: b) }
            to.close()
            let made = try AVAudioFile(forReading: part).length
            // never let go of the original for a copy that came out short
            guard abs(Double(made - from.length)) < Sink.rate else { throw CaptureError.empty }
            try? fm.removeItem(at: out)
            try fm.moveItem(at: part, to: out)
            try fm.removeItem(at: raw)
        }
        let f = try AVAudioFile(forReading: out)
        return Double(f.length) / f.processingFormat.sampleRate
    }
}
