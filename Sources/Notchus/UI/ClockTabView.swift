import SwiftUI

struct ClockTabView: View {
    @Bindable var state: NotchState
    @Namespace private var modeNS

    private var clock: TimerStopwatchService { state.clock }

    private let timerAccent = NotchTheme.amber
    private let mutedInk = NotchTheme.subtleText

    var body: some View {
        HStack(spacing: 10) {
            // LEFT CARD: Nothing-Inspired Smoked Obsidian Dot-Matrix Instrument
            instrumentFaceCard
                .frame(width: 282)

            tactileControlDeckCard
                .frame(maxWidth: .infinity)
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Left: Smoked Obsidian Dot-Matrix Hardware Instrument

    private var instrumentFaceCard: some View {
        ZStack {
            // Textured dark anodized aluminum card
            TactileTexturedBackground(
                baseColor: Color(red: 0.085, green: 0.09, blue: 0.105),
                highlightColor: Color(red: 0.14, green: 0.15, blue: 0.17),
                grainOpacity: 0.09,
                cornerRadius: 16
            )

            // Subtle architectural dot-grid backdrop + corner registration ticks
            Canvas { ctx, size in
                let step: CGFloat = 14
                var y: CGFloat = 12
                while y < size.height - 8 {
                    var x: CGFloat = 12
                    while x < size.width - 8 {
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: x, y: y, width: 1.2, height: 1.2)),
                            with: .color(Color.white.opacity(0.06))
                        )
                        x += step
                    }
                    y += step
                }

                // Micro crosshair corner ticks
                let inset: CGFloat = 9
                let len: CGFloat = 6
                let corners: [(CGPoint, CGFloat, CGFloat)] = [
                    (CGPoint(x: inset, y: inset), 1, 1),
                    (CGPoint(x: size.width - inset, y: inset), -1, 1),
                    (CGPoint(x: inset, y: size.height - inset), 1, -1),
                    (CGPoint(x: size.width - inset, y: size.height - inset), -1, -1)
                ]
                for (pt, dx, dy) in corners {
                    var p = Path()
                    p.move(to: CGPoint(x: pt.x, y: pt.y + dy * len))
                    p.addLine(to: pt)
                    p.addLine(to: CGPoint(x: pt.x + dx * len, y: pt.y))
                    ctx.stroke(p, with: .color(Color.white.opacity(0.18)), lineWidth: 0.8)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            VStack(spacing: 0) {
                // Top telemetry header
                HStack {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(isRunningCurrent ? timerAccent : Color.white.opacity(0.28))
                            .frame(width: 5.5, height: 5.5)
                            .shadow(color: isRunningCurrent ? timerAccent.opacity(0.8) : .clear, radius: 4)
                        Text(clock.subMode == .timer ? clock.timerLabel.uppercased() : "CHRONOGRAPH")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .lineLimit(1)
                            .tracking(0.8)
                            .foregroundStyle(Color.white.opacity(0.62))
                    }
                    Spacer()

                }
                .padding(.horizontal, 14)
                .padding(.top, 11)

                Spacer(minLength: 2)

                // Center Kinetic Graphics + Authentic 5×7 LED Dot-Matrix Digits
                if clock.subMode == .timer {
                    NothingTimerGraphic(
                        progress: clock.timerProgress,
                        remaining: clock.timerRemaining,
                        isRunning: clock.isTimerRunning,
                        accent: timerAccent
                    )
                } else {
                    NothingStopwatchGraphic(
                        elapsed: clock.stopwatchElapsed,
                        isRunning: clock.isStopwatchRunning,
                        accent: NotchTheme.emerald
                    )
                }

                Spacer(minLength: 2)

                // Bottom telemetry readout bar
                HStack {
                    if clock.subMode == .timer {
                        if let end = clock.timerEndDate, clock.isTimerRunning {
                            Text("ENDS \(Self.endTimeFormatter.string(from: end).uppercased())")
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(timerAccent.opacity(0.92))
                        } else {
                            Text("SET \(TimerStopwatchService.formatCompact(clock.timerTotalDuration))")
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(NotchTheme.subtleText)
                        }
                    } else {
                        Text(clock.laps.isEmpty ? "00 LAPS" : String(format: "%02d LAPS", clock.laps.count))
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.45))
                    }

                    Spacer()

                    Text(isRunningCurrent ? "LIVE" : "STANDBY")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(isRunningCurrent ? (clock.subMode == .timer ? timerAccent : NotchTheme.emerald) : NotchTheme.subtleText)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }
        }
    }


    private var tactileControlDeckCard: some View {
        ZStack {
            TactileTexturedBackground(
                baseColor: NotchTheme.graphite,
                highlightColor: NotchTheme.raised,
                grainOpacity: 0.08,
                cornerRadius: 16
            )

            VStack(alignment: .leading, spacing: 9) {
                // Mode Switcher + Fine Nudges
                HStack(spacing: 4) {
                    HStack(spacing: 2) {
                        ForEach(ClockSubMode.allCases, id: \.self) { m in
                            let selected = clock.subMode == m
                            Button {
                                withAnimation(NotchMotion.tabSwitch) {
                                    clock.subMode = m
                                }
                            } label: {
                                Text(m.rawValue)
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? .black : NotchTheme.secondaryText)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4.5)
                                    .background {
                                        if selected {
                                            Capsule()
                                                .fill(Color.white)
                                                .matchedGeometryEffect(id: "clockHardwareMode", in: modeNS)
                                        }
                                    }
                            }
                            .buttonStyle(NotchPressStyle())
                        }
                    }
                    .padding(2)
                    .background(Capsule().fill(Color.black.opacity(0.08)))

                    Spacer()

                    if clock.subMode == .timer {
                        HStack(spacing: 4) {
                            adjustButton("-1m") { clock.adjustTimer(bySeconds: -60) }
                            adjustButton("+1m") { clock.adjustTimer(bySeconds: 60) }
                        }
                    }
                }

                EditorialDottedRule(color: Color.white.opacity(0.22))

                if clock.subMode == .timer {
                    // Presets Matrix
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 6),
                            GridItem(.flexible(), spacing: 6),
                            GridItem(.flexible(), spacing: 6)
                        ],
                        spacing: 6
                    ) {
                        presetButton("1m", minutes: 1, tag: "Quick")
                        presetButton("5m", minutes: 5, tag: "Break")
                        presetButton("10m", minutes: 10, tag: "Sprint")
                        presetButton("15m", minutes: 15, tag: "Sync")
                        presetButton("25m", minutes: 25, tag: "Focus")
                        presetButton("45m", minutes: 45, tag: "Deep")
                    }
                } else {
                    // Stopwatch Laps Ledger
                    if clock.laps.isEmpty {
                        VStack(spacing: 3) {
                            Text("SPLIT LEDGER")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .tracking(1.0)
                                .foregroundStyle(mutedInk)
                            Text("Press Lap while running to record splits.")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Color.white.opacity(0.6))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(NotchTheme.softSurface)
                        )
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 4) {
                                ForEach(clock.laps) { lap in
                                    let isFastest = lap.id == clock.fastestLapID
                                    let isSlowest = lap.id == clock.slowestLapID
                                    let split = TimerStopwatchService.formatChronograph(lap.splitDuration)
                                    let total = TimerStopwatchService.formatChronograph(lap.totalDuration)

                                    HStack {
                                        HStack(spacing: 4) {
                                            if isFastest || isSlowest {
                                                Circle()
                                                    .fill(isFastest ? Color(red: 0.08, green: 0.56, blue: 0.28) : timerAccent)
                                                    .frame(width: 5, height: 5)
                                            }
                                            Text(String(format: "L%02d", lap.number))
                                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                .foregroundStyle(Color.white)
                                        }
                                        Spacer()
                                        Text(split.main + split.centis)
                                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(Color.white)
                                        Text(total.main + total.centis)
                                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(mutedInk)
                                            .frame(width: 54, alignment: .trailing)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(NotchTheme.softSurface))
                                }
                            }
                        }
                        .frame(maxHeight: .infinity)
                    }
                }

                Spacer(minLength: 0)

                HStack(spacing: 8) {
                    Button {
                        withAnimation(NotchMotion.micro) {
                            if clock.subMode == .timer {
                                clock.toggleTimer()
                            } else {
                                clock.toggleStopwatch()
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isRunningCurrent ? "pause.fill" : "play.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text(primaryButtonLabel)
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8.5)
                        .background(
                            Capsule()
                                .fill(isRunningCurrent ? Color.white : (clock.subMode == .timer ? timerAccent : NotchTheme.accent))
                        )
                    }
                    .buttonStyle(NotchPressStyle(scale: 0.96))

                    Button {
                        withAnimation(NotchMotion.micro) {
                            if clock.subMode == .timer {
                                clock.resetTimer()
                            } else if clock.isStopwatchRunning {
                                clock.recordLap()
                            } else {
                                clock.resetStopwatch()
                            }
                        }
                    } label: {
                        if clock.subMode == .stopwatch && clock.isStopwatchRunning {
                            Text("Lap")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.white)
                                .frame(width: 58, height: 32)
                                .background(Capsule().fill(Color.white.opacity(0.1)))
                        } else {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Color.white)
                                .frame(width: 34, height: 32)
                                .background(Capsule().fill(Color.white.opacity(0.1)))
                        }
                    }
                    .buttonStyle(NotchPressStyle(scale: 0.92))
                }
            }
            .padding(13)
        }
    }

    private var isRunningCurrent: Bool {
        clock.subMode == .timer ? clock.isTimerRunning : clock.isStopwatchRunning
    }

    private var primaryButtonLabel: String {
        if clock.subMode == .timer {
            if clock.isTimerRunning { return "Pause" }
            if clock.timerRemaining < clock.timerTotalDuration && clock.timerRemaining > 0 { return "Resume" }
            return "Start"
        } else {
            if clock.isStopwatchRunning { return "Stop" }
            return clock.stopwatchElapsed > 0 ? "Resume" : "Start"
        }
    }

    private func presetButton(_ title: String, minutes: Int, tag: String) -> some View {
        let selected = Int(clock.timerTotalDuration) == minutes * 60 && !clock.isTimerRunning
        return Button {
            withAnimation(NotchMotion.micro) {
                clock.setTimerPreset(minutes: minutes, label: tag)
            }
        } label: {
            VStack(spacing: 1) {
                HStack(spacing: 3) {
                    if selected {
                        Circle()
                            .fill(timerAccent)
                            .frame(width: 4, height: 4)
                    }
                    Text(title)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(selected ? timerAccent : .white)
                }
                Text(tag)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(selected ? timerAccent : mutedInk)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? timerAccent.opacity(0.15) : NotchTheme.softSurface)
            )
        }
        .buttonStyle(NotchPressStyle(scale: 0.95))
    }

    private func adjustButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.82))
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(Color.white.opacity(0.09)))
        }
        .buttonStyle(NotchPressStyle())
    }

    private static let endTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()
}

