import UIKit
import MetalKit
import CryptoKit

@main
final class App: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        config.delegateClass = PlayerScene.self
        return config
    }
}

final class PlayerViewController: UIViewController {
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
}

final class PlayerScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var renderer: Renderer?
    private var updates: Task<Void, Never>?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let screen = UIWindow(windowScene: windowScene)
        window = screen
        let vc = PlayerViewController()
        screen.rootViewController = vc
        screen.makeKeyAndVisible()
        // BE_CONSOLE_INSTALL
        do {
            guard let gpu = MTLCreateSystemDefaultDevice() else { throw PlayerError.metal }
            let view = PlayerView(frame: screen.bounds, device: gpu)
            let player = try Renderer(view, gpu)
            renderer = player
            vc.view = view
            GameLogger.write(.info, "BlackEngine Metal Player ready")
            view.isPaused = true
            view.delegate = player
            if BEGameEnabled() == 1 {
                view.isMultipleTouchEnabled = true
            } else {
                view.addGestureRecognizer(UITapGestureRecognizer(target: player, action: #selector(Renderer.toggle)))
                view.addGestureRecognizer(UILongPressGestureRecognizer(target: player, action: #selector(Renderer.secondary(_:))))
            }
        } catch {
            GameLogger.write(.error, "Player startup failed: \(error)")
            showFailure(error, in: vc)
        }
    }

    private func showFailure(_ error: Error, in vc: UIViewController) {
        let label = UILabel()
        label.textColor = .white
        label.backgroundColor = .black
        label.numberOfLines = 0
        label.text = "BlackEngine failed to start: \(error)"
        vc.view = label
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        guard let player = renderer else { return }
        player.resume()
        let previous = updates
        previous?.cancel()
        updates = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
#if BE_PRESENTATION
            await player.restorePresentation()
            guard !Task.isCancelled else { return }
            async let presentation: Void = player.watchPresentation()
            await Feed.watch(player)
            await presentation
#else
            await Feed.watch(player)
#endif
        }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        updates?.cancel()
        renderer?.disconnect()
        renderer = nil
    }

    func sceneWillResignActive(_ scene: UIScene) {
        updates?.cancel()
        renderer?.suspend()
    }
}

enum PlayerError: Error { case metal, geometry, signature, transport, audio }

// A shader or resource missing from the build is a content error. Only an
// actual Metal pipeline creation failure is eligible for backend selection.
func playerPipeline(_ gpu: MTLDevice, _ desc: MTLRenderPipelineDescriptor) throws -> MTLRenderPipelineState {
    guard desc.vertexFunction != nil, desc.fragmentFunction != nil else { throw PlayerError.geometry }
    do { return try gpu.makeRenderPipelineState(descriptor: desc) }
    catch {
        GameLogger.write(.error, "BlackEngine: Metal pipeline creation failed: \(String(describing: error))")
        throw PlayerError.metal
    }
}

// Only the current view owns these contacts. Latch short taps until the next
// simulation step, without carrying them across interruptions or relaunch.
private final class PlayerHudView: UIView {
    private var commands = ""
    private var hitRegions: [CGRect] = []
    private var pending: Int64 = 0
    private let language: Int64 = {
        let tag = Locale.preferredLanguages.first?.lowercased() ?? ""
        guard tag.hasPrefix("zh") else { return 0 }
        return tag.contains("hant") || tag.contains("-tw") || tag.contains("-hk") || tag.contains("-mo") ? 2 : 1
    }()
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        hitRegions.contains { $0.contains(point) }
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self) else { return }
        pending = (Int64(p.x) + 1) * 16384 + Int64(p.y) + 1
    }
    func update(_ handle: UnsafeMutableRawPointer) {
        let w = Int64(bounds.width), h = Int64(bounds.height)
        guard w > 0, h > 0, w < 16384, h < 16384 else { return }
        let packet = ((language * 16384 + w) * 16384 + h) * 268435456 + pending
        pending = 0
        let next = BEGameHud(handle, packet)
        if commands != next { commands = next; setNeedsDisplay() }
    }
    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        hitRegions.removeAll(keepingCapacity: true)
        context.clear(rect)
        for row in commands.split(separator: "\n") {
            let p = row.split(separator: "\t", maxSplits: 6)
            guard p.count == 7, let x = Int(p[1]), let y = Int(p[2]), let a = Int(p[3]),
                  let b = Int(p[4]), let rgb = Int(p[5]) else { continue }
            let color = UIColor(red: CGFloat(rgb >> 16 & 255)/255, green: CGFloat(rgb >> 8 & 255)/255,
                                blue: CGFloat(rgb & 255)/255, alpha: 1)
            switch p[0] {
            case "H": hitRegions.append(CGRect(x: x, y: y, width: a, height: b))
            case "Q": context.setFillColor(color.cgColor); context.fill(CGRect(x: x, y: y, width: a, height: b))
            case "L":
                context.setStrokeColor(color.cgColor)
                context.setLineWidth(1.5)
                context.move(to: CGPoint(x: x, y: y)); context.addLine(to: CGPoint(x: a, y: b)); context.strokePath()
            case "T":
                (String(p[6]) as NSString).draw(in: CGRect(x: x, y: y+2, width: a, height: 22),
                    withAttributes: [.foregroundColor: color, .font: UIFont.systemFont(ofSize: 14)])
            default: break
            }
        }
    }
}

