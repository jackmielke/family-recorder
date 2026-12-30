import AVFoundation

/// Puts names to voices while recording, with the voiceprints and Python of ~/fun/voice-id (see Resources/voices.py).
/// Without those, everything else works and lines just have no names. No sound leaves this Mac.
/// The iPhone has none of it.
public final class Voices: @unchecked Sendable {
    public struct Word { public var a, b: Double, x: String }
    public enum Said { case ready([String]), now(String), lines(Int, [Memo.Line]), gone }
    static let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!

    #if os(macOS)
    private let run = Process(), feed = Pipe(), back = Pipe()
    private let line = DispatchQueue(label: "voices")       // writing waits while the model loads; nothing else may
    private let shape = Reshaper(Voices.format)
    private var open = true

    static var home: URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["VOICE_HOME"] ?? NSHomeDirectory() + "/fun/voice-id") }

    public init?(_ script: URL?, _ said: @escaping @Sendable @MainActor (Said) -> Void) {
        let python = Voices.home.appendingPathComponent(".venv/bin/python")
        guard let script, FileManager.default.isExecutableFile(atPath: python.path), FileManager.default.fileExists(atPath: script.path) else { return nil }
        run.executableURL = python
        run.arguments = [script.path]
        run.environment = ProcessInfo.processInfo.environment.merging(["VOICE_HOME": Voices.home.path, "PYTHONDONTWRITEBYTECODE": "1"]) { $1 }
        run.standardInput = feed; run.standardOutput = back; run.standardError = FileHandle.nullDevice
        // a helper that died must not take the app, and the recording, with it
        _ = fcntl(feed.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        do { try run.run() } catch { return nil }
        let from = back.fileHandleForReading
        Task.detached {
            do { for try await l in from.bytes.lines { if let s = Voices.read(l) { await said(s) } } } catch {}
            await said(.gone)
        }
    }

    private static func read(_ l: String) -> Said? {
        guard let o = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: Any] else { return nil }
        if let r = o["ready"] as? [String] { return .ready(r) }
        if let n = o["now"] as? String { return .now(n) }
        guard let id = o["id"] as? Int, let ls = o["lines"] as? [[String: Any]] else { return nil }
        return .lines(id, ls.compactMap { d in (d["a"] as? Double).map { .init(a: $0, x: d["x"] as? String ?? "", p: d["p"] as? String) } })
    }

    private func put(_ kind: UInt8, _ d: Data) {
        guard open else { return }
        var m = Data([kind]); withUnsafeBytes(of: UInt32(d.count).littleEndian) { m.append(contentsOf: $0) }
        do { try feed.fileHandleForWriting.write(contentsOf: m + d) } catch { open = false }
    }
    /// `b` must not change afterwards. Every bit of the recording has to pass here, or the times stop matching.
    func hear(_ b: AVAudioPCMBuffer) {
        line.async { [self] in
            guard let s = shape(b) else { return }
            put(0, Data(bytes: s.floatChannelData![0], count: Int(s.frameLength) * 4))
        }
    }
    /// Asks whose words these are. The answer comes as `.lines` with the same number.
    public func ask(_ id: Int, _ words: [Word]) {
        line.async { [self] in
            if let d = try? JSONSerialization.data(withJSONObject: ["id": id, "words": words.map { [$0.a, $0.b, $0.x] as [Any] }]) { put(1, d) }
        }
    }
    /// It answers what was asked, then stops by itself.
    public func close() { line.async { [self] in open = false; try? feed.fileHandleForWriting.close() } }
    /// For when nobody waits for the answers any more.
    public func quit() { if run.isRunning { run.terminate() } }
    #else
    public init?(_ script: URL?, _ said: @escaping @Sendable @MainActor (Said) -> Void) { return nil }
    func hear(_ b: AVAudioPCMBuffer) {}
    public func ask(_ id: Int, _ words: [Word]) {}
    public func close() {}
    public func quit() {}
    #endif
}
