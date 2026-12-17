import Metal

// Only included in gameplay exports with an enabled be.post/1.
final class PostPass {
    private let pipeline: MTLRenderPipelineState
    private var scene: MTLTexture?

    init(_ gpu: MTLDevice, library: MTLLibrary?, color: MTLPixelFormat) throws {
        guard color == .bgra8Unorm else { throw PlayerError.metal }
        guard let vertex = library?.makeFunction(name: "postVertex"),
              let fragment = library?.makeFunction(name: "postFragment") else { throw PlayerError.geometry }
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

    func encode(_ command: MTLCommandBuffer, output: MTLTexture) -> Bool {
        guard let scene else { return false }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = output
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return false }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(scene, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return true
    }
}
