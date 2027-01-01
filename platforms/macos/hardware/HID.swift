import Foundation
import IOKit.hid

// Explicit VID/PID and usage filters. Never open all input devices or seize
// system controls. Generic joystick mode has no vendor output capability.
final class HIDDevice {
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    private let wire: Wire
    private let raw: Bool
    private var selected: IOHIDDevice?
    private var x: Int8 = 0, y: Int8 = 0
    private var buttons: UInt8 = 0, hat: UInt8 = 0
    private let writes = DispatchQueue(label:"be.hardware.hid-output",qos:.userInitiated)
    private var busy = false
    private var pending = PendingPulse()
    private var dpad: UInt8 = 0

    init(_ wire: Wire, vendor: Int, product: Int, raw: Bool) {
        self.wire = wire
        self.raw = raw
        let filter: [String:Any] = [kIOHIDVendorIDKey:vendor, kIOHIDProductIDKey:product]
        let context = Unmanaged.passUnretained(self).toOpaque()
        if raw {
            var match = filter
            match[kIOHIDTransportKey] = "USB"
            match[kIOHIDPrimaryUsagePageKey] = 0xff00
            IOHIDManagerSetDeviceMatching(manager,match as CFDictionary)
            IOHIDManagerRegisterInputReportCallback(manager, { ctx, status, sender, _, id, report, size in
                guard let ctx, let sender, status == kIOReturnSuccess, id == 0, size == 5 else { return }
                let host = Unmanaged<HIDDevice>.fromOpaque(ctx).takeUnretainedValue()
                guard let current = host.selected, Unmanaged.passUnretained(current).toOpaque() == sender else { return }
                host.wire.report(Array(UnsafeBufferPointer(start:report,count:size)))
            },context)
        } else {
            let matches = [4,5,8].map { usage -> [String:Any] in
                var spec = filter
                spec[kIOHIDDeviceUsagePageKey] = 1
                spec[kIOHIDDeviceUsageKey] = usage
                return spec
            }
            IOHIDManagerSetDeviceMatchingMultiple(manager,matches as CFArray)
            IOHIDManagerRegisterInputValueCallback(manager, { ctx,status,_,value in
                guard let ctx, status == kIOReturnSuccess else { return }
                Unmanaged<HIDDevice>.fromOpaque(ctx).takeUnretainedValue().sample(value)
            },context)
        }
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx,status,_,dev in
            guard let ctx, status == kIOReturnSuccess else { return }
            Unmanaged<HIDDevice>.fromOpaque(ctx).takeUnretainedValue().attach(dev)
        },context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx,_,_,dev in
            guard let ctx else { return }
            let host = Unmanaged<HIDDevice>.fromOpaque(ctx).takeUnretainedValue()
            if dev === host.selected {
                host.selected = nil
                host.wire.detach()
            }
        },context)
        IOHIDManagerSetDispatchQueue(manager,.main)
        guard IOHIDManagerOpen(manager,0) == kIOReturnSuccess else { fail("HID access unavailable") }
        IOHIDManagerActivate(manager)
    }

    private func attach(_ dev: IOHIDDevice) {
        guard selected == nil else { return }
        selected = dev
        x = 0; y = 0; buttons = 0; hat = 0
        busy = false; pending = PendingPulse(); dpad = 0
        if raw {
            let length = (IOHIDDeviceGetProperty(dev,kIOHIDMaxOutputReportSizeKey as CFString) as? NSNumber)?.intValue
            wire.attach("usb", rumble:length == 4 ? { [weak self] in self?.write($0) } : nil)
        } else {
            wire.attach("hid",changesOnly:true)
        }
    }

    private func sample(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        guard let current = selected, IOHIDElementGetDevice(element) === current,
              (1...4).contains(IOHIDValueGetLength(value)) else { return }
        let page = IOHIDElementGetUsagePage(element), usage = IOHIDElementGetUsage(element)
        let n = IOHIDValueGetIntegerValue(value)
        if page == 9 {
            let flag: UInt8
            switch usage {
            case 1: flag = 64
            case 3: flag = 16
            case 4: flag = 32
            default: return
            }
            if n != 0 { buttons |= flag } else { buttons &= ~flag }
        } else if page == 1 {
            let lo = IOHIDElementGetLogicalMin(element)
            let hi = IOHIDElementGetLogicalMax(element)
            if (0x90...0x93).contains(usage) {
                let bit: UInt8 = [4,8,2,1][Int(usage - 0x90)]
                if n == 0 { dpad &= ~bit } else { dpad |= bit }
            } else if usage == 0x39 {
                let direction = n-lo
                if hi-lo == 3 {
                    hat = (0..<4).contains(direction) ? [4,2,8,1][direction] : 0
                } else {
                    hat = (0..<8).contains(direction) ? [4,6,2,10,8,9,1,5][direction] : 0
                }
            } else {
                guard hi > lo, n >= lo, n <= hi else { return }
                let axis = Int8(((n-lo)*254 + (hi-lo)/2)/(hi-lo) - 127)
                if usage == 0x30 { x = axis }
                else if usage == 0x31 { y = axis }
                else { return }
            }
        } else { return }
        wire.sample(buttons | hat | dpad,x,y)
    }

    private func write(_ pulse: Pulse) {
        guard let dev = selected else { return }
        if busy { pending.replace(pulse); return }
        busy = true
        let packet = pulse.packet
        writes.async {
            let result = IOHIDDeviceSetReport(dev,kIOHIDReportTypeOutput,0,packet,packet.count)
            DispatchQueue.main.async {
                guard dev === self.selected else { return }
                self.busy = false
                if result != kIOReturnSuccess {
                    self.pending = PendingPulse()
                    self.wire.outputFailed()
                    return
                }
                if let next = self.pending.take() { self.write(next) }
            }
        }
    }
}
