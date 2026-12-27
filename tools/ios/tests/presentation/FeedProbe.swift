import CryptoKit
import Foundation

enum SceneBuild { static let applicationID = "com.blackengine.presentationfirst" }

enum ProbeError: Error { case content, assertion(String) }

func require(_ ok: Bool, _ context: String) throws {
    if !ok { throw ProbeError.assertion(context) }
}

actor Origin {
    private let files: [String: Data]
    private(set) var requests = [String]()

    init(_ files: [String: Data]) { self.files = files }

    func get(_ name: String, limit: Int) throws -> Data {
        requests.append(name)
        guard let data = files[name], data.count <= limit else { throw ProbeError.content }
        return data
    }
}

@MainActor
final class PlayerProbe {
    let validator: URL
    let root: URL
    private(set) var installs = [Int32]()

    init(validator: URL, root: URL) {
        self.validator = validator
        self.root = root
    }

    func prepare(_ snapshot: PresentationFeed.Snapshot, _ version: Int32) throws -> PresentationFeed.Install {
        let directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        try snapshot.timeline.write(to: directory.appendingPathComponent("timeline.cinematic.json"))
        try snapshot.director.write(to: directory.appendingPathComponent("story.director.json"))
        try snapshot.post.write(to: directory.appendingPathComponent("post.json"))
        let process = Process()
        process.executableURL = validator
        process.currentDirectoryURL = directory
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw ProbeError.content }
        return { self.installs.append(version) }
    }
}

func release(_ revision: Int32, _ key: P256.Signing.PrivateKey, _ payloads: [Data],
             app: String = SceneBuild.applicationID, channel: String = "main") throws -> [String: Data] {
    var body = "BEPRES1:\(channel):\(revision)"
    var files = [String: Data]()
    for data in payloads {
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        body += ":\(data.count):\(digest)"
        files[digest + ".bepres"] = data
    }
    let signature = try key.signature(for: Data("BEP1:\(app):\(body)".utf8)).rawRepresentation.base64EncodedString()
    files["presentation.txt"] = Data("\(body):\(signature)".utf8)
    return files
}

