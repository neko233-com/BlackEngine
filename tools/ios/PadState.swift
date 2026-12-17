// No UIKit or GameController dependency. The archive probe exercises this
// exact sampler and the exact batching code used before calling BEGameFrame.
struct PadState {
    private let bindings: [Int32]
    private var stick: Int32 = 0
    private var down: Int32 = 0
    private var pending: Int32 = 0

    init(bindings: [Int32]) {
        precondition(bindings.count == 18 && bindings.allSatisfy { (0...127).contains($0) })
        self.bindings = bindings
    }

    private func axis(_ value: Float, negative: Int32, positive: Int32) -> Int32 {
        guard value.isFinite else { return 0 }
        if value >= 0.35 || (value > 0.25 && (stick & positive) != 0) { return positive }
        if value <= -0.35 || (value < -0.25 && (stick & negative) != 0) { return negative }
        return 0
    }

    mutating func sample(x: Float = 0, y: Float = 0,
                         left: Bool = false, right: Bool = false, up: Bool = false, down: Bool = false,
                         west: Bool = false, north: Bool = false, south: Bool = false,
                         east: Bool = false, lb: Bool = false, rb: Bool = false,
                         lt: Float = 0, rt: Float = 0, ls: Bool = false, rs: Bool = false,
                         aimX: Float = 0, aimY: Float = 0, menu: Bool = false, options: Bool = false) {
        // GameController y is positive upward. Never prime the stick's
        // hysteresis from either the D-pad or a touch contact.
        let move = axis(x, negative: 1, positive: 2) | axis(y, negative: 8, positive: 4)
        let aim = axis(aimX, negative: 1 << 14, positive: 1 << 15)
                | axis(aimY, negative: 1 << 17, positive: 1 << 16)
        let triggers = axis(lt, negative: 0, positive: 1 << 10) | axis(rt, negative: 0, positive: 1 << 11)
        stick = move | aim | triggers
        // Physical slots, not actions. Map after sampling all sources so
        // switching aliases cannot retrigger a held upgrade.
        var slots = stick
        if left  { slots |= 1 }
        if right { slots |= 2 }
        if up    { slots |= 4 }
        if down  { slots |= 8 }
        if south { slots |= 1 << 4 }
        if east  { slots |= 1 << 5 }
        if west  { slots |= 1 << 6 }
        if north { slots |= 1 << 7 }
        if lb    { slots |= 1 << 8 }
        if rb    { slots |= 1 << 9 }
        if ls    { slots |= 1 << 12 }
        if rs    { slots |= 1 << 13 }
        var mask: Int32 = 0
        while slots != 0 {
            mask |= bindings[slots.trailingZeroBitCount]
            slots &= slots - 1
        }
        if menu && options { mask |= 128 }
        pending |= mask & ~self.down
        self.down = mask
    }

    mutating func clear() { stick = 0; down = 0; pending = 0 }

    mutating func batch(ticks: Int32, sprites: Bool, touch: (held: Int32, taps: Int32)) -> InputBatch {
        guard ticks > 0 else { return InputBatch(ticks: 0, first: 0, held: 0) }
        let held = touch.held | (down & (sprites ? 15 : 127))
        let first = held | pending | touch.taps
        pending = 0
        return InputBatch(ticks: ticks, first: first, held: held)
    }
}

struct InputBatch {
    let ticks: Int32
    let first: Int32
    let held: Int32

    func submit(_ step: (Int32, Int32) -> Bool) -> Bool {
        // Preserve the zero-step pose query and avoid a second Wang call
        // unless a one-shot input would otherwise repeat in a catch-up.
        if ticks > 1 && first != held {
            return step(1, first) && step(ticks - 1, held)
        }
        return step(ticks, first)
    }
}
