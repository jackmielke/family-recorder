import CryptoKit
import Foundation

public enum SendError: LocalizedError, Equatable {
    case notConnected, tooBig, noSound, server(Int)
    public var errorDescription: String? {
        switch self {
        case .notConnected: return "Family Ties doesn't know this app yet."
        case .tooBig: return "That recording is over 400 MB, which is more than the site takes."
        case .noSound: return "The sound file is missing."
        case .server(let c): return "The site didn't take it (\(c))."
        }
    }
}

/// The family site. This app makes a key of its own and only the fingerprint goes there, where its owner says yes once.
/// The key can add recordings and nothing else. New ones are heard by nobody but the owner until they share them.
public enum FamilyTies {
    /// From FAMILY_SITE, or put in Info.plist by build.sh. None: recordings simply stay on this device.
    private static let address = ProcessInfo.processInfo.environment["FAMILY_SITE"] ?? Bundle.main.object(forInfoDictionaryKey: "FamilySite") as? String ?? ""
    public static let on = URL(string: address)?.host != nil
    public static let site = on ? URL(string: address)! : URL(string: "http://localhost")!
    static var api: URL { site.appendingPathComponent("api/recordings") }
    public static var page: URL { URL(string: site.absoluteString + "/family/#recordings")! }
    private static var keyFile: URL { Shelf.home.appendingPathComponent("recorder.key") }

    /// An app that already has a key for the site gives it here, with the name the site knows it by.
    nonisolated(unsafe) public static var given: (name: String, key: () -> String?)?

    public static func key() throws -> String {
        if let given { guard let k = given.key() else { throw CocoaError(.fileWriteUnknown) }; return k }
        if let s = try? String(contentsOf: keyFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines), s.count >= 32 { return s }
        let k = SymmetricKey(size: .bits256).withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
        try FileManager.default.createDirectory(at: Shelf.home, withIntermediateDirectories: true)
        guard FileManager.default.createFile(atPath: keyFile.path, contents: Data(k.utf8), attributes: [.posixPermissions: 0o600]) else { throw CocoaError(.fileWriteUnknown) }
        return k
    }
    public static func fingerprint(_ k: String) -> String { SHA256.hash(data: Data(k.utf8)).map { String(format: "%02x", $0) }.joined() }
    /// The site shows the same four letters, so you can see that both mean this app.
    public static func code() -> String { (try? key()).map { String(fingerprint($0).prefix(4)).uppercased() } ?? "" }
    public static func connectPage() throws -> URL { URL(string: "\(site.absoluteString)/family/#connect=\(fingerprint(try key())).add.\((given?.name ?? "Family Recorder").addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)")! }

    /// true: connected, false: not allowed in yet, nil: the site can't be reached.
    public static func check() async -> Bool? {
        guard on, let r = try? request(api), let (_, a) = try? await line.data(for: r), let c = (a as? HTTPURLResponse)?.statusCode else { return nil }
        return c == 200 ? true : c == 401 ? false : nil
    }
    private static func request(_ url: URL) throws -> URLRequest {
        var r = URLRequest(url: url)
        r.setValue("Bearer \(try key())", forHTTPHeaderField: "Authorization")
        return r
    }
    private static let line: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 60
        c.timeoutIntervalForResource = 300
        return URLSession(configuration: c)
    }()

    // at most 100 pieces of 4 MB each
    static let biggest = 4_000_000, most = 100
    static func pieces(_ size: Int) -> [Int] {
        let each = min(biggest, max(1_000_000, size / 90 + 1))
        return stride(from: 0, to: size, by: each).map { min(each, size - $0) }
    }

    /// Send it in pieces, then put it on the list. `moved` hears after every piece how many the site has.
    public static func send(_ m: Memo, moved: @escaping @MainActor (Int, Double) -> Void) async throws {
        let file = Shelf.sound(m)
        guard let size = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? Int, size > 0 else { throw SendError.noSound }
        guard size <= biggest * most else { throw SendError.tooBig }
        let parts = pieces(size), h = try FileHandle(forReadingFrom: file)
        defer { try? h.close() }
        var from = min(m.piecesSent, parts.count)
        for round in 0..<2 {
            try h.seek(toOffset: UInt64(parts[..<from].reduce(0, +)))
            for i in from..<parts.count {
                guard let data = try h.read(upToCount: parts[i]), data.count == parts[i] else { throw SendError.noSound }
                var u = URLComponents(url: api, resolvingAgainstBaseURL: false)!
                u.queryItems = [.init(name: "k", value: m.id), .init(name: "n", value: String(i))]
                do { try await push(u.url!, "application/octet-stream", data) }
                // the site takes no pieces for a recording it already has: then this one is there
                catch SendError.server(400) { try await add(m, parts); return }
                await moved(i + 1, Double(i + 1) / Double(parts.count))
            }
            do { try await add(m, parts); return }
            // the site lost a piece: once more from the start
            catch SendError.server(400) where round == 0 && from > 0 { from = 0 }
        }
    }

    private static func add(_ m: Memo, _ parts: [Int]) async throws {
        let day = DateFormatter(), name = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX"); day.dateFormat = "yyyy-MM-dd"
        name.locale = day.locale; name.dateFormat = "MMM d, h:mm a"
        // this name is replaced by a real title once the transcriber has heard it
        let b: [String: Any] = ["op": "add", "k": m.id, "t": "Recording, \(name.string(from: m.made))", "on": day.string(from: m.made),
                                "x": "", "type": "audio/mp4", "parts": parts, "dur": m.seconds]
        try await push(api, "application/json", JSONSerialization.data(withJSONObject: b))
    }

    /// A weak connection gets a few more tries; a "no" from the site doesn't.
    private static func push(_ url: URL, _ type: String, _ data: Data) async throws {
        var r = try request(url)
        r.httpMethod = "POST"
        r.setValue(type, forHTTPHeaderField: "Content-Type")
        for attempt in 0... {
            do {
                let (_, a) = try await line.upload(for: r, from: data)
                let c = (a as? HTTPURLResponse)?.statusCode ?? 0
                if c == 200 { return }
                if c == 401 { throw SendError.notConnected }
                if c < 500 && c != 429 || attempt >= 3 { throw SendError.server(c) }
            } catch let e as URLError { if e.code == .cancelled || attempt >= 3 { throw e } }
            try await Task.sleep(for: .seconds(2 * Double(attempt + 1)))
        }
    }
}
