import SwiftUI

struct BatteryChart: View {
    let service: BatteryService
    let now: Date
    @State private var span: Span = .day
    @Namespace private var selection

    enum Span: String, CaseIterable {
        case hour = "1H", day = "24H", week = "7D"
        var seconds: Double {
            switch self {
            case .hour: 3600
            case .day: 86400
            case .week: BatteryHistory.week
            }
        }
    }

    var body: some View {
        let start = now.addingTimeInterval(-span.seconds)
        var points = service.history.samples.filter { $0.date >= start && $0.date < now }
        if let reading = service.reading {
            points.append(BatterySample(date: now, level: reading.level, pluggedIn: reading.pluggedIn, session: nil))
        }
        return VStack(spacing: 7) {
            HStack {
                if points.count > 1, let low = points.map(\.level).min(), let high = points.map(\.level).max() {
                    HStack(spacing: 12) {
                        Text("Low \(low)%").foregroundStyle(low <= 20 ? NotchTheme.amber : NotchTheme.secondaryText)
                        Text("High \(high)%").foregroundStyle(NotchTheme.accent)
                    }
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                } else {
                    Text("Battery level").font(.system(size: 13, weight: .semibold))
                }
                Spacer()
                HStack(spacing: 0) {
                    ForEach(Span.allCases, id: \.self) { range in
                        Button {
                            withAnimation(NotchMotion.micro) { span = range }
                        } label: {
                            Text(range.rawValue)
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(span == range ? .white : NotchTheme.subtleText)
                                .frame(width: 37, height: 21)
                                .background {
                                    if span == range {
                                        Capsule().fill(.white.opacity(0.14))
                                            .matchedGeometryEffect(id: "range", in: selection)
                                    }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(NotchPressStyle())
                        .accessibilityLabel(range == .week ? "Last 7 days" : range == .day ? "Last 24 hours" : "Last hour")
                        .accessibilityAddTraits(range == span ? .isSelected : [])
                    }
                }
                .padding(2)
                .background(.black.opacity(0.24), in: Capsule())
            }
            BatteryPlot(points: points, span: span, now: now, importing: service.importing, live: service.reading != nil)
                .id(span)
                .transition(.opacity)
        }
    }
}

struct BatteryInsights: View {
    let uptime: Int?
    let drain: BatteryHistory.Drain?
    let reading: BatteryReading?
    var change: String? = nil

    private var overdue: Bool { BatteryHistory.needsShutdown(uptime: uptime) }
    private var uptimeText: String {
        guard let uptime else { return "Uptime unavailable" }
        let hours = (uptime / 3600) % 24
        if uptime >= 86400 { return "\(uptime / 86400)d \(hours)h since restart" }
        return "\(hours)h \((uptime / 60) % 60)m since restart"
    }

    var body: some View {
        HStack(spacing: 10) {
            MiniCDSSpriteView(mood: overdue ? .sleepy : .idleChill, height: 46)
            detail(uptimeText, overdue ? "Shut down your MacBook when you can." : "Includes time asleep", warning: overdue)
                .frame(width: 235, alignment: .leading)
            Rectangle().fill(NotchTheme.hairline).frame(width: 1, height: 30)
            Image(systemName: drain?.unusual == true ? "exclamationmark.triangle.fill" : "waveform.path.ecg")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(drain?.unusual == true ? NotchTheme.amber : NotchTheme.accent)
                .frame(width: 30)
            if let drain {
                let loss = "\(drain.drop)% used in \(drain.minutes) min"
                let comparison = drain.usualDrop.map { " · usually \($0)%" } ?? ""
                detail(drain.unusual ? "Faster battery drain" : "Recent battery use", loss + comparison, warning: drain.unusual)
            } else if let reading {
                detail(reading.status, change ?? (reading.pluggedIn ? "Connected to power" : "Measuring recent usage…"))
            } else {
                detail("Battery unavailable", "Waiting for a fresh reading")
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(height: 46)
    }

    private func detail(_ title: String, _ caption: String, warning: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(warning ? NotchTheme.amber : .white)
            Text(caption).font(.system(size: 11)).foregroundStyle(NotchTheme.secondaryText)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.9)
        .accessibilityElement(children: .combine)
    }
}

private struct BatteryPlot: View {
    let points: [BatterySample]
    let span: BatteryChart.Span
    let now: Date
    let importing: Bool
    let live: Bool
    @State private var probe: BatterySample?
    private let maximumGap: TimeInterval = 45 * 60
    @Environment(\.accessibilityReduceTransparency) private var opaque

    private func x(_ point: BatterySample, _ width: CGFloat) -> CGFloat {
        width * (1 + point.date.timeIntervalSince(now) / span.seconds)
    }

    private func y(_ point: BatterySample, _ height: CGFloat) -> CGFloat {
        height * (1 - Double(point.level) / 100)
    }

    private func label(_ index: Int) -> String {
        if index == 4 { return "Now" }
        let date = now.addingTimeInterval(Double(index - 4) * span.seconds / 4)
        switch span {
        case .hour: return "−\((4-index) * 15)m"
        case .day: return date.formatted(.dateTime.hour())
        case .week: return date.formatted(.dateTime.day().month(.abbreviated))
        }
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width - 36
            let height = geo.size.height - 23
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    for i in 0...2 {
                        let baseline = height * Double(i) / 2
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: baseline))
                        line.addLine(to: CGPoint(x: width, y: baseline))
                        ctx.stroke(line, with: .color(.white.opacity(0.16)), style: StrokeStyle(lineWidth: 0.6, dash: [2, 3]))
                    }
                    drawTrace(&ctx, width: width, height: height)
                }
                ForEach(0..<3) { i in
                    Text("\(100 - i * 50)%")
                        .frame(width: 33, alignment: .trailing)
                        .position(x: width + 19, y: height * Double(i) / 2)
                }
                ForEach(0..<5) { i in
                    Text(label(i))
                        .frame(width: 64, alignment: i == 0 ? .leading : i == 4 ? .trailing : .center)
                        .position(x: width * Double(i) / 4 + (i == 0 ? 32 : i == 4 ? -32 : 0), y: height + 15)
                }
                if let point = probe ?? (live ? points.last : nil) {
                    let px = x(point, width)
                    let py = y(point, height)
                    if probe != nil {
                        Rectangle().fill(.white.opacity(0.42)).frame(width: 1, height: height).offset(x: px)
                        Text(point.date.formatted(.dateTime.weekday(.abbreviated).hour().minute()) + "  ·  \(point.level)%" + (point.pluggedIn ? "  ⚡︎" : ""))
                            .foregroundStyle(.white)
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .frame(width: 144, height: 22)
                            .background(NotchTheme.raised, in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.7))
                            .position(x: min(width - 72, max(72, px)), y: py < height / 2 ? height - 11 : 11)
                    }
                    Circle().fill(.white).frame(width: 6, height: 6)
                        .background {
                            if !opaque {
                                Circle().fill(NotchTheme.accent).frame(width: 15, height: 15).blur(radius: 6)
                            }
                            Circle().fill(.cyan.opacity(0.65)).frame(width: 7, height: 7).offset(x: -0.8)
                            Circle().fill(.pink.opacity(0.48)).frame(width: 7, height: 7).offset(x: 0.8)
                        }
                        .position(x: px, y: py)
                }
                if points.count < 2 || points.first.map({ now.timeIntervalSince($0.date) < 60 }) == true {
                    Text(!live ? "No battery reading" : importing ? "Reading history…" : "Collecting battery history")
                        .font(.system(size: 11))
                        .position(x: width / 2, y: height * 0.72)
                }
            }
            .font(.system(size: 9.5, weight: .medium).monospacedDigit())
            .foregroundStyle(NotchTheme.subtleText)
            .offset(y: 5)
            .contentShape(Rectangle())
            .overlay {
                NotchTrackingArea { location in
                    guard let location, location.x <= width + 4 else { probe = nil; return }
                    let date = now.addingTimeInterval((location.x / width - 1) * span.seconds)
                    probe = BatterySample.nearest(to: date, in: points, maximumGap: maximumGap,
                                                  tolerance: 4 * span.seconds / width)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Charge history")
        .accessibilityValue(points.isEmpty ? "No battery readings" : "Lowest \(points.map(\.level).min() ?? 0) percent, highest \(points.map(\.level).max() ?? 0) percent")
    }

    private func drawTrace(_ ctx: inout GraphicsContext, width: CGFloat, height: CGFloat) {
        var path = Path()
        var start = CGFloat.zero
        for (i, point) in points.enumerated() {
            let pos = CGPoint(x: x(point, width), y: y(point, height))
            if path.isEmpty {
                path.move(to: pos)
                start = pos.x
            } else {
                path.addLine(to: pos)
            }
            if i + 1 < points.count, points[i + 1].date.timeIntervalSince(point.date) <= maximumGap {
                if point.pluggedIn {
                    let end = x(points[i + 1], width)
                    ctx.fill(Path(CGRect(x: pos.x, y: height - 1, width: end - pos.x, height: 2)), with: .color(NotchTheme.accent))
                }
                continue
            }
            if start == pos.x {
                ctx.fill(Path(ellipseIn: CGRect(x: pos.x - 1.5, y: pos.y - 1.5, width: 3, height: 3)), with: .color(NotchTheme.accent))
            } else {
                ctx.stroke(path, with: .color(NotchTheme.accent), style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round))
                path.addLine(to: CGPoint(x: pos.x, y: height))
                path.addLine(to: CGPoint(x: start, y: height))
                path.closeSubpath()
                ctx.fill(path, with: .linearGradient(Gradient(colors: [NotchTheme.accent.opacity(0.32), NotchTheme.accent.opacity(0.015)]),
                                                    startPoint: .zero, endPoint: CGPoint(x: 0, y: height)))
            }
            path = Path()
        }
    }
}
