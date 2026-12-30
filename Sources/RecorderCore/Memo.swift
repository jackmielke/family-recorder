import Foundation

/// One recording on this Mac: a folder with the sound and info.json. The words here are the quick ones written while
/// talking. The lasting ones, with names, a title and a summary, are made by tools/scribe once it is on Family Ties.
public struct Memo: Codable, Identifiable, Equatable {
    public enum State: String, Codable { case recording, ready, sent }
    public struct Line: Codable, Equatable { public var a: Double, x: String
        /// Who said it. "" when the voice wasn't clear, nil when nobody listened for names.
        public var p: String?
        public init(a: Double, x: String, p: String? = nil) { self.a = a; self.x = x; self.p = p } }

    public var id = (0..<8).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    public var made = Date()
    public var seconds = 0.0
    public var lines: [Line] = []
    public var state = State.recording
    /// How many pieces the site already has, so a broken upload goes on where it stopped.
    public var piecesSent = 0

    public init() {}
    public var words: String { lines.map(\.x).joined(separator: " ") }
}

public enum Shelf {
    public static let home: URL = {
        if let p = ProcessInfo.processInfo.environment["RECORDER_HOME"] { return URL(fileURLWithPath: p, isDirectory: true) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Family Ties", isDirectory: true)
    }()
    static var recordings: URL { home.appendingPathComponent("Recordings", isDirectory: true) }

    public static func folder(_ m: Memo) -> URL { recordings.appendingPathComponent(m.id, isDirectory: true) }
    /// Written while recording: plain sound that is still readable if the Mac loses power halfway.
    public static func raw(_ m: Memo) -> URL { folder(m).appendingPathComponent("recording.caf") }
    /// What is kept and sent. Family Ties can only cut stories from .m4a.
    public static func sound(_ m: Memo) -> URL { folder(m).appendingPathComponent("recording.m4a") }

    public static func save(_ m: Memo) throws {
        try FileManager.default.createDirectory(at: folder(m), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(m).write(to: folder(m).appendingPathComponent("info.json"), options: .atomic)
    }
    public static func load() -> [Memo] {
        let all = (try? FileManager.default.contentsOfDirectory(at: recordings, includingPropertiesForKeys: nil)) ?? []
        return all.compactMap { try? JSONDecoder().decode(Memo.self, from: Data(contentsOf: $0.appendingPathComponent("info.json"))) }
            .sorted { $0.made > $1.made }
    }
    public static func trash(_ m: Memo) throws {
        #if os(macOS)
        try FileManager.default.trashItem(at: folder(m), resultingItemURL: nil)
        #else
        try FileManager.default.removeItem(at: folder(m))
        #endif
    }

    public static var freeSpace: Int64 {
        (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? .max
    }
}
