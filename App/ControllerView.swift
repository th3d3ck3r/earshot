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
}

/// An original, simplified controller drawing that mirrors live input:
/// pressed buttons light up in the accent colour, triggers fill with pressure
/// and show a percentage, sticks show position (and light up when clicked),
/// and touchpad contacts appear as dots. Laid out in a fixed 300 x 200 space.
struct ControllerView: View {
    let state: ChiakiControllerState
    let kind: ControllerKind
    var accent: Color = .accentColor

    private var ps4: Bool { kind == .ps4 }
    private func on(_ b: ChiakiControllerButton) -> Bool { state.buttons & b.rawValue != 0 }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(kind.rawValue).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("L2 \(pct(state.l2_state))   R2 \(pct(state.r2_state))")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            ZStack(alignment: .topLeading) {
                // Triggers and shoulders sit behind the body's top edge.
                trigger(state.l2_state, x: 52)
                trigger(state.r2_state, x: 188)
                shoulder(on(CHIAKI_CONTROLLER_BUTTON_L1), x: 58)
                shoulder(on(CHIAKI_CONTROLLER_BUTTON_R1), x: 186)

                ControllerOutline(ps4: ps4)
                    .fill(Color.primary.opacity(0.07))
                    .overlay(ControllerOutline(ps4: ps4).stroke(Color.primary.opacity(0.28), lineWidth: 1.2))

                touchpad
                if ps4 {
                    Capsule().fill(accent.opacity(0.85)).frame(width: 56, height: 3).position(x: 150, y: 35)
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
            .frame(width: 300, height: 200)
            .animation(.easeOut(duration: 0.06), value: state.buttons)
        }
        .frame(width: 300)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Live controller input")
    }

    // MARK: Triggers and shoulders

