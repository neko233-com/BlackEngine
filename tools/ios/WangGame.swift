import Foundation

// Native iOS game host backed by the Wang interpreter (wang-embed).
// The interpreter and its handles stay on one thread for the whole session.

private final class WangGameState {
    var engine: OpaquePointer?
    var session: UInt64 = 0
    var designWidth: Int64 = 0
    var designHeight: Int64 = 0
    private var lastCallStatus: Int32 = Int32(WANG_OK.rawValue)
    private var hasLogger = true
    private var viewHandle: UInt64 = 0
    private var hasHud = true
    func hud(_ packet: Int64) -> String {
        guard let engine, hasHud else { return "" }
        if viewHandle == 0 {
            let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute], from: Date())
            let day = ((parts.year ?? 2000) * 100 + (parts.month ?? 1)) * 100 + (parts.day ?? 1)
            var now = WangValue()
            now.kind = Int32(WANG_KIND_INT.rawValue)
            now.i = Int64(day * 10000 + (parts.hour ?? 0) * 100 + (parts.minute ?? 0))
            guard call("", "project_hud_open", [now]) != nil else { hasHud = false; return "" }
            viewHandle = wang_embed_result_handle(engine)
            guard viewHandle != 0 else { hasHud = false; return "" }
        }
        var game = WangValue()
        game.kind = Int32(WANG_KIND_HANDLE.rawValue); game.u = session
        var state = game; state.u = viewHandle
        var input = WangValue(); input.kind = Int32(WANG_KIND_INT.rawValue); input.i = packet
        guard let out = call("", "project_hud", [game, state, input]), out.kind == Int32(WANG_KIND_STR.rawValue),
              let data = out.s, out.s_len > 0, out.s_len <= 524288 else { return "" }
        return String(decoding: UnsafeRawBufferPointer(start: data, count: out.s_len), as: UTF8.self)
    }
    private var textWrapperWarning = false
    private var layoutWrapperWarning = false

    init?() {
        guard let url = Bundle.main.url(forResource: "gameplay", withExtension: "wanglib"),
              let bytes = try? Data(contentsOf: url) else { return nil }
        if let cfgURL = Bundle.main.url(forResource: "game", withExtension: "json"),
           let cfgData = try? Data(contentsOf: cfgURL),
           let cfg = (try? JSONSerialization.jsonObject(with: cfgData)) as? [String: Any] {
            designWidth = (cfg["width"] as? NSNumber)?.int64Value ?? 0
            designHeight = (cfg["height"] as? NSNumber)?.int64Value ?? 0
        }
        guard wang_embed_abi_version() == UInt32(WANG_EMBED_ABI_VERSION) else { return nil }
        var config = WangConfig()
        config.allow_ffi = 0
        config.allow_native_pointer = 0
        config.single_thread = 1
#if BE_LOGIC_PROBE
        LogicThreadProbe.observe("init")
#endif
        var created: OpaquePointer?
        guard wang_embed_init(&config, &created) == Int32(WANG_OK.rawValue), let e = created else { return nil }
        engine = e
        let status: Int32 = bytes.withUnsafeBytes { buf in
            guard let base = buf.bindMemory(to: UInt8.self).baseAddress else { return Int32(WANG_ERR_NULL.rawValue) }
            return wang_embed_load_bytecode(e, base, buf.count)
        }
        guard status == Int32(WANG_OK.rawValue) else {
            wang_embed_shutdown(e)
            engine = nil
            return nil
        }
        guard let api = call("", "project_frame_api", []),
              api.kind == Int32(WANG_KIND_INT.rawValue), api.i == 1 || api.i == 2 else {
            wang_embed_shutdown(e)
            engine = nil
            return nil
        }
        guard let started = call("", "project_create", []),
              started.kind == Int32(WANG_KIND_OBJ.rawValue) || started.kind == Int32(WANG_KIND_HANDLE.rawValue),
              wang_embed_result_handle(e) != 0 else {
            wang_embed_shutdown(e)
            engine = nil
            return nil
        }
        _ = started
        session = wang_embed_result_handle(e)
    }

    deinit {
#if BE_LOGIC_PROBE
        LogicThreadProbe.observe("shutdown")
#endif
        if let e = engine { wang_embed_shutdown(e) }
    }

    private func call(_ module: String, _ name: String, _ args: [WangValue]) -> WangValue? {
        guard let e = engine else { return nil }
#if BE_LOGIC_PROBE
        LogicThreadProbe.observe(name)
#endif
        var out = WangValue()
        let rc: Int32 = module.withCString { m in
            name.withCString { fn in
                args.withUnsafeBufferPointer { buf in
                    wang_embed_call(e, m, strlen(m), fn, strlen(fn), buf.baseAddress, buf.count, &out)
                }
            }
        }
        lastCallStatus = rc
        return rc == Int32(WANG_OK.rawValue) ? out : nil
    }

    func scalar(_ name: String, _ values: [Int64]) -> WangValue? {
        var args = values.map { value -> WangValue in
            var v = WangValue()
            v.kind = Int32(WANG_KIND_INT.rawValue)
            v.i = value
            return v
        }
        if name == "project_light" {
            var handle = WangValue()
            handle.kind = Int32(WANG_KIND_HANDLE.rawValue)
            handle.u = session
            args.append(handle)
        }
        return call("", name, args)
    }

    func frame(steps: Int32, keys: Int32, pose: UnsafeMutablePointer<Float>) -> Int32 {
        guard let e = engine else { return 0 }
        var s = WangValue(); s.kind = Int32(WANG_KIND_HANDLE.rawValue); s.u = session
        var t = WangValue(); t.kind = Int32(WANG_KIND_INT.rawValue); t.i = Int64(steps)
        var k = WangValue(); k.kind = Int32(WANG_KIND_INT.rawValue); k.i = Int64(keys)
        guard call("", "project_frame", [s, t, k]) != nil else { return 0 }
        let h = wang_embed_result_handle(e)
        guard h != 0 else { return 0 }
        defer { _ = wang_embed_value_release(e, h) }
        var len: Int = 0
        guard wang_embed_value_len(e, h, &len) == Int32(WANG_OK.rawValue), len >= 68 else { return 0 }
        for i in 0..<68 {
            var v = WangValue()
            guard wang_embed_value_get_index(e, h, i, &v) == Int32(WANG_OK.rawValue) else { return 0 }
            pose[i] = Float(v.f)
        }
        if hasLogger {
            var mask = WangValue()
            mask.kind = Int32(WANG_KIND_INT.rawValue)
            mask.i = Int64(GameLogger.mask)
            if let logs = call("", "project_logs", [mask]), logs.kind == Int32(WANG_KIND_STR.rawValue) {
                if let data = logs.s, logs.s_len > 0, logs.s_len <= 65536 {
                    let bytes = UnsafeRawBufferPointer(start: data, count: logs.s_len)
                    GameLogger.receive(String(decoding: bytes, as: UTF8.self))
                }
            } else { hasLogger = false }
        }
        return 1
    }

    func spriteBatch(width: Int32, height: Int32, out: UnsafeMutablePointer<Float>) -> Int32 {
        guard let e = engine else { return -1 }
        // Sprite games work in the project's fixed design resolution
        // (game.settings.json); the Metal viewport stretches normalized output.
        let w = designWidth > 0 ? designWidth : Int64(width)
        let hgt = designHeight > 0 ? designHeight : Int64(height)
        var s = WangValue(); s.kind = Int32(WANG_KIND_HANDLE.rawValue); s.u = session
        var wv = WangValue(); wv.kind = Int32(WANG_KIND_INT.rawValue); wv.i = w
        var hv = WangValue(); hv.kind = Int32(WANG_KIND_INT.rawValue); hv.i = hgt
        guard call("", "project_sprites", [s, wv, hv]) != nil else { return -1 }
        let h = wang_embed_result_handle(e)
        guard h != 0 else { return -1 }
        defer { _ = wang_embed_value_release(e, h) }
        var len: Int = 0
        guard wang_embed_value_len(e, h, &len) == Int32(WANG_OK.rawValue), len > 0, len <= 8192, len % 8 == 0 else { return -1 }
        for i in 0..<len {
            var v = WangValue()
            guard wang_embed_value_get_index(e, h, i, &v) == Int32(WANG_OK.rawValue) else { return -1 }
            out[i] = Float(v.f)
        }
        return Int32(len / 8)
    }

    func textBatch(width: Int32, height: Int32, out: UnsafeMutablePointer<Float>, capacity: Int32) -> Int32 {
        guard let e = engine, capacity > 0, capacity % 10 == 0 else { return -1 }
        let w = designWidth > 0 ? designWidth : Int64(width)
        let hgt = designHeight > 0 ? designHeight : Int64(height)
        var s = WangValue(); s.kind = Int32(WANG_KIND_HANDLE.rawValue); s.u = session
        var wv = WangValue(); wv.kind = Int32(WANG_KIND_INT.rawValue); wv.i = w
        var hv = WangValue(); hv.kind = Int32(WANG_KIND_INT.rawValue); hv.i = hgt
        guard call("", "project_texts", [s, wv, hv]) != nil else {
            if lastCallStatus == Int32(WANG_ERR_NO_FUNCTION.rawValue) {
                if !textWrapperWarning {
                    GameLogger.write(.warn, "BlackEngine: project_texts is not exported; gameplay text overlay is disabled")
                    textWrapperWarning = true
                }
                return 0
            }
            return -1
        }
        let h = wang_embed_result_handle(e)
        guard h != 0 else { return -1 }
        defer { _ = wang_embed_value_release(e, h) }
        var len: Int = 0
        guard wang_embed_value_len(e, h, &len) == Int32(WANG_OK.rawValue) else { return -1 }
        guard len == 0 || (len <= Int(capacity) && len % 10 == 0) else { return -1 }
        for i in 0..<len {
            var v = WangValue()
            guard wang_embed_value_get_index(e, h, i, &v) == Int32(WANG_OK.rawValue) else { return -1 }
            out[i] = Float(v.f)
        }
        return Int32(len / 10)
    }

    func layout(top: Int32, bottom: Int32, left: Int32, right: Int32,
               capLeft: Int32, capTop: Int32, capRight: Int32, capBottom: Int32) -> Int32 {
        guard engine != nil else { return 0 }
        var s = WangValue(); s.kind = Int32(WANG_KIND_HANDLE.rawValue); s.u = session
        let ints = [top, bottom, left, right, capLeft, capTop, capRight, capBottom]
        var args: [WangValue] = [s]
        for value in ints {
            var v = WangValue(); v.kind = Int32(WANG_KIND_INT.rawValue); v.i = Int64(value)
            args.append(v)
        }
        guard let result = call("", "project_layout", args) else {
            if lastCallStatus == Int32(WANG_ERR_NO_FUNCTION.rawValue) {
                if !layoutWrapperWarning {
                    GameLogger.write(.warn, "BlackEngine: project_layout is not exported; safe-area gameplay layout is unchanged")
                    layoutWrapperWarning = true
                }
                return 1
            }
            return 0
        }
        guard result.kind == Int32(WANG_KIND_INT.rawValue) else { return 0 }
        return Int32(exactly: result.i) ?? 0
    }

    func setSpeed(_ value: Int32) -> Int32 {
        guard engine != nil else { return 0 }
        var s = WangValue(); s.kind = Int32(WANG_KIND_HANDLE.rawValue); s.u = session
        var v = WangValue(); v.kind = Int32(WANG_KIND_INT.rawValue); v.i = Int64(value)
        guard let result = call("", "project_speed", [s, v]),
              result.kind == Int32(WANG_KIND_INT.rawValue) else { return 0 }
        return 1
    }
}

