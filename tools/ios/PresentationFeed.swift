import CryptoKit
import Darwin
import Foundation

// The renderer supplies semantic preparation at its safe point. The feed
// authenticates the whole cohort and never executes a downloaded payload.
enum PresentationFeed {
    static let indexLimit = 512
    static let trackLimit = 1_048_576
    static let postLimit = 4_096

    enum Rejection: Error {
        case manifest, payload, stale, busy, cache
    }

    struct Object: Equatable, Sendable {
        let length: Int
        let hash: String

        init(_ size: String, _ hash: String, limit: Int) throws {
            guard let length = Int(size), (1...limit).contains(length), String(length) == size,
                  hash.utf8.count == 64,
                  hash.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
            else { throw Rejection.manifest }
            self.length = length
            self.hash = hash
        }

        func valid(_ data: Data) -> Bool {
            data.count == length && digest(data) == hash && String(data: data, encoding: .utf8) != nil
        }
    }

    struct Header: Sendable {
        let index: String
        let body: String
        let version: Int32
        let objects: [Object]

        init(_ text: String, channel: String, key: P256.Signing.PublicKey) throws {
            let parts = text.components(separatedBy: ":")
            guard !SceneBuild.applicationID.isEmpty, validChannel(channel), text.utf8.count <= indexLimit,
                  parts.count == 10, parts[0] == "BEPRES1", parts[1] == channel,
                  let version = Int32(parts[2]), version > 0, String(version) == parts[2]
            else { throw Rejection.manifest }
            let body = parts.prefix(9).joined(separator: ":")
            guard UpdateSignature.accepts(body, encoded: parts[9], key: key) else { throw Rejection.manifest }
            objects = try [Object(parts[3], parts[4], limit: trackLimit),
                           Object(parts[5], parts[6], limit: trackLimit),
                           Object(parts[7], parts[8], limit: postLimit)]
            self.index = text
            self.body = body
            self.version = version
        }
    }

    struct Snapshot: Codable, Sendable {
        let index: String
        let timeline: Data
        let director: Data
        let post: Data

        var objects: [Data] { [timeline, director, post] }

        func valid(_ header: Header) -> Bool {
            index == header.index && zip(header.objects, objects).allSatisfy { $0.0.valid($0.1) }
        }
    }

    typealias Source = @Sendable (_ filename: String, _ limit: Int) async throws -> Data
    typealias Install = @MainActor @Sendable () -> Void
    typealias Prepare = @MainActor @Sendable (_ snapshot: Snapshot, _ version: Int32) throws -> Install

    actor Store {
        private let accepted: URL
        private let key: P256.Signing.PublicKey
        private let channel: String
        private var floor: Header?
        private var saved: Snapshot?
        private var pending = false
        private(set) var activeVersion: Int32 = 0
        var acceptedVersion: Int32 { floor?.version ?? 0 }

        init(root: URL, base: URL, channel: String, key: P256.Signing.PublicKey) throws {
            guard base.scheme == "https", let host = base.host, !host.isEmpty,
                  base.user == nil, base.password == nil, base.query == nil, base.fragment == nil,
                  validChannel(channel), !SceneBuild.applicationID.isEmpty else { throw Rejection.manifest }
            // A configured mirror does not start a new revision history.
            let scope = Data("\(SceneBuild.applicationID)\n\(channel)\n".utf8) + key.derRepresentation
            var directory = root.appendingPathComponent("BEPRES1-" + digest(scope), isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            accepted = directory.appendingPathComponent("accepted")
            self.key = key
            self.channel = channel
            if let record = try Self.readCached(accepted) {
                let header = try Header(record.index, channel: channel, key: key)
                floor = header
                if record.valid(header) { saved = record }
            }
        }

        private static func readCached(_ pointer: URL) throws -> Snapshot? {
            if !FileManager.default.fileExists(atPath: pointer.path) { return nil }
            let info = try pointer.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
            guard info.isRegularFile == true, info.isSymbolicLink == false,
                  let length = info.fileSize, (1...(trackLimit * 2 + postLimit + 4096)).contains(length)
            else { throw Rejection.cache }
            return try PropertyListDecoder().decode(Snapshot.self, from: Data(contentsOf: pointer))
        }

        func restore(_ prepare: Prepare) async throws -> Bool {
            guard !pending else { throw Rejection.busy }
            guard let saved, let floor, activeVersion == 0 else { return false }
            pending = true
            defer { pending = false }
            try await install(saved, header: floor, persist: false, prepare)
            activeVersion = floor.version
            return true
        }

        func refresh(_ fetch: Source, prepare: Prepare) async throws -> Bool {
            guard !pending else { throw Rejection.busy }
            pending = true
            defer { pending = false }
            let raw = try await fetch("presentation.txt", indexLimit)
            guard raw.count <= indexLimit, let text = String(data: raw, encoding: .ascii) else { throw Rejection.manifest }
            let candidate = try Header(text, channel: channel, key: key)
            if let floor {
                guard candidate.version > floor.version || (candidate.version == floor.version && candidate.body == floor.body)
                else { throw Rejection.stale }
            }
            if candidate.version == activeVersion { return false }
            var payloads = [Data]()
            for (slot, object) in candidate.objects.enumerated() {
                try Task.checkCancellation()
                if let floor, let saved, floor.objects[slot] == object {
                    payloads.append(saved.objects[slot])
                } else {
                    let bytes = try await fetch(object.hash + ".bepres", object.length)
                    guard object.valid(bytes) else { throw Rejection.payload }
                    payloads.append(bytes)
                }
            }
            let snapshot = Snapshot(index: text, timeline: payloads[0], director: payloads[1], post: payloads[2])
            try await install(snapshot, header: candidate, persist: true, prepare)
            floor = candidate
            saved = snapshot
            activeVersion = candidate.version
            return true
        }

        private func install(_ snapshot: Snapshot, header: Header, persist: Bool, _ prepare: Prepare) async throws {
            let pointer = accepted
            let selectedChannel = channel
            let verifier = key
            let stage = persist ? pointer.appendingPathExtension(UUID().uuidString) : nil
            defer { if let stage { try? FileManager.default.removeItem(at: stage) } }
            if let stage {
                let encoder = PropertyListEncoder()
                encoder.outputFormat = .binary
                try encoder.encode(snapshot).write(to: stage, options: .atomic)
            }
            try await MainActor.run {
                try Task.checkCancellation()
                let lock = Darwin.open(pointer.appendingPathExtension("lock").path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
                guard lock >= 0 else { throw Rejection.cache }
                defer { Darwin.close(lock) }
                guard Darwin.lockf(lock, F_TLOCK, 0) == 0 else { throw Rejection.busy }
                if let old = try Self.readCached(pointer) {
                    let committed = try Header(old.index, channel: selectedChannel, key: verifier)
                    guard header.version > committed.version ||
                          (header.version == committed.version && header.body == committed.body)
                    else { throw Rejection.stale }
                }
                let activate = try prepare(snapshot, header.version)
                // A successful rename publishes both the cached snapshot and
                // its rollback floor. The prepared action cannot fail.
                if let stage, Darwin.rename(stage.path, pointer.path) != 0 { throw Rejection.cache }
                activate()
            }
        }
    }

    private static func validChannel(_ channel: String) -> Bool {
        guard let first = channel.utf8.first, (97...122).contains(first), channel.utf8.count <= 32 else { return false }
        return channel.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95 }
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
