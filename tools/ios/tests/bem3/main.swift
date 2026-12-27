import Foundation

func check(_ ok: Bool, _ label: String) {
    if !ok { fatalError("FAIL: " + label) }
}

let args = CommandLine.arguments
let be2 = [UInt8](try Data(contentsOf: URL(fileURLWithPath: args[1])))
let bem3 = [UInt8](try Data(contentsOf: URL(fileURLWithPath: args[2])))
let a = try decodeSceneBytes(be2)
let b = try decodeSceneBytes(bem3)
try validateSceneValues(a)
try validateSceneValues(b)
print("a",a.triangles,a.behavior,"b",b.triangles,b.behavior)
check(a.behavior && b.behavior, "behavior marker")
check(a.values == b.values, "BE2/BEM3 parity")
check(a.behavior && a.values[21] == -16777216.0, "behavior marker")
check(Int(a.values[22]) == 27 && Int(a.values[23]) == 10, "behavior key/initial")
var maxLayer = 0
var i = a.behavior ? 120 : 21
while i < a.values.count {
    let code = a.values[i + 10]
    let surface = code > 515 ? code.truncatingRemainder(dividingBy: 1024) : code
    if code != 0 && code != 1 && (surface < 256 || surface > 515) { fatalError("FAIL: material code") }
    if surface > 1 { maxLayer = max(maxLayer, (Int(surface) - 256) / 4) }
    i += 33
}
check(maxLayer <= 64, "material layer")

// Synthetic 65537-triangle chunked BEM3 with behavior marker.
let triangles = 65537, prefix = 120, chunks = 2, first = 65536
var data = [UInt8](repeating: 0, count: 24 + prefix * 4 + chunks * 4 + triangles * 132)
data[0] = 66; data[1] = 69; data[2] = 77; data[3] = 51
func put32(_ off: Int, _ v: Int) {
    data[off] = UInt8(v & 255); data[off + 1] = UInt8((v >> 8) & 255)
    data[off + 2] = UInt8((v >> 16) & 255); data[off + 3] = UInt8((v >> 24) & 255)
}
func putFloat(_ off: Int, _ v: Float) { put32(off, Int(v.bitPattern)) }
put32(4, 1); put32(8, 1); put32(12, chunks); put32(16, triangles)
putFloat(24 + 21 * 4, -16777216)
var at = 24 + prefix * 4
put32(at, first); at += 4
for i in 0..<first * 33 {
    if i % 33 == 6 { putFloat(at + i * 4, 16777215) }
}
at += first * 132
put32(at, 1); at += 4
putFloat(at + 6 * 4, 16777215)
let big = try decodeSceneBytes(data)
try validateSceneValues(big)
check(big.triangles == triangles, "65537 triangle BEM3")
var bad = data; bad[4] = 9
do { _ = try decodeSceneBytes(bad); fatalError("FAIL: bad version accepted") } catch {}
print("swift-bem3-ok fixtures=\(a.triangles) big=\(big.triangles)")
