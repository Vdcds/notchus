import SwiftUI

struct StorageView: View {
    let capacity: Capacity
    let history: SystemHistory

    private var fraction: Double { capacity.percent / 100 }
    private let used = SystemMetric.storage.tint
    private let free = NotchTheme.accent

    var body: some View {
        HStack(spacing: 22) {
            ZStack {
                Circle().fill(free)
                PieSlice(fraction: fraction).fill(used)
                Circle().fill(NotchTheme.graphite).padding(16)
                VStack(spacing: 1) {
                    Text(String(format: "%.1f%%", capacity.percent))
                        .font(.system(size: 19, weight: .semibold, design: .rounded).monospacedDigit())
                    Text("used").foregroundStyle(NotchTheme.secondaryText)
                }
            }
            .frame(width: 112, height: 112)
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("Startup disk").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Text(size(capacity.total)).foregroundStyle(NotchTheme.secondaryText)
                }
                row("Used", bytes: capacity.used, color: used)
                row("Free", bytes: capacity.total - capacity.used, color: free)
                Rectangle().fill(NotchTheme.hairline).frame(height: 1)
                Text(change).font(.system(size: 11, weight: .medium))
                    .foregroundStyle(NotchTheme.secondaryText)
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
        }
        .monospacedDigit()
    }

    private func row(_ label: String, bytes: UInt64, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
            Spacer()
            Text(size(bytes)).foregroundStyle(color)
        }.accessibilityElement(children: .combine)
    }

    private func size(_ bytes: UInt64) -> String {
        String(format: "%.1f GB", Double(bytes) / 1e9)
    }

    private var change: String {
        guard let start = history.samples.first(where: { $0.storage?.total == capacity.total }),
              let earlier = start.storage, Date().timeIntervalSince(start.date) >= 3600 else {
            return "Changes appear after an hour"
        }
        let delta = (Double(capacity.used) - Double(earlier.used)) / 1e9
        let date = Calendar.current.isDateInToday(start.date)
            ? start.date.formatted(date: .omitted, time: .shortened)
            : start.date.formatted(.dateTime.month(.abbreviated).day())
        if abs(delta) < 0.05 { return "Stable since \(date)" }
        let amount = String(format: "%.1f GB", abs(delta))
        return delta > 0 ? "\(amount) added since \(date)" : "\(amount) freed since \(date)"
    }
}

private struct PieSlice: Shape {
    let fraction: Double

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: center)
        path.addArc(center: center, radius: rect.width / 2, startAngle: .degrees(-90),
                    endAngle: .degrees(fraction * 360 - 90), clockwise: false)
        path.closeSubpath()
        return path
    }
}
