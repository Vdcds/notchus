import SwiftUI

struct TeleprompterView: View {
    @Bindable var state: NotchState
    @State private var measuredTextHeight: CGFloat = 240
    @State private var viewportHeight: CGFloat = 130

    private var prompt: TeleprompterService { state.teleprompter }

    private var maxScrollOffset: CGFloat {
        max(0, measuredTextHeight - viewportHeight * 0.45)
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
                        .fill(Color.white.opacity(0.055))
                        .frame(height: CGFloat(prompt.fontSize) * 1.55)
                        .offset(y: 12)

                    // Scrolling Script Text
                    Text(prompt.scriptText.isEmpty ? "Tap Edit or Paste to load your script..." : prompt.scriptText)
                        .font(.system(size: CGFloat(prompt.fontSize), weight: .medium, design: .default))
                        .lineSpacing(5)
                        .foregroundStyle(Color.white.opacity(0.95))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .top)
                        .padding(.horizontal, 18)
                        .padding(.top, 14)
                        .padding(.bottom, geo.size.height * 0.65)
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
                            prompt.nudge(by: -value.translation.height * 0.08, maxOffset: maxScrollOffset)
                        }
                        .onEnded { _ in
                            state.isInteractingWithControl = false
                        }
                )
                .onTapGesture {
                    prompt.togglePlay()
                    if prompt.isPlaying {
                        state.isPinned = true
                    }
                }
                .onAppear {
                    viewportHeight = geo.size.height
                }
                .onChange(of: geo.size.height) { _, h in
                    viewportHeight = h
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
                Text("Teleprompter Script")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(NotchTheme.secondaryText)
                Spacer()
                Button("Paste Clipboard") {
                    prompt.pasteFromClipboard()
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(NotchTheme.appleBlue)
                .buttonStyle(.plain)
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
                        .font(.system(size: 10.5, weight: .bold))
                    Text(prompt.isPlaying ? "Pause" : "Prompt")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(prompt.isPlaying ? .black : .white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(
                    Capsule()
                        .fill(prompt.isPlaying ? Color.white : NotchTheme.appleBlue)
                )
            }
            .buttonStyle(.plain)

            HoverIconButton(symbol: "arrow.counterclockwise", size: 10.5, helpText: "Restart Script") {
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
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)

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
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            .help("Scroll Speed")

            // Font size control
            HStack(spacing: 3) {
                Button {
                    prompt.fontSize = max(12, prompt.fontSize - 1.5)
                } label: {
                    Text("A-")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(NotchTheme.subtleText)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2.5)
                }
                .buttonStyle(.plain)

                Button {
                    prompt.fontSize = min(24, prompt.fontSize + 1.5)
                } label: {
                    Text("A+")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(NotchTheme.secondaryText)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2.5)
                }
                .buttonStyle(.plain)
            }
            .background(Capsule().fill(Color.white.opacity(0.06)))

            Spacer()

            // Slim / Standard height toggle
            HoverIconButton(
                symbol: prompt.isCompactEyeLine ? "arrow.up.left.and.arrow.down.right" : "rectangle.compress.vertical",
                size: 10.5,
                active: prompt.isCompactEyeLine,
                helpText: prompt.isCompactEyeLine ? "Expand Reading View" : "Slim Eye-Line Strip"
            ) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                    prompt.isCompactEyeLine.toggle()
                }
            }

            // Paste clipboard shortcut
            if !prompt.isEditing {
                HoverIconButton(symbol: "doc.on.clipboard", size: 10.5, helpText: "Paste Script from Clipboard") {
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
            } label: {
                Text(prompt.isEditing ? "Done" : "Edit")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(prompt.isEditing ? NotchTheme.appleBlue : NotchTheme.secondaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
        }
    }
}
