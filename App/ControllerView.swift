import AppKit
import GameController
import SwiftUI

enum ControllerKind: String {
    case ps5 = "PS5 controller", ps4 = "PS4 controller", other = "Controller", keyboard = "Keyboard + mouse"

    static func detect(_ controller: GCController?) -> ControllerKind {
        guard let pad = controller?.extendedGamepad else { return .keyboard }
        if pad is GCDualSenseGamepad { return .ps5 }
        if pad is GCDualShockGamepad { return .ps4 }
        return .other
    }

    var symbol: String {
        switch self { case .keyboard: "keyboard"; default: "gamecontroller" }
    }
}

/// Apple's glyph names for the connected controller's buttons (from GameController's
/// `sfSymbolsName`). Kept for places that show button names as symbols.
struct ControllerGlyphs: Equatable {
    var cross = "xmark.circle", circle = "circle.circle", square = "square.circle", triangle = "triangle.circle"
    var l1 = "l1.rectangle.roundedbottom", r1 = "r1.rectangle.roundedbottom"
    var l2 = "l2.rectangle.roundedtop", r2 = "r2.rectangle.roundedtop"

    init() {}

    init(_ controller: GCController?) {
        guard let pad = controller?.extendedGamepad else { return }
        cross = pad.buttonA.sfSymbolsName ?? cross
        circle = pad.buttonB.sfSymbolsName ?? circle
        square = pad.buttonX.sfSymbolsName ?? square
        triangle = pad.buttonY.sfSymbolsName ?? triangle
        l1 = pad.leftShoulder.sfSymbolsName ?? l1
        r1 = pad.rightShoulder.sfSymbolsName ?? r1
        l2 = pad.leftTrigger.sfSymbolsName ?? l2
        r2 = pad.rightTrigger.sfSymbolsName ?? r2
    }
}

/// Live controller view using the DualSense / DualShock 4 line drawings from
/// dualshock-tools (MIT, see ControllerArt.swift). Pressed buttons fill with the accent
/// colour, L2/R2 fill from the bottom with trigger pressure, sticks move with their
/// position (and fill when clicked), and touchpad contacts appear as dots.
struct ControllerView: View {
    let state: ChiakiControllerState
    let kind: ControllerKind
    var glyphs = ControllerGlyphs()
    var accent: Color = .accentColor
    var width: CGFloat = 300

