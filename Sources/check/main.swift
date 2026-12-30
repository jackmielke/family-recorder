// swift run check FILE          records FILE through the real code as if a microphone heard it, then sends it to FAMILY_SITE
// swift run check FILE --die    stops dead in the middle, to try out recovery
// swift run check FILE --names  says who is talking as it goes, and sends nothing (add --real for the speed of real life)
// swift run check --recover     finishes what --die left
import AVFoundation
import RecorderCore

setvbuf(stdout, nil, _IONBF, 0)
let env = ProcessInfo.processInfo.environment
guard env["RECORDER_HOME"] != nil, env["FAMILY_SITE"]?.contains("localhost") == true else { fatalError("set RECORDER_HOME and a localhost FAMILY_SITE") }
let args = CommandLine.arguments

func finish(_ old: Memo, _ words: Bool) async throws {
    var m = old
    m.seconds = try Pack.finish(m)
    if !words { m.lines = try await Words.file(Shelf.sound(m)) }
    m.state = .ready; try Shelf.save(m)
    print("seconds", m.seconds); for l in m.lines { print(l.a, l.x) }
    print("connected", await FamilyTies.check() as Any)
    let done = m
    try await FamilyTies.send(done) { n, p in print("piece", n, p) }
    var again = done; again.piecesSent = 999
    try await FamilyTies.send(again) { _, _ in }          // the site's answer got lost: asking twice must be harmless
    print("sent", m.id)
}

if args.contains("--recover") {
    for m in Shelf.load() where m.state == .recording { try await finish(m, false) }
} else {
    print("code", FamilyTies.code(), try FamilyTies.connectPage())
    let f = try AVAudioFile(forReading: URL(fileURLWithPath: args[1])), die = args.contains("--die")
    final class Box: @unchecked Sendable { var m = Memo(), soft = 0, asked = 0, answered = 0, gone = false }
    let box = Box()
    try Shelf.save(box.m)
    let sink = try Sink(url: Shelf.raw(box.m))
    let names = args.contains("--names"), t0 = Date()
    let voices = !names ? nil : Voices(URL(fileURLWithPath: "Resources/voices.py")) { s in
        switch s {
        case .ready(let who): print("ready", who, Date().timeIntervalSince(t0))
        case .now(let p): print(String(format: "now %6.1f", sink.seconds), p.isEmpty ? "-" : p)
        case .lines(_, let ls): box.answered += 1; for l in ls { print("LINE", l.a, l.p ?? "nil", "|", l.x) }
        case .gone: box.gone = true
        }
    }
    sink.voices = voices
    let listening = Task { () -> Words? in
        guard let w = await Words() else { return nil }
        do { try await w.live(sink) { l, w, s in
            if let l { box.m.lines.append(l); if let voices { box.asked += 1; voices.ask(box.asked, w) } }
            else if !s.isEmpty { box.soft += 1 } } } catch { print("not live:", error); return nil }
        return w
    }
    let buf = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 4096)!
    while f.framePosition < f.length {
        try f.read(into: buf); if buf.frameLength == 0 { break }
        sink.take(buf)
        try await Task.sleep(for: .seconds(args.contains("--fast") ? 0.001 : args.contains("--real") ? 4096 / f.processingFormat.sampleRate : 0.06))
        if die && f.framePosition > f.length / 2 { print("dying at", sink.seconds); kill(getpid(), SIGKILL) }
    }
    sink.close()
    let w = try await listening.value
    print("closing"); let complete = await w?.finish() ?? false
    print("complete", complete)
    print("live updates", box.soft)
    if names {
        voices?.close()
        while !box.gone { try await Task.sleep(for: .milliseconds(50)) }
        print("asked", box.asked, "answered", box.answered)
        exit(0)
    }
    try await finish(box.m, complete)
}
