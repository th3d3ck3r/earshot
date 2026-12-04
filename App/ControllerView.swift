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

/// Apple's own glyph names for the connected controller's buttons, read from
/// GameController (`sfSymbolsName`), so they match the hardware and follow the
/// player's button remapping. Falls back to the standard PlayStation-style names.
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

    /// The ".fill" variant when it exists (pressed state), else the plain symbol.
    static func resolve(_ name: String, filled: Bool) -> String {
        guard filled else { return name }
        let key = name + ".fill"
        if let cached = cache[key] { return cached }
        let result = NSImage(systemSymbolName: key, accessibilityDescription: nil) != nil ? key : name
        cache[key] = result
        return result
    }
    private static var cache: [String: String] = [:]
}

/// Live controller view. The outline is an original drawing; button glyphs are
/// Apple's system symbols. Pressed buttons light up in the accent colour, L2/R2
/// glyphs fill from the bottom with pressure, sticks show position (and light
/// up when clicked), and touchpad contacts appear as dots.
/// Laid out in a fixed 300 x 212 space: glyph row on top, body below.
struct ControllerView: View {
    let state: ChiakiControllerState
    let kind: ControllerKind
    var glyphs = ControllerGlyphs()
    var accent: Color = .accentColor

    private let bodyTop: CGFloat = 12
    private var ps4: Bool { kind == .ps4 }
    private func on(_ b: ChiakiControllerButton) -> Bool { state.buttons & b.rawValue != 0 }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                kindIcon
                Text(kind.rawValue).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("L2 \(pct(state.l2_state))   R2 \(pct(state.r2_state))")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            ZStack(alignment: .topLeading) {
                // Top row: L2 L1 ... R1 R2
                trigger(glyphs.l2, value: state.l2_state).position(x: 59, y: 17)
                shoulder(glyphs.l1, pressed: on(CHIAKI_CONTROLLER_BUTTON_L1)).position(x: 95, y: 17)
                shoulder(glyphs.r1, pressed: on(CHIAKI_CONTROLLER_BUTTON_R1)).position(x: 205, y: 17)
                trigger(glyphs.r2, value: state.r2_state).position(x: 241, y: 17)

                Group {
                    ControllerOutline(ps4: ps4)
                        .fill(Color.primary.opacity(0.07))
                        .overlay(ControllerOutline(ps4: ps4).stroke(Color.primary.opacity(0.28), lineWidth: 1.2))
                        .frame(width: 300, height: 200)
                        .position(x: 150, y: 100)
                    touchpad
                    if ps4 {
                        Capsule().fill(accent.opacity(0.85)).frame(width: 56, height: 3).position(x: 150, y: 36.5)
                    }
                    pill(on(CHIAKI_CONTROLLER_BUTTON_SHARE)).position(x: 96, y: 52)
                    pill(on(CHIAKI_CONTROLLER_BUTTON_OPTIONS)).position(x: 204, y: 52)
                    Circle().fill(fill(on(CHIAKI_CONTROLLER_BUTTON_PS)))
                        .overlay(Circle().stroke(stroke(on(CHIAKI_CONTROLLER_BUTTON_PS)), lineWidth: 1))
                        .frame(width: 14, height: 14).position(x: 150, y: 120)
                    dpad.position(x: 68, y: 88)
                    faceButtons.position(x: 232, y: 88)
                    stick(x: state.left_x, y: state.left_y, pressed: on(CHIAKI_CONTROLLER_BUTTON_L3)).position(x: 110, y: 128)
                    stick(x: state.right_x, y: state.right_y, pressed: on(CHIAKI_CONTROLLER_BUTTON_R3)).position(x: 190, y: 128)
                }
                .offset(y: bodyTop)
            }
            .frame(width: 300, height: 212)
            .animation(.easeOut(duration: 0.06), value: state.buttons)
        }
        .frame(width: 300)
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

    // MARK: Triggers and shoulders (system glyphs)

    /// Outline glyph with the filled glyph rising from the bottom as pressure increases.
    private func trigger(_ name: String, value: UInt8) -> some View {
        let p = CGFloat(value) / 255
        return ZStack {
            Image(systemName: name).foregroundStyle(.secondary)
            Image(systemName: ControllerGlyphs.resolve(name, filled: true))
                .foregroundStyle(accent)
                .mask(alignment: .bottom) { Rectangle().frame(height: 30 * p) }
        }
        .font(.system(size: 24, weight: .medium))
        .frame(width: 30, height: 30)
    }

    private func shoulder(_ name: String, pressed: Bool) -> some View {
        Image(systemName: ControllerGlyphs.resolve(name, filled: pressed))
            .font(.system(size: 24, weight: .medium))
            .foregroundStyle(pressed ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
            .frame(width: 30, height: 30)
    }

    // MARK: Centre

    private var touchpad: some View {
        let w: CGFloat = ps4 ? 72 : 86, h: CGFloat = ps4 ? 44 : 50
        let pressed = on(CHIAKI_CONTROLLER_BUTTON_TOUCHPAD)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 9).fill(pressed ? accent.opacity(0.45) : Color.primary.opacity(0.06))
            RoundedRectangle(cornerRadius: 9).stroke(stroke(pressed), lineWidth: 1)
            ForEach(Array(touchPoints.enumerated()), id: \.offset) { _, pt in
                Circle().fill(accent).frame(width: 8, height: 8)
                    .position(x: pt.x * w, y: pt.y * h)
            }
        }
        .frame(width: w, height: h)
        .position(x: 150, y: ps4 ? 62 : 60)
    }

    /// Active touch contacts, normalised to 0...1 (touchpad is 1920 x 1080 units).
    private var touchPoints: [CGPoint] {
        var s = state
        return withUnsafeBytes(of: &s.touches) { raw in
            raw.bindMemory(to: ChiakiControllerTouch.self).compactMap { t in
                t.id < 0 ? nil : CGPoint(x: CGFloat(t.x) / 1920, y: CGFloat(t.y) / 1080)
            }
        }
    }

    private func pill(_ pressed: Bool) -> some View {
        Capsule().fill(fill(pressed)).overlay(Capsule().stroke(stroke(pressed), lineWidth: 1)).frame(width: 7, height: 15)
    }

    // MARK: D-pad (system glyph: "dpad", or "dpad.<direction>.fill" when pressed)

    private var dpad: some View {
        let dir: String? =
            on(CHIAKI_CONTROLLER_BUTTON_DPAD_UP) ? "up" :
            on(CHIAKI_CONTROLLER_BUTTON_DPAD_DOWN) ? "down" :
            on(CHIAKI_CONTROLLER_BUTTON_DPAD_LEFT) ? "left" :
            on(CHIAKI_CONTROLLER_BUTTON_DPAD_RIGHT) ? "right" : nil
        return Image(systemName: dir.map { "dpad.\($0).fill" } ?? "dpad")
            .symbolRenderingMode(.hierarchical)
            .font(.system(size: 40, weight: .regular))
            .foregroundStyle(dir == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(accent))
            .frame(width: 50, height: 50)
    }

    // MARK: Face buttons (system glyphs)

    private var faceButtons: some View {
        ZStack {
            face(glyphs.triangle, pressed: on(CHIAKI_CONTROLLER_BUTTON_PYRAMID)).offset(y: -20)
            face(glyphs.cross, pressed: on(CHIAKI_CONTROLLER_BUTTON_CROSS)).offset(y: 20)
            face(glyphs.square, pressed: on(CHIAKI_CONTROLLER_BUTTON_BOX)).offset(x: -20)
            face(glyphs.circle, pressed: on(CHIAKI_CONTROLLER_BUTTON_MOON)).offset(x: 20)
        }
    }

    private func face(_ name: String, pressed: Bool) -> some View {
        Image(systemName: ControllerGlyphs.resolve(name, filled: pressed))
            .font(.system(size: 22, weight: .regular))
            .foregroundStyle(pressed ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
            .shadow(color: pressed ? accent.opacity(0.6) : .clear, radius: 5)
            .frame(width: 24, height: 24)
    }

    // MARK: Sticks

    private func stick(x: Int16, y: Int16, pressed: Bool) -> some View {
        let dx = CGFloat(x) / CGFloat(Int16.max) * 10
        let dy = CGFloat(y) / CGFloat(Int16.max) * 10
        let moved = abs(dx) > 0.5 || abs(dy) > 0.5
        return ZStack {
            Circle().fill(Color.primary.opacity(0.05))
            Circle().stroke(Color.primary.opacity(0.28), lineWidth: 1)
            Path { p in
                p.move(to: CGPoint(x: 18, y: 6)); p.addLine(to: CGPoint(x: 18, y: 30))
                p.move(to: CGPoint(x: 6, y: 18)); p.addLine(to: CGPoint(x: 30, y: 18))
            }
            .stroke(Color.primary.opacity(0.12), lineWidth: 1)
            Circle()
                .fill(pressed ? accent : Color.primary.opacity(moved ? 0.32 : 0.2))
                .overlay(Circle().stroke(moved ? accent : Color.primary.opacity(0.3), lineWidth: moved ? 1.5 : 1))
                .frame(width: 20, height: 20)
                .offset(x: dx, y: dy)
        }
        .frame(width: 36, height: 36)
    }

    // MARK: Style

    private func fill(_ pressed: Bool) -> Color { pressed ? accent : Color.primary.opacity(0.1) }
    private func stroke(_ pressed: Bool) -> Color { pressed ? accent : Color.primary.opacity(0.25) }
    private func pct(_ v: UInt8) -> String { "\(Int(Double(v) / 255 * 100))%" }
}

