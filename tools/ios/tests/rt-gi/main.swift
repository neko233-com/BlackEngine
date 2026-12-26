import Foundation
import Metal

// Hardware GI bake over the real BEMetalRtScene BLAS/TLAS using Metal ray
// queries. argv[1] is the compiled gi.metallib path.
func triangle(_ z: Float, _ r: Float) -> [Float] {
    var v = [Float]()
    v.reserveCapacity(33 * 3)
    for p: (Float, Float, Float) in [(-2.0, -2.0, z), (2.0, -2.0, z), (0.0, 2.0, z)] {
        for _ in 0..<11 { v.append(0) }
        v[0] = p.0; v[1] = p.1; v[2] = p.2
        v[6] = r
    }
    return v
}

let identity: [Float] = [1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1]
let yaw: [Float] = [0,0,-1,0, 0,1,0,0, 1,0,0,0, 0.5,0,0.25,1]

guard CommandLine.arguments.count >= 2,
      let dev = MTLCreateSystemDefaultDevice(),
      let queue = dev.makeCommandQueue(),
      BEProbeMetalRtCaps(dev).hardware_rt,
      let lib = try? dev.makeLibrary(URL: URL(fileURLWithPath: CommandLine.arguments[1])),
      let fn = lib.makeFunction(name: "giProbe"),
      let pipe = try? dev.makeComputePipelineState(function: fn),
      let scene = BEMetalRtScene(device: dev, queue: queue,
          meshes: [triangle(0, 1), triangle(0, 0.2)], instances: [
          BEMetalRtInstance(blas: 0, transform: identity, mask: 1),
          BEMetalRtInstance(blas: 1, transform: yaw, mask: 2),
          BEMetalRtInstance(blas: 0, transform: identity, mask: 3)
      ]) else { fatalError("FAIL: Metal hardware GI setup") }

let probes = 64, rays = 8
var params = [UInt32](repeating: 0, count: 20)
params[0] = UInt32(probes); params[1] = UInt32(rays)
params[4..<8].withUnsafeMutableBufferPointer { p in
    p[0] = Float(-2.5).bitPattern; p[1] = Float(-1.0).bitPattern
    p[2] = Float(-2.5).bitPattern; p[3] = Float(0.0).bitPattern
}
params[8..<12].withUnsafeMutableBufferPointer { p in
    p[0] = Float(2.5).bitPattern; p[1] = Float(2.5).bitPattern
    p[2] = Float(2.5).bitPattern; p[3] = Float(0.0).bitPattern
}
params[12..<16].withUnsafeMutableBufferPointer { p in
    p[0] = Float(0.35).bitPattern; p[1] = Float(0.9).bitPattern
    p[2] = Float(0.25).bitPattern; p[3] = Float(0.6).bitPattern
}
params[16..<20].withUnsafeMutableBufferPointer { p in
    p[0] = UInt32(rays); p[1] = Float(0.9).bitPattern
    p[2] = Float(0.12).bitPattern; p[3] = Float(0.28).bitPattern
}
guard let paramBuf = dev.makeBuffer(bytes: params, length: 80, options: [.storageModePrivate]),
      let current = dev.makeBuffer(length: probes * 32, options: [.storageModePrivate]),
      let readback = dev.makeBuffer(length: probes * 32, options: [.storageModeShared]) else {
    fatalError("FAIL: Metal GI buffers")
}

func bake(_ mask: UInt32) -> [Float] {
    params[2] = mask
    let upd = dev.makeBuffer(bytes: params, length: 80, options: [.storageModeShared])!
    guard let cmd = queue.makeCommandBuffer(), let enc = cmd.makeComputeCommandEncoder() else {
        fatalError("FAIL: Metal GI encoder")
    }
    enc.setComputePipelineState(pipe)
    enc.setAccelerationStructure(scene.tlas, bufferIndex: 0)
    enc.setBuffer(upd, offset: 0, index: 1)
    enc.setBuffer(current, offset: 0, index: 2)
    enc.dispatchThreads(MTLSize(width: probes, height: 1, depth: 1),
                        threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1))
    enc.endEncoding()
    cmd.commit(); cmd.waitUntilCompleted()
    guard cmd.status == .completed else { fatalError("FAIL: Metal GI command") }
    let copy = queue.makeCommandBuffer()!
    let blit = copy.makeBlitCommandEncoder()!
    blit.copy(from: current, sourceOffset: 0, to: readback, destinationOffset: 0, size: probes * 32)
    blit.endEncoding(); copy.commit(); copy.waitUntilCompleted()
    let ptr = readback.contents().assumingMemoryBound(to: Float.self)
    return Array(UnsafeBufferPointer(start: ptr, count: probes * 8))
}

let all = bake(0), onlyA = bake(1), onlyB = bake(2), none = bake(0x100)
func mean(_ a: [Float]) -> Double {
    var s = 0.0
    for i in stride(from: 0, to: a.count, by: 8) { s += Double(a[i] + a[i+1] + a[i+2]) }
    return s / Double(probes)
}
func delta(_ a: [Float], _ b: [Float]) -> Double {
    var s = 0.0
    for i in stride(from: 0, to: a.count, by: 8) {
        s += abs(Double(a[i] + a[i+1] + a[i+2]) - Double(b[i] + b[i+1] + b[i+2]))
    }
    return s / Double(probes)
}
FileHandle.standardError.write("DEBUG none=\(mean(none)) maskSeen=\(none[6])\n".data(using:.utf8)!)
let mAll = mean(all), mA = mean(onlyA), mB = mean(onlyB)
FileHandle.standardError.write("DEBUG mAll=\(mAll) mA=\(mA) mB=\(mB) maskA=\(all[6]) maskB=\(onlyA[6])\n".data(using:.utf8)!)
let dA = delta(all, onlyA), dB = delta(all, onlyB)
guard mAll > 0.05, mA > 0.05, mB > 0.05, dA > 0.001, dB > 0.001 else {
    fatalError("FAIL: Metal GI readback all=\(mAll) A=\(mA) B=\(mB) dA=\(dA) dB=\(dB)")
}
print(String(format: "metal-gi-ok device=%@ probes=%d rays=%d means=%.5f,%.5f,%.5f deltas=%.5f,%.5f",
             dev.name, probes, rays, mAll, mA, mB, dA, dB))
