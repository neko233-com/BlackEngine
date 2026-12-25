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

func decodeBem3Scene(_ data: [UInt8]) throws -> Bem3Scene {
    if data.count < 244 || data.count > 138674680 { throw Bem3Error.size }
    if bem3U32(data, 4) != 1 { throw Bem3Error.version }
    let flags = bem3U32(data, 8), chunks = bem3U32(data, 12), triangles = bem3U32(data, 16)
    if (flags != 0 && flags != 1) || bem3U32(data, 20) != 0 ||
       chunks < 1 || chunks > 65536 || triangles < 1 || triangles > 1048576 {
        throw Bem3Error.header
    }
    let prefix = flags == 1 ? 120 : 21
    let headerBytes = 24 + prefix * 4
    if data.count < headerBytes + chunks * 4 + triangles * 132 { throw Bem3Error.size }
    var values = [Float](repeating: 0, count: prefix + triangles * 33)
    var i = 0
    while i < prefix {
        values[i] = bem3F32(data, 24 + i * 4)
        i += 1
    }
    var at = headerBytes, done = 0
    for _ in 0..<chunks {
        let count = bem3U32(data, at)
        at += 4
        if count < 1 || count > 65536 || done + count > triangles { throw Bem3Error.chunk }
        var k = 0
        while k < count * 33 {
            values[prefix + done * 33 + k] = bem3F32(data, at + k * 4)
            k += 1
        }
        at += count * 132
        done += count
    }
    if done != triangles || at != data.count { throw Bem3Error.length }
    return Bem3Scene(values: values, behavior: flags == 1, triangles: triangles)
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
    if count < 33 || count % 33 != 0 || count / 33 > 1048576 { FileHandle.standardError.write("BADSIZE \(count)\n".data(using:.utf8)!); throw Bem3Error.size }
    for i in 0..<scene.values.count {
        if i >= 21 && i < start { continue }
        if i < 21 || (i == 21 && start == 120) { continue }
        let v = scene.values[i]
        if !v.isFinite || abs(v) > 16777215 { FileHandle.standardError.write("BAD \(i) \(v) start \(start)\n".data(using:.utf8)!); throw Bem3Error.value }
        let slot = (i - start) % 11
        if slot == 6 && (v < 0 || v != v.rounded()) { FileHandle.standardError.write("BADCOLOR \(i) \(v)\n".data(using:.utf8)!); throw Bem3Error.value }
    }
}
