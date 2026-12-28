import CryptoKit
import Darwin
import Foundation

// A signed catalog commits one complete closure. The content store keeps no
// assembled copy: immutable chunks are durable before publishing the pointer.
extension Feed {
    private static let chunkBytes = 262144
    private static let catalogLimit = 262144

    private static func digest(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    private struct Asset {
        let kind: Channel
        let length: Int
        let hashes: [String]

        init(_ line: String, _ kind: Channel) throws {
            let parts = line.components(separatedBy: ":")
            guard parts.count == 3, parts[0] == kind.rawValue,
                  let size = Int(parts[1]), String(size) == parts[1], (1...kind.limit).contains(size)
            else { throw PlayerError.signature }
            switch kind {
            case .tint: guard size == 3 else { throw PlayerError.signature }
            case .scene: guard size >= 216, (size - 84) % 132 == 0 else { throw PlayerError.signature }
            case .texture: guard size >= 16, size % 4 == 0 else { throw PlayerError.signature }
            case .audio: guard size >= 24, size % 4 == 0 else { throw PlayerError.signature }
            }
            let ids = parts[2].components(separatedBy: ",")
            guard ids.count == (size + Feed.chunkBytes - 1) / Feed.chunkBytes else { throw PlayerError.signature }
            for id in ids {
                guard id.utf8.count == 64,
                      id.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
                else { throw PlayerError.signature }
            }
            self.kind = kind
            length = size
            hashes = ids
        }
    }

    private struct Catalog {
        let entry: Release
        let header: Header
        let rollout: Int
        let speed: Int32
        let particles: [Int32]?
        let quality: (Int32, UInt32, [Int32])?
        let assets: [Asset]
        var pins: Set<String> { Set(assets.flatMap { $0.hashes }) }

        private static func validID(_ id: String) -> Bool {
            let bytes = id.utf8
            guard let first = bytes.first, (97...122).contains(first), bytes.count <= 32 else { return false }
            return bytes.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95 }
        }

        // BPK4 wire order is also the BEParticlesCandidate ABI. Require a
        // canonical ASCII representation, including for signed coordinates.
        private static func parseParticles(_ fields: ArraySlice<String>) throws -> [Int32] {
            let bounds: [ClosedRange<Int32>] = [
                0...1, 0...1, 1...2147483646, 1...4096, 1...3600, 1...3600,
                -1000000...1000000, -1000000...1000000, -1000000...1000000, 0...16777215
            ]
            guard fields.count == bounds.count else { throw PlayerError.signature }
            var values = [Int32]()
            for (text, range) in zip(fields, bounds) {
                guard text.utf8.count <= 10, let value = Int32(text), String(value) == text, range.contains(value)
                else { throw PlayerError.signature }
                values.append(value)
            }
            guard BESpritesEnabled() != 1 || values[1] == 1 else { throw PlayerError.signature }
#if !BE_PARTICLES
            guard values[0] == 0 else { throw PlayerError.signature }
#endif
            return values
        }

        // BPQ1 quality tier + bounded overrides in canonical key order.
        private static func parseQuality(_ fields: [String]) throws -> (Int32, UInt32, [Int32]) {
            let keys = ["render_scale_percent","shadow_map_size","shadow_cascades","virtual_shadow_map",
                        "vsm_virtual_pages","vsm_physical_pages","gi_probes","gi_bounces",
                        "lod_error_percent","visibility_percent","texture_mip_bias","particle_budget",
                        "post_quality","target_fps"]
            let lo: [Int32] = [50,256,1,0,0,0,0,0,25,25,0,0,0,30]
            let hi: [Int32] = [200,16384,4,1,65536,16384,16384,4,400,400,4,1048576,3,120]
            let presets: [[Int32]] = [
                [67,512,1,0,0,0,0,0,200,50,2,4096,0,30],
                [75,1024,2,0,0,0,64,1,150,75,1,16384,1,60],
                [100,2048,3,1,2048,512,256,2,100,100,0,65536,2,60],
                [100,4096,4,1,8192,2048,1024,3,75,150,0,262144,3,120]
            ]
            guard fields.count == 4 || fields.count == 5,
                  let tier = Int32(fields[3]), (0...3).contains(tier), String(tier) == fields[3]
            else { throw PlayerError.signature }
            var words = presets[Int(tier)]
            var mask: UInt32 = 0
            if fields.count == 5 {
                let field = fields[4]
                guard field.utf8.count <= 512 else { throw PlayerError.signature }
                let pairs = field.components(separatedBy: ",")
                guard pairs.count <= 8 else { throw PlayerError.signature }
                var seen = Set<String>()
                for pair in pairs {
                    let bits = pair.components(separatedBy: "=")
                    guard bits.count == 2, let index = keys.firstIndex(of: bits[0]), !seen.contains(bits[0]),
                          bits[1].utf8.count <= 10, let value = Int32(bits[1]), String(value) == bits[1],
                          value >= lo[index], value <= hi[index]
                    else { throw PlayerError.signature }
                    if index == 13 && value != 30 && value != 60 && value != 120 { throw PlayerError.signature }
                    seen.insert(bits[0])
                    mask |= 1 << index
                    words[index] = value
                }
            }
            guard words[3] == 0 || (words[4] >= 1 && words[5] >= 1) else { throw PlayerError.signature }
            return (tier, mask, words)
        }

        // Flatten each package once. References must point backwards, so even
        // a graph of nested diamonds only visits each edge once.
        private static func resolve(_ lines: [String], _ selector: String) throws -> (Int, [Asset], Int32, [Int32]?, (Int32, UInt32, [Int32])?) {
            guard (2...513).contains(lines.count) else { throw PlayerError.signature }
            let fields = lines[0].components(separatedBy: ":")
            let quality: (Int32, UInt32, [Int32])?
            let hasSettings = fields[0] == "BPK4"
            var speed: Int32 = 0
            var particles: [Int32]? = nil
            if fields[0] == "BPQ1" {
                guard !SceneBuild.applicationID.isEmpty, BEGameEnabled() == 1
                else { throw PlayerError.signature }
                quality = try parseQuality(fields)
            } else {
                quality = nil
                if fields[0] == "BPK3" || hasSettings {
                    guard !SceneBuild.applicationID.isEmpty, BEGameEnabled() == 1,
                          fields.count == (hasSettings ? 14 : 4),
                          let n = Int32(fields[3]), (1...4).contains(n), String(n) == fields[3]
                    else { throw PlayerError.signature }
                    speed = n
                    if hasSettings { particles = try parseParticles(fields.dropFirst(4)) }
                } else {
                    guard fields[0] == "BPK2", fields.count == 3 else { throw PlayerError.signature }
                }
            }
            guard validID(fields[2]),
                  let rollout = Int(fields[1]), (0...10000).contains(rollout), String(rollout) == fields[1]
            else { throw PlayerError.signature }
            var nodes = [String: [Channel: String]]()
            var assets = [String: Asset]()
            var lengths = [String: Int]()
            for row in lines.dropFirst() {
                let parts = row.components(separatedBy: ":")
                guard parts.count >= 3, validID(parts[1]), nodes[parts[1]] == nil
                else { throw PlayerError.signature }
                let id = parts[1]
                if parts[0] == "A" {
                    guard parts.count == 5, let kind = Channel(rawValue: parts[2])
                    else { throw PlayerError.signature }
                    let asset = try Asset(parts.dropFirst(2).joined(separator: ":"), kind)
                    var remaining = asset.length
                    for hash in asset.hashes {
                        let size = min(Feed.chunkBytes, remaining)
                        if let old = lengths[hash], old != size { throw PlayerError.signature }
                        lengths[hash] = size
                        remaining -= size
                    }
                    assets[id] = asset
                    nodes[id] = [kind: id]
                } else {
                    guard parts.count == 3, parts[0] == "P" else { throw PlayerError.signature }
                    let refs = parts[2].components(separatedBy: ",")
                    guard (1...32).contains(refs.count), Set(refs).count == refs.count
                    else { throw PlayerError.signature }
                    var closure = [Channel: String]()
                    for ref in refs {
                        guard let dependency = nodes[ref] else { throw PlayerError.signature }
                        for (kind, leaf) in dependency {
                            if let old = closure[kind], old != leaf { throw PlayerError.signature }
                            closure[kind] = leaf
                        }
                    }
                    nodes[id] = closure
                }
            }
            func complete(_ name: String) throws -> [Asset] {
                guard assets[name] == nil, let node = nodes[name], node[.tint] != nil,
                      node[.scene] != nil, node[.texture] != nil else { throw PlayerError.signature }
                return [Channel.tint, .scene, .texture, .audio].compactMap { kind in
                    node[kind].flatMap { assets[$0] }
                }
            }
            let primary = try complete(fields[2])
            if selector.isEmpty { return (rollout, primary, speed, particles, quality) }
            return (rollout, try complete(selector), speed, particles, quality)
        }

        init(_ entry: Release, _ key: P256.Signing.PublicKey, _ selector: String) throws {
            let header = try Header(entry.manifest, kind: "BE4", key: key)
            guard entry.payload.count <= Feed.catalogLimit, Feed.digest(entry.payload) == header.hash,
                  entry.payload.allSatisfy({ $0 == 10 || (33...126).contains($0) }),
                  let text = String(data: entry.payload, encoding: .ascii) else { throw PlayerError.signature }
            let lines = text.components(separatedBy: "\n")
            self.entry = entry
            self.header = header
            if lines[0].hasPrefix("BPK2:") || lines[0].hasPrefix("BPK3:") || lines[0].hasPrefix("BPK4:")
                || lines[0].hasPrefix("BPQ1:") {
                let resolved = try Self.resolve(lines, selector)
                rollout = resolved.0
                assets = resolved.1
                speed = resolved.2
                particles = resolved.3
                quality = resolved.4
                return
            }
            guard selector.isEmpty, entry.payload.count <= 8192,
                  (4...5).contains(lines.count), lines[0].hasPrefix("BPK1:"),
                  let bucket = Int(lines[0].dropFirst(5)), (0...10000).contains(bucket),
                  lines[0] == "BPK1:\(bucket)" else { throw PlayerError.signature }
            rollout = bucket
            speed = 0
            particles = nil
            quality = nil
            var list = try [Asset(lines[1], .tint), Asset(lines[2], .scene), Asset(lines[3], .texture)]
            if lines.count == 5 { list.append(try Asset(lines[4], .audio)) }
            assets = list
        }
    }

