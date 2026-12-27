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
        } else if event == "frame" && pauseNext {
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