    private var height: CGFloat { width * ControllerArt.size.height / ControllerArt.size.width }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                kindIcon
                Text(kind.rawValue).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("L2 \(pct(state.l2_state))   R2 \(pct(state.r2_state))")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            Canvas { ctx, size in draw(in: &ctx, size: size) }
                .frame(width: width, height: height)
        }
        .frame(width: width)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Live controller input")
    }

    /// Kenney's PS5 / PS4 controller icon for the connected pad; a system symbol otherwise.
    @ViewBuilder private var kindIcon: some View {
        switch kind {
        case .ps5:
            KenneyIconShape(pathData: KenneyIcon.playstation5Controller).fill(.secondary).frame(width: 20, height: 20)
        case .ps4:
            KenneyIconShape(pathData: KenneyIcon.playstation4Controller).fill(.secondary).frame(width: 20, height: 20)
        default:
            Image(systemName: kind.symbol).foregroundStyle(.secondary)
        }
    }

    // MARK: Drawing

    private func draw(in ctx: inout GraphicsContext, size: CGSize) {
        let layers = kind == .ps4 ? ControllerArt.parsedDualShock4 : ControllerArt.parsedDualSense
        let s = size.width / ControllerArt.size.width
        ctx.scaleBy(x: s, y: s)

        let line = Color.secondary
        let idle = Color.primary.opacity(0.10)
        let stickTravel: CGFloat = 14   // in drawing units

        for layer in layers {
            let role = layer.role
            if role == "body" {
                ctx.fill(layer.path, with: .color(Color.primary.opacity(0.07)))
            } else if role == "outline" {
                ctx.fill(layer.path, with: .color(line))
            } else if role.hasPrefix("cap:") {
                let offset = stickOffset(String(role.dropFirst(4)), travel: stickTravel)
                ctx.fill(layer.path.offsetBy(dx: offset.width, dy: offset.height), with: .color(Color.primary.opacity(0.7)))
            } else if role.hasPrefix("fill:") {
                let name = String(role.dropFirst(5))
                switch name {
                case "L2", "R2":
                    let p = CGFloat(name == "L2" ? state.l2_state : state.r2_state) / 255
                    guard p > 0 else { continue }
                    let b = layer.bounds
                    ctx.drawLayer { l in
                        l.clip(to: Path(CGRect(x: b.minX, y: b.maxY - b.height * p, width: b.width, height: b.height * p)))
                        l.fill(layer.path, with: .color(accent))
                    }
                case "L3", "R3":
                    let offset = stickOffset(name, travel: stickTravel)
                    let pressed = on(name == "L3" ? CHIAKI_CONTROLLER_BUTTON_L3 : CHIAKI_CONTROLLER_BUTTON_R3)
                    ctx.fill(layer.path.offsetBy(dx: offset.width, dy: offset.height), with: .color(pressed ? accent : idle))
                case "Trackpad":
                    if on(CHIAKI_CONTROLLER_BUTTON_TOUCHPAD) {
                        ctx.fill(layer.path, with: .color(accent.opacity(0.55)))
                    }
                    for pt in touchPoints {
                        let c = CGPoint(x: layer.bounds.minX + pt.x * layer.bounds.width,
                                        y: layer.bounds.minY + pt.y * layer.bounds.height)
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18)), with: .color(accent))
                    }
                default:
                    if let button = Self.buttons[name], on(button) {
                        ctx.fill(layer.path, with: .color(accent))
                    }
                }
            }
        }
    }

    /// Drawing-layer names to chiaki button bits.
    private static let buttons: [String: ChiakiControllerButton] = [
        "Cross": CHIAKI_CONTROLLER_BUTTON_CROSS, "Circle": CHIAKI_CONTROLLER_BUTTON_MOON,
        "Square": CHIAKI_CONTROLLER_BUTTON_BOX, "Triangle": CHIAKI_CONTROLLER_BUTTON_PYRAMID,
        "Up": CHIAKI_CONTROLLER_BUTTON_DPAD_UP, "Down": CHIAKI_CONTROLLER_BUTTON_DPAD_DOWN,
        "Left": CHIAKI_CONTROLLER_BUTTON_DPAD_LEFT, "Right": CHIAKI_CONTROLLER_BUTTON_DPAD_RIGHT,
        "L1": CHIAKI_CONTROLLER_BUTTON_L1, "R1": CHIAKI_CONTROLLER_BUTTON_R1,
        "Options": CHIAKI_CONTROLLER_BUTTON_OPTIONS, "Create": CHIAKI_CONTROLLER_BUTTON_SHARE,
        "PS": CHIAKI_CONTROLLER_BUTTON_PS,
    ]

    private func stickOffset(_ name: String, travel: CGFloat) -> CGSize {
        let x = name == "L3" ? state.left_x : state.right_x
        let y = name == "L3" ? state.left_y : state.right_y
        return CGSize(width: CGFloat(x) / CGFloat(Int16.max) * travel,
                      height: CGFloat(y) / CGFloat(Int16.max) * travel)
    }

    private func on(_ b: ChiakiControllerButton) -> Bool { state.buttons & b.rawValue != 0 }

    /// Active touch contacts, normalised to 0...1 (touchpad is 1920 x 1080 units).
    private var touchPoints: [CGPoint] {
        var s = state
        return withUnsafeBytes(of: &s.touches) { raw in
            raw.bindMemory(to: ChiakiControllerTouch.self).compactMap { t in
                t.id < 0 ? nil : CGPoint(x: CGFloat(t.x) / 1920, y: CGFloat(t.y) / 1080)
            }
        }
    }

    private func pct(_ v: UInt8) -> String { "\(Int(Double(v) / 255 * 100))%" }
}
