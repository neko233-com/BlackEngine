import Foundation
import CryptoKit

enum Feed {
    enum Channel: String {
        case tint = "BE1", scene = "BE2", texture = "BE3", audio = "BE5"
        var index: String {
            switch self {
            case .tint: return "manifest.txt"
            case .scene: return "scene.txt"
            case .texture: return "texture.txt"
            case .audio: return "audio.txt"
            }
        }
        var suffix: String {
            switch self {
            case .tint: return ".rgb"
            case .scene: return ".bemesh"
            case .texture: return ".betex"
            case .audio: return ".beaudio"
            }
        }
        var limit: Int {
            switch self {
            case .tint: return 3
            case .scene: return 8650836
            case .texture: return 16777228
            case .audio: return 6291456
            }
        }
    }
    struct Config: Decodable {
        let url: URL
        let spki: Data
        let bundle: Bool
        let assetGroup: String?
    }
    struct Release: Codable {
        let manifest: String
        let payload: Data
    }
    struct Header {
        let version: Int32
        let hash: String
        init(_ text: String, channel: Channel, key: P256.Signing.PublicKey) throws {
            try self.init(text, kind: channel.rawValue, key: key)
        }
        init(_ text: String, kind: String, key: P256.Signing.PublicKey) throws {
            let fields = text.components(separatedBy: ":")
            guard text.utf8.count <= 192, fields.count == 4, fields[0] == kind,
                  let n = Int32(fields[1]), n > 0, String(n) == fields[1],
                  fields[2].utf8.count == 64,
                  fields[2].utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
                  UpdateSignature.accepts(fields.prefix(3).joined(separator: ":"), encoded: fields[3], key: key)
            else { throw PlayerError.signature }
            version = n
            hash = fields[2]
        }

        func check(_ bytes: Data, channel: Channel) throws {
            let actual = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            guard actual == hash else { throw PlayerError.signature }
            let layers = try Feed.validate(bytes, channel: channel)
            if channel == .scene && layers > 1 { throw PlayerError.geometry }
        }
    }