// Dispatch queues can change pthread between operations. Use a joinable
// thread and a single synchronous mailbox so the borrowed frame / batch
// pointers are written completely before the main thread encodes Metal.
private final class WangLogicThread {
    private let submit = NSLock()
    private let wake = DispatchSemaphore(value: 0)
    private let replied = DispatchSemaphore(value: 0)
    private var thread: pthread_t?
    private var operation: ((WangGameState) -> Int32)?
    private var result: Int32 = 0
    private var closed = false

    init?() {
        var attributes = pthread_attr_t()
        guard pthread_attr_init(&attributes) == 0 else { return nil }
        defer { pthread_attr_destroy(&attributes) }
        // Allow the interpreter a deeper stack than the default iOS worker.
        guard pthread_attr_setstacksize(&attributes, 4 * 1024 * 1024) == 0 else { return nil }
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard pthread_create(&thread, &attributes, { context in
            let owner = Unmanaged<WangLogicThread>.fromOpaque(context).takeUnretainedValue()
            autoreleasepool { owner.run() }
            return nil
        }, context) == 0, let thread else { return nil }
        replied.wait()
        if result == 0 {
            pthread_join(thread, nil)
            return nil
        }
    }

    private func run() {
        pthread_setname_np("BlackEngine.WangLogic")
        pthread_set_qos_class_self_np(QOS_CLASS_USER_INITIATED, 0)
        guard let state = autoreleasepool(invoking: { WangGameState() }) else {
            replied.signal()
            return
        }
        result = 1
        replied.signal()
        while true {
            wake.wait()
            guard let operation else { return }
            result = autoreleasepool { operation(state) }
            replied.signal()
        }
    }

