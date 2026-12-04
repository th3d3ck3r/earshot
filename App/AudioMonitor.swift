import Observation
import SwiftUI

/// Samples the audio engine's output level 60 times a second and keeps a short history,
/// smoothed like a VU meter (fast attack, slower release) with peak hold.
@Observable
final class AudioMeter {
    static let historyLength = 120          // 2 s at 60 Hz

    var left: Float = 0                     // 0...1, dB-scaled
    var right: Float = 0
    var peakLeft: Float = 0
    var peakRight: Float = 0
    var history: [Float] = Array(repeating: 0, count: AudioMeter.historyLength)

    @ObservationIgnored private weak var audio: AudioEngine?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var peakAgeL = 0
    @ObservationIgnored private var peakAgeR = 0

    func start(_ audio: AudioEngine) {
        self.audio = audio
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
    }

    func stop() {
        timer?.invalidate(); timer = nil
    }

    /// Maps an RMS amplitude to 0...1 over a -60...0 dBFS range.
    static func scaled(_ rms: Float) -> Float {
        guard rms > 0 else { return 0 }
        let db = 20 * log10(rms)
        return min(1, max(0, (db + 60) / 60))
    }

    private func tick() {
        guard let audio else { return }
        let l = Self.scaled(audio.levelL), r = Self.scaled(audio.levelR)
        left = l > left ? l : left * 0.85 + l * 0.15
        right = r > right ? r : right * 0.85 + r * 0.15
        (peakLeft, peakAgeL) = Self.hold(peakLeft, peakAgeL, left)
        (peakRight, peakAgeR) = Self.hold(peakRight, peakAgeR, right)
        history.removeFirst()
        history.append(max(left, right))
    }

    /// Peak marker holds for ~1 s, then falls.
    private static func hold(_ peak: Float, _ age: Int, _ level: Float) -> (Float, Int) {
        if level >= peak { return (level, 0) }
        if age < 60 { return (peak, age + 1) }
        return (max(level, peak - 0.02), age + 1)
    }
}

/// Scrolling, mirrored level history (newest on the right) with L/R meters underneath.
struct AudioMonitorView: View {
    let meter: AudioMeter
    var accent: Color

    var body: some View {
        VStack(spacing: 14) {
            Canvas { ctx, size in
                let n = meter.history.count
                let gap: CGFloat = 2
                let w = max(1, (size.width - gap * CGFloat(n - 1)) / CGFloat(n))
                let mid = size.height / 2
                for (i, v) in meter.history.enumerated() {
                    let h = max(2, CGFloat(v) * size.height)
                    let x = CGFloat(i) * (w + gap)
                    let rect = CGRect(x: x, y: mid - h / 2, width: w, height: h)
                    // Older bars fade out toward the left.
                    let age = Double(i) / Double(n)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: w / 2), with: .color(accent.opacity(0.25 + 0.75 * age)))
                }
            }
            .frame(height: 90)

            VStack(spacing: 6) {
                meterBar("L", level: meter.left, peak: meter.peakLeft)
                meterBar("R", level: meter.right, peak: meter.peakRight)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Game audio level")
    }

    private func meterBar(_ label: String, level: Float, peak: Float) -> some View {
        HStack(spacing: 10) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(width: 12)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(color(for: level)).frame(width: geo.size.width * CGFloat(level))
                    Rectangle().fill(Color.white.opacity(0.8))
                        .frame(width: 2)
                        .offset(x: max(0, geo.size.width * CGFloat(peak) - 1))
                        .opacity(peak > 0.01 ? 1 : 0)
                }
            }
            .frame(height: 6)
        }
    }

    /// Accent normally; amber near the top, red when clipping.
    private func color(for level: Float) -> Color {
        level > 0.97 ? .red : level > 0.85 ? .orange : accent
    }
}