    private struct Store {
        let chunks: URL
        let pointer: URL
        let bucket: Int
        let selector: String

        init(_ root: URL, _ config: Config) throws {
            selector = config.assetGroup ?? ""
            var scope = Data(config.url.absoluteString.utf8) + config.spki
            if !selector.isEmpty { scope += Data((":group:" + selector).utf8) }
            var directory = root.appendingPathComponent("BE4-" + Feed.digest(scope), isDirectory: true)
            chunks = directory.appendingPathComponent("chunks", isDirectory: true)
            pointer = directory.appendingPathComponent("accepted")
            let fs = FileManager.default
            try fs.createDirectory(at: chunks, withIntermediateDirectories: true)
            var flags = URLResourceValues()
            flags.isExcludedFromBackup = true
            try directory.setResourceValues(flags)
            let cohort = directory.appendingPathComponent("bucket")
            if !fs.fileExists(atPath: cohort.path) {
                try Data(String(Int.random(in: 0..<10000)).utf8).write(to: cohort, options: .atomic)
            }
            let saved = try String(contentsOf: cohort, encoding: .ascii)
            guard let value = Int(saved), (0..<10000).contains(value), String(value) == saved
            else { throw PlayerError.signature }
            bucket = value
        }

        func load(_ key: P256.Signing.PublicKey) throws -> Catalog? {
            if !FileManager.default.fileExists(atPath: pointer.path) { return nil }
            guard let size = try pointer.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size <= Feed.catalogLimit + 4096 else { throw PlayerError.signature }
            let release = try PropertyListDecoder().decode(Release.self, from: Data(contentsOf: pointer))
            return try Catalog(release, key, selector)
        }

