import Foundation
import Metal

func triangle(_ z: Float, _ r: Float) -> [Float] {
    var v = [Float](repeating: 0, count: 33 * 3)
    let pts: [(Float, Float, Float)] = [(-2.0, -2.0, z), (2.0, -2.0, z), (0.0, 2.0, z)]
    for t in 0..<3 {
        let o = t * 33
        for (k, p) in pts.enumerated() {
            let dst = o + [0, 11, 22][k]
            v[dst] = p.0; v[dst + 1] = p.1; v[dst + 2] = p.2
        }
        v[o + 6] = r
    }
    return v
}
let identity: [Float] = [1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1]
let yaw: [Float] = [0,0,-1,0, 0,1,0,0, 1,0,0,0, 0.5,0,0.25,1]

guard let dev = MTLCreateSystemDefaultDevice(), let queue = dev.makeCommandQueue() else {
    fatalError("FAIL: no Metal device")
}
let caps = BEProbeMetalRtCaps(dev)
guard caps.hardware_rt else { fatalError("FAIL: " + caps.driver_status) }
guard let scene = BEMetalRtScene(device: dev, queue: queue,
    meshes: [triangle(0, 1), triangle(0, 0.2)], instances: [
    BEMetalRtInstance(blas: 0, transform: identity, mask: 1),
    BEMetalRtInstance(blas: 1, transform: yaw, mask: 2),
    BEMetalRtInstance(blas: 0, transform: identity, mask: 3)
]) else { fatalError("FAIL: hardware BLAS/TLAS build") }
print("metal-rt-ok device=\(dev.name) blases=\(scene.blases.count) instances=\(scene.instances) triangles=\(scene.triangles)")