// MARK: Outline (original design, 300 x 200 space)

/// Body outline: a wide, nearly flat top with two flared grips. The PS4 variant
/// has slimmer, more angular grips.
struct ControllerOutline: Shape {
    var ps4: Bool
    func path(in r: CGRect) -> Path {
        let sx = r.width / 300, sy = r.height / 200
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * sx, y: r.minY + y * sy) }
        var path = Path()
        if ps4 {
            path.move(to: p(72, 30))
            path.addCurve(to: p(228, 30), control1: p(100, 27), control2: p(200, 27))
            path.addCurve(to: p(284, 132), control1: p(258, 38), control2: p(276, 84))
            path.addCurve(to: p(256, 188), control1: p(290, 166), control2: p(278, 190))
            path.addCurve(to: p(212, 152), control1: p(238, 186), control2: p(226, 168))
            path.addLine(to: p(88, 152))
            path.addCurve(to: p(44, 188), control1: p(74, 168), control2: p(62, 186))
            path.addCurve(to: p(16, 132), control1: p(22, 190), control2: p(10, 166))
            path.addCurve(to: p(72, 30), control1: p(24, 84), control2: p(42, 38))
        } else {
            path.move(to: p(70, 30))
            path.addCurve(to: p(230, 30), control1: p(100, 26), control2: p(200, 26))
            path.addCurve(to: p(290, 130), control1: p(262, 40), control2: p(282, 80))
            path.addCurve(to: p(262, 194), control1: p(296, 168), control2: p(282, 192))
            path.addCurve(to: p(222, 162), control1: p(244, 196), control2: p(232, 182))
            path.addCurve(to: p(190, 142), control1: p(214, 148), control2: p(204, 142))
            path.addLine(to: p(110, 142))
            path.addCurve(to: p(78, 162), control1: p(96, 142), control2: p(86, 148))
            path.addCurve(to: p(38, 194), control1: p(68, 182), control2: p(56, 196))
            path.addCurve(to: p(10, 130), control1: p(18, 192), control2: p(4, 168))
            path.addCurve(to: p(70, 30), control1: p(18, 80), control2: p(38, 40))
        }
        path.closeSubpath()
        return path
    }
}
