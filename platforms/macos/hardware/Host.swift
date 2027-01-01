// Optional Apple framework boundary. This process owns all OS delegates.
// Only fixed-format records cross the private pipes to the Wang game.
import Foundation
import GameController
import Darwin

func log(_ text: String) {
    FileHandle.standardError.write(Data((text + "\n").utf8))
}

func fail(_ text: String) -> Never {
    log(text)
    exit(1)
}

struct Pulse {
    let low: UInt8
    let high: UInt8
    let milliseconds: Int
    static let stop = Pulse(low: 0, high: 0, milliseconds: 0)
    var packet: [UInt8] { [1, 1, max(low, high), UInt8(milliseconds / 10)] }
}

// Single replaceable output slot. Never queue a series of stale effects
// behind a busy USB endpoint or an outstanding GATT write.
struct PendingPulse {
    private var value: Pulse?
    private var deadline: UInt64 = 0

    mutating func replace(_ pulse: Pulse) {
        if value?.milliseconds == 0 && pulse.milliseconds != 0 { return }
        value = pulse
        deadline = DispatchTime.now().uptimeNanoseconds + UInt64(pulse.milliseconds) * 1_000_000
    }

    mutating func take() -> Pulse? {
        guard let pulse = value else { return nil }
        value = nil
        let now = DispatchTime.now().uptimeNanoseconds
        if now >= deadline { return .stop }
        let remaining = Int((deadline - now) / 10_000_000) * 10
        if remaining == 0 { return .stop }
        return Pulse(low:pulse.low, high:pulse.high, milliseconds:remaining)
    }
}

// One producer queue per host. Never wait for the child to drain its pipe
// from a radio/HID callback. A stalled child loses its session, not just a
// release edge. The active link is closed on the reader side at EOF.
final class Wire {
    let feedback: Bool
    private let child = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var token = 0
    private var active = false
    private var seq: UInt8 = 0
    private var sink: ((Pulse) -> Void)?
    private var partial = [UInt8]()
    private var discard = false
    private var pendingCR = false
    private var heartbeat: DispatchSourceTimer?
    private var last = (UInt8(0), Int8(0), Int8(0))
    private var record = [UInt8]()
    private var header = 0
    var onExit: (() -> Void)?

    init(program: String, args: [String], feedback: Bool) throws {
        self.feedback = feedback
        child.executableURL = URL(fileURLWithPath: program)
        child.arguments = args
        child.standardInput = input
        child.standardOutput = output
        child.standardError = FileHandle.standardError
        child.terminationHandler = { [weak self] process in
            DispatchQueue.main.async { [weak self] in
                self?.shutdown()
                exit(process.terminationStatus)
            }
        }
        try child.run()
        let fd = input.fileHandleForWriting.fileDescriptor
        guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { fail("Cannot configure input pipe") }
        output.fileHandleForReading.readabilityHandler = { [weak self] file in
            let data = file.availableData
            if data.isEmpty { file.readabilityHandler = nil; return }
            DispatchQueue.main.async { [weak self] in self?.commands(data) }
        }
    }

    private func sendBytes(_ data: UnsafeRawBufferPointer) {
        let count = data.count
        var sent: Int
        repeat {
            sent = Darwin.write(input.fileHandleForWriting.fileDescriptor, data.baseAddress, count)
        } while sent < 0 && errno == EINTR
        if sent != count {
            try? input.fileHandleForWriting.close()
            active = false
            sink?(.stop)
            onExit?()
            if child.isRunning { child.terminate() }
            fail("Hardware input pipe closed or congested")
        }
    }

    private func send(_ text: String) {
        Array(text.utf8).withUnsafeBytes(sendBytes)
    }

