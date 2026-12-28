import UIKit
import GLKit
import OpenGLES

// Metal presents the world. The independent alpha layer uses the same GLES
// drawables, shader inputs, ordering and clipping path as the Android player.
@MainActor
final class Live2DView: GLKView {
    private var actor: OpaquePointer?
    private var setup: Data?
    private var packet = [Float](repeating: 0, count: 8192)
    private var length: Int32 = 0

    init(parent: UIView) throws {
        guard let gl = EAGLContext(api: .openGLES3),
              let url = Bundle.main.url(forResource: "live2d", withExtension: "belive"),
              let index = Bundle.main.url(forResource: "live2d", withExtension: "json") else { throw PlayerError.geometry }
        let raw = try Data(contentsOf: url, options: .mappedIfSafe)
        setup = try Data(contentsOf: index)
        super.init(frame: parent.bounds, context: gl)
        drawableColorFormat = .RGBA8888
        drawableDepthFormat = .formatNone
        enableSetNeedsDisplay = false
        isOpaque = false
        layer.isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        autoresizingMask = [.flexibleWidth,.flexibleHeight]
        let before = EAGLContext.current()
        defer { EAGLContext.setCurrent(before) }
        guard EAGLContext.setCurrent(gl) else { throw PlayerError.geometry }
        actor = raw.withUnsafeBytes { buf in be_avatar_open(buf.bindMemory(to: UInt8.self).baseAddress,buf.count) }
        guard actor != nil else { throw PlayerError.geometry }
        parent.addSubview(self)
        NSLog("BlackEngine Live2D native GLES3 ready")
    }
    required init?(coder: NSCoder) { fatalError("programmatic Live2D only") }
    func step(_ game:UnsafeMutableRawPointer,_ ticks:Int32) -> Bool {
        length = packet.withUnsafeMutableBufferPointer {
            beGameLive2D(game,setup,ticks,$0.baseAddress!)
        }
        setup = nil
        return length >= 6 && length <= 8192
    }
    override func draw(_ rect:CGRect) {
        guard let actor, length > 0, drawableWidth > 0, drawableHeight > 0 else { return }
        let ok = packet.withUnsafeBufferPointer {
            be_avatar_draw(actor,Int32(drawableWidth),Int32(drawableHeight),$0.baseAddress,length)
        }
        if ok == 0 { NSLog("BlackEngine Live2D draw failed"); close() }
    }
    func close() {
        guard let actor else { return }
        self.actor=nil
        let before=EAGLContext.current()
        let active=EAGLContext.setCurrent(context)
        be_avatar_close(actor,active ? 1 : 0)
        EAGLContext.setCurrent(before)
        removeFromSuperview()
    }
    deinit { if let actor { be_avatar_close(actor,0) } }
}
