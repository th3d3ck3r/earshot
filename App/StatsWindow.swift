import Charts
import SwiftUI

/// Floating, always-on-top stats window in full, compact or pill layout.
struct StatsWindow: View {
    let model: AppModel
    private var stats: StatsModel { model.stats }
    @AppStorage(Prefs.showController) private var showController = true
    @AppStorage(Prefs.accentHex) private var accentHex = "#8AA4FF"
    @AppStorage(Prefs.statsLayout) private var layout = StatsLayout.full.rawValue
    @AppStorage(Prefs.windowOpacity) private var opacity = 0.96
    @AppStorage(Prefs.statsOnTop) private var onTop = true

    var body: some View {
        Group {
            switch StatsLayout(rawValue: layout) ?? .full {
            case .full: full
            case .compact: compact
            case .pill: pill
            }
        }
        .background(.regularMaterial.opacity(opacity))
        .background(WindowLevelSetter(floating: onTop))
    }

    private var full: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Latency").font(.headline)
                Spacer()
                Text("last 60 s").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.bottom, 8)
            ForEach(stats.all) { m in
                Divider()
                HStack(spacing: 12) {
                    Text(m.label).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                    (Text(String(format: m.unit == "%" ? "%.1f" : "%.0f", m.current)).font(.title3.weight(.semibold))
                     + Text(" \(m.unit)").font(.caption).foregroundStyle(.secondary))
                        .monospacedDigit().foregroundStyle(m.health.color)
                        .frame(width: 80, alignment: .leading)
                    Sparkline(values: m.history, color: m.health.color)
                }
                .padding(.vertical, 10)
            }
            if !stats.deviceName.isEmpty {
                Text("Audio delay = Earshot buffer \(Int(stats.bufferMs)) ms + \(stats.deviceName) \(Int(stats.deviceMs)) ms")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 6)
            }
            if showController {
                Divider()
                ControllerView(state: model.liveState, kind: model.controllerKind, glyphs: model.glyphs, accent: Color(hex: accentHex))
                    .padding(.top, 10)
            }
        }
        .padding(16)
        .frame(width: 460)
    }

    private var compact: some View {
        HStack(spacing: 16) {
            ForEach(stats.all) { m in
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.label).font(.caption2).foregroundStyle(.secondary)
                    Text(String(format: "%.0f %@", m.current, m.unit)).monospacedDigit().foregroundStyle(m.health.color)
                }
            }
        }
        .padding(12)
    }

    private var pill: some View {
        HStack(spacing: 14) {
            Circle().fill(stats.overall.color).frame(width: 7, height: 7)
            Text("Ping \(Int(stats.ping.current)) ms")
            Text("Audio \(Int(stats.audioDelay.current)) ms")
            Text(String(format: "Loss %.1f%%", stats.loss.current))
        }
        .monospacedDigit()
        .font(.system(size: 13))
        .padding(.horizontal, 16).padding(.vertical, 9)
        .clipShape(.capsule)
    }
}

struct Sparkline: View {
    let values: [Double]
    let color: Color
    var body: some View {
        Chart(Array(values.enumerated()), id: \.offset) { i, v in
            LineMark(x: .value("t", i), y: .value("v", v))
                .interpolationMethod(.monotone)
                .foregroundStyle(color)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 34)
    }
}

/// Keeps the stats window above other windows when enabled.
struct WindowLevelSetter: NSViewRepresentable {
    let floating: Bool
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async { view.window?.level = floating ? .floating : .normal }
    }
}
