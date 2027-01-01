import Foundation
import Darwin

// USB CDC devices: one five-byte v1 report as ten ASCII hex digits per line.
// Only an explicitly selected USB callout path is opened. No shell, no polling.
final class SerialDevice {
    private let wire: Wire
    private let fd: Int32
    private let stream: Bool
    private var source: DispatchSourceRead?
    private var original = termios()
    private var line = [UInt8]()
    private var buffer = [UInt8](repeating:0,count:512)
    private var invalid = false
    private var pendingCR = false
    private var closed = false

    static func validPath(_ path: String) -> Bool {
        (path.hasPrefix("/dev/cu.usbmodem") || path.hasPrefix("/dev/cu.usbserial")) &&
            path.utf8.count < 256 && !path.dropFirst(5).contains("/") && !path.contains("..")
    }

    init(_ wire: Wire, path: String?) {
        self.wire = wire
        stream = path == nil
        fd = path.map { open($0,O_RDWR | O_NONBLOCK | O_NOCTTY | O_CLOEXEC | O_NOFOLLOW) } ?? dup(STDIN_FILENO)
        guard fd >= 0 else { fail("Cannot open USB serial port") }
        if !stream {
            guard isatty(fd) != 0, tcgetattr(fd,&original) == 0 else { fail("Not a serial port") }
            var config = original
            cfmakeraw(&config)
            config.c_cflag |= tcflag_t(CLOCAL | CREAD)
            guard cfsetspeed(&config,speed_t(B115200)) == 0, tcsetattr(fd,TCSANOW,&config) == 0 else {
                fail("Cannot configure USB serial port")
            }
        }
        wire.attach("serial",rumble:{ [weak self] pulse in self?.send(pulse) })
        if stream {
            // A named FIFO may deliver the last data and EOF as a single
            // readiness event. Read again off the main thread to observe EOF.
            DispatchQueue.global(qos:.userInteractive).async {
                var chunk = [UInt8](repeating:0,count:512)
                while true {
                    let n = read(self.fd,&chunk,512)
                    if n < 0 && errno == EINTR { continue }
                    if n <= 0 {
                        DispatchQueue.main.async { self.wire.shutdown(); exit(n == 0 ? 0 : 1) }
                        return
                    }
                    DispatchQueue.main.sync { self.consume(chunk.prefix(n)) }
                }
            }
        } else {
            let handle = fd
            let reader = DispatchSource.makeReadSource(fileDescriptor:fd,queue:.main)
            reader.setCancelHandler { close(handle) }
            reader.setEventHandler { [weak self] in self?.receive() }
            source = reader
            reader.resume()
        }
    }

    func shutdown() {
        if closed { return }
        closed = true
        source?.cancel()
        if !stream { _ = tcsetattr(fd,TCSANOW,&original) }
    }

    private func receive() {
        let n = read(fd,&buffer,512)
        if n < 0 && (errno == EAGAIN || errno == EINTR) { return }
        if n <= 0 {
            wire.shutdown()
            fail("USB serial port disconnected")
        }
        consume(buffer.prefix(n))
    }

    private func consume(_ data: ArraySlice<UInt8>) {
        for b in data {
            if b == 10 {
                if !invalid && line.count == 10 {
                    var packet = [UInt8]()
                    for i in stride(from:0,to:10,by:2) {
                        let token = String(decoding:line[i...i+1],as:UTF8.self)
                        guard let octet = UInt8(token,radix:16) else { break }
                        packet.append(octet)
                    }
                    wire.report(packet)
                }
                line.removeAll(keepingCapacity:true)
                invalid = false
                pendingCR = false
            } else if b == 13 {
                if pendingCR { invalid = true }
                pendingCR = true
            } else if !pendingCR && line.count < 10 && ((48...57).contains(b) || (65...70).contains(b) || (97...102).contains(b)) {
                line.append(b)
            } else { invalid = true }
        }
    }

    private func send(_ pulse: Pulse) {
        guard !closed else { return }
        let bytes = Array((Wire.hex(pulse.packet) + "\n").utf8)
        if write(stream ? STDOUT_FILENO : fd,bytes,bytes.count) != bytes.count { wire.outputFailed() }
    }
}
