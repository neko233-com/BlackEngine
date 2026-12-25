import Foundation
import Metal

func triangle(_ z: Float, _ r: Float) -> [Float] {
    var v = [Float]()
    v.reserveCapacity(33 * 3)
    let pts: [(Float, Float, Float)] = [(-0.1, -0.1, z), (0.1, -0.1, z), (0, 0.1, z)]
    for p in pts {
        for _ in 0..<11 { v.append(0) }
        v[0] = p.0; v[1] = p.1; v[2] = p.2
        v[6] = r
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
