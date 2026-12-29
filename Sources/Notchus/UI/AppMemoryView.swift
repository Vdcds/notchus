import SwiftUI

struct AppMemoryView: View {
    let usage: SystemUsage
    @State private var apps: [AppMemory]?
    @State private var colors = [String: Color]()
    @State private var hovered: String?
    private let columns = 16
    private let rows = 10

    var body: some View {
        Group {
            if let apps, !apps.isEmpty {
                let focus = apps.first { $0.id == hovered }
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Text(focus?.name ?? "App memory")
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Text(focus.map { formatted($0.bytes) } ?? "\(apps.count) apps  ·  \(formatted(apps.reduce(0) { $0 + $1.bytes }))")
                            .monospacedDigit()
                            .foregroundStyle(focus.flatMap { colors[$0.id] } ?? NotchTheme.secondaryText)
                    }
                    .help("Share of measured app footprints, including bundled helpers. System processes are excluded.")
                    HStack(spacing: 13) {
                        grid(apps, focus: focus)
                            .frame(width: 150)
                        ScrollView(.vertical) {
                            LazyVStack(spacing: 0) {
                                ForEach(apps) { app in
                                    HStack(spacing: 6) {
                                        RoundedRectangle(cornerRadius: 2.4)
                                            .fill(colors[app.id] ?? .gray)
                                            .frame(width: 9, height: 9)
                                        Text(app.name).lineLimit(1).truncationMode(.tail)
                                        Spacer(minLength: 0)
                                        Text(formatted(app.bytes)).monospacedDigit()
                                            .foregroundStyle(NotchTheme.secondaryText)
                                            .fixedSize()
                                    }
                                    .font(.system(size: 11, weight: .medium))
                                    .padding(.horizontal, 4)
                                    .frame(height: 21)
                                    .background(hovered == app.id ? NotchTheme.softSurfaceHover : .clear,
                                                in: RoundedRectangle(cornerRadius: 5))
                                    .overlay {
                                        NotchTrackingArea { point in
                                            if point != nil { hovered = app.id }
                                            else if hovered == app.id { hovered = nil }
                                        }
                                    }
                                    .accessibilityElement(children: .combine)
                                }
                            }
                        }
                    }
                }
            } else {
                Text(apps == nil ? "Measuring app memory…" : "App memory unavailable")
                    .foregroundStyle(NotchTheme.secondaryText)
            }
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            while !Task.isCancelled {
                let next = await Task.detached(priority: .utility) { AppMemory.snapshot() }.value
                guard !Task.isCancelled else { return }
                for app in next where colors[app.id] == nil {
                    let hue = (0.56 + Double(usage.colorSlot(for: app.id)) * 0.618034).truncatingRemainder(dividingBy: 1)
                    colors[app.id] = Color(hue: hue, saturation: 0.49, brightness: 0.98)
                }
                apps = next
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private func grid(_ apps: [AppMemory], focus: AppMemory?) -> some View {
        let owners = AppMemory.cells(apps, count: columns * rows)
        return GeometryReader { geo in
            let dx = geo.size.width / CGFloat(columns)
            let dy = geo.size.height / CGFloat(rows)
            Canvas { ctx, _ in
                for (i, owner) in owners.enumerated() {
                    let app = apps[owner]
                    let rect = CGRect(x: CGFloat(i % columns) * dx, y: CGFloat(i / columns) * dy,
                                      width: dx, height: dy).insetBy(dx: 0.95, dy: 0.95)
                    let color = colors[app.id] ?? .gray
                    let opacity = focus == nil || focus?.id == app.id ? 1.0 : 0.20
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 1.8), with: .color(color.opacity(opacity)))
                }
            }
            .overlay {
                NotchTrackingArea { point in
                    guard let point else { hovered = nil; return }
                    let col = min(columns - 1, max(0, Int(point.x / dx)))
                    let row = min(rows - 1, max(0, Int((geo.size.height - point.y) / dy)))
                    let index = row * columns + col
                    hovered = owners.indices.contains(index) ? apps[owners[index]].id : nil
                }
            }
            .accessibilityHidden(true)
        }
    }

    private func formatted(_ bytes: UInt64) -> String {
        let mb = Double(bytes) / 1_048_576
        if mb < 1 { return "<1 MB" }
        return mb < 1024 ? String(format: "%.0f MB", mb) : String(format: "%.2f GB", mb / 1024)
    }
}
