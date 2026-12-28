import Foundation

// Wang calls arrive on the logic pthread. UIKit reads a bounded snapshot
// on the main thread, never synchronously from a VM callback.
enum GameLogger {
    enum Level: Int, CaseIterable { case debug, info, warn, error }
    private static let lock = NSLock()
    private static var switches = 14
    private static var history: [(Level, String)]?
    private static var revision = 0
    static var mask: Int {
        lock.lock(); defer { lock.unlock() }
        return switches
    }
    static func toggle(_ level: Level) {
        lock.lock(); defer { lock.unlock() }
        switches ^= 1 << level.rawValue
        revision &+= 1
    }
    static func clear() {
        lock.lock(); defer { lock.unlock() }
        history = []
        revision &+= 1
    }
    static func snapshot(after: Int) -> (Int, String)? {
        lock.lock(); defer { lock.unlock() }
        guard after != revision, let lines = history else { return nil }
        let visible = lines.compactMap { level, text in
            switches & (1 << level.rawValue) == 0 ? nil : "[\(level)]  \(text)"
        }
        return (revision, visible.joined(separator: "\n"))
    }
    static func write(_ level: Level, _ message: String) {
        lock.lock()
        guard switches & (1 << level.rawValue) != 0 else { lock.unlock(); return }
        if history != nil {
            if history?.count == 256 { history?.removeFirst() }
            history?.append((level, String(message.prefix(2048))))
            revision &+= 1
        }
        lock.unlock()
        NSLog("[BE:%@] %@", String(describing: level), message)
    }
    static func receive(_ batch: String) {
        for line in batch.split(separator: "\n") {
            for level in Level.allCases {
                let prefix = "[BE:\(level)] "
                if line.hasPrefix(prefix) {
                    write(level, String(line.dropFirst(prefix.count)))
                    break
                }
            }
        }
    }
}