final class PlayerView: MTKView {
    private var anchors: [UITouch: CGPoint] = [:]
    private var keys: [UITouch: Int32] = [:]
    private var taps: Int32 = 0
    var spriteStatus: Int32 = 0
    var overlayTapHandler: ((CGPoint) -> Bool)?
    var displayRateLimit: Int? { didSet { followScreenRefreshRate() } }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        followScreenRefreshRate()
    }

    func followScreenRefreshRate() {
        guard let screen = window?.windowScene?.screen, screen.maximumFramesPerSecond > 0 else { return }
        let maximum = screen.maximumFramesPerSecond
        preferredFramesPerSecond = min(maximum, displayRateLimit ?? maximum)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let p = touch.location(in: self)
            if let handler = overlayTapHandler, handler(p) { continue }
            if BESpritesEnabled() == 1 {
                if p.x > bounds.width * 0.86 && p.y < safeAreaInsets.top + 64 {
                    taps |= 128
                } else if spriteStatus == 2 {
                    taps |= 128
                } else if spriteStatus == 1 {
                    taps |= 16 << min(2, max(0, Int(p.x * 3 / max(1, bounds.width))))
                } else if spriteStatus == 0 {
                    anchors[touch] = p
                }
            } else if p.x < bounds.midX {
                anchors[touch] = p
            } else if p.y < safeAreaInsets.top + 64 {
                let button: Int32 = p.x > bounds.width * 0.86 ? 128 : (p.x > bounds.width * 0.68 ? 32 : 16)
                keys[touch] = button
                taps |= button
            } else {
                taps |= 64
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let start = anchors[touch] else { continue }
            let p = touch.location(in: self)
            let x = p.x - start.x, z = p.y - start.y
            var mask: Int32 = 0
            if abs(x) > 12 { mask |= x < 0 ? 1 : 2 }
            if abs(z) > 12 { mask |= z < 0 ? 4 : 8 }
            taps |= mask & ~(keys[touch] ?? 0)
            keys[touch] = mask
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { anchors[touch] = nil; keys[touch] = nil }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        resetInput()
    }
    func resetInput() { anchors.removeAll(); keys.removeAll(); taps = 0 }
    func input(ticks: Int32) -> (held: Int32, taps: Int32) {
        guard ticks > 0 else { return (0, 0) }
        defer { taps = 0 }
        return (keys.values.reduce(0, |), taps)
    }
}

private final class GameInstance {
    let handle: UnsafeMutableRawPointer
    init() throws {
        guard let game = BEGameCreate() else { throw PlayerError.geometry }
        handle = game
    }
    deinit { BEGameDestroy(handle) }
}

private let inFlightFrames = 3

#if BE_PARTICLES
private final class ParticlePass {
    private var handle: UnsafeMutableRawPointer
    private var space: Int32
    private let pipeline: MTLRenderPipelineState
    private let worldDepth: MTLDepthStencilState
    private let canvasDepth: MTLDepthStencilState
    private let batches: [MTLBuffer]

    init(_ gpu: MTLDevice, library: MTLLibrary?, color: MTLPixelFormat, z: MTLPixelFormat, sprites: Bool) throws {
        let mode = BEParticlesMode()
        guard mode == 2 || (mode == 1 && !sprites) else { throw PlayerError.geometry }
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library?.makeFunction(name: "particleVertex")
        desc.fragmentFunction = library?.makeFunction(name: "particleFragment")
        desc.depthAttachmentPixelFormat = z
        let target = desc.colorAttachments[0]!
        target.pixelFormat = color
        target.isBlendingEnabled = true
        target.sourceRGBBlendFactor = .sourceAlpha
        target.destinationRGBBlendFactor = .oneMinusSourceAlpha
        target.sourceAlphaBlendFactor = .one
        target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        pipeline = try playerPipeline(gpu, desc)
        let ds = MTLDepthStencilDescriptor()
        ds.depthCompareFunction = .lessEqual
        ds.isDepthWriteEnabled = false
        guard let world = gpu.makeDepthStencilState(descriptor: ds) else { throw PlayerError.metal }
        ds.depthCompareFunction = .always
        guard let canvas = gpu.makeDepthStencilState(descriptor: ds) else { throw PlayerError.metal }
        worldDepth = world
        canvasDepth = canvas
        batches = try (0..<inFlightFrames).map { _ in
            guard let buffer = gpu.makeBuffer(length: 4096 * 8 * MemoryLayout<Float>.stride, options: .storageModeShared)
                else { throw PlayerError.metal }
            return buffer
        }
        guard let instance = BEParticlesCreate() else { throw PlayerError.geometry }
        handle = instance
        space = mode
    }