    private func trigger(_ value: UInt8, x: CGFloat) -> some View {
        let p = CGFloat(value) / 255
        let shape = UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 3, bottomTrailingRadius: 3, topTrailingRadius: 10)
        return ZStack(alignment: .bottom) {
            shape.fill(Color.primary.opacity(0.08))
            accent.opacity(0.85).frame(height: 22 * p)
            Text(value == 0 ? "" : "\(Int(p * 100))")
                .font(.system(size: 9, weight: .semibold)).monospacedDigit()
                .foregroundStyle(p > 0.5 ? Color.white : Color.secondary)
                .frame(maxHeight: .infinity)
        }
        .clipShape(shape)
        .overlay(shape.stroke(Color.primary.opacity(0.25), lineWidth: 1))
        .frame(width: 60, height: 22)
        .offset(x: x, y: 0)
    }

    private func shoulder(_ pressed: Bool, x: CGFloat) -> some View {
        Capsule().fill(fill(pressed)).overlay(Capsule().stroke(stroke(pressed), lineWidth: 1))
            .frame(width: 56, height: 7).offset(x: x, y: 24)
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

    // MARK: D-pad

    private var dpad: some View {
        ZStack {
            arm(on(CHIAKI_CONTROLLER_BUTTON_DPAD_UP), angle: 0)
            arm(on(CHIAKI_CONTROLLER_BUTTON_DPAD_RIGHT), angle: 90)
            arm(on(CHIAKI_CONTROLLER_BUTTON_DPAD_DOWN), angle: 180)
            arm(on(CHIAKI_CONTROLLER_BUTTON_DPAD_LEFT), angle: 270)
        }
        .frame(width: 50, height: 50)
    }

    /// One D-pad arm, drawn pointing up and rotated into place.
    private func arm(_ pressed: Bool, angle: Double) -> some View {
        ZStack {
            DpadArm().fill(fill(pressed))
            DpadArm().stroke(stroke(pressed), lineWidth: 1)
            Chevron().stroke(pressed ? Color.white : Color.secondary, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                .frame(width: 6, height: 4).offset(y: -15)
        }
        .frame(width: 50, height: 50)
        .rotationEffect(.degrees(angle))
    }

    // MARK: Face buttons

    private var faceButtons: some View {
        ZStack {
            face(on(CHIAKI_CONTROLLER_BUTTON_PYRAMID)) { Triangle().stroke(style: .init(lineWidth: 1.5, lineJoin: .round)).frame(width: 10, height: 9).offset(y: -0.5) }
                .offset(y: -20)
            face(on(CHIAKI_CONTROLLER_BUTTON_CROSS)) { XMark().stroke(style: .init(lineWidth: 1.5, lineCap: .round)).frame(width: 8, height: 8) }
                .offset(y: 20)
            face(on(CHIAKI_CONTROLLER_BUTTON_BOX)) { Rectangle().stroke(lineWidth: 1.5).frame(width: 8, height: 8) }
                .offset(x: -20)
            face(on(CHIAKI_CONTROLLER_BUTTON_MOON)) { Circle().stroke(lineWidth: 1.5).frame(width: 9, height: 9) }
                .offset(x: 20)
        }
    }

    private func face<S: View>(_ pressed: Bool, @ViewBuilder symbol: () -> S) -> some View {
        ZStack {
            Circle().fill(fill(pressed))
            Circle().stroke(stroke(pressed), lineWidth: 1)
            symbol().foregroundStyle(pressed ? Color.white : Color.secondary)
        }
        .frame(width: 22, height: 22)
        .shadow(color: pressed ? accent.opacity(0.6) : .clear, radius: 5)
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

// MARK: Shapes (original designs, 300 x 200 space)

/// Body outline: a wide top with two flared grips. The PS4 variant has slimmer,
/// more angular grips.
struct ControllerOutline: Shape {
    var ps4: Bool
    func path(in r: CGRect) -> Path {
        let sx = r.width / 300, sy = r.height / 200
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * sx, y: r.minY + y * sy) }
        var path = Path()
        if ps4 {
            path.move(to: p(72, 30))
            path.addCurve(to: p(228, 30), control1: p(100, 24), control2: p(200, 24))
            path.addCurve(to: p(284, 132), control1: p(258, 38), control2: p(276, 84))
            path.addCurve(to: p(256, 188), control1: p(290, 166), control2: p(278, 190))
            path.addCurve(to: p(212, 152), control1: p(238, 186), control2: p(226, 168))
            path.addLine(to: p(88, 152))
            path.addCurve(to: p(44, 188), control1: p(74, 168), control2: p(62, 186))
            path.addCurve(to: p(16, 132), control1: p(22, 190), control2: p(10, 166))
            path.addCurve(to: p(72, 30), control1: p(24, 84), control2: p(42, 38))
        } else {
            path.move(to: p(70, 30))
            path.addCurve(to: p(230, 30), control1: p(100, 22), control2: p(200, 22))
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

/// One D-pad arm in a 50 x 50 box, pointing up from the centre.
struct DpadArm: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let cx = r.midX, w: CGFloat = 15, top = r.minY + 2, inner = r.midY - 4
        p.move(to: CGPoint(x: cx - w / 2, y: inner))
        p.addLine(to: CGPoint(x: cx - w / 2, y: top + 3))
        p.addQuadCurve(to: CGPoint(x: cx - w / 2 + 3, y: top), control: CGPoint(x: cx - w / 2, y: top))
        p.addLine(to: CGPoint(x: cx + w / 2 - 3, y: top))
        p.addQuadCurve(to: CGPoint(x: cx + w / 2, y: top + 3), control: CGPoint(x: cx + w / 2, y: top))
        p.addLine(to: CGPoint(x: cx + w / 2, y: inner))
        p.addLine(to: CGPoint(x: cx, y: inner + 5))
        p.closeSubpath()
        return p
    }
}

struct Chevron: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in p.move(to: CGPoint(x: r.minX, y: r.maxY)); p.addLine(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)) }
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath() }
    }
}

struct XMark: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in p.move(to: r.origin); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)) }
    }
}