    func attach(_ kind: String, changesOnly: Bool = false, rumble: ((Pulse) -> Void)? = nil) {
        detach()
        token += 1
        seq = 0
        last = (0,0,0)
        record = Array("= \(token) ".utf8)
        header = record.count
        record.append(contentsOf: "0000000000\n".utf8)
        active = true
        sink = feedback ? rumble : nil
        send("+ \(token) \(kind) \(sink == nil ? 0 : 1)\n")
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + .milliseconds(250), repeating: .milliseconds(250))
        timer.setEventHandler { [weak self] in
            guard let self, self.active else { return }
            if changesOnly {
                self.sample(self.last.0, self.last.1, self.last.2, force: true)
            } else {
                // Wake an event-driven reader without extending physical liveness.
                self.send(".\n")
            }
        }
        heartbeat = timer
        timer.resume()
    }

    func detach() {
        guard active else { return }
        active = false
        heartbeat?.cancel()
        heartbeat = nil
        sink?(.stop)
        sink = nil
        if child.isRunning { send("- \(token)\n") }
    }

    func shutdown() {
        detach()
        onExit?()
        onExit = nil
        try? input.fileHandleForWriting.close()
        if child.isRunning { child.terminate() }
    }

    func outputFailed() {
        if active && sink != nil {
            sink = nil
            send("! \(token)\n")
        }
    }

    func sample(_ buttons: UInt8, _ x: Int8, _ y: Int8, force: Bool = false) {
        guard active && (force || last != (buttons,x,y)) else { return }
        last = (buttons,x,y)
        report([1,seq,buttons,UInt8(Int(x)+128),UInt8(Int(y)+128)])
        seq &+= 1
    }

    static let digits = Array("0123456789abcdef".utf8)
    static func hex(_ bytes: [UInt8]) -> String {
        var result = [UInt8]()
        result.reserveCapacity(bytes.count * 2)
        for byte in bytes {
            result.append(digits[Int(byte >> 4)])
            result.append(digits[Int(byte & 15)])
        }
        return String(decoding: result, as: UTF8.self)
    }

    func report(_ bytes: [UInt8]) {
        guard active, bytes.count == 5, bytes[0] == 1, bytes[2] < 128, bytes[3] > 0, bytes[4] > 0 else { return }
        for i in 0..<5 {
            record[header + 2*i] = Self.digits[Int(bytes[i] >> 4)]
            record[header + 2*i + 1] = Self.digits[Int(bytes[i] & 15)]
        }
        record.withUnsafeBytes(sendBytes)
    }

    private func commands(_ data: Data) {
        guard feedback else { return }
        for b in data {
            if b != 10 {
                if b == 13 {
                    if pendingCR { discard = true }
                    pendingCR = true
                } else if pendingCR || b < 32 || b > 126 || partial.count >= 64 {
                    discard = true
                } else { partial.append(b) }
                continue
            }
            defer { partial.removeAll(keepingCapacity: true); discard = false; pendingCR = false }
            guard !discard, active, let sink else { continue }
            let f = String(decoding: partial, as: UTF8.self).split(separator: " ")
            guard f.count == 5, f[0] == "R", Int(f[1]) == token, let low = UInt8(f[2]),
                  let high = UInt8(f[3]), let ms = Int(f[4]), (0...1000).contains(ms),
                  ms % 10 == 0, (ms == 0) == (low == 0 && high == 0) else { continue }
            sink(Pulse(low:low, high:high, milliseconds:ms))
        }
    }
}

@main
enum HardwareHost {
    static let usage = """
    HardwareHost --status | --scan
    HardwareHost [--allow-rumble] MODE [-- /absolute/path/to/trusted-game [args...]]
    MODE: --pad | --ble UUID | --hid VID PID | --usb VID PID | --serial /dev/cu.usb... | --stream
    Device identifiers VID and PID are hexadecimal. Default child: bundled Wang monitor.
    """

    static func main() throws {
        signal(SIGPIPE, SIG_IGN)
        var options = Array(CommandLine.arguments.dropFirst())
        if options == ["--status"] {
            print("macos-arm64 GameController CoreHaptics CoreBluetooth IOHID USB-CDC")
            return
        }
        if options == ["--scan"] {
            let scan = BLEDevice(wire:nil, target:nil)
            withExtendedLifetime(scan) { RunLoop.main.run() }
            return
        }
        let feedback = options.first == "--allow-rumble"
        if feedback { options.removeFirst() }
        let split = options.firstIndex(of:"--") ?? options.count
        let mode = Array(options.prefix(split))
        let command = Array(options.dropFirst(split).dropFirst())
        guard split == options.count || command.first?.hasPrefix("/") == true else { fail(usage) }
        guard let action = mode.first else { fail(usage) }
        var target: UUID?
        var vendor = 0, product = 0
        switch action {
        case "--pad" where mode.count == 1, "--stream" where mode.count == 1: break
        case "--ble" where mode.count == 2:
            target = UUID(uuidString:mode[1])
            guard target != nil else { fail(usage) }
        case "--usb", "--hid":
            guard mode.count == 3, let vid = UInt16(mode[1],radix:16), vid > 0,
                  let pid = UInt16(mode[2],radix:16) else { fail(usage) }
            vendor = Int(vid); product = Int(pid)
        case "--serial" where mode.count == 2:
            guard SerialDevice.validPath(mode[1]) else { fail(usage) }
        default: fail(usage)
        }
        let monitor = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("Monitor").path
        let wire = try Wire(program:command.first ?? monitor, args:Array(command.dropFirst()), feedback:feedback)
        let adapter: AnyObject
        switch action {
        case "--pad": adapter = ApplePad(wire)
        case "--ble": adapter = BLEDevice(wire:wire, target:target)
        case "--serial", "--stream":
            let serial = SerialDevice(wire, path:action == "--serial" ? mode[1] : nil)
            wire.onExit = { [weak serial] in serial?.shutdown() }
            adapter = serial
        default: adapter = HIDDevice(wire, vendor:vendor, product:product, raw:action == "--usb")
        }
        signal(SIGINT,SIG_IGN)
        signal(SIGTERM,SIG_IGN)
        let cuts = [SIGINT,SIGTERM].map { code -> DispatchSourceSignal in
            let source = DispatchSource.makeSignalSource(signal:code,queue:.main)
            source.setEventHandler { wire.shutdown(); exit(0) }
            source.resume()
            return source
        }
        withExtendedLifetime((adapter,cuts)) { RunLoop.main.run() }
    }
}
