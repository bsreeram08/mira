import SwiftUI

/// The popover and Menu Bar settings share the same readout. Sampling and history
/// belong to the view so closing it also stops the work.
struct StatsGrid: View {
    @State private var stats = SystemStats()
    @State private var cpu: [Double] = []
    @State private var traffic: [Double] = []

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            tile("CPU", symbol: "cpu", color: .blue) {
                value(stats.cpu?.formatted(.percent.precision(.fractionLength(0))) ?? "—")
                trend(cpu, limit: 1, color: .blue)
            }
            capacity("Memory", symbol: "memorychip", color: .purple, usage: stats.memory, unit: 1_073_741_824)
            tile("Network", symbol: "network", color: .teal) {
                HStack(spacing: 8) {
                    rate("↓", stats.network?.down)
                    rate("↑", stats.network?.up)
                }
                trend(traffic, limit: max(1, traffic.max() ?? 1), color: .teal)
            }
            capacity("Storage", symbol: "internaldrive", color: .orange, usage: stats.disk, unit: 1_000_000_000)
        }
        .task {
            while !Task.isCancelled {
                let last = stats
                let sample = await Task.detached(priority: .utility) { SystemStats.sample(after: last) }.value
                if Task.isCancelled { return }
                stats = sample
                if let load = sample.cpu { cpu = Array(cpu.suffix(29)) + [load] }
                if let rates = sample.network { traffic = Array(traffic.suffix(29)) + [rates.down + rates.up] }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func value(_ text: String) -> some View {
        Text(text).font(.system(size: 20, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
    }

    private func rate(_ arrow: String, _ bytes: Double?) -> some View {
        let reading = bytes.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) + "/s" }
        return Text(arrow + (reading ?? "—")).font(.callout.weight(.semibold))
            .lineLimit(1).minimumScaleFactor(0.7).frame(height: 24)
            .accessibilityLabel((arrow == "↓" ? "Download " : "Upload ") + (reading ?? "unavailable"))
    }

    private func capacity(_ title: String, symbol: String, color: Color, usage: SystemStats.Capacity?, unit: Double) -> some View {
        func size(_ bytes: UInt64) -> String {
            let gb = Double(bytes) / unit
            let formatted = (gb >= 1000 ? gb / 1000 : gb).formatted(.number.precision(.fractionLength(0...1)))
            return formatted + (gb >= 1000 ? " TB" : " GB")
        }
        return tile(title, symbol: symbol, color: color) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                value(usage.map { size($0.used) } ?? "—")
                Text(usage.map { "/ " + size($0.total) } ?? "").font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            GeometryReader { geo in
                Capsule().fill(color.opacity(0.2)).overlay(alignment: .leading) {
                    Capsule().fill(color.gradient).frame(width: geo.size.width * (usage?.fraction ?? 0))
                }
            }
            .frame(height: 6).frame(height: 20)
        }
    }

    private func trend(_ values: [Double], limit: Double, color: Color) -> some View {
        Canvas { context, size in
            let bottom = size.height - 1
            var path = Path()
            for (i, number) in values.enumerated() {
                let point = CGPoint(x: size.width * CGFloat(i) / CGFloat(max(values.count - 1, 1)),
                                    y: bottom - (bottom - 1) * number / limit)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            guard values.count > 1 else { return }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.7, lineJoin: .round))
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.addLine(to: CGPoint(x: 0, y: size.height))
            context.fill(path, with: .linearGradient(Gradient(colors: [color.opacity(0.32), .clear]),
                                                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        }
        .frame(height: 20).accessibilityHidden(true)
    }

    private func tile<Content: View>(_ title: String, symbol: String, color: Color,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label { Text(title) } icon: { Image(systemName: symbol).foregroundStyle(color) }
                .font(.callout.weight(.medium))
            content()
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 72)
        .padding(12)
        .background(color.opacity(0.075).gradient, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(color.opacity(0.18)))
        .accessibilityElement(children: .combine)
    }
}
