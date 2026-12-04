import GameController
import simd

/// Turns controllers, keyboard and mouse into a ChiakiControllerState and sends
/// it on every change.
final class InputManager {
    var onStateChange: ((ChiakiControllerState) -> Void)?
    var mapping = InputMapping.default
    private(set) var activeControllerName: String?
    private(set) var batteryLevel: Float?

    private var padState = ChiakiControllerState()
    private var keysDown = Set<GCKeyCode>()
    private var mouseStick = SIMD2<Float>(0, 0)
    private var mouseButtons = (left: false, right: false, middle: false)
    private var decayTimer: Timer?

    func start() {
        GCController.shouldMonitorBackgroundEvents = true
        NotificationCenter.default.addObserver(forName: .GCControllerDidBecomeCurrent, object: nil, queue: .main) { [weak self] n in
            if let c = n.object as? GCController { self?.attach(c) }
        }
        NotificationCenter.default.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { [weak self] n in
            if let k = n.object as? GCKeyboard { self?.attach(k) }
        }
        NotificationCenter.default.addObserver(forName: .GCMouseDidConnect, object: nil, queue: .main) { [weak self] n in
            if let m = n.object as? GCMouse { self?.attach(m) }
        }
        if let c = GCController.current { attach(c) }
        if let k = GCKeyboard.coalesced { attach(k) }
        if let m = GCMouse.current { attach(m) }

        // Mouse movement is relative: let the virtual stick return to centre.
        decayTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 250, repeats: true) { [weak self] _ in
            guard let self, self.mouseStick != .zero else { return }
            self.mouseStick *= self.mapping.mouseDecay
            if simd_length(self.mouseStick) < 0.01 { self.mouseStick = .zero }
            self.emit()
        }
    }

    // MARK: Gamepads

    private func attach(_ controller: GCController) {
        activeControllerName = controller.vendorName
        batteryLevel = controller.battery?.batteryLevel
        controller.extendedGamepad?.valueChangedHandler = { [weak self] pad, _ in
            self?.update(from: pad)
        }
    }

    private func update(from pad: GCExtendedGamepad) {
        var s = ChiakiControllerState()
        func set(_ pressed: Bool, _ b: ChiakiControllerButton) { if pressed { s.buttons |= b.rawValue } }
        set(pad.buttonA.isPressed, CHIAKI_CONTROLLER_BUTTON_CROSS)
        set(pad.buttonB.isPressed, CHIAKI_CONTROLLER_BUTTON_MOON)
        set(pad.buttonX.isPressed, CHIAKI_CONTROLLER_BUTTON_BOX)
        set(pad.buttonY.isPressed, CHIAKI_CONTROLLER_BUTTON_PYRAMID)
        set(pad.dpad.left.isPressed, CHIAKI_CONTROLLER_BUTTON_DPAD_LEFT)
        set(pad.dpad.right.isPressed, CHIAKI_CONTROLLER_BUTTON_DPAD_RIGHT)
        set(pad.dpad.up.isPressed, CHIAKI_CONTROLLER_BUTTON_DPAD_UP)
        set(pad.dpad.down.isPressed, CHIAKI_CONTROLLER_BUTTON_DPAD_DOWN)
        set(pad.leftShoulder.isPressed, CHIAKI_CONTROLLER_BUTTON_L1)
        set(pad.rightShoulder.isPressed, CHIAKI_CONTROLLER_BUTTON_R1)
        set(pad.leftThumbstickButton?.isPressed ?? false, CHIAKI_CONTROLLER_BUTTON_L3)
        set(pad.rightThumbstickButton?.isPressed ?? false, CHIAKI_CONTROLLER_BUTTON_R3)
        set(pad.buttonMenu.isPressed, CHIAKI_CONTROLLER_BUTTON_OPTIONS)
        set(pad.buttonOptions?.isPressed ?? false, CHIAKI_CONTROLLER_BUTTON_SHARE)
        set(pad.buttonHome?.isPressed ?? false, CHIAKI_CONTROLLER_BUTTON_PS)
        if let ds = pad as? GCDualSenseGamepad { set(ds.touchpadButton.isPressed, CHIAKI_CONTROLLER_BUTTON_TOUCHPAD) }
        s.l2_state = UInt8(pad.leftTrigger.value * 255)
        s.r2_state = UInt8(pad.rightTrigger.value * 255)
        s.left_x = axis(pad.leftThumbstick.xAxis.value)
        s.left_y = axis(-pad.leftThumbstick.yAxis.value)
        s.right_x = axis(pad.rightThumbstick.xAxis.value)
        s.right_y = axis(-pad.rightThumbstick.yAxis.value)
        padState = s
        emit()
    }

    // MARK: Keyboard and mouse

    private func attach(_ keyboard: GCKeyboard) {
        keyboard.keyboardInput?.keyChangedHandler = { [weak self] _, _, key, pressed in
            guard let self else { return }
            if pressed { self.keysDown.insert(key) } else { self.keysDown.remove(key) }
            self.emit()
        }
    }

    private func attach(_ mouse: GCMouse) {
        mouse.mouseInput?.mouseMovedHandler = { [weak self] _, dx, dy in
            guard let self else { return }
            let gain = self.mapping.mouseSensitivity * 0.02
            self.mouseStick += SIMD2(dx * gain, -dy * gain)
            self.mouseStick = simd_clamp(self.mouseStick, SIMD2(repeating: -1), SIMD2(repeating: 1))
            self.emit()
        }
        mouse.mouseInput?.leftButton.pressedChangedHandler = { [weak self] _, _, p in self?.mouseButtons.left = p; self?.emit() }
        mouse.mouseInput?.rightButton?.pressedChangedHandler = { [weak self] _, _, p in self?.mouseButtons.right = p; self?.emit() }
        // Middle click (or scroll-wheel press) = right stick click, R3.
        mouse.mouseInput?.middleButton?.pressedChangedHandler = { [weak self] _, _, p in self?.mouseButtons.middle = p; self?.emit() }
    }

    // MARK: Merge and send

    private func emit() {
        var s = padState
        for (key, button) in mapping.keyToButton where keysDown.contains(key) { s.buttons |= button.rawValue }
        // WASD -> left stick
        let x = (keysDown.contains(mapping.right) ? 1 : 0) - (keysDown.contains(mapping.left) ? 1 : 0)
        let y = (keysDown.contains(mapping.down) ? 1 : 0) - (keysDown.contains(mapping.up) ? 1 : 0)
        if x != 0 { s.left_x = axis(Float(x)) }
        if y != 0 { s.left_y = axis(Float(y)) }
        if mouseStick != .zero {
            s.right_x = axis(mapping.curve.apply(mouseStick.x))
            s.right_y = axis(mapping.curve.apply(-mouseStick.y))
        }
        if mouseButtons.left { s.r2_state = 255 }
        if mouseButtons.right { s.l2_state = 255 }
        if mouseButtons.middle { s.buttons |= mapping.middleMouse.rawValue }
        onStateChange?(s)
    }

    private func axis(_ v: Float) -> Int16 {
        let dz = mapping.deadzone
        let m = abs(v) < dz ? 0 : (v - (v > 0 ? dz : -dz)) / (1 - dz)
        return Int16(max(-1, min(1, m)) * Float(Int16.max))
    }
}