        func prune(_ hashes: Set<String>) throws {
            let fs = FileManager.default
            for file in try fs.contentsOfDirectory(at: chunks, includingPropertiesForKeys: nil) {
                if file.pathExtension == "bechunk" && !hashes.contains(file.deletingPathExtension().lastPathComponent) {
                    try fs.removeItem(at: file)
                }
            }
        }

        func assemble(_ asset: Asset, _ config: Config, session: URLSession?) async throws -> Data {
            var payload = Data()
            payload.reserveCapacity(asset.length)
            for id in asset.hashes {
                try Task.checkCancellation()
                let count = min(Feed.chunkBytes, asset.length - payload.count)
                let file = chunks.appendingPathComponent(id + ".bechunk")
                if let info = try? file.resourceValues(forKeys: [.fileSizeKey]), info.fileSize == count,
                   let bytes = try? Data(contentsOf: file), bytes.count == count, Feed.digest(bytes) == id {
                    payload.append(bytes)
                } else {
                    guard let session else { throw PlayerError.transport }
                    let data = try await Feed.get(file.lastPathComponent, config, session, count)
                    guard data.count == count, Feed.digest(data) == id else { throw PlayerError.signature }
                    try data.write(to: file, options: .atomic)
                    payload.append(data)
                }
            }
            return payload
        }