    var isCurrent: Bool { pthread_equal(pthread_self(), thread!) != 0 }

    func sync(_ failure: Int32 = 0, _ work: @escaping (WangGameState) -> Int32) -> Int32 {
        submit.lock()
        defer { submit.unlock() }
        guard !closed else { return failure }
        operation = work
        wake.signal()
        replied.wait()
        operation = nil
        return result
    }

    func stop() {
        submit.lock()
        defer { submit.unlock() }
        guard !closed else { return }
        closed = true
        wake.signal()
        pthread_join(thread!, nil)
    }
}

// Opaque non-recycled tokens let destroy revoke access before joining the
// owner. A call already in progress keeps its owner alive until the barrier.
private final class WangGames {
    static let shared = WangGames()
    private let lock = NSLock()
    private var next: UInt = 0
    private var games = [UInt: WangLogicThread]()

    func add(_ game: WangLogicThread) -> UnsafeMutableRawPointer {
        lock.lock()
        defer { lock.unlock() }
        next += 1
        games[next] = game
        return UnsafeMutableRawPointer(bitPattern: next)!
    }

    func lookup(_ token: UnsafeMutableRawPointer?, remove: Bool = false) -> WangLogicThread? {
        guard let token else { return nil }
        let key = UInt(bitPattern: token)
        lock.lock()
        defer { lock.unlock() }
        guard let game = games[key], !game.isCurrent else { return nil }
        if remove { games.removeValue(forKey: key) }
        return game
    }
}

