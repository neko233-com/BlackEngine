import Metal
import Foundation

// Included for a compiled be.post/1 profile or a signed presentation feed.
final class PostPass {
    private let pipeline: MTLRenderPipelineState
    private var scene: MTLTexture?

    init(_ gpu: MTLDevice, library: MTLLibrary?, color: MTLPixelFormat) throws {
        guard color == .bgra8Unorm else { throw PlayerError.metal }
        var sourceLibrary = library
        if sourceLibrary?.makeFunction(name: "postFragment") == nil,
           let path = Bundle.main.url(forResource: "Post", withExtension: "metal") {
            let trusted = try String(contentsOf: path, encoding: .utf8)
            sourceLibrary = try gpu.makeLibrary(source: trusted, options: nil)
        }
        guard let vertex = sourceLibrary?.makeFunction(name: "postVertex"),
              let fragment = sourceLibrary?.makeFunction(name: "postFragment") else { throw PlayerError.geometry }
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vertex
        desc.fragmentFunction = fragment
        desc.colorAttachments[0].pixelFormat = color
        pipeline = try playerPipeline(gpu, desc)
    }

    // One queue with tracked hazards can reuse this private attachment. Command
    // buffers retain old textures until completion when the drawable resizes.
    func redirect(_ pass: MTLRenderPassDescriptor, output: MTLTexture) -> Bool {
        if scene?.width != output.width || scene?.height != output.height {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: output.pixelFormat,
                width: output.width, height: output.height, mipmapped: false)
            desc.storageMode = .private
            desc.usage = [.renderTarget, .shaderRead]
            scene = output.device.makeTexture(descriptor: desc)
        }
        guard let scene else { return false }
        // Keep the view's original depth and clear operations for both batches.
        pass.colorAttachments[0].texture = scene
        pass.colorAttachments[0].storeAction = .store
        return true
    }

    func encode(_ command: MTLCommandBuffer, output: MTLTexture,
                grade: [Int32] = [], fade: SIMD4<Float> = .zero) -> Bool {
#if BE_PRESENTATION
        guard grade.count == 8 else { return false }
#endif
        guard let scene else { return false }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = output
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return false }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(scene, index: 0)
#if BE_PRESENTATION
        grade.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        var transition = fade
        encoder.setFragmentBytes(&transition, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
#endif
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return true
    }
}