        func activate(_ catalog: Catalog, _ config: Config, _ renderer: Renderer, session: URLSession?) async throws {
            var actions: [@MainActor () -> Void] = []
            var required = 0
            for asset in catalog.assets {
                let payload = try await assemble(asset, config, session: session)
                let layers = try Feed.validate(payload, channel: asset.kind)
                if asset.kind == .scene { required = layers }
                if asset.kind == .texture && layers < required { throw PlayerError.geometry }
                actions.append(try renderer.prepare(payload, channel: asset.kind, cached: session == nil))
            }
            if catalog.assets.count == 3 { actions.append { renderer.resetAudio() } }
            try Task.checkCancellation()
            // Write the record off the draw actor. Only the same-directory
            // rename below changes the accepted pointer and rollback floor.
            let staged: URL? = session == nil ? nil : pointer.appendingPathExtension(UUID().uuidString)
            if let staged {
                let record = try PropertyListEncoder().encode(catalog.entry)
                try record.write(to: staged, options: .atomic)
            }
            defer { if let staged { try? FileManager.default.removeItem(at: staged) } }
            // No await from reading the old emitter's previousFrame through
            // committing its replacement and swapping the paired resources.
            let install = actions
            let speed = catalog.speed
            let settings = catalog.particles
            let quality = catalog.quality
            let accepted = pointer
            try await MainActor.run {
                try Task.checkCancellation()
                try renderer.installSettings(speed, particles: settings, quality: quality) {
                    if let staged, Darwin.rename(staged.path, accepted.path) != 0 {
                        throw PlayerError.transport
                    }
                }
                for action in install { action() }
            }
        }
    }

    static func watchBundle(_ config: Config, _ key: P256.Signing.PublicKey,
                            _ root: URL, _ renderer: Renderer) async throws {
        let store = try Store(root, config)
        var committed = try store.load(key)
        var active: Int32 = 0
        if let saved = committed {
            do {
                try await store.activate(saved, config, renderer, session: nil)
                active = saved.header.version
            } catch { GameLogger.write(.warn, "BlackEngine: cached BE4 needs repair: \(error)") }
        }
        try Task.checkCancellation()
        await renderer.finishLocalRestore()
        let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        while !Task.isCancelled {
            do {
                let bytes = try await get("bundle.txt", config, session, 192)
                guard let signed = String(data: bytes, encoding: .ascii) else { throw PlayerError.signature }
                let header = try Header(signed, kind: "BE4", key: key)
                let previous = committed?.header.version ?? 0
                guard header.version > previous ||
                      (header.version == previous && header.hash == committed?.header.hash)
                else { throw PlayerError.signature }
                if header.version > active {
                    let next: Catalog
                    if let old = committed, header.version == previous {
                        next = old
                    } else {
                        let data = try await get(header.hash + ".becat", config, session, catalogLimit)
                        next = try Catalog(Release(manifest: signed, payload: data), key, store.selector)
                    }
                    if header.version == previous || store.bucket < next.rollout {
                        try store.prune(next.pins.union(committed?.pins ?? []))
                        try await store.activate(next, config, renderer, session: session)
                        committed = next
                        active = header.version
                        try store.prune(next.pins)
                    }
                }
            } catch {
                if !Task.isCancelled { GameLogger.write(.warn, "BlackEngine: keeping BE4 v\(active): \(error)") }
            }
            try? await Task.sleep(nanoseconds: 15_000_000_000)
        }
    }
}