private var cachedGeometry: UnsafeMutablePointer<Float>?
private var cachedGeometryCount: Int32 = 0

@_cdecl("BEPrepare")
public func BEPrepare() -> Int32 {
    var count: Int32 = 0
    let ptr = loadEmbeddedGeometry(&count)
    BEFree(cachedGeometry)
    cachedGeometry = ptr
    cachedGeometryCount = count
    return ptr == nil ? 0 : 1
}

private func loadEmbeddedGeometry(_ count: UnsafeMutablePointer<Int32>?) -> UnsafeMutablePointer<Float>? {
    guard let url = Bundle.main.url(forResource: "default", withExtension: "bemesh"),
          let data = try? Data(contentsOf: url, options: .mappedIfSafe),
          let scene = try? decodeSceneBytes([UInt8](data)),
          (try? validateSceneValues(scene)) != nil else { return nil }
    let ptr = UnsafeMutablePointer<Float>.allocate(capacity: scene.values.count)
    ptr.initialize(from: scene.values, count: scene.values.count)
    count?.pointee = Int32(scene.values.count)
    return ptr
}

@_cdecl("BEGameEnabled")
public func BEGameEnabled() -> Int32 { 1 }

@_cdecl("BEGameCreate")
public func BEGameCreate() -> UnsafeMutableRawPointer? {
    guard let owner = WangLogicThread() else { return nil }
    return WangGames.shared.add(owner)
}

@_cdecl("BEGameDestroy")
public func BEGameDestroy(_ game: UnsafeMutableRawPointer?) {
    WangGames.shared.lookup(game, remove: true)?.stop()
}

@_cdecl("BEGameSpeed")
public func BEGameSpeed(_ game: UnsafeMutableRawPointer?, _ speed: Int32) -> Int32 {
    WangGames.shared.lookup(game)?.sync { $0.setSpeed(speed) } ?? 0
}

