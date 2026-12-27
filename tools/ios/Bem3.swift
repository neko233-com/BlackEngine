import Foundation

// Pure Swift BE2/BEM3 scene decoder for the iOS host.
// Layout parity with src/core/SceneFormat.wang and UpdateManifest.java:
// 21 header f32, optional 99 behavior f32, then 33 f32 per triangle.
enum Bem3Error: Error {
    case size
    case version
    case header
    case chunk
    case length
    case value
}

struct Bem3Scene {
    let values: [Float]
    let behavior: Bool
    let triangles: Int
}

func bem3U32(_ bytes: [UInt8], _ offset: Int) -> Int {
    return Int(bytes[offset]) | (Int(bytes[offset + 1]) << 8) |
           (Int(bytes[offset + 2]) << 16) | (Int(bytes[offset + 3]) << 24)
}

func bem3F32(_ bytes: [UInt8], _ offset: Int) -> Float {
    return Float(bitPattern: UInt32(truncatingIfNeeded: bem3U32(bytes, offset)))
}

// Preserve mapped BE2 bytes. Strip only BEM3 headers, never reinterpret them
// as vertex/behavior words. No per-float copy or second [UInt8] allocation.
func scenePayload(_ data: Data) throws -> Data {
    guard (216...138674680).contains(data.count), data.count % 4 == 0 else { throw Bem3Error.size }
    return try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Data in
        func word(_ at: Int) -> Int {
            Int(raw.loadUnaligned(fromByteOffset: at, as: UInt32.self))
        }
        guard word(0) == 0x334d4542 else {
            guard data.count <= 8650836, (data.count - 84) % 132 == 0 else { throw Bem3Error.size }
            return data
        }
        guard word(4) == 1, word(8) <= 1, word(20) == 0 else { throw Bem3Error.header }
        let prefix = word(8) == 1 ? 480 : 84, chunks = word(12), triangles = word(16)
        guard (1...65536).contains(chunks), (1...1048576).contains(triangles),
              data.count == 24 + prefix + 4 * chunks + 132 * triangles,
              (word(24+84) == Float(-16777216).bitPattern) == (prefix == 480)
                else { throw Bem3Error.length }
        let base = raw.baseAddress!.assumingMemoryBound(to: UInt8.self)
        var output = Data(capacity: prefix + 132 * triangles)
        output.append(base + 24, count: prefix)
        var at = 24 + prefix, left = triangles
        for _ in 0..<chunks {
            let n = word(at)
            guard (1...65536).contains(n), n <= left else { throw Bem3Error.chunk }
            output.append(base + at + 4, count: n * 132)
            at += 4 + n * 132
            left -= n
        }
        guard left == 0 else { throw Bem3Error.length }
        return output
    }
}

func decodeBem3Scene(_ data: [UInt8]) throws -> Bem3Scene {
    guard data.starts(with: [66,69,77,51]) else { throw Bem3Error.header }
    let payload = try scenePayload(Data(data))
    let values = payload.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    let behavior = values[21] == -16777216
    return Bem3Scene(values: values, behavior: behavior, triangles: (values.count - (behavior ? 120 : 21)) / 33)
}

func decodeBe2Scene(_ data: [UInt8]) throws -> Bem3Scene {
    if data.count < 216 || data.count > (21 + 33 * 65536) * 4 || data.count % 4 != 0 {
        throw Bem3Error.size
    }
    var values = [Float](repeating: 0, count: data.count / 4)
    var i = 0
    while i < values.count {
        values[i] = bem3F32(data, i * 4)
        i += 1
    }
    let behavior = values.count >= 22 && values[21] == -16777216.0
    return Bem3Scene(values: values, behavior: behavior, triangles: (values.count - (behavior ? 120 : 21)) / 33)
}

func decodeSceneBytes(_ data: [UInt8]) throws -> Bem3Scene {
    if data.count >= 4 && data[0] == 66 && data[1] == 69 && data[2] == 77 && data[3] == 51 {
        return try decodeBem3Scene(data)
    }
    return try decodeBe2Scene(data)
}

func validateSceneValues(_ scene: Bem3Scene) throws {
    let start = scene.behavior ? 120 : 21
    let count = scene.values.count - start
    if count < 33 || count % 33 != 0 || count / 33 > 1048576 { throw Bem3Error.size }
    for i in 0..<scene.values.count {
        if i >= 21 && i < start { continue }
        if i < 21 || (i == 21 && start == 120) { continue }
        let v = scene.values[i]
        if !v.isFinite || abs(v) > 16777215 { throw Bem3Error.value }
        let slot = (i - start) % 11
        if slot == 6 && (v < 0 || v != v.rounded()) { throw Bem3Error.value }
    }
}
