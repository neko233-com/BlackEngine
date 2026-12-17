import UIKit
import GameController

// Single-player input. Poll only on the draw actor; no handler ownership
// conflicts with other scenes and no cross-queue writes to the Wang session.
@MainActor
final class AppleGamepad: NSObject {
    private weak var view: PlayerView?
    private var controller: GCController?
    private var state = PadState(bindings: beGamepadMap)

    init(view: PlayerView) {
        self.view = view
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(disconnected(_:)),
                                               name: .GCControllerDidDisconnect, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(lostFocus(_:)),
                                               name: UIWindow.didResignKeyNotification, object: nil)
    }

    func reset() {
        state.clear()
        controller = nil
    }

    @objc private func disconnected(_ note: Notification) {
        if let lost = note.object as? GCController, controller === lost { reset() }
    }

    @objc private func lostFocus(_ note: Notification) {
        if let window = note.object as? UIWindow, window === view?.window {
            reset()
            view?.resetInput()
        }
    }

    private func sample() {
        let devices = GCController.controllers()
        if let current = controller,
           !devices.contains(where: { $0 === current }) || current.extendedGamepad == nil {
            reset()
        }
        if controller == nil { controller = devices.first { $0.extendedGamepad != nil } }
        guard let pad = controller?.extendedGamepad else { reset(); return }
        state.sample(x: pad.leftThumbstick.xAxis.value, y: pad.leftThumbstick.yAxis.value,
                     left: pad.dpad.left.isPressed, right: pad.dpad.right.isPressed,
                     up: pad.dpad.up.isPressed, down: pad.dpad.down.isPressed,
                     west: pad.buttonX.isPressed, north: pad.buttonY.isPressed, south: pad.buttonA.isPressed,
                     east: pad.buttonB.isPressed,
                     lb: pad.leftShoulder.isPressed, rb: pad.rightShoulder.isPressed,
                     lt: pad.leftTrigger.value, rt: pad.rightTrigger.value,
                     ls: pad.leftThumbstickButton?.isPressed == true, rs: pad.rightThumbstickButton?.isPressed == true,
                     aimX: pad.rightThumbstick.xAxis.value, aimY: pad.rightThumbstick.yAxis.value,
                     menu: pad.buttonMenu.isPressed, options: pad.buttonOptions?.isPressed == true)
    }

    func batch(ticks: Int32, sprites: Bool) -> InputBatch {
        guard let view, let window = view.window, window.isKeyWindow,
              window.windowScene?.activationState == .foregroundActive else {
            reset()
            self.view?.resetInput()
            return InputBatch(ticks: ticks, first: 0, held: 0)
        }
        sample() // Even when no fixed step is due, remember sampled edges.
        return state.batch(ticks: ticks, sprites: sprites, touch: view.input(ticks: ticks))
    }
}