enum ResponseCurve: String, CaseIterable, Codable {
    case linear = "Linear", smooth = "Smooth", aggressive = "Aggressive"
    func apply(_ v: Float) -> Float {
        switch self {
        case .linear: v
        case .smooth: v * abs(v)
        case .aggressive: v < 0 ? -sqrt(-v) : sqrt(v)
        }
    }
}

struct InputMapping {
    var deadzone: Float = 0.06
    var mouseSensitivity: Float = 1.4
    var mouseDecay: Float = 0.85
    var curve: ResponseCurve = .smooth
    var up: GCKeyCode = .keyW, down: GCKeyCode = .keyS, left: GCKeyCode = .keyA, right: GCKeyCode = .keyD
    var middleMouse: ChiakiControllerButton = CHIAKI_CONTROLLER_BUTTON_R3
    var keyToButton: [GCKeyCode: ChiakiControllerButton] = [
        .leftShift: CHIAKI_CONTROLLER_BUTTON_L3,   // left stick click (sprint in most games)
        .keyV: CHIAKI_CONTROLLER_BUTTON_R3,        // right stick click, also on middle mouse
        .spacebar: CHIAKI_CONTROLLER_BUTTON_CROSS,
        .keyC: CHIAKI_CONTROLLER_BUTTON_MOON,
        .keyR: CHIAKI_CONTROLLER_BUTTON_BOX,
        .keyE: CHIAKI_CONTROLLER_BUTTON_PYRAMID,
        .keyQ: CHIAKI_CONTROLLER_BUTTON_L1,
        .keyF: CHIAKI_CONTROLLER_BUTTON_R1,
        .escape: CHIAKI_CONTROLLER_BUTTON_OPTIONS,
        .tab: CHIAKI_CONTROLLER_BUTTON_TOUCHPAD,
    ]
    static let `default` = InputMapping()
}