    static func textureSize(_ bytes: Data, embedded: Bool = false) throws -> (width: Int, height: Int, layers: Int) {
        guard (16...Channel.texture.limit).contains(bytes.count) else { throw PlayerError.geometry }
        let astc = embedded && bytes.starts(with: "BTA4".utf8)
        let array = astc || bytes.starts(with: "BTX2".utf8)
        guard array || bytes.starts(with: "BTX1".utf8) else { throw PlayerError.geometry }
        return try bytes.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let first = Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: 4, as: UInt32.self)))
            let second = Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: 8, as: UInt32.self)))
            let w = array ? first & 65535 : first
            let h = array ? first >> 16 : second
            let layers = array ? second : 1
            if BESpritesEnabled() == 1 && (layers != 1 || w != 512 || h != 512) { throw PlayerError.geometry }
            guard (1...2048).contains(w), (1...2048).contains(h),
                  ((array && !astc ? 2 : 1)...64).contains(layers),
                  w*h*layers <= 4194304 else { throw PlayerError.geometry }
            let stride = astc ? ((w+3)/4)*((h+3)/4)*16 : w*h*4
            guard 12 + stride*layers == raw.count else { throw PlayerError.geometry }
            return (w,h,layers)
        }
    }

    // Scene returns required depth; texture returns available depth.
    static func validate(_ bytes: Data, channel: Channel) throws -> Int {
        if channel == .audio {
            _ = try AudioBank.layout(bytes)
            return 0
        }
        if channel == .texture {
            return try textureSize(bytes).layers
        }
        if channel == .tint {
            guard bytes.count == 3 else { throw PlayerError.geometry }
            return 0
        }
        let payload: Data
        do { payload = try scenePayload(bytes) } catch { throw PlayerError.geometry }
        return try payload.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let start = try Behavior.decode(raw) == nil ? 21 : 120
            guard raw.count >= start * 4 + 132, (raw.count - start * 4) % 132 == 0 else { throw PlayerError.geometry }
            var depth = 0
            var triangle = 0
            for i in 0..<(raw.count/4) {
                if i >= 21 && i < start { continue }
                let v = raw.loadUnaligned(fromByteOffset: i*4, as: Float.self)
                guard v.isFinite, abs(v) <= 16777215 else { throw PlayerError.geometry }
                if i < 21 { continue }
                switch (i-21) % 11 {
                case 6: guard v >= 0, v.rounded() == v else { throw PlayerError.geometry }
                case 10:
                    let material = v.truncatingRemainder(dividingBy: 1024)
                    guard v == 0 || v == 1 || (v <= 16899 && material >= 256 && material <= 515 && v.rounded() == v)
                    else { throw PlayerError.geometry }
                    let code = Int(v)
                    if (i-31) % 33 == 0 { triangle = code }
                    guard triangle == code else { throw PlayerError.geometry }
                    depth = max(depth, code < 2 ? code : (code%1024-256)/4)
                default: break
                }
            }
            return depth
        }
    }

    static func watch(_ renderer: Renderer) async {
        guard let path = Bundle.main.url(forResource: "updates", withExtension: "json") else {
            await renderer.finishLocalRestore()
            return
        }
        do {
            let config = try JSONDecoder().decode(Config.self, from: Data(contentsOf: path))
            let key = try P256.Signing.PublicKey(derRepresentation: config.spki)
            var storage = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            if !SceneBuild.applicationID.isEmpty {
                guard Bundle.main.bundleIdentifier == SceneBuild.applicationID else { throw PlayerError.signature }
                storage = storage.appendingPathComponent("BEP1", isDirectory: true)
                try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
            }
            let root = storage
            if config.bundle {
                try await watchBundle(config, key, root, renderer)
                return
            }
            await renderer.finishLocalRestore()
            async let tint: Void = follow(.tint, config, key, root, renderer)
            async let geometry: Void = follow(.scene, config, key, root, renderer)
            async let texture: Void = follow(.texture, config, key, root, renderer)
            async let audio: Void = follow(.audio, config, key, root, renderer)
            _ = await (tint, geometry, texture, audio)
        } catch {
            await renderer.finishLocalRestore()
            GameLogger.write(.warn, "BlackEngine: updates unavailable: \(error)")
        }
    }

    private static func follow(_ channel: Channel, _ config: Config, _ key: P256.Signing.PublicKey,
                               _ root: URL, _ player: Renderer) async {
        let state = root.appendingPathComponent(channel.rawValue)
        var version: Int32 = 0
        var acceptedHash = ""
        if FileManager.default.fileExists(atPath: state.path) {
            do {
                let saved = try cached(state, channel)
                let header = try Header(saved.manifest, channel: channel, key: key)
                try header.check(saved.payload, channel: channel)
                try Task.checkCancellation()
                let install = try player.prepare(saved.payload, channel: channel, cached: true)
                await install()
                acceptedHash = header.hash
                version = header.version
            } catch {
                GameLogger.write(.warn, "BlackEngine: rejected \(channel) cache, keeping current scene: \(error)")
                return
            }
        }
        let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        while !Task.isCancelled {
            do {
                let raw = try await get(channel.index, config, session, 192)
                guard let text = String(data: raw, encoding: .ascii) else { throw PlayerError.signature }
                let header = try Header(text, channel: channel, key: key)
                if header.version > version {
                    let bytes: Data
                    if header.hash == acceptedHash { bytes = try cached(state, channel).payload }
                    else { bytes = try await get(header.hash + channel.suffix, config, session, channel.limit) }
                    try header.check(bytes, channel: channel)
                    let record = try PropertyListEncoder().encode(Release(manifest: text, payload: bytes))
                    let install = try player.prepare(bytes, channel: channel)
                    try Task.checkCancellation()
                    try record.write(to: state, options: .atomic)
                    await install()
                    version = header.version
                    acceptedHash = header.hash
                }
            } catch {
                if !Task.isCancelled { GameLogger.write(.warn, "BlackEngine: keeping \(channel) v\(version): \(error)") }
            }
            try? await Task.sleep(nanoseconds: 15_000_000_000)
        }
    }

    private static func cached(_ path: URL, _ channel: Channel) throws -> Release {
        guard let length = try path.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              length <= channel.limit + 4096 else { throw PlayerError.signature }
        return try PropertyListDecoder().decode(Release.self, from: Data(contentsOf: path))
    }

    static func get(_ name: String, _ config: Config, _ session: URLSession, _ max: Int) async throws -> Data {
        let url = config.url.appendingPathComponent(name)
        guard url.scheme == "https" else { throw PlayerError.transport }
        let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        let (stream, response) = try await session.bytes(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.expectedContentLength <= Int64(max)
            else { throw PlayerError.transport }
        var bytes = Data()
        if response.expectedContentLength > 0 { bytes.reserveCapacity(Int(response.expectedContentLength)) }
        for try await byte in stream {
            guard bytes.count < max else { throw PlayerError.transport }
            bytes.append(byte)
        }
        return bytes
    }
}

final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
