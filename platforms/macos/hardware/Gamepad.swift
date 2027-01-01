import Foundation
import GameController
import CoreHaptics

// Each controller owns its own bank. Engine setup and haptic playback never
// run on GameController's input callback queue.
private final class Motors {
    private let queue = DispatchQueue(label:"be.hardware.haptics", qos:.userInitiated)
    private var engines = [(CHHapticEngine,Int)]()
    private var playing = [CHHapticPatternPlayer]()
    private var ticket: UInt64 = 0
    private let lock = NSLock()
    var failed: (() -> Void)?

    init(_ haptics: GCDeviceHaptics) {
        queue.async {
            let sides: [GCHapticsLocality] = [.leftHandle, .rightHandle]
            let split = sides.allSatisfy { haptics.supportedLocalities.contains($0) }
            for (index, location) in (split ? sides : [.default]).enumerated() {
                if let engine = haptics.createEngine(withLocality:location) {
                    engine.isAutoShutdownEnabled = true
                    self.engines.append((engine, split ? index : 2))
                }
            }
        }
    }

    private func current(_ number: UInt64) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return number == ticket
    }

    func submit(_ pulse: Pulse) {
        lock.lock()
        ticket &+= 1
        let number = ticket
        lock.unlock()
        let deadline = DispatchTime.now() + .milliseconds(pulse.milliseconds)
        queue.async {
            guard self.current(number) else { return }
            for player in self.playing { try? player.stop(atTime:CHHapticTimeImmediate) }
            self.playing.removeAll(keepingCapacity:true)
            if pulse.milliseconds == 0 { return }
            do {
                if self.engines.isEmpty { throw CocoaError(.featureUnsupported) }
                for (engine, side) in self.engines {
                    let level = side == 0 ? pulse.low : side == 1 ? pulse.high : max(pulse.low,pulse.high)
                    if level == 0 { continue }
                    try engine.start()
                    let now = DispatchTime.now().uptimeNanoseconds
                    guard self.current(number), now < deadline.uptimeNanoseconds else { return }
                    let event = CHHapticEvent(eventType:.hapticContinuous, parameters:[
                        .init(parameterID:.hapticIntensity, value:Float(level)/255),
                        .init(parameterID:.hapticSharpness, value:side == 0 ? 0.2 : 0.8)
                    ], relativeTime:0, duration:Double(deadline.uptimeNanoseconds-now)/1_000_000_000)
                    let pattern = try CHHapticPattern(events:[event],parameters:[])
                    let player = try engine.makePlayer(with:pattern)
                    try player.start(atTime:CHHapticTimeImmediate)
                    self.playing.append(player)
                }
            } catch {
                for player in self.playing { try? player.stop(atTime:CHHapticTimeImmediate) }
                self.playing.removeAll()
                DispatchQueue.main.async { self.failed?() }
            }
        }
    }
}

final class ApplePad {
    private let wire: Wire
    private var selected: GCController?
    private var motors: Motors?
    private var observers = [NSObjectProtocol]()

    init(_ wire: Wire) {
        self.wire = wire
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName:.GCControllerDidConnect,object:nil,queue:.main) { [weak self] _ in
            self?.select()
        })
        observers.append(center.addObserver(forName:.GCControllerDidDisconnect,object:nil,queue:.main) { [weak self] note in
            guard let self, let old = note.object as? GCController, old === self.selected else { return }
            old.extendedGamepad?.valueChangedHandler = nil
            self.wire.detach()
            self.motors = nil
            self.selected = nil
            self.select(excluding:old)
        })
        select()
    }

    private func select(excluding old: GCController? = nil) {
        guard selected == nil, let device = GCController.controllers().first(where:{
            $0 !== old && $0.extendedGamepad != nil
        }), let pad = device.extendedGamepad else { return }
        selected = device
        device.handlerQueue = .main
        if wire.feedback, let caps = device.haptics {
            let bank = Motors(caps)
            motors = bank
            bank.failed = { [weak self,weak bank] in
                if let bank, self?.motors === bank { self?.wire.outputFailed() }
            }
            wire.attach("pad",changesOnly:true,rumble:bank.submit)
        } else {
            wire.attach("pad",changesOnly:true)
        }
        pad.valueChangedHandler = { [weak self, weak device] profile, _ in
            guard let self, let device, self.selected === device else { return }
            self.sample(profile)
        }
        sample(pad)
    }

    private func sample(_ p: GCExtendedGamepad) {
        func axis(_ v: Float) -> Int8 { v.isFinite ? Int8((min(1,max(-1,v))*127).rounded()) : 0 }
        var buttons: UInt8 = 0
        if p.dpad.left.isPressed { buttons |= 1 }
        if p.dpad.right.isPressed { buttons |= 2 }
        if p.dpad.up.isPressed { buttons |= 4 }
        if p.dpad.down.isPressed { buttons |= 8 }
        if p.buttonX.isPressed || p.leftShoulder.isPressed { buttons |= 16 }
        if p.buttonY.isPressed || p.rightShoulder.isPressed { buttons |= 32 }
        if p.buttonA.isPressed { buttons |= 64 }
        wire.sample(buttons,axis(p.leftThumbstick.xAxis.value),axis(-p.leftThumbstick.yAxis.value))
    }
}
