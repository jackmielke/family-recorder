import AVFoundation
import Speech

/// Words from Apple's speech model, which runs on this Mac. No sound leaves it for this.
public final class Words {
    private let module: SpeechTranscriber
    private let analyzer: SpeechAnalyzer
    private var reader: Task<Void, Never>?
    public typealias Heard = @Sendable @MainActor (Memo.Line?, [Voices.Word], String) -> Void

    /// nil when this Mac has no speech model for the language
    public init?() async {
        guard SpeechTranscriber.isAvailable else { return nil }
        // English, whatever the Mac is set to; its own kind of English when there is one
        let own = Locale.current.language.languageCode?.identifier == "en" ? await SpeechTranscriber.supportedLocale(equivalentTo: .current) : nil
        module = SpeechTranscriber(locale: own ?? Locale(identifier: "en_US"), transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [.audioTimeRange])
        analyzer = SpeechAnalyzer(modules: [module])
        do { if let get = try await AssetInventory.assetInstallationRequest(supporting: [module]) { try await get.downloadAndInstall() } } catch { return nil }
    }

    /// The words with their times. What has none, like a space, belongs to the word before it.
    private static func timed(_ t: AttributedString) -> [Voices.Word] {
        var out: [Voices.Word] = []
        for run in t.runs {
            let x = String(t[run.range].characters)
            if let r = run.audioTimeRange { out.append(.init(a: r.start.seconds, b: r.end.seconds, x: x)) }
            else if !out.isEmpty { out[out.count - 1].x += x }
        }
        return out
    }

    /// `heard` gets a finished line, or nil with the words that may still change.
    private func read(_ heard: @escaping Heard) {
        reader = Task { [module] in
            do {
                for try await r in module.results {
                    let x = String(r.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                    if r.isFinal { await heard(x.isEmpty ? nil : .init(a: (r.range.start.seconds * 10).rounded() / 10, x: x), Self.timed(r.text), "") }
                    else { await heard(nil, [], x) }
                }
            } catch {}
        }
    }

    public func live(_ sink: Sink, _ heard: @escaping Heard) async throws {
        guard let f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else { throw CaptureError.noFormat }
        let (stream, feed) = AsyncStream<AnalyzerInput>.makeStream()
        read(heard)
        try await analyzer.start(inputSequence: stream)
        guard sink.listen(f, feed) else { await stopNow(); throw CancellationError() }
    }
    private func stopNow() async { reader?.cancel(); await analyzer.cancelAndFinishNow() }
    /// Call after the sink is closed: waits for the last words. false when the model didn't answer in time, so the
    /// words may be cut short.
    /// The time limit doesn't wait for the model to notice it: a task group would, and a model that hangs would then
    /// keep the recording from being saved.
    public func finish() async -> Bool {
        let once = Once()
        let work = Task { [analyzer, reader] in
            do { try await analyzer.finalizeAndFinishThroughEndOfInput() } catch { return once.answer(false) }
            await reader?.value
            once.answer(true)
        }
        let limit = Task { try? await Task.sleep(for: .seconds(20)); once.answer(false) }
        let ok = await withCheckedContinuation { once.set($0) }
        limit.cancel()
        if !ok { work.cancel(); Task { await stopNow() } }
        return ok
    }
    /// Passes on the first answer only.
    final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var to: CheckedContinuation<Bool, Never>?, had: Bool?, done = false
        func set(_ c: CheckedContinuation<Bool, Never>) { lock.withLock { to = c; pass() } }
        func answer(_ v: Bool) { lock.withLock { if had == nil { had = v }; pass() } }
        private func pass() { if !done, let to, let had { done = true; to.resume(returning: had) } }
    }

    /// A whole file at once, for a recording that was interrupted.
    public static func file(_ url: URL) async throws -> [Memo.Line] {
        guard let w = await Words() else { return [] }
        final class Box: @unchecked Sendable { var lines: [Memo.Line] = [] }
        let box = Box()
        w.read { l, _, _ in if let l { box.lines.append(l) } }
        let end = try await w.analyzer.analyzeSequence(from: AVAudioFile(forReading: url))
        if let end { try await w.analyzer.finalizeAndFinish(through: end) } else { await w.analyzer.cancelAndFinishNow() }
        await w.reader?.value
        return box.lines
    }
}