// MARK: - Nothing OS Dot-Matrix Timer Graphic

private struct NothingTimerGraphic: View {
    let progress: Double
    let remaining: TimeInterval
    let isRunning: Bool
    let accent: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isRunning)) { ctx in
            let pulse = isRunning ? (0.5 + 0.5 * sin(ctx.date.timeIntervalSinceReferenceDate * 3.0)) : 0.25

            ZStack {
                // Soft LED ambient bloom
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [accent.opacity(0.20 * pulse + 0.06), Color.clear],
                            center: .center,
                            startRadius: 8,
                            endRadius: 72
                        )
                    )
                    .frame(width: 148, height: 148)

                // Dual concentric dot-matrix radial dial + orbital bead
                Canvas { c, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let rOuter = min(size.width, size.height) / 2 - 4
                    let rInner = rOuter - 10
                    let nodes = 48

                    for i in 0..<nodes {
                        let frac = Double(i) / Double(nodes)
                        let rad = CGFloat(Angle.degrees(frac * 360 - 90).radians)
                        let lit = frac <= progress
                        let isQuarter = (i % 12 == 0)

                        let ox = center.x + cos(rad) * rOuter
                        let oy = center.y + sin(rad) * rOuter
                        let dSize: CGFloat = isQuarter ? 3.4 : 2.2
                        let rect = CGRect(x: ox - dSize / 2, y: oy - dSize / 2, width: dSize, height: dSize)

                        if lit {
                            let isNearTip = abs(progress - frac) < 0.08
                            let color = isNearTip ? accent : Color.white.opacity(isQuarter ? 0.95 : 0.65)
                            c.fill(Path(ellipseIn: rect), with: .color(color))
                        } else {
                            c.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(isQuarter ? 0.16 : 0.07)))
                        }

                        // Secondary inner micro-dot ring every 2nd index
                        if i % 2 == 0 {
                            let ix = center.x + cos(rad) * rInner
                            let iy = center.y + sin(rad) * rInner
                            let iRect = CGRect(x: ix - 1.0, y: iy - 1.0, width: 2.0, height: 2.0)
                            c.fill(
                                Path(ellipseIn: iRect),
                                with: .color(lit ? accent.opacity(0.45) : Color.white.opacity(0.05))
                            )
                        }
                    }

                    if progress > 0.005 {
                        let tipRad = CGFloat(Angle.degrees(progress * 360 - 90).radians)
                        let tip = CGPoint(x: center.x + cos(tipRad) * rOuter, y: center.y + sin(tipRad) * rOuter)
                        c.fill(Path(ellipseIn: CGRect(x: tip.x - 6, y: tip.y - 6, width: 12, height: 12)), with: .color(accent.opacity(0.35)))
                        c.fill(Path(ellipseIn: CGRect(x: tip.x - 3, y: tip.y - 3, width: 6, height: 6)), with: .color(accent))
                    }
                }
                .frame(width: 144, height: 144)

                // Authentic 5×7 LED Dot-Matrix Digits centered inside dial
                DotMatrixDigits(
                    text: TimerStopwatchService.formatCompact(remaining),
                    dotSize: remaining >= 3600 ? 2.1 : 2.9,
                    dotSpacing: remaining >= 3600 ? 1.1 : 1.5,
                    charSpacing: remaining >= 3600 ? 3.5 : 5.0,
                    litColor: .white,
                    ghostColor: Color.white.opacity(0.07),
                    glowRadius: 2.6
                )
            }
        }
    }
}

