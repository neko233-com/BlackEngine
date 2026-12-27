import CryptoKit
import Foundation

enum SceneBuild { static let applicationID = "com.blackengine.presentationplayer" }

private enum TestFailure: Error { case check(String) }

private func require(_ condition: Bool, _ message: String) throws {
    if !condition { throw TestFailure.check(message) }
}

private func source(_ version: Int32, _ key: P256.Signing.PrivateKey,
                    _ timeline: Data, _ director: Data, _ brightness: Int) throws -> PresentationFeed.Source {
    let post = Data("""
        {"format":"be.post/1","enabled":true,"brightness":\(brightness),"contrast":256,"saturation":256,"vignette_strength":0,"vignette_radius":256,"bloom_threshold":190,"bloom_strength":0,"tonemap":false}
        """.utf8)
    var files = [String: Data]()
    let refs = [timeline, director, post].flatMap { bytes -> [String] in
        let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        files[hash + ".bepres"] = bytes
        return [String(bytes.count), hash]
    }
    let body = (["BEPRES1", "main", String(version)] + refs).joined(separator: ":")
    let signed = Data("BEP1:\(SceneBuild.applicationID):\(body)".utf8)
    let signature = try key.signature(for: signed).rawRepresentation.base64EncodedString()
    files["presentation.txt"] = Data("\(body):\(signature)".utf8)
    let objects = files
    return { name, limit in
        guard let bytes = objects[name], bytes.count <= limit else { throw TestFailure.check("bad fixture request") }
        return bytes
    }
}

@main
enum PlayerProbe {
    @MainActor
    static func main() async throws {
        let args = CommandLine.arguments
        let archive = try Data(contentsOf: URL(fileURLWithPath: args[1]))
        let root = URL(fileURLWithPath: args[2], isDirectory: true)
        let timeline = try Data(contentsOf: URL(fileURLWithPath: args[3]))
        let authored = try String(contentsOfFile: args[4], encoding: .utf8)
            .replacingOccurrences(of: "\"signal\": \"intercept\"", with: "\"signal\": \"confirm\"")
            .replacingOccurrences(of: "\"fact\": \"target_visible\"", with: "\"fact\": \"score\"")
        let director = Data(authored.utf8)
        let hash = SHA256.hash(data: archive).map { String(format: "%02x", $0) }.joined()
        let player = try WangPresentation(archive: archive, sha256: hash, language: "en")
        let key = P256.Signing.PrivateKey()
        let base = URL(string: "https://updates.example.test/presentation")!
        let store = try PresentationFeed.Store(root: root, base: base, channel: "main", key: key.publicKey)
        let prepare: PresentationFeed.Prepare = { try player.prepare($0, revision: $1) }

        try require(await store.refresh(source(1, key, timeline, director, 12), prepare: prepare), "initial cohort")
        try require(player.grade?.words.first == 12 && player.frame?.matrix.count == 16, "initial grade and camera")
        let opening = player.frame?.matrix
        for _ in 0..<23 { try player.advance(ticks: 8, signals: 0, score: 0) }
        let held = player.frame?.matrix
        try player.advance(ticks: 8, signals: 0, score: 0)
        try require(held != opening && player.frame?.matrix == held, "director wait")
        try player.advance(ticks: 1, signals: 1, score: 1)
        try require(player.frame?.matrix != held, "authored input and fact branch")
        let resume = player.frame?.matrix

        do {
            _ = try await store.refresh(source(2, key, timeline, Data("{}".utf8), 96), prepare: prepare)
            throw TestFailure.check("invalid director installed")
        } catch WangPresentation.Rejected.asset { }
        try require(player.revision == 1 && player.grade?.words.first == 12 && player.frame?.matrix == resume,
                    "semantic failure mutated render inputs")
        try require(await store.refresh(source(2, key, timeline, director, 32), prepare: prepare), "second cohort")
        try require(player.revision == 2 && player.grade?.words.first == 32 && player.frame?.matrix == resume, "migration playhead and grade")

        let reopened = try WangPresentation(archive: archive, sha256: hash, language: "zh-CN")
        let offline = try PresentationFeed.Store(root: root, base: base, channel: "main", key: key.publicKey)
        try require(await offline.restore { try reopened.prepare($0, revision: $1) }, "offline restore")
        try require(reopened.revision == 2 && reopened.grade?.words.first == 32 && reopened.frame?.matrix == opening,
                    "cold restore requires the signed active cohort")
        print("ios presentation host: signed cohorts=2 rejected=1 director branch=1 offline restore=1")
    }
}