    deinit { BEParticlesDestroy(handle) }

    // Called synchronously on the draw actor. A candidate may alias the live
    // handle: identical settings must not lose the clock or release ownership.
    func install(_ settings: [Int32]?, publish: () throws -> Void) throws {
        let candidate: UnsafeMutableRawPointer?
        let expected: Int32
        if let settings {
            guard settings.count == 10, (0...1).contains(settings[1]) else { throw PlayerError.signature }
            expected = settings[0] == 0 ? 0 : 1 + settings[1]
            candidate = settings.withUnsafeBufferPointer { BEParticlesCandidate(handle, $0.baseAddress) }
        } else {
            expected = BEParticlesMode()
            candidate = BEParticlesCandidate(handle, nil)
        }
        guard let next = candidate else { throw PlayerError.geometry }
        // Before a successful swap, a distinct candidate is ours to discard.
        defer { if next != handle { BEParticlesDestroy(next) } }
        let mode = BEParticlesSpace(next)
        guard (0...2).contains(mode), mode == expected, mode != 1 || BESpritesEnabled() == 0
        else { throw PlayerError.geometry }
        try publish()
        if next != handle {
            let old = handle
            handle = next
            space = mode
            BEParticlesDestroy(old)
        }
    }

    func advance(_ ticks: Int32, _ buttons: Int32, speed: Int32, frame: Float) -> Bool {
        BEParticlesAdvance(handle, ticks, buttons, speed, frame) == 1
    }

    func encode(_ encoder: MTLRenderCommandEncoder, slot: Int, width: Int, height: Int, uniforms: [Float]) -> Bool {
        if space == 0 { return true }
        let batch = batches[slot]
        let count = uniforms.withUnsafeBufferPointer {
            BEParticlesDraw(handle, $0.baseAddress, Int32(width), Int32(height), $0[28],
                            batch.contents().assumingMemoryBound(to: Float.self))
        }
        guard (0...4096).contains(count) else { return false }
        if count > 0 {
            encoder.setRenderPipelineState(pipeline)
            encoder.setDepthStencilState(space == 1 ? worldDepth : canvasDepth)
            encoder.setCullMode(.none)
            encoder.setVertexBuffer(batch, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: Int(count))
        }
        return true
    }
}
#endif

@MainActor
final class Renderer: NSObject, MTKViewDelegate {
    private let view: PlayerView
    private nonisolated let gpu: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let depth: MTLDepthStencilState
    private struct Page {
        let offset: Int
        let bounds: BeGeometryPage
        var buffer: MTLBuffer?
        var cold = 0
    }
    private var source = Data()
    private var pages = [Page]()
    private var detail: MTLTexture!
    private var uniforms = [Float](repeating: 0, count: 28 + 68)
    private var game: GameInstance?
    private var hudView: PlayerHudView?
    private var activeSpeed: Int32 = 0 // 0 selects the project's compiled speed
    private var gamepad: AppleGamepad?
    private var batches: [MTLBuffer] = []
    private let slots = MetalFrameSlots(count: inFlightFrames)
    private let submission: MetalSubmission
    private var active = false
#if BE_POST
    private let post: PostPass
#endif
#if BE_PRESENTATION
    private struct PresentationConfig: Decodable {
        let url: URL
        let spki: Data
        let channel: String
        let runtimeSha256: String
    }
    private let presentation: WangPresentation
    private let presentationConfig: PresentationConfig
    private let presentationStore: PresentationFeed.Store?
    private var presentationKeys: Int32 = 0
    private var presentationFailedRevision: Int32 = 0
    private var presentationUniforms = [Float](repeating: 0, count: 28 + 68)
    private var captionView: UILabel?
#endif
#if BE_PARTICLES
    private var particles: ParticlePass?
#endif
    private var carry: UInt64 = 0
    private var verifiedTint: Float = -1
    private var behavior = BehaviorClock()
    private var hasExternalScene = false
    private var elapsed = 0.0
    private var last: UInt64?
    private var paused = false
    private let sound = PlayerAudio()
    private var hd: MTLTexture?
    private var overlay: OverlayRenderer?
    private var safeAreaKey: [Int32] = []