// MARK: - Nothing OS Radar + Oscilloscope Stopwatch Graphic

private struct NothingStopwatchGraphic: View {
    let elapsed: TimeInterval
    let isRunning: Bool
    let accent: Color

    var body: some View {
        let formatted = TimerStopwatchService.formatChronograph(elapsed)
        let secFrac = elapsed.truncatingRemainder(dividingBy: 60.0) / 60.0

        ZStack {
            // Sweeping radar phosphor sector + 48-dot perimeter + live telemetry sine strip
            Canvas { c, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let rOuter = min(size.width, size.height) / 2 - 4

                // Phosphor sweep wedge
                if elapsed > 0 {
                    let endAngle = Angle.degrees(secFrac * 360 - 90)
                    let startAngle = Angle.degrees(secFrac * 360 - 90 - 52)
                    var wedge = Path()
                    wedge.move(to: center)
                    wedge.addArc(center: center, radius: rOuter - 5, startAngle: startAngle, endAngle: endAngle, clockwise: false)
                    wedge.closeSubpath()
                    c.fill(wedge, with: .color(accent.opacity(0.11)))
                }

                // 48 perimeter dot matrix bezel
                for i in 0..<48 {
                    let frac = Double(i) / 48.0
                    let rad = CGFloat(Angle.degrees(frac * 360 - 90).radians)
                    var dist = secFrac - frac
                    if dist < 0 { dist += 1.0 }
                    let trail = (elapsed > 0 && dist < 0.22) ? (1.0 - dist / 0.22) : 0.0
                    let isMajor = (i % 12 == 0)
                    let dSize: CGFloat = isMajor ? 3.2 : 2.1
                    let pt = CGPoint(x: center.x + cos(rad) * rOuter, y: center.y + sin(rad) * rOuter)
                    let color = trail > 0.05 ? accent.opacity(0.3 + 0.7 * trail) : Color.white.opacity(isMajor ? 0.22 : 0.08)
                    c.fill(Path(ellipseIn: CGRect(x: pt.x - dSize / 2, y: pt.y - dSize / 2, width: dSize, height: dSize)), with: .color(color))
                }

                // Leading radar orb
                if elapsed > 0 {
                    let tipRad = CGFloat(Angle.degrees(secFrac * 360 - 90).radians)
                    let tip = CGPoint(x: center.x + cos(tipRad) * rOuter, y: center.y + sin(tipRad) * rOuter)
                    c.fill(Path(ellipseIn: CGRect(x: tip.x - 5.5, y: tip.y - 5.5, width: 11, height: 11)), with: .color(accent.opacity(0.35)))
                    c.fill(Path(ellipseIn: CGRect(x: tip.x - 2.6, y: tip.y - 2.6, width: 5.2, height: 5.2)), with: .color(.white))
                }

                // Mini oscilloscope wave below digits
                let waveW: CGFloat = 76
                let waveY = center.y + 24
                let startX = center.x - waveW / 2
                var wave = Path()
                for step in 0...38 {
                    let t = CGFloat(step) / 38.0
                    let env = sin(t * .pi)
                    let amp: CGFloat = isRunning ? 5.5 : 1.0
                    let y = waveY + sin(t * 14 + CGFloat(elapsed * 9)) * amp * env
                    let x = startX + t * waveW
                    if step == 0 { wave.move(to: CGPoint(x: x, y: y)) }
                    else { wave.addLine(to: CGPoint(x: x, y: y)) }
                }
                c.stroke(wave, with: .color(accent.opacity(isRunning ? 0.85 : 0.25)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
            .frame(width: 144, height: 144)

            // Center 5×7 LED Dot-Matrix Readout
            VStack(spacing: 4) {
                DotMatrixDigits(
                    text: formatted.main,
                    dotSize: 2.7,
                    dotSpacing: 1.4,
                    charSpacing: 4.5,
                    litColor: .white,
                    ghostColor: Color.white.opacity(0.07),
                    glowRadius: 2.2
                )
                Text(formatted.centis)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(isRunning ? accent : Color.white.opacity(0.45))
            }
            .offset(y: -4)
        }
    }
}
