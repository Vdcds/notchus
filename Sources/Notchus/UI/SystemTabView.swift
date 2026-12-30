import SwiftUI

enum SystemMetric: String, CaseIterable {
    case battery = "Battery"
    case memory = "RAM"
    case storage = "Storage"
    case clean = "Clean"

    var bytesPerGB: Double { self == .memory ? 1_073_741_824 : 1_000_000_000 }

    var tint: Color {
        switch self {
        case .battery: NotchTheme.accent
        case .memory: Color(red: 0.49, green: 0.76, blue: 1)
        case .storage: Color(red: 0.81, green: 0.69, blue: 1)
        case .clean: NotchTheme.amber
        }
    }

    var symbol: String {
        switch self {
        case .battery: "battery.75percent"
        case .memory: "memorychip"
        case .storage: "internaldrive"
        case .clean: "sparkles"
        }
    }
}

struct SystemTabView: View {
    let service: BatteryService
    let usage: SystemUsage
    let cleanMode: CleanModeService
    @Binding var selected: SystemMetric
    @State private var browser: StorageSection?
    @Namespace private var selection
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        Group {
            if let browser, selected == .storage {
                StorageBrowser(section: browser, usage: usage) {
                    withAnimation(NotchMotion.tabSwitch) { self.browser = nil }
                }
            } else {
                dashboard
            }
        }
        .onChange(of: selected) { browser = nil }
    }

    private var dashboard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                VStack(spacing: 2) {
                    ForEach(SystemMetric.allCases, id: \.self) { metric in
                        selector(metric)
                    }
                }
                .frame(width: 189)
                Rectangle().fill(NotchTheme.hairline).frame(width: 1).padding(.vertical, 5)
                Group {
                    switch selected {
                    case .battery:
                        TimelineView(.everyMinute) { context in
                            BatteryChart(service: service, now: max(context.date, Date()))
                        }
                    case .memory:
                        AppMemoryView(usage: usage)
                    case .storage:
                        if let disk = usage.current?.storage {
                            StorageView(capacity: disk, history: usage.history)
                        } else {
                            Text(usage.current == nil ? "Reading storage…" : "Startup disk unavailable")
                                .foregroundStyle(NotchTheme.secondaryText)
                        }
                    case .clean:
                        CleanModeView(service: cleanMode)
                    }
                }
                .id(selected)
                .transition(.opacity)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.trailing, 6)
            }
            .padding(10)
            .background {
                let panel = RoundedRectangle(cornerRadius: 19, style: .continuous)
                panel.fill(NotchTheme.graphite)
                    .overlay {
                        if !opaque {
                            panel.fill(RadialGradient(colors: [selected.tint.opacity(0.09), .clear],
                                                      center: .topLeading, startRadius: 0, endRadius: 260))
                        }
                    }
                    .overlay(panel.strokeBorder(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.05)],
                                                              startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.75))
            }
            if selected == .storage {
                HStack(spacing: 10) {
                    browse(.files, symbol: "arrow.down.circle.fill", title: "Downloads", caption: "Largest files and folders")
                    browse(.screenshots, symbol: "photo.on.rectangle.angled", title: "Screenshots", caption: "Browse captures")
                }.frame(height: 46)
            } else if selected == .clean {
                HStack(spacing: 10) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(NotchTheme.accent)
                    Text("Display blacks out every screen so dust & streaks stand out. Keyboard & Whole Mac block stray input — hold Esc 1.5s or Unlock anytime.")
                        .font(.system(size: 10.8, weight: .medium))
                        .foregroundStyle(NotchTheme.secondaryText)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .frame(height: 46)
                .background(NotchTheme.softSurface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            } else {
                BatteryInsights(uptime: service.uptime, drain: service.drain, reading: service.reading,
                                change: service.reading.flatMap { service.history.recentChange(level: $0.level, now: Date()) })
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
        .onAppear { service.openTab() }
        .task {
            while !Task.isCancelled {
                await usage.refresh()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private func browse(_ section: StorageSection, symbol: String, title: String, caption: String) -> some View {
        Button {
            withAnimation(NotchMotion.tabSwitch) { browser = section }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(SystemMetric.storage.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).fontWeight(.semibold)
                    Text(caption).font(.system(size: 10.5)).foregroundStyle(NotchTheme.subtleText)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 10)).foregroundStyle(NotchTheme.subtleText)
            }
            .padding(.horizontal, 14).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(NotchTheme.softSurface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(NotchPressStyle(scale: 0.98))
    }

    private func details(_ metric: SystemMetric) -> (value: String, caption: String) {
        let unavailable = ("—", "Reading unavailable")
        if metric == .clean {
            if cleanMode.isActive {
                return (cleanMode.formattedRemaining, "\(cleanMode.activeTarget?.title ?? "Mac") locked")
            }
            return (cleanMode.formattedSelectedDuration, "Screen & key lock")
        }
        if metric == .battery {
            guard let reading = service.reading else {
                if let last = service.history.samples.last, (0..<3600).contains(Date().timeIntervalSince(last.date)) {
                    return ("\(last.level)%", "Last seen " + last.date.formatted(date: .omitted, time: .shortened))
                }
                return unavailable
            }
            var status = reading.status
            if let minutes = reading.minutes {
                let time = minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
                status = reading.charging ? "~\(time) to full" : "~\(time) left"
            }
            return ("\(reading.level)%", status)
        }
        guard let capacity = (metric == .memory ? usage.current?.memory : usage.current?.storage) else {
            return usage.current == nil ? ("—", "Measuring…") : unavailable
        }
        let unit = metric.bytesPerGB
        let used = Double(capacity.used) / unit
        let total = Double(capacity.total) / unit
        let value = String(format: metric == .memory ? "%.1f GB" : "%.0f GB", used)
        let caption = metric == .memory ? String(format: "of %.0f GB  ·  %.0f%% used", total, capacity.percent)
                                        : String(format: "%.1f GB free of %.0f GB", total - used, total)
        return (value, caption)
    }

    private func selector(_ metric: SystemMetric) -> some View {
        let active = selected == metric
        let info = details(metric)
        return Button {
            withAnimation(NotchMotion.tabSwitch) { selected = metric }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: metric == .battery ? service.reading?.symbol ?? metric.symbol : metric.symbol)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(metric.tint)
                    .frame(width: 23)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(metric.rawValue)
                        Spacer(minLength: 1)
                        Text(info.value).monospacedDigit().foregroundStyle(metric.tint)
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    Text(info.caption)
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(NotchTheme.subtleText)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.88)
            .padding(.horizontal, 10)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .background {
                if active {
                    let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
                    shape.fill(metric.tint.opacity(0.115))
                        .overlay(shape.strokeBorder(metric.tint.opacity(0.23), lineWidth: 0.7))
                        .matchedGeometryEffect(id: "metric", in: selection)
                }
            }
        }
        .buttonStyle(NotchPressStyle(scale: 0.98))
        .accessibilityLabel("\(metric.rawValue), \(info.value), \(info.caption)")
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(metric == .memory ? "Estimated RAM in use, excluding file caches" :
              metric == .storage ? "Startup volume usage, excluding free space" : service.reading?.status ?? "Battery")
    }
}
