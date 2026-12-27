import Foundation

// Immutable scene data; only the MainActor owns the live cursor.
struct Behavior {
    struct Row {
        let id, primary, secondary, after, next, speed, rgb, lift: Int64
    }
    let key: Int64
    let initial: Int64
    let rows: [Int64: Row]

    static func decode(_ raw: UnsafeRawBufferPointer) throws -> Behavior? {
        guard raw.count >= 216 else { throw PlayerError.geometry }
        guard raw.loadUnaligned(fromByteOffset: 84, as: Float.self) == -16777216 else { return nil }
        guard raw.count >= 153 * 4 else { throw PlayerError.geometry }
        func word(_ index: Int, _ range: ClosedRange<Int64>) throws -> Int64 {
            let value = raw.loadUnaligned(fromByteOffset: index * 4, as: Float.self)
            guard let n = Int64(exactly: value), range.contains(n) else { throw PlayerError.geometry }
            return n
        }
        let key = try word(22, 1...65535)
        let initial = try word(23, 1...65535)
        var rows: [Int64: Row] = [:]
        var previous: Int64 = 0
        for i in stride(from: 24, to: 120, by: 8) {
            let id = try word(i, 0...65535)
            if id == 0 {
                for j in i..<120 { _ = try word(j, 0...0) }
                break
            }
            let row = try Row(id: id, primary: word(i+1, 0...65535), secondary: word(i+2, 0...65535),
                              after: word(i+3, 0...65535), next: word(i+4, 0...65535),
                              speed: word(i+5, -30...30), rgb: word(i+6, -1...16777215),
                              lift: word(i+7, -10000...10000))
            guard id > previous, (row.next == 0) == (row.after == 0) else { throw PlayerError.geometry }
            previous = id
            rows[id] = row
        }
        guard rows[initial] != nil else { throw PlayerError.geometry }
        for row in rows.values {
            for target in [row.primary, row.secondary, row.next] where target != 0 {
                guard rows[target] != nil else { throw PlayerError.geometry }
            }
        }
        return Behavior(key: key, initial: initial, rows: rows)
    }
}

struct BehaviorClock {
    var game: UnsafeMutableRawPointer?
    private(set) var table: Behavior?
    private var cursor: Int64 = 0
    private var fraction: UInt64 = 0
    var row: Behavior.Row? { table?.rows[cursor / (65536 * 360)] }
    var angle: Float { Float(cursor % 360) * (.pi / 180) }

    mutating func install(_ replacement: Behavior?, reset: Bool) {
        let retain = !reset && table?.key == replacement?.key &&
                     replacement?.rows[cursor / (65536 * 360)] != nil
        if !retain {
            cursor = (replacement?.initial ?? 0) * 65536 * 360
            fraction = 0
        }
        table = replacement
    }

    mutating func advance(nanoseconds: UInt64) {
        let scaled = fraction + min(4_000_000_000, nanoseconds) * 60
        fraction = scaled % 1_000_000_000
        if scaled >= 1_000_000_000 { step(ticks: Int64(scaled / 1_000_000_000)) }
    }

    mutating func step(ticks: Int64 = 0, event: Int64 = 0) {
        var remaining = ticks
        repeat {
            guard let current = row else { return }
            let word = BEStep(game, cursor, remaining, event, current.after, current.next,
                              current.primary, current.secondary, current.speed)
            cursor = word / 256
            remaining = word % 256
        } while remaining != 0
    }
}
