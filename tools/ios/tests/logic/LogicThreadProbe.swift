let beSpritePipeline: Int32 = 1
import Foundation

// Compiled only into the command-line probe. A live WBC session exercises the
// exported C boundary, including callbacks from callers other than the UI.
@main
enum LogicThreadProbe {
    private static var owner: UInt64 = 0
    private static var calls = 0
    private static var opens = 0
    private static var closes = 0
    private static let entered = DispatchSemaphore(value: 0)
    private static let resume = DispatchSemaphore(value: 0)
    private static var pauseNext = false

    static func checkSubmission() {
        let ram: UInt64 = 6 << 30
        precondition(RenderTopology.choose(cores: 6, memory: ram, lowPower: false, thermal: .fair) == .split)
        precondition(RenderTopology.choose(cores: 5, memory: ram, lowPower: false, thermal: .nominal) == .paired)
        precondition(RenderTopology.choose(cores: 6, memory: ram - 1, lowPower: false, thermal: .nominal) == .paired)
        precondition(RenderTopology.choose(cores: 8, memory: ram, lowPower: true, thermal: .nominal) == .paired)
        precondition(RenderTopology.choose(cores: 8, memory: ram, lowPower: false, thermal: .serious) == .paired)
        precondition(RenderTopology.choose(cores: 8, memory: ram, lowPower: false, thermal: .critical) == .paired)

        let slots = MetalFrameSlots(count: 3)
        precondition(slots.acquire() == 0 && slots.acquire() == 1 && slots.acquire() == 2)
        precondition(slots.acquire() == nil)
        slots.release(1)
        precondition(slots.acquire() == 1 && slots.acquire() == nil)
        let paired = MetalSubmission(.paired, capacity: 1)
        var immediate = false
        precondition(paired.submit { immediate = Thread.isMainThread })
        precondition(immediate)
        paired.close()
        precondition(!paired.submit { fatalError("Closed paired queue") })

        let split = MetalSubmission(.split, capacity: 2)
        precondition(split.topology == .split)
        let started = DispatchSemaphore(value: 0), unblock = DispatchSemaphore(value: 0)
        var seen = [Int]()
        var thread: UInt64 = 0
        let gameThread = owner
        func record(_ frame: Int) {
            var id: UInt64 = 0
            precondition(pthread_threadid_np(nil, &id) == 0 && !Thread.isMainThread && id != gameThread)
            if thread == 0 { thread = id }
            precondition(thread == id)
            seen.append(frame)
        }
        precondition(split.submit {
            record(0)
            started.signal()
            precondition(unblock.wait(timeout: .now() + 5) == .success)
        })
        precondition(started.wait(timeout: .now() + 5) == .success)
        precondition(split.submit { record(1) } && split.submit { record(2) })
        precondition(!split.submit { fatalError("Over capacity") })
        unblock.signal()
        split.drain()
        precondition(seen == [0, 1, 2])
        precondition(split.submit { record(3) } && split.submit { record(4) })
        split.close()
        split.close()
        precondition(!split.submit { fatalError("Closed split queue") })
        precondition(seen == [0, 1, 2, 3, 4])
        print("Metal paired/split topology, distinct RHI pthread, FIFO, backpressure, drain and shutdown passed")
    }

    static func observe(_ event: String) {
        var id: UInt64 = 0
        precondition(pthread_main_np() == 0 && pthread_threadid_np(nil, &id) == 0)
        if event == "init" {
            precondition(owner == 0)
            owner = id
            opens += 1
        }
        precondition(owner == id)
        calls += 1
        if event == "shutdown" {
            owner = 0
            closes += 1
        } else if event == "project_frame" && pauseNext {
            pauseNext = false
            entered.signal()
            precondition(resume.wait(timeout: .now() + 5) == .success)
        }
    }

