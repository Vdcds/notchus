import SwiftUI

struct TeleprompterView: View {
    @Bindable var state: NotchState
    @State private var measuredTextHeight: CGFloat = 240
    @State private var dragOrigin: CGFloat?

    private var prompt: TeleprompterService { state.teleprompter }

    private var maxScrollOffset: CGFloat {
        max(0, measuredTextHeight - 14 - CGFloat(prompt.fontSize) * 1.25)
    }

    var body: some View {
        VStack(spacing: 8) {
            if prompt.isEditing {
                editorView
            } else {
                prompterView
            }

            controlBar
        }
        .onDisappear {
            prompt.pause()
        }
    }

    // MARK: - Studio Camera-Aligned Teleprompter

    private var prompterView: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !prompt.isPlaying)) { context in
            GeometryReader { geo in
                ZStack(alignment: .top) {
                    // Subtle eye-line focus guide right underneath the MacBook camera lens
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(NotchTheme.accent.opacity(0.10))
                        .overlay(alignment: .leading) { Capsule().fill(NotchTheme.accent).frame(width: 3) }
                        .frame(height: CGFloat(prompt.fontSize) * 1.55)
                        .offset(y: 12)

                    // Scrolling Script Text
                    Text(prompt.scriptText.isEmpty ? "Choose Edit or paste a script to begin." : prompt.scriptText)
                        .font(.system(size: CGFloat(prompt.fontSize), weight: .medium, design: .default))
                        .lineSpacing(5)
                        .foregroundStyle(Color.white.opacity(0.95))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .top)
                        .padding(.horizontal, 18)
                        .padding(.top, 14)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(
                            GeometryReader { textGeo in
                                Color.clear
                                    .onAppear { measuredTextHeight = textGeo.size.height }
                                    .onChange(of: textGeo.size.height) { _, h in measuredTextHeight = h }
                                    .onChange(of: prompt.scriptText) { _, _ in measuredTextHeight = textGeo.size.height }
                                    .onChange(of: prompt.fontSize) { _, _ in measuredTextHeight = textGeo.size.height }
                            }
                        )
                        .offset(y: -prompt.scrollOffset)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                .clipped()
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .white, location: 0.14),
                            .init(color: .white, location: 0.78),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { value in
                            state.isInteractingWithControl = true
                            if dragOrigin == nil { dragOrigin = prompt.scrollOffset }
                            let target = (dragOrigin ?? 0) - value.translation.height
                            prompt.nudge(by: target - prompt.scrollOffset, maxOffset: maxScrollOffset)
                        }
                        .onEnded { _ in
                            dragOrigin = nil
                            state.isInteractingWithControl = false
                        }
                )
                .onTapGesture {
                    prompt.togglePlay()
                    if prompt.isPlaying {
                        state.isPinned = true
                    }
                }
                .onChange(of: maxScrollOffset) { _, maximum in
                    prompt.nudge(by: 0, maxOffset: maximum)
                }
                .onChange(of: context.date) { _, now in
                    if prompt.isPlaying {
                        prompt.tick(now: now, maxOffset: maxScrollOffset)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Inline Script Editor

    private var editorView: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Script")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(NotchTheme.secondaryText)
                Spacer()
                Button("Paste Clipboard") {
                    prompt.pasteFromClipboard()
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(NotchTheme.accent)
                .buttonStyle(NotchPressStyle())
            }

            TextEditor(text: Binding(
                get: { prompt.scriptText },
                set: { prompt.scriptText = $0 }
            ))
            .font(.system(size: 12, weight: .regular))
            .foregroundStyle(.white)
            .scrollContentBackground(.hidden)
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Sleek Bottom Controls

    private var controlBar: some View {
        HStack(spacing: 10) {
            // Play / Pause + Restart
            Button {
                prompt.togglePlay()
                if prompt.isPlaying {
                    state.isPinned = true
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: prompt.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 11.5, weight: .bold))
                    Text(prompt.isPlaying ? "Pause" : "Play")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(prompt.isPlaying ? Color.white : NotchTheme.accent)
                )
            }
            .buttonStyle(NotchPressStyle())

            HoverIconButton(symbol: "arrow.counterclockwise", size: 11.5, helpText: "Restart Script") {
                prompt.restart()
            }

            // Speed control
            HStack(spacing: 4) {
                Button {
                    prompt.speedPointsPerSecond = max(10, prompt.speedPointsPerSecond - 6)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(NotchTheme.secondaryText)
                        .frame(width: 23, height: 23)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(NotchPressStyle())

                Text(prompt.speedLabel)
                    .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.86))
                    .frame(width: 30)

                Button {
                    prompt.speedPointsPerSecond = min(90, prompt.speedPointsPerSecond + 6)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(NotchTheme.secondaryText)
                        .frame(width: 23, height: 23)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(NotchPressStyle())
            }
            .help("Scroll Speed")

            // Font size control
            HStack(spacing: 3) {
                Button {
                    prompt.fontSize = max(12, prompt.fontSize - 1.5)
                } label: {
                    Text("A−")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(NotchTheme.subtleText)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2.5)
                }
                .buttonStyle(NotchPressStyle())

                Button {
                    prompt.fontSize = min(24, prompt.fontSize + 1.5)
                } label: {
                    Text("A+")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(NotchTheme.secondaryText)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2.5)
                }
                .buttonStyle(NotchPressStyle())
            }
            .background(Capsule().fill(Color.white.opacity(0.06)))

            Spacer()

            // Slim / Standard height toggle
            HoverIconButton(
                symbol: prompt.isCompactEyeLine ? "arrow.up.left.and.arrow.down.right" : "rectangle.compress.vertical",
                size: 11.5,
                active: prompt.isCompactEyeLine,
                helpText: prompt.isCompactEyeLine ? "Expand Reading View" : "Slim Eye-Line Strip"
            ) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                    prompt.isCompactEyeLine.toggle()
                }
            }

            // Paste clipboard shortcut
            if !prompt.isEditing {
                HoverIconButton(symbol: "doc.on.clipboard", size: 11.5, helpText: "Paste Script from Clipboard") {
                    prompt.pasteFromClipboard()
                }
            }

            // Edit / Done toggle
            Button {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                    if !prompt.isEditing {
                        prompt.pause()
                        state.isPinned = true
                    }
                    prompt.isEditing.toggle()
                }
                if prompt.isEditing {
                    state.requestKeyboardFocus()
                } else {
                    state.releaseKeyboardFocus()
                }
            } label: {
                Text(prompt.isEditing ? "Done" : "Edit")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(prompt.isEditing ? NotchTheme.accent : NotchTheme.secondaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(NotchPressStyle())
        }
    }
}