    init(_ view: PlayerView, _ gpu: MTLDevice) throws {
        self.view = view
        self.gpu = gpu
        view.depthStencilPixelFormat = .depth32Float
        view.clearColor = MTLClearColorMake(21/255, 33/255, 56/255, 1)
        // Presentation is ordered by the command queue, not a UI transaction.
        view.presentsWithTransaction = false
        let desc = MTLRenderPipelineDescriptor()
        // Prefer a bundled .metallib; fall back to compiling Player.metal when
        // the offline Metal toolchain is unavailable (for example on simulator hosts).
        let library: MTLLibrary?
        if let metal = Bundle.main.url(forResource: "Player", withExtension: "metal"),
           let source = try? String(contentsOf: metal, encoding: .utf8),
           let compiled = try? gpu.makeLibrary(source: source, options: nil) {
            library = compiled
        } else {
            library = gpu.makeDefaultLibrary()
        }
#if BE_POST
        post = try PostPass(gpu, library: library, color: view.colorPixelFormat)
#endif
#if BE_PRESENTATION
        guard Bundle.main.bundleIdentifier == SceneBuild.applicationID,
              let configPath = Bundle.main.url(forResource: "presentation", withExtension: "json"),
              let archivePath = Bundle.main.url(forResource: "presentation", withExtension: "wanglib"),
              let length = try archivePath.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              (8...4_194_304).contains(length) else { throw PlayerError.signature }
        let policy = try JSONDecoder().decode(PresentationConfig.self, from: Data(contentsOf: configPath))
        presentationConfig = policy
        presentation = try WangPresentation(archive: Data(contentsOf: archivePath), sha256: policy.runtimeSha256,
                                            language: WangPresentation.preferredLanguage())
        let key = try P256.Signing.PublicKey(derRepresentation: policy.spki)
        let storage = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
        do { presentationStore = try PresentationFeed.Store(root: storage, base: policy.url, channel: policy.channel, key: key) }
        catch {
            GameLogger.write(.warn, "BlackEngine: presentation feed unavailable: \(String(describing: error))")
            presentationStore = nil
        }
#endif
        let sprites = BESpritesEnabled() == 1
        desc.vertexFunction = library?.makeFunction(name: sprites ? "spriteVertex" : "playerVertex")
        desc.fragmentFunction = library?.makeFunction(name: sprites ? "spriteFragment" : "playerFragment")
        if sprites {
            let target = desc.colorAttachments[0]!
            target.isBlendingEnabled = true
            target.sourceRGBBlendFactor = .sourceAlpha
            target.destinationRGBBlendFactor = .oneMinusSourceAlpha
            target.sourceAlphaBlendFactor = .one
            target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        desc.colorAttachments[0].pixelFormat = view.colorPixelFormat
        desc.depthAttachmentPixelFormat = view.depthStencilPixelFormat
        pipeline = try playerPipeline(gpu, desc)
        let ds = MTLDepthStencilDescriptor()
        ds.depthCompareFunction = .less
        ds.isDepthWriteEnabled = true
        guard let q = gpu.makeCommandQueue(), let z = gpu.makeDepthStencilState(descriptor: ds)
            else { throw PlayerError.metal }
        queue = q
        depth = z
        submission = MetalSubmission(.current(), capacity: inFlightFrames)
        super.init()
        GameLogger.write(.info, "BlackEngine: Metal topology \(submission.topology.rawValue)")
        view.overlayTapHandler = { [weak self] point in self?.handleOverlayTap(point) ?? false }
        if !sprites {
            let hud = PlayerHudView(frame: view.bounds)
            hud.isOpaque = false
            hud.backgroundColor = .clear
            hud.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(hud)
            hudView = hud
        }
        hd = Self.loadHD(gpu)
        if sprites {
            guard let library = library else { throw PlayerError.geometry }
            overlay = try OverlayRenderer(gpu: gpu, library: library, colorFormat: view.colorPixelFormat,
                                          depthFormat: view.depthStencilPixelFormat, slots: inFlightFrames)
            for _ in 0..<inFlightFrames {
                guard let batch = gpu.makeBuffer(length: 8192 * MemoryLayout<Float>.stride, options: .storageModeShared)
                    else { throw PlayerError.metal }
                batches.append(batch)
            }
        }
        uniforms[23] = -1
        let data: Data
        if SceneBuild.sha256.isEmpty {
            var count: Int32 = 0
            guard let raw = BEGeometry(&count), count >= 54 else { throw PlayerError.geometry }
            defer { BEFree(raw) }
            data = Data(bytes: raw, count: Int(count)*4)
        } else {
            guard let url = Bundle.main.url(forResource: "default", withExtension: "bemesh"),
                  let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  (216...138674680).contains(size) else { throw PlayerError.geometry }
            data = try Data(contentsOf: url, options: .mappedIfSafe)
            let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard hash == SceneBuild.sha256, BEPrepare() == 1 else { throw PlayerError.geometry }
        }
        let layers = try Feed.validate(data, channel: .scene)
        if layers > 1, let url = Bundle.main.url(forResource: "updates", withExtension: "json") {
            let config = try JSONDecoder().decode(Feed.Config.self, from: Data(contentsOf: url))
            guard config.bundle else { throw PlayerError.geometry }
        }
        let base = try Bundle.main.url(forResource: "default", withExtension: "betex")
            .map { try Data(contentsOf: $0, options: .mappedIfSafe) }
            ?? Data([66,84,88,49, 1,0,0,0, 1,0,0,0, 255,255,255,255])
        guard try Feed.textureSize(base, embedded: true).layers >= layers else { throw PlayerError.geometry }
        let install = try prepare(data, channel: .scene, embedded: true)
        let fallback = try prepare(base, channel: .texture, embedded: true)
        install()
        fallback()
        if BEGameEnabled() == 1 {
            game = try GameInstance()
            behavior.game = game?.handle
#if BE_PARTICLES
            particles = try ParticlePass(gpu, library: library, color: view.colorPixelFormat,
                                         z: view.depthStencilPixelFormat, sprites: sprites)
#endif
            gamepad = AppleGamepad(view: view)
            guard stepProject(0) else { throw PlayerError.geometry }
        }
    }

    // Build immutable replacements on the feed task. Only the final swap runs on the draw actor.
    nonisolated func prepare(_ data: Data, channel: Feed.Channel, embedded: Bool = false,
                             cached: Bool = false) throws -> @MainActor () -> Void {
        if channel == .audio {
            let bank = try AudioBank.decode(data)
            return { self.sound.bank = bank }
        }
        if channel == .tint {
            let tint = Float(data.reduce(0) { ($0 << 8) | Int($1) })
            return { self.verifiedTint = tint }
        }
        if channel == .texture {
            let (width, height, layers) = try Feed.textureSize(data, embedded: embedded)
            let astc = embedded && data.starts(with: "BTA4".utf8)
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: astc ? .astc_4x4_ldr : .rgba8Unorm, width: width,
                                                                height: height, mipmapped: false)
            desc.textureType = .type2DArray
            desc.arrayLength = layers
            desc.storageMode = .shared
            desc.usage = .shaderRead
            guard let texture = gpu.makeTexture(descriptor: desc) else { throw PlayerError.metal }
            data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
                let row = astc ? ((width + 3) / 4) * 16 : width * 4
                let stride = row * (astc ? (height + 3) / 4 : height)
                for slice in 0..<layers {
                    texture.replace(region: MTLRegionMake2D(0,0,width,height), mipmapLevel: 0, slice: slice,
                                    withBytes: raw.baseAddress!.advanced(by: 12 + slice * stride),
                                    bytesPerRow: row, bytesPerImage: stride)
                }
            }
            return { self.detail = texture }
        }
        let payload = try scenePayload(data)
        let (directory, header, table) = try payload.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> ([Page], [Float], Behavior?) in
            let table = try Behavior.decode(raw)
            let offset = table == nil ? 84 : 480
            guard raw.count >= offset + 132, (raw.count-offset)%132 == 0 else { throw PlayerError.geometry }
            let base = raw.baseAddress!.assumingMemoryBound(to: Float.self)
            var directory = [Page]()
            for start in stride(from: offset, to: raw.count, by: Int(BE_PAGE_VERTICES)*44) {
                let count = min(Int(BE_PAGE_VERTICES), (raw.count-start)/44)
                directory.append(Page(offset: start, bounds: beGeometryPage(base + start/4, UInt32(count))))
            }
            return (directory, Array(UnsafeBufferPointer(start: base, count: 21)), table)
        }
        return {
            // Capture the current cursor only at activation, not while staging the upload.
            self.behavior.install(table, reset: cached && !self.hasExternalScene)
            if !embedded { self.hasExternalScene = true }
            self.uniforms.replaceSubrange(0..<21, with: header)
            self.source = payload
            self.pages = directory
        }
    }

    func resetAudio() { sound.bank = sound.baseline }
    @objc func toggle() {
        if behavior.table == nil { paused.toggle() }
        else { behavior.step(event: 1) }
        sound.play(1)
    }
    @objc func secondary(_ press: UILongPressGestureRecognizer) {
        if press.state == .began { behavior.step(event: 2); sound.play(2) }
    }
    // Same main-actor turn as the mesh, tint, texture and audio swaps.
    private var activeQuality: (Int32, UInt32, [Int32])?
    // BPQ1 four-tier render scaling: presentation-only, never changes tick
    // rate or simulation state (speed is still controlled by BEGameSpeed).
    private func applyQuality(_ q: (Int32, UInt32, [Int32])?) {
        let native = view.window?.screen.nativeScale ?? UIScreen.main.nativeScale
        let percent = q.map { CGFloat($0.2[2]) } ?? 100
        view.contentScaleFactor = max(0.5, min(3.0, native * percent / 100.0))
        // A quality tier alone does not throttle the display. Only the
        // explicitly authored target_fps override limits the native rate.
        if let q, q.1 & (1 << 13) != 0 { view.displayRateLimit = Int(q.2[13]) }
        else { view.displayRateLimit = nil }
    }
    func installSettings(_ value: Int32, particles settings: [Int32]?,
                         quality: (Int32, UInt32, [Int32])? = nil,
                         publish: () throws -> Void) throws {
        guard let game else {
            guard value == 0, settings == nil, quality == nil else { throw PlayerError.geometry }
            try publish()
            return
        }
        let previous = activeSpeed
        let previousQuality = activeQuality
        func commit() throws {
            // Speed is the only change to live gameplay. Revert it before
            // returning to the draw loop if the staged pointer cannot publish.
            if value != previous, BEGameSpeed(game.handle, value) != 1 { throw PlayerError.geometry }
            activeQuality = quality
            applyQuality(quality)
            do {
                try publish()
            } catch {
                activeQuality = previousQuality
                applyQuality(previousQuality)
                if value != previous, BEGameSpeed(game.handle, previous) != 1 { throw PlayerError.geometry }
                throw error
            }
        }
#if BE_PARTICLES
        guard let particles else { throw PlayerError.geometry }
        try particles.install(settings, publish: commit)
#else
        if let settings, settings.first != 0 { throw PlayerError.signature }
        try commit()
#endif
        activeSpeed = value
        if let quality {
            GameLogger.write(.info, "BE4 quality tier=\(quality.0) mask=\(quality.1) scale=\(quality.2[0]) gi=\(quality.2[6])")
        }
    }

    private static func loadHD(_ gpu: MTLDevice) -> MTLTexture? {
        guard let url = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "hd"),
              let data = try? Data(contentsOf: url),
              let manifest = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let width = manifest["width"] as? Int, let height = manifest["height"] as? Int,
              let layers = manifest["layers"] as? Int, let files = manifest["files"] as? [String],
              width > 0, height > 0, layers > 0, layers <= 64, files.count == layers else { return nil }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width,
                                                            height: height, mipmapped: false)
        desc.textureType = .type2DArray
        desc.arrayLength = layers
        desc.storageMode = .shared
        desc.usage = .shaderRead
        guard let texture = gpu.makeTexture(descriptor: desc) else { return nil }
        let dir = url.deletingLastPathComponent()
        let space = CGColorSpaceCreateDeviceRGB()
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for (layer, name) in files.enumerated() {
            guard let image = UIImage(contentsOfFile: dir.appendingPathComponent(name).path)?.cgImage else { return nil }
            pixels = [UInt8](repeating: 0, count: width * height * 4)
            pixels.withUnsafeMutableBytes { raw in
                guard let ctx = CGContext(data: raw.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                ctx.interpolationQuality = .high
                // CGImage draws bottom-up in a bitmap context; flip to texture top-left UV origin.
                ctx.translateBy(x: 0, y: CGFloat(height))
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            pixels.withUnsafeBytes { raw in
                texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, slice: layer,
                                withBytes: raw.baseAddress!, bytesPerRow: width * 4, bytesPerImage: width * height * 4)
            }
        }
        return texture
    }

    private func stepProject(_ delta: UInt64) -> Bool {
        guard let game else { return true }
        carry += min(delta, 250_000_000) * 60
        let ticks = Int32(min(8, carry / 1_000_000_000))
        carry %= 1_000_000_000
        guard let gamepad else { return false }
        let input = gamepad.batch(ticks: ticks, sprites: !batches.isEmpty)
        let oldScore = uniforms[29]
#if BE_PRESENTATION
        var presentationSignals: Int32 = 0
#endif
#if BE_PARTICLES
        guard let particles else { return false }
        let rate = activeSpeed
#endif
        let ok = uniforms.withUnsafeMutableBufferPointer { buffer in
            let pose = buffer.baseAddress!.advanced(by: 28)
            return input.submit { steps, mask in
                guard BEGameFrame(game.handle, steps, mask, pose) == 1 else { return false }
#if BE_PRESENTATION
                if steps > 0 {
                    let selected = mask & 96
                    let rising = selected & ~presentationKeys
                    presentationKeys = selected
                    if rising & 64 != 0 { presentationSignals |= 1 }
                    if rising & 32 != 0 { presentationSignals |= 2 }
                }
#endif
#if BE_PARTICLES
                // Includes zero-tick pose queries and each half of a split tap.
                return particles.advance(steps, mask, speed: rate, frame: pose[0])
#else
                return true
#endif
            }
        }
        if ok && uniforms[29] > oldScore { sound.play(1) }
#if BE_PRESENTATION
        if ok, ticks > 0, presentation.revision != presentationFailedRevision {
            let score = uniforms[29]
            let fact = score.isFinite && abs(score) <= 16_777_215 ? Int64(score) : 0
            do { try presentation.advance(ticks: ticks, signals: presentationSignals, score: fact) }
            catch {
                presentationFailedRevision = presentation.revision
                GameLogger.write(.error, "BlackEngine: presentation stopped: \(String(describing: error))")
            }
        }
#endif
        if ok && !batches.isEmpty {
            let status = Int32(uniforms[30])
            if status != view.spriteStatus { view.resetInput() }
            view.spriteStatus = status
        }
        return ok
    }
    func suspend() {
        active = false
        view.isPaused = true
        submission.drain()
        view.resetInput()
        gamepad?.reset()
        carry = 0
#if BE_PRESENTATION
        presentationKeys = 0
#endif
        sound.suspend()
    }
    func disconnect() {
        suspend()
        view.delegate = nil
        submission.close()
    }
    func resume() {
        active = true
        last = nil
        view.followScreenRefreshRate()
        // A game must not consume even one tick at the compiled rate before
        // inspecting the local signed bundle. Never wait for the network.
        view.isPaused = game != nil
    }
    func finishLocalRestore() {
        guard active, game != nil, !Task.isCancelled else { return }
        last = nil
        view.isPaused = false
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

#if BE_PRESENTATION
    private func preparePresentation(_ snapshot: PresentationFeed.Snapshot,
                                     _ revision: Int32) throws -> PresentationFeed.Install {
        try presentation.prepare(snapshot, revision: revision)
    }

    func restorePresentation() async {
        guard let presentationStore else { return }
        do { _ = try await presentationStore.restore { [self] in try preparePresentation($0, $1) } }
        catch {
            if !Task.isCancelled { GameLogger.write(.warn, "BlackEngine: presentation cache rejected: \(String(describing: error))") }
        }
    }

    func watchPresentation() async {
        guard let presentationStore else { return }
        let policy = presentationConfig
        let request = Feed.Config(url: policy.url, spki: policy.spki, bundle: false, assetGroup: nil)
        let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        while !Task.isCancelled {
            do {
                let changed = try await presentationStore.refresh({ try await Feed.get($0, request, session, $1) },
                                                            prepare: { [self] in try preparePresentation($0, $1) })
                if changed { GameLogger.write(.info, "BlackEngine: signed presentation \(String(presentation.revision)) installed") }
            } catch {
                if !Task.isCancelled { GameLogger.write(.warn, "BlackEngine: keeping current presentation: \(String(describing: error))") }
            }
            try? await Task.sleep(nanoseconds: 15_000_000_000)
        }
    }

    private var presentationFrame: WangPresentation.Frame? {
        guard presentation.revision != presentationFailedRevision, let frame = presentation.frame, !frame.finished else { return nil }
        return frame
    }

    private func updateCaption(_ text: String) {
        if text.isEmpty {
            captionView?.isHidden = true
            return
        }
        let label: UILabel
        if let captionView { label = captionView }
        else {
            label = UILabel()
            label.translatesAutoresizingMaskIntoConstraints = false
            label.isUserInteractionEnabled = false
            label.backgroundColor = UIColor.black.withAlphaComponent(0.75)
            label.textColor = .white
            label.textAlignment = .center
            label.numberOfLines = 3
            label.font = .preferredFont(forTextStyle: .headline)
            label.adjustsFontForContentSizeCategory = true
            view.addSubview(label)
            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                label.widthAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.widthAnchor, multiplier: 0.88),
                label.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -28)
            ])
            captionView = label
        }
        if label.text != text { label.text = text }
        label.isHidden = false
    }