func BEGameHud(_ game: UnsafeMutableRawPointer, _ packet: Int64) -> String {
    var result = ""
    _ = WangGames.shared.lookup(game)?.sync { state in
        result = state.hud(packet)
        return 1
    }
    return result
}

@_cdecl("BEGameFrame")
public func BEGameFrame(_ game: UnsafeMutableRawPointer?, _ ticks: Int32, _ buttons: Int32,
                        _ out: UnsafeMutablePointer<Float>?) -> Int32 {
    guard let owner = WangGames.shared.lookup(game), let out else { return 0 }
    return owner.sync { $0.frame(steps: ticks, keys: buttons, pose: out) }
}

@_cdecl("BESpritesEnabled")
public func BESpritesEnabled() -> Int32 { beSpritePipeline }

@_cdecl("BEGameSprites")
public func BEGameSprites(_ game: UnsafeMutableRawPointer?, _ width: Int32, _ height: Int32,
                          _ out: UnsafeMutablePointer<Float>?) -> Int32 {
    guard let owner = WangGames.shared.lookup(game), let out else { return -1 }
    return owner.sync(-1) { $0.spriteBatch(width: width, height: height, out: out) }
}

@_cdecl("BEGameTexts")
public func BEGameTexts(_ game: UnsafeMutableRawPointer?, _ width: Int32, _ height: Int32,
                        _ out: UnsafeMutablePointer<Float>?, _ capacity: Int32) -> Int32 {
    guard let owner = WangGames.shared.lookup(game), let out else { return -1 }
    return owner.sync(-1) { $0.textBatch(width: width, height: height, out: out, capacity: capacity) }
}

@_cdecl("BEGameLayout")
public func BEGameLayout(_ game: UnsafeMutableRawPointer?, _ top: Int32, _ bottom: Int32, _ left: Int32, _ right: Int32,
                         _ capLeft: Int32, _ capTop: Int32, _ capRight: Int32, _ capBottom: Int32) -> Int32 {
    guard let owner = WangGames.shared.lookup(game) else { return 0 }
    return owner.sync {
        $0.layout(top: top, bottom: bottom, left: left, right: right,
                  capLeft: capLeft, capTop: capTop, capRight: capRight, capBottom: capBottom)
    }
}

@_cdecl("BEGeometry")
public func BEGeometry(_ count: UnsafeMutablePointer<Int32>?) -> UnsafeMutablePointer<Float>? {
    if cachedGeometry == nil { _ = BEPrepare() }
    count?.pointee = cachedGeometryCount
    return cachedGeometry
}

@_cdecl("BEFree")
public func BEFree(_ ptr: UnsafeMutablePointer<Float>?) {
    free(ptr)
}

// No global current game. Both clock calls obey the session owner's lifetime.
@_cdecl("BEYaw")
public func BEYaw(_ game: UnsafeMutableRawPointer?, _ elapsed: Int64) -> Float {
    guard let owner = WangGames.shared.lookup(game) else { return 0 }
    var angle: Float = 0
    _ = owner.sync { state in
        guard let value = state.scalar("Yaw", [elapsed]), value.kind == Int32(WANG_KIND_FLOAT.rawValue) else { return 0 }
        angle = Float(value.f)
        return 1
    }
    return angle
}

func indirectLight(_ game: UnsafeMutableRawPointer?) -> Float {
    guard let owner = WangGames.shared.lookup(game) else { return 0 }
    return Float(owner.sync { state in
        guard let v = state.scalar("project_light", []), v.kind == Int32(WANG_KIND_INT.rawValue),
              (0...0xffffff).contains(v.i) else { return 0 }
        return Int32(v.i)
    })
}

@_cdecl("BEStep")
public func BEStep(_ game: UnsafeMutableRawPointer?, _ cursor: Int64, _ ticks: Int64, _ event: Int64, _ after: Int64,
                   _ next: Int64, _ primary: Int64, _ secondary: Int64, _ speed: Int64) -> Int64 {
    guard let owner = WangGames.shared.lookup(game) else { return cursor * 256 }
    var word = cursor * 256
    _ = owner.sync { state in
        guard let v = state.scalar("Step", [cursor,ticks,event,after,next,primary,secondary,speed]),
              v.kind == Int32(WANG_KIND_INT.rawValue) else { return 0 }
        word = v.i
        return 1
    }
    return word
}