@main
struct FeedProbe {
    @MainActor
    static func main() async throws {
        let args = CommandLine.arguments
        try require(args.count == 5, "Expected validator, test root, timeline and director")
        let validator = URL(fileURLWithPath: args[1])
        let root = URL(fileURLWithPath: args[2], isDirectory: true)
        let timeline = try Data(contentsOf: URL(fileURLWithPath: args[3]))
        let director = try Data(contentsOf: URL(fileURLWithPath: args[4]))
        let post = Data(#"{"format":"be.post/1","enabled":true,"brightness":-12,"contrast":290,"saturation":180,"vignette_strength":32,"vignette_radius":140,"bloom_threshold":190,"bloom_strength":48,"tonemap":true}"#.utf8)
        let nextPost = Data(String(decoding: post, as: UTF8.self).replacingOccurrences(of: "-12", with: "4").utf8)
        let key = P256.Signing.PrivateKey()
        let base = URL(string: "https://updates.invalid/main/")!
        let storeRoot = root.appendingPathComponent("store", isDirectory: true)
        let store = try PresentationFeed.Store(root: storeRoot, base: base, channel: "main", key: key.publicKey)
        let player = PlayerProbe(validator: validator, root: root)
        let prepare: PresentationFeed.Prepare = { try player.prepare($0, $1) }
        let first = try release(1, key, [timeline, director, post])

        for bad in try [release(1, key, [timeline, director, post], app: "com.blackengine.otherproject"),
                        release(1, key, [timeline, director, post], channel: "alt")] {
            let source = Origin(bad)
            do {
                _ = try await store.refresh({ try await source.get($0, limit: $1) }, prepare: prepare)
                throw ProbeError.assertion("Accepted a foreign app or channel")
            } catch PresentationFeed.Rejection.manifest { }
            try require(await source.requests == ["presentation.txt"], "Fetched a payload before scope validation")
        }

        let origin = Origin(first)
        let firstAccepted = try await store.refresh({ try await origin.get($0, limit: $1) }, prepare: prepare)
        try require(firstAccepted && player.installs == [1], "Initial activation did not publish")
        try require(await origin.requests.count == 4, "Missing initial payloads")
        let mirror = URL(string: "https://mirror.invalid/same-release/")!
        let held = try PresentationFeed.Store(root: storeRoot, base: mirror, channel: "main", key: key.publicKey)
        try require(await held.acceptedVersion == 1, "Mirror reset the rollback floor")

        let invalidPost = Data(#"{"format":"be.post/1","enabled":true}"#.utf8)
        let rejected = Origin(try release(2, key, [timeline, director, invalidPost]))
        do {
            _ = try await store.refresh({ try await rejected.get($0, limit: $1) }, prepare: prepare)
            throw ProbeError.assertion("Prepared an invalid Wang candidate")
        } catch ProbeError.content { }
        try require(await store.acceptedVersion == 1, "Semantic failure raised the rollback floor")
        try require(player.installs == [1], "Semantic failure mutated presentation")

        let second = try release(2, key, [timeline, director, nextPost])
        var tampered = second
        let nextHash = SHA256.hash(data: nextPost).map { String(format: "%02x", $0) }.joined()
        tampered[nextHash + ".bepres"] = Data(repeating: 32, count: nextPost.count)
        let badObject = Origin(tampered)
        do {
            _ = try await store.refresh({ try await badObject.get($0, limit: $1) }, prepare: prepare)
            throw ProbeError.assertion("Accepted a same-size bad digest")
        } catch PresentationFeed.Rejection.payload { }
        try require(await store.acceptedVersion == 1, "Payload failure raised the rollback floor")

        let recovered = Origin(second)
        let secondAccepted = try await store.refresh({ try await recovered.get($0, limit: $1) }, prepare: prepare)
        try require(secondAccepted && player.installs == [1, 2], "Valid recovery did not activate")
        try require(await recovered.requests == ["presentation.txt", nextHash + ".bepres"], "Downloaded unchanged resources")
        do {
            _ = try await held.restore(prepare)
            throw ProbeError.assertion("A second store restored an older snapshot")
        } catch PresentationFeed.Rejection.stale { }

        let offline = try PresentationFeed.Store(root: storeRoot, base: base, channel: "main", key: key.publicKey)
        let offlineRestored = try await offline.restore(prepare)
        try require(offlineRestored && player.installs == [1, 2, 2], "Offline restore picked the wrong cohort")
        let stale = Origin(first)
        do {
            _ = try await offline.refresh({ try await stale.get($0, limit: $1) }, prepare: prepare)
            throw ProbeError.assertion("Offline recovery allowed a rollback")
        } catch PresentationFeed.Rejection.stale { }
        try require(await stale.requests == ["presentation.txt"], "Downloaded a stale payload")
        let conflict = Origin(try release(2, key, [timeline, director, post]))
        do {
            _ = try await offline.refresh({ try await conflict.get($0, limit: $1) }, prepare: prepare)
            throw ProbeError.assertion("Allowed a conflicting accepted version")
        } catch PresentationFeed.Rejection.stale { }
        try require(await conflict.requests == ["presentation.txt"], "Downloaded a conflicting payload")

        let failRoot = root.appendingPathComponent("failure", isDirectory: true)
        let blocked = try PresentationFeed.Store(root: failRoot, base: base, channel: "main", key: key.publicKey)
        let roots = try FileManager.default.contentsOfDirectory(at: failRoot, includingPropertiesForKeys: nil)
        try require(roots.count == 1, "Ambiguous cache fixture")
        let failPointer = roots[0].appendingPathComponent("accepted")
        let blockPersist: PresentationFeed.Prepare = { snapshot, version in
            let install = try player.prepare(snapshot, version)
            try FileManager.default.createDirectory(at: failPointer, withIntermediateDirectories: false)
            return install
        }
        let retryFirst = Origin(first)
        do {
            _ = try await blocked.refresh({ try await retryFirst.get($0, limit: $1) }, prepare: blockPersist)
            throw ProbeError.assertion("Ignored failure to persist the new generation")
        } catch PresentationFeed.Rejection.cache { }
        try require(await blocked.activeVersion == 0, "Failed rename activated a candidate")
        try require(player.installs == [1, 2, 2], "Failed rename called the install closure")

        print(#"{"ok":true,"revisions":2,"rejections":8,"offlineRestore":true,"wangValidation":true,"mirrorFloor":true}"#)
    }
}
