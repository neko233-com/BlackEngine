import Foundation
import Metal

enum RenderTopology: String {
    // Even constrained devices keep Wang on its owner pthread. Split adds a
    // dedicated submission thread without moving UI or encoding off main.
    case paired, split

    static func choose(cores: Int, memory: UInt64, lowPower: Bool, thermal: ProcessInfo.ThermalState) -> Self {
        if cores >= 6 && memory >= (6 << 30) && !lowPower && (thermal == .nominal || thermal == .fair) {
            return .split
        }
        return .paired
    }

    static func current() -> Self {
        let info = ProcessInfo.processInfo
        return choose(cores: info.activeProcessorCount, memory: info.physicalMemory,
                      lowPower: info.isLowPowerModeEnabled, thermal: info.thermalState)
    }
}

// An individual slot owns the shared sprite, particle and overlay resources
// until its GPU completion handler fires. Never assume callback ordering.
final class MetalFrameSlots: @unchecked Sendable {
    private let lock = NSLock()
    private var available: [Int]

    init(count: Int) {
        available = Array((0..<count).reversed())
    }

    func acquire() -> Int? {
        lock.lock()
        defer { lock.unlock() }
        return available.popLast()
    }

    func release(_ slot: Int) {
        lock.lock()
        available.append(slot)
        lock.unlock()
    }
}

// Main-thread producer, one FIFO consumer. A submitted command buffer is
// immutable to its producer until a lifecycle fence. No per-frame join.
final class MetalSubmission {
    private final class Inbox {
        private let condition = NSCondition()
        private let capacity: Int
        private var frames: [() -> Void] = []
        private var executing = false
        private var stopping = false

        init(capacity: Int) { self.capacity = capacity }

        func offer(_ frame: @escaping () -> Void) -> Bool {
            condition.lock()
            defer { condition.unlock() }
            guard !stopping && frames.count < capacity else { return false }
            frames.append(frame)
            condition.signal()
            return true
        }

        func run() {
            pthread_setname_np("BlackEngine.MetalRHI")
            pthread_set_qos_class_self_np(QOS_CLASS_USER_INITIATED, 0)
            condition.lock()
            while true {
                while frames.isEmpty && !stopping { condition.wait() }
                if frames.isEmpty { break }
                executing = true
                autoreleasepool {
                    let frame = frames.removeFirst()
                    condition.unlock()
                    frame()
                }
                condition.lock()
                executing = false
                if frames.isEmpty { condition.broadcast() }
            }
            condition.unlock()
        }

        func drain() {
            condition.lock()
            while executing || !frames.isEmpty { condition.wait() }
            condition.unlock()
        }

        func stop() {
            condition.lock()
            stopping = true
            condition.signal()
            condition.unlock()
        }
    }

    private let inbox: Inbox
    private var worker: pthread_t?
    private var last: MTLCommandBuffer?
    private var closed = false
    let topology: RenderTopology

    init(_ requested: RenderTopology, capacity: Int) {
        inbox = Inbox(capacity: capacity)
        if requested == .split {
            // The inbox outlives the thread through close() and pthread_join.
            let context = Unmanaged.passUnretained(inbox).toOpaque()
            var thread: pthread_t?
            let result = pthread_create(&thread, nil, { context in
                Unmanaged<Inbox>.fromOpaque(context).takeUnretainedValue().run()
                return nil
            }, context)
            if result == 0 { worker = thread }
            else { NSLog("BlackEngine: Metal RHI thread creation failed (%d), using paired mode", result) }
        }
        topology = worker == nil ? .paired : .split
    }

    deinit { close() }

    func submit(_ frame: @escaping () -> Void) -> Bool {
        guard !closed else { return false }
        if worker != nil { return inbox.offer(frame) }
        frame()
        return true
    }

    func present(_ command: MTLCommandBuffer, drawable: MTLDrawable) -> Bool {
        // Strong captures keep the drawable and its encoded frame together.
        guard submit({
            command.present(drawable)
            command.commit()
        }) else { return false }
        last = command
        return true
    }

    private func finishScheduling() {
        // Only at suspension/disconnection: iOS must schedule outstanding
        // command buffers before backgrounding. Completion still owns slots.
        last?.waitUntilScheduled()
        last = nil
    }

    func drain() {
        if worker != nil { inbox.drain() }
        finishScheduling()
    }

    func close() {
        guard !closed else { return }
        closed = true
        if let worker {
            inbox.stop()
            pthread_join(worker, nil)
            self.worker = nil
        }
        finishScheduling()
    }
}
