import Foundation
import Metal

// Native Metal hardware BLAS/TLAS driver binding (MTLAccelerationStructure).
// Builds one primitive BLAS per mesh and an instance TLAS; command buffers
// complete before publication. Requires Metal ray tracing support.
public struct BEMetalRtCaps {
    public let backend = "metal"
    public let hardware_extension: Bool
    public let hardware_rt: Bool
    public let driver_status: String
    public let maxInstances: Int = 1024
    public let maxTriangles: Int = 4096
}

public func BEProbeMetalRtCaps(_ device: MTLDevice) -> BEMetalRtCaps {
    if #available(macOS 11.0, iOS 14.0, *) {
        let ok = device.supportsRaytracing
        return BEMetalRtCaps(hardware_extension: ok, hardware_rt: ok,
            driver_status: ok ? "Metal MTLAccelerationStructure driver bound"
                              : "Metal device does not support ray tracing")
    }
    return BEMetalRtCaps(hardware_extension: false, hardware_rt: false,
        driver_status: "Metal acceleration structure API unavailable")
}

public struct BEMetalRtInstance {
    public let blas: Int
    public let transform: [Float] // 16 floats, column-major 4x4
    public let mask: UInt32
    public init(blas: Int, transform: [Float], mask: UInt32) {
        self.blas = blas
        self.transform = transform
        self.mask = mask
    }
}

@available(macOS 11.0, iOS 14.0, *)
public final class BEMetalRtScene {
    public let device: MTLDevice
    public let caps: BEMetalRtCaps
    public let blases: [MTLAccelerationStructure]
    public let tlas: MTLAccelerationStructure
    public let instanceDescriptorBuffer: MTLBuffer
    public let triangles: Int
    public let instances: Int
    private let vertexBuffers: [MTLBuffer]
    private let indexBuffers: [MTLBuffer]

    public init?(device: MTLDevice, queue: MTLCommandQueue,
                 meshes: [[Float]], instances: [BEMetalRtInstance]) {
        let caps = BEProbeMetalRtCaps(device)
        guard caps.hardware_rt, !meshes.isEmpty, !instances.isEmpty,
              meshes.count <= caps.maxInstances, instances.count <= caps.maxInstances else { return nil }
        var built: [MTLAccelerationStructure] = []
        var verts: [MTLBuffer] = []
        var inds: [MTLBuffer] = []
        var total = 0
        for mesh in meshes {
            guard !mesh.isEmpty, mesh.count % 33 == 0, mesh.count / 33 <= caps.maxTriangles else { return nil }
            let count = mesh.count / 33
            total += count
            var vertices: [Float] = []
            vertices.reserveCapacity(count * 9)
            var indices: [UInt32] = []
            indices.reserveCapacity(count * 3)
            for t in 0..<count {
                let o = t * 33
                for slot in [0, 11, 22] {
                    vertices.append(mesh[o + slot])
                    vertices.append(mesh[o + slot + 1])
                    vertices.append(mesh[o + slot + 2])
                }
                let base = UInt32(t * 3)
                indices.append(base); indices.append(base + 1); indices.append(base + 2)
            }
            guard let vbuf = device.makeBuffer(bytes: vertices, length: vertices.count * 4,
                                               options: [.storageModePrivate]),
                  let ibuf = device.makeBuffer(bytes: indices, length: indices.count * 4,
                                               options: [.storageModePrivate]) else { return nil }
            let geom = MTLAccelerationStructureTriangleGeometryDescriptor()
            geom.vertexBuffer = vbuf
            geom.vertexStride = 12
            geom.vertexFormat = .float3
            geom.indexBuffer = ibuf
            geom.indexType = .uint32
            geom.triangleCount = count
            let desc = MTLPrimitiveAccelerationStructureDescriptor()
            desc.geometryDescriptors = [geom]
            let sizes = device.accelerationStructureSizes(descriptor: desc)
            guard let blas = device.makeAccelerationStructure(size: sizes.accelerationStructureSize),
                  let scratch = device.makeBuffer(length: sizes.buildScratchBufferSize,
                                                  options: [.storageModePrivate]),
                  let cmd = queue.makeCommandBuffer(),
                  let encoder = cmd.makeAccelerationStructureCommandEncoder() else { return nil }
            encoder.build(accelerationStructure: blas, descriptor: desc,
                          scratchBuffer: scratch, scratchBufferOffset: 0)
            encoder.endEncoding()
            cmd.commit(); cmd.waitUntilCompleted()
            guard cmd.status == .completed else { return nil }
            built.append(blas)
            verts.append(vbuf)
            inds.append(ibuf)
        }
        var descriptors: [MTLAccelerationStructureInstanceDescriptor] = []
        descriptors.reserveCapacity(instances.count)
        for inst in instances {
            guard inst.blas >= 0 && inst.blas < built.count, inst.transform.count == 16 else { return nil }
            var d = MTLAccelerationStructureInstanceDescriptor()
            d.accelerationStructureIndex = UInt32(inst.blas)
            d.mask = inst.mask
            d.options = []
            d.intersectionFunctionTableOffset = 0
            var matrix: MTLPackedFloat4x3 = MTLPackedFloat4x3()
            withUnsafeMutableBytes(of: &matrix) { raw in
                let dst = raw.bindMemory(to: Float.self)
                // MTLPackedFloat4x3 is 4 columns x 3 floats (48 bytes);
                // writing 16 floats would overwrite options/mask/AS index.
                for c in 0..<4 { for r in 0..<3 { dst[c * 3 + r] = inst.transform[c * 4 + r] } }
            }
            d.transformationMatrix = matrix
            descriptors.append(d)
        }
        let descSize = MemoryLayout<MTLAccelerationStructureInstanceDescriptor>.stride
        guard let instanceBuf = device.makeBuffer(bytes: descriptors,
                                                  length: descriptors.count * descSize,
                                                  options: [.storageModePrivate]) else { return nil }
        let tlasDesc = MTLInstanceAccelerationStructureDescriptor()
        tlasDesc.instanceDescriptorBuffer = instanceBuf
        tlasDesc.instanceCount = descriptors.count
        tlasDesc.instancedAccelerationStructures = built
        let sizes = device.accelerationStructureSizes(descriptor: tlasDesc)
        guard let tlas = device.makeAccelerationStructure(size: sizes.accelerationStructureSize),
              let scratch = device.makeBuffer(length: sizes.buildScratchBufferSize,
                                              options: [.storageModePrivate]),
              let cmd = queue.makeCommandBuffer(),
              let encoder = cmd.makeAccelerationStructureCommandEncoder() else { return nil }
        encoder.build(accelerationStructure: tlas, descriptor: tlasDesc,
                      scratchBuffer: scratch, scratchBufferOffset: 0)
        encoder.endEncoding()
        cmd.commit(); cmd.waitUntilCompleted()
        guard cmd.status == .completed else { return nil }
        self.device = device
        self.caps = caps
        self.blases = built
        self.tlas = tlas
        self.instanceDescriptorBuffer = instanceBuf
        self.triangles = total
        self.instances = descriptors.count
        self.vertexBuffers = verts
        self.indexBuffers = inds
    }
}