#endif

    func draw(in view: MTKView) {
        guard active, view.drawableSize.width > 0, view.drawableSize.height > 0,
              let slot = slots.acquire() else { return }
        var submitted = false
        defer { if !submitted { slots.release(slot) } }
        guard let drawable = view.currentDrawable,
              let pass = view.currentRenderPassDescriptor, let command = queue.makeCommandBuffer() else { return }
        syncSafeArea()
        let now = DispatchTime.now().uptimeNanoseconds
        if let last, now >= last {
            guard stepProject(now - last) else {
                view.isPaused = true
                GameLogger.write(.error, "BlackEngine: invalid Wang gameplay frame")
                return
            }
            if behavior.table != nil { behavior.advance(nanoseconds: now - last) }
            else if !paused { elapsed += Double(now - last) / 1_000_000_000 }
        }
        last = now
#if BE_POST
#if BE_PRESENTATION
        let grade = presentation.revision != presentationFailedRevision ? (presentation.grade ?? beInitialGrade) : beInitialGrade
        let fade = presentationFrame?.fade ?? .zero
        let needsPost = grade.enabled || fade.w > 0
#else
        let needsPost = true
#endif
        guard !needsPost || post.redirect(pass, output: drawable.texture) else {
            view.isPaused = true
            GameLogger.write(.error, "BlackEngine: cannot allocate Metal post surface")
            return
        }
#endif
        guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
        let width = drawable.texture.width, height = drawable.texture.height
        if let game, !batches.isEmpty {
            let batch = batches[slot]
            let count = BEGameSprites(game.handle, Int32(width), Int32(height),
                                      batch.contents().assumingMemoryBound(to: Float.self))
            guard (1...1024).contains(count) else {
                encoder.endEncoding()
                view.isPaused = true
                GameLogger.write(.error, "BlackEngine: invalid Wang sprite batch")
                return
            }
            var size = SIMD2<Float>(Float(width), Float(height))
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBuffer(batch, offset: 0, index: 0)
            encoder.setVertexBytes(&size, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
            encoder.setFragmentTexture(detail, index: 0)
            encoder.setFragmentTexture(hd, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: Int(count))
        } else {
            guard encodeScene(encoder, width: width, height: height) else {
                encoder.endEncoding()
                view.isPaused = true
                GameLogger.write(.error, "BlackEngine: cannot allocate visible geometry page")
                return
            }
        }
#if BE_PARTICLES
        guard let particles, particles.encode(encoder, slot: slot, width: width, height: height, uniforms: uniforms) else {
            encoder.endEncoding()
            view.isPaused = true
            GameLogger.write(.error, "BlackEngine: invalid Wang particle batch")
            return
        }
#endif
        if let overlay, let game {
            overlay.encode(gameHandle: game.handle, encoder: encoder, slot: slot)
        }
        encoder.endEncoding()
#if BE_POST
#if BE_PRESENTATION
        let gradeWords = grade.enabled ? grade.words : WangPresentation.Grade.disabled.words
        let postOK = !needsPost || post.encode(command, output: drawable.texture, grade: gradeWords, fade: fade)
        updateCaption(presentationFrame?.caption ?? "")
#else
        let postOK = post.encode(command, output: drawable.texture)
#endif
        guard postOK else {
            view.isPaused = true
            GameLogger.write(.error, "BlackEngine: cannot encode Metal post pass")
            return
        }
#endif
        command.addCompletedHandler { [slots] completed in
            slots.release(slot)
            if let error = completed.error { GameLogger.write(.error, "BlackEngine: Metal submission failed: \(error.localizedDescription)") }
        }
        submitted = submission.present(command, drawable: drawable)
        if submitted, let game { hudView?.update(game.handle) }
    }

    private func syncSafeArea() {
        guard let game, let overlay else { return }
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        let sx = CGFloat(overlay.designWidth) / bounds.width
        let sy = CGFloat(overlay.designHeight) / bounds.height
        let inset = view.safeAreaInsets
        let key: [Int32] = [
            Int32((inset.top * sy).rounded()), Int32((inset.bottom * sy).rounded()),
            Int32((inset.left * sx).rounded()), Int32((inset.right * sx).rounded())
        ]
        guard key != safeAreaKey else { return }
        safeAreaKey = key
        _ = BEGameLayout(game.handle, key[0], key[1], key[2], key[3], 0, 0, 0, 0)
    }

    private func handleOverlayTap(_ point: CGPoint) -> Bool {
        guard let overlay else { return false }
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0 else { return false }
        let design = CGPoint(x: point.x / bounds.width * CGFloat(overlay.designWidth),
                             y: point.y / bounds.height * CGFloat(overlay.designHeight))
        guard overlay.hitLanguage(design) else { return false }
        overlay.toggleLanguage()
        return true
    }

    private func encodeScene(_ encoder: MTLRenderCommandEncoder, width: Int, height: Int) -> Bool {
        uniforms[21] = Float(height) / Float(width)
        uniforms[25] = game == nil ? 1 : min(1, 1 / uniforms[21])
        uniforms[26] = indirectLight(game?.handle)
        if let row = behavior.row {
            uniforms[22] = behavior.angle
            uniforms[23] = row.rgb < 0 ? verifiedTint : Float(row.rgb)
            uniforms[24] = Float(row.lift) / 1000
        } else {
            uniforms[22] = BEYaw(game?.handle, Int64(elapsed * 1000))
            uniforms[23] = verifiedTint
            uniforms[24] = 0
        }
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depth)
        encoder.setFragmentTexture(detail, index: 0)
#if BE_PRESENTATION
        if let frame = presentationFrame {
            for index in 0..<16 { presentationUniforms[index] = frame.matrix[index] }
            for index in 16..<uniforms.count { presentationUniforms[index] = uniforms[index] }
            presentationUniforms[25] = 1
            presentationUniforms[28] = 0
            presentationUniforms.withUnsafeBytes { encoder.setVertexBytes($0.baseAddress!, length: $0.count, index: 1) }
        } else {
            uniforms.withUnsafeBytes { encoder.setVertexBytes($0.baseAddress!, length: $0.count, index: 1) }
        }
#else
        uniforms.withUnsafeBytes { encoder.setVertexBytes($0.baseAddress!, length: $0.count, index: 1) }
#endif
#if BE_PRESENTATION
        let activeUniforms = presentationFrame != nil ? presentationUniforms : uniforms
#else
        let activeUniforms = uniforms
#endif
        return activeUniforms.withUnsafeBufferPointer { frame in
            let vp = frame.baseAddress!
            for i in pages.indices {
                let bounds = pages[i].bounds
                if bePageVisible(bounds, vp, vp + 28, vp[21], vp[25], vp[22], vp[24]) == 0 {
                    if pages[i].buffer != nil {
                        pages[i].cold += 1
                        if pages[i].cold >= BE_PAGE_GRACE { pages[i].buffer = nil }
                    }
                    continue
                }
                pages[i].cold = 0
                if pages[i].buffer == nil {
                    let offset = pages[i].offset
                    pages[i].buffer = source.withUnsafeBytes { raw in
                        gpu.makeBuffer(bytes: raw.baseAddress! + offset, length: Int(bounds.count)*44, options: .storageModeShared)
                    }
                }
                guard let buffer = pages[i].buffer else { return false }
                // The command buffer retains its page through GPU completion.
                encoder.setVertexBuffer(buffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Int(bounds.count))
            }
            return true
        }
    }
}
