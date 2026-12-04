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

/// A simplified, original controller drawing that lights up with live input:
/// buttons glow when pressed, sticks show their position, L2/R2 fill with pressure.
/// The PS5 variant has a wider touchpad and rounder grips; the PS4 variant has a
/// light-bar strip and a narrower touchpad.
struct ControllerView: View {
    let state: ChiakiControllerState
    let kind: ControllerKind
    var accent: Color = .accentColor

    private func on(_ b: ChiakiControllerButton) -> Bool { state.buttons & b.rawValue != 0 }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(kind.rawValue).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("L2 \(pct(state.l2_state))  R2 \(pct(state.r2_state))")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            ZStack {
                triggersRow.offset(y: -78)
                shouldersRow.offset(y: -60)
                bodyShape(kind)
                // Touchpad / light bar
                RoundedRectangle(cornerRadius: kind == .ps5 ? 8 : 6)
                    .fill(on(CHIAKI_CONTROLLER_BUTTON_TOUCHPAD) ? accent.opacity(0.6) : Color.secondary.opacity(0.15))
                    .frame(width: kind == .ps5 ? 96 : 80, height: 40)
                    .offset(y: -26)
                if kind == .ps4 {
                    Capsule().fill(accent.opacity(0.7)).frame(width: 60, height: 3).offset(y: -50)
                }
                pill(on(CHIAKI_CONTROLLER_BUTTON_SHARE)).offset(x: -62, y: -36)
                pill(on(CHIAKI_CONTROLLER_BUTTON_OPTIONS)).offset(x: 62, y: -36)
                Circle().fill(fill(on(CHIAKI_CONTROLLER_BUTTON_PS))).frame(width: 12, height: 12).offset(y: 16)
                dpad.offset(x: -78, y: -14)
                faceButtons.offset(x: 78, y: -14)
                stick(x: state.left_x, y: state.left_y, pressed: on(CHIAKI_CONTROLLER_BUTTON_L3)).offset(x: -40, y: 28)
                stick(x: state.right_x, y: state.right_y, pressed: on(CHIAKI_CONTROLLER_BUTTON_R3)).offset(x: 40, y: 28)
            }
            .frame(width: 260, height: 190)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Live controller input")
    }

    // MARK: Parts

    @ViewBuilder private func bodyShape(_ kind: ControllerKind) -> some View {
        let shape = ControllerBodyShape(gripRound: kind == .ps5 ? 1 : 0.7)
        shape.fill(Color.secondary.opacity(0.12))
            .overlay(shape.stroke(Color.secondary.opacity(0.5), lineWidth: 1.2))
            .frame(width: 250, height: 150)
            .offset(y: 10)
    }

    private var triggersRow: some View {
        HStack(spacing: 120) { trigger(state.l2_state); trigger(state.r2_state) }
    }

    private func trigger(_ value: UInt8) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 4).fill(Color.secondary.opacity(0.15))
            RoundedRectangle(cornerRadius: 4).fill(accent)
                .frame(height: 22 * CGFloat(value) / 255)
        }
        .frame(width: 44, height: 22)
    }

    private var shouldersRow: some View {
        HStack(spacing: 120) {
            Capsule().fill(fill(on(CHIAKI_CONTROLLER_BUTTON_L1))).frame(width: 44, height: 8)
            Capsule().fill(fill(on(CHIAKI_CONTROLLER_BUTTON_R1))).frame(width: 44, height: 8)
        }
    }

    private var dpad: some View {
        ZStack {
            arm(on(CHIAKI_CONTROLLER_BUTTON_DPAD_UP)).offset(y: -12)
            arm(on(CHIAKI_CONTROLLER_BUTTON_DPAD_DOWN)).offset(y: 12)
            arm(on(CHIAKI_CONTROLLER_BUTTON_DPAD_LEFT)).rotationEffect(.degrees(90)).offset(x: -12)
            arm(on(CHIAKI_CONTROLLER_BUTTON_DPAD_RIGHT)).rotationEffect(.degrees(90)).offset(x: 12)
        }
    }

    private func arm(_ pressed: Bool) -> some View {
        RoundedRectangle(cornerRadius: 2).fill(fill(pressed)).frame(width: 11, height: 13)
    }

    private var faceButtons: some View {
        ZStack {
            face(on(CHIAKI_CONTROLLER_BUTTON_PYRAMID)) { Triangle().stroke(lineWidth: 1.4).frame(width: 8, height: 7) }.offset(y: -15)
            face(on(CHIAKI_CONTROLLER_BUTTON_CROSS)) { XMark().stroke(lineWidth: 1.4).frame(width: 7, height: 7) }.offset(y: 15)
            face(on(CHIAKI_CONTROLLER_BUTTON_BOX)) { Rectangle().stroke(lineWidth: 1.4).frame(width: 7, height: 7) }.offset(x: -15)
            face(on(CHIAKI_CONTROLLER_BUTTON_MOON)) { Circle().stroke(lineWidth: 1.4).frame(width: 8, height: 8) }.offset(x: 15)
        }
    }

    private func face<S: View>(_ pressed: Bool, @ViewBuilder symbol: () -> S) -> some View {
        ZStack {
            Circle().fill(fill(pressed)).frame(width: 16, height: 16)
            symbol().foregroundStyle(pressed ? Color.white : Color.secondary)
        }
    }

    private func stick(x: Int16, y: Int16, pressed: Bool) -> some View {
        let dx = CGFloat(x) / CGFloat(Int16.max) * 7
        let dy = CGFloat(y) / CGFloat(Int16.max) * 7
        return ZStack {
            Circle().stroke(Color.secondary.opacity(0.5), lineWidth: 1).frame(width: 30, height: 30)
            Circle().fill(pressed ? accent : Color.secondary.opacity(0.35)).frame(width: 18, height: 18).offset(x: dx, y: dy)
        }
    }

    private func pill(_ pressed: Bool) -> some View {
        Capsule().fill(fill(pressed)).frame(width: 8, height: 13)
    }

    private func fill(_ pressed: Bool) -> Color { pressed ? accent : Color.secondary.opacity(0.25) }
    private func pct(_ v: UInt8) -> String { "\(Int(Double(v) / 255 * 100))%" }
}

/// Generic gamepad outline: a wide top with two grips.
struct ControllerBodyShape: Shape {
    var gripRound: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: w * 0.18, y: 0))
        p.addLine(to: CGPoint(x: w * 0.82, y: 0))
        p.addCurve(to: CGPoint(x: w * 0.98, y: h * 0.85),
                   control1: CGPoint(x: w * 0.95, y: 0), control2: CGPoint(x: w, y: h * 0.5))
        p.addCurve(to: CGPoint(x: w * 0.72, y: h * 0.72),
                   control1: CGPoint(x: w * 0.95, y: h * (0.95 + 0.05 * gripRound)), control2: CGPoint(x: w * 0.8, y: h))
        p.addLine(to: CGPoint(x: w * 0.28, y: h * 0.72))
        p.addCurve(to: CGPoint(x: w * 0.02, y: h * 0.85),
                   control1: CGPoint(x: w * 0.2, y: h), control2: CGPoint(x: w * 0.05, y: h * (0.95 + 0.05 * gripRound)))
        p.addCurve(to: CGPoint(x: w * 0.18, y: 0),
                   control1: CGPoint(x: 0, y: h * 0.5), control2: CGPoint(x: w * 0.05, y: 0))
        p.closeSubpath()
        return p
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