    static func main() throws {
        precondition(Thread.isMainThread)
        if CommandLine.arguments.contains("--invalid") {
            precondition(BEGameCreate() == nil)
            precondition(owner == 0 && opens == 1 && closes == 1)
            print("Invalid archive rejected and worker joined")
            return
        }
        guard let game = BEGameCreate() else { fatalError("Cannot open WBC fixture") }
        var pose = [Float](repeating: -1, count: 68)
        precondition(BEGameSpeed(game, 2) == 1)
        precondition(BEGameFrame(game, 3, 4, &pose) == 1 && pose[0] == 10 && pose[67] == 77)
        if CommandLine.arguments.contains("--legacy") {
            precondition(BEGameLayout(game, 1, 2, 3, 4, 5, 6, 7, 8) == 1)
            precondition(BEGameTexts(game, 10, 20, &pose, 10) == 0 && pose[0] == 10)
            precondition(BEGameFrame(game, 1, 0, &pose) == 1 && pose[0] == 12)
            BEGameDestroy(game)
            precondition(owner == 0 && opens == 1 && closes == 1)
            print("Frame API 1 and missing optional wrappers passed")
            return
        }
        checkSubmission()
        precondition(abs(BEYaw(game, 1500) - Float.pi / 2) < 0.0001)
        precondition(indirectLight(game) == 1193046)
        let start: Int64 = 65536 * 360
        precondition(BEStep(game, start, 3, 0, 2, 2, 0, 0, -3) == (2 * start + 354) * 256 + 1)
        precondition(BEGameLayout(game, 1, 2, 3, 4, 5, 6, 7, 8) == 46)
        var batch = [Float](repeating: -1, count: 8192)
        precondition(BEGameSprites(game, 10, 20, &batch) == 1 && batch[7] == 40)
        precondition(BEGameTexts(game, 10, 20, &batch, 10) == 1 && batch[9] == 10)
        precondition(BEGameTexts(game, 10, 20, &batch, 3) == -1 && batch[9] == 10)
        precondition(BEGameFrame(game, 1, 0, nil) == 0)
        let key = UInt(bitPattern: game)
        DispatchQueue.concurrentPerform(iterations: 128) { _ in
            var values = [Float](repeating: 0, count: 68)
            precondition(BEGameFrame(UnsafeMutableRawPointer(bitPattern: key), 1, 0, &values) == 1)
            precondition(values[67] - values[0] == 67)
        }
        precondition(BEGameFrame(game, 0, 0, &pose) == 1 && pose[0] == 266)
        pauseNext = true
        let done = DispatchGroup()
        DispatchQueue.global().async(group: done) {
            var values = [Float](repeating: 0, count: 68)
            precondition(BEGameFrame(UnsafeMutableRawPointer(bitPattern: key), 1, 0, &values) == 1)
            precondition(values[0] == 268)
        }
        precondition(entered.wait(timeout: .now() + 5) == .success)
        let destroying = DispatchSemaphore(value: 0)
        let destroyed = DispatchSemaphore(value: 0)
        DispatchQueue.global().async(group: done) {
            destroying.signal()
            BEGameDestroy(UnsafeMutableRawPointer(bitPattern: key))
            destroyed.signal()
        }
        precondition(destroying.wait(timeout: .now() + 5) == .success)
        precondition(destroyed.wait(timeout: .now() + .milliseconds(10)) == .timedOut)
        resume.signal()
        precondition(done.wait(timeout: .now() + 5) == .success)
        precondition(owner == 0 && opens == 1 && closes == 1)
        BEGameDestroy(game)
        guard let second = BEGameCreate() else { fatalError("Cannot reopen WBC") }
        precondition(second != game && BEGameSpeed(game, 3) == 0 && BEGameFrame(game, 1, 1, &pose) == 0)
        precondition(BEGameFrame(second, 0, 0, &pose) == 1 && pose[0] == 0)
        BEGameDestroy(second)
        precondition(opens == 2 && closes == 2 && owner == 0 && calls >= 140)
        print("WBC logic checkpoints: \(calls), sessions: \(opens), joined: \(closes)")
    }
}
