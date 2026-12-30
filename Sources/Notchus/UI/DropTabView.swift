import AppKit
import SwiftUI

struct DropTabView: View {
    @Bindable var state: NotchState

    private var drop: FileDropService { state.fileDrop }

    var body: some View {
        ZStack {
            if drop.items.isEmpty {
                emptyWorkbenchView
                    .transition(.opacity.combined(with: .scale(scale: 0.985)))
            } else {
                stagedWorkbenchView
                    .transition(.opacity.combined(with: .scale(scale: 0.985)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            if drop.isDragTargeted && !drop.items.isEmpty {
                dragTargetOverlay
                    .transition(.opacity)
            }
        }
        .animation(NotchMotion.tabSwitch, value: drop.items.isEmpty)
        .animation(NotchMotion.micro, value: drop.isDragTargeted)
        .onAppear {
            drop.refreshRecentScreenshots()
        }
    }

    // MARK: - Empty State (Universal Drop Zone + Recent Screenshots Strip)

    private var emptyWorkbenchView: some View {
        VStack(spacing: 10) {
            // Universal Drop Well
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(drop.isDragTargeted ? NotchTheme.accent.opacity(0.22) : Color.white.opacity(0.07))
                        .frame(width: 48, height: 48)
                    Image(systemName: drop.isDragTargeted ? "arrow.down.circle.fill" : "tray.and.arrow.down.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(drop.isDragTargeted ? NotchTheme.accent : .white)
                        .scaleEffect(drop.isDragTargeted ? 1.12 : 1.0)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(drop.isDragTargeted ? "Release to drop in notch" : "Drop any file here")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(drop.isDragTargeted ? NotchTheme.accent : .white)

                    Text("Excel, PDF, Photo, Video, Audio, JSON — processed 100% locally")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(NotchTheme.subtleText)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        typeTag("XLSX", color: NotchTheme.emerald)
                        typeTag("PDF", color: NotchTheme.coral)
                        typeTag("IMG", color: NotchTheme.accent)
                        typeTag("VID", color: NotchTheme.purple)
                        typeTag("JSON", color: NotchTheme.amber)
                    }
                    .padding(.top, 2)
                }

                Spacer(minLength: 4)

                VStack(spacing: 6) {
                    Button {
                        drop.pickFiles { open in
                            state.isInteractingWithControl = open
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Choose")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(.black)
                        .frame(width: 86, height: 27)
                        .background(NotchTheme.accent, in: Capsule())
                    }
                    .buttonStyle(NotchPressStyle())

                    Button {
                        drop.pasteFromClipboard()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 10.5, weight: .medium))
                            Text("Paste")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(.white)
                        .frame(width: 86, height: 25)
                        .background(NotchTheme.softSurfaceHover, in: Capsule())
                    }
                    .buttonStyle(NotchPressStyle())
                    .help("Paste file, copied screenshot, or JSON from clipboard")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(drop.isDragTargeted ? NotchTheme.accent.opacity(0.11) : NotchTheme.graphite)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        drop.isDragTargeted ? NotchTheme.accent : Color.white.opacity(0.14),
                        style: StrokeStyle(lineWidth: drop.isDragTargeted ? 1.5 : 1.0, dash: [6, 4])
                    )
            )

            if let err = drop.errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(NotchTheme.amber)
                    Text(err)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                    Spacer()
                    Button {
                        drop.errorMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(NotchTheme.subtleText)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(NotchTheme.amber.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            }

            // Recent Screenshots Strip
            recentScreenshotsSection
        }
    }

    private var recentScreenshotsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(NotchTheme.accent)
                Text("Recent Screenshots")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                if !drop.recentScreenshots.isEmpty {
                    Text("\(drop.recentScreenshots.count)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(NotchTheme.subtleText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
                Spacer()
                Text("Click for tools · Drag anywhere")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(NotchTheme.subtleText)
                Button {
                    drop.refreshRecentScreenshots(force: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(NotchTheme.secondaryText)
                        .frame(width: 22, height: 22)
                        .background(Color.white.opacity(0.07), in: Circle())
                }
                .buttonStyle(NotchPressStyle())
                .help("Refresh recent screenshots")
            }
            .padding(.horizontal, 2)

            if drop.isLoadingScreenshots && drop.recentScreenshots.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Scanning macOS screenshots…")
                        .font(.system(size: 11.5))
                        .foregroundStyle(NotchTheme.subtleText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            } else if drop.recentScreenshots.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 14))
                        .foregroundStyle(NotchTheme.subtleText)
                    Text("No recent screenshots found in \(ScreenshotLibrary.folder.lastPathComponent)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(NotchTheme.subtleText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(drop.recentScreenshots) { shot in
                            ScreenshotCard(item: shot) {
                                drop.selectScreenshot(shot)
                            }
                            .contextMenu {
                                Button("Open in Drop Workbench") {
                                    drop.selectScreenshot(shot)
                                }
                                Button("Copy Image") {
                                    if let img = NSImage(contentsOf: shot.url) {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.writeObjects([shot.url as NSURL, img])
                                    }
                                }
                                Button("Reveal in Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([shot.url])
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                }
                .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
                )
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Staged File Workbench (Left File Card + Right Actions / Result)

    private var stagedWorkbenchView: some View {
        HStack(spacing: 10) {
            leftFileColumn
                .frame(width: 194)

            rightActionColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var leftFileColumn: some View {
        VStack(spacing: 7) {
            if let primary = drop.items.first {
                VStack(alignment: .leading, spacing: 8) {
                    // Preview + Category Pill
                    HStack(spacing: 10) {
                        fileThumbnailBox(primary, size: 48)
                            .draggable(primary.url)
                            .help("Drag file straight into another app")

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(drop.items.count > 1 ? "\(drop.items.count) FILES" : primary.category.badgeLabel)
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(accentColor(for: primary.category), in: Capsule())

                                if drop.items.count == 1 && !primary.ext.isEmpty {
                                    Text(".\(primary.ext)")
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(NotchTheme.subtleText)
                                }
                            }

                            Text(drop.items.count > 1 ? drop.primaryCategoryLabel : primary.name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .truncationMode(.middle)
                        }
                    }

                    // Size + live metadata
                    VStack(alignment: .leading, spacing: 2) {
                        if drop.items.count == 1 {
                            HStack(spacing: 5) {
                                Text(primary.formattedSize)
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(NotchTheme.secondaryText)
                                if let meta = primary.metadataSummary {
                                    Text("·")
                                        .foregroundStyle(NotchTheme.subtleText)
                                    Text(meta)
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(NotchTheme.accent)
                                        .lineLimit(1)
                                }
                            }
                        } else {
                            let total = drop.items.reduce(Int64(0)) { $0 + $1.sizeBytes }
                            Text("Total \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(NotchTheme.accent)

                            ScrollView(.vertical, showsIndicators: false) {
                                VStack(spacing: 3) {
                                    ForEach(drop.items) { item in
                                        HStack(spacing: 5) {
                                            Image(systemName: item.category.symbol)
                                                .font(.system(size: 9))
                                                .foregroundStyle(NotchTheme.subtleText)
                                            Text(item.name)
                                                .font(.system(size: 10, weight: .medium))
                                                .foregroundStyle(.white.opacity(0.84))
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                            Spacer(minLength: 2)
                                            Button {
                                                drop.removeItem(item)
                                            } label: {
                                                Image(systemName: "xmark")
                                                    .font(.system(size: 8, weight: .bold))
                                                    .foregroundStyle(NotchTheme.subtleText)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                                    }
                                }
                            }
                            .frame(maxHeight: 58)
                        }
                    }

                    Spacer(minLength: 0)

                    // Quick controls: +Add / Reveal / Clear
                    HStack(spacing: 5) {
                        Button {
                            drop.pickFiles { open in
                                state.isInteractingWithControl = open
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "plus")
                                    .font(.system(size: 9.5, weight: .bold))
                                Text("Add")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 24)
                            .background(NotchTheme.softSurfaceHover, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(NotchPressStyle())
                        .help("Add more files (or hold ⌥ while dropping)")

                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting(drop.items.map(\.url))
                        } label: {
                            Image(systemName: "finder")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(NotchTheme.secondaryText)
                                .frame(width: 26, height: 24)
                                .background(NotchTheme.softSurface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(NotchPressStyle())
                        .help("Reveal in Finder")

                        Button {
                            drop.clearItems()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(NotchTheme.coral)
                                .frame(width: 26, height: 24)
                                .background(NotchTheme.coral.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(NotchPressStyle())
                        .help("Clear staged files")
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.6)
                )
            }

            // Compact Recent Screenshots switcher at bottom of left column
            if !drop.recentScreenshots.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Screenshots")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(NotchTheme.subtleText)
                        Spacer()
                        Text("Click / ⌥+Click")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(NotchTheme.subtleText.opacity(0.75))
                    }
                    HStack(spacing: 5) {
                        ForEach(drop.recentScreenshots.prefix(4)) { shot in
                            Button {
                                let append = NSEvent.modifierFlags.contains(.option)
                                drop.selectScreenshot(shot, append: append)
                            } label: {
                                Group {
                                    if let img = shot.thumbnail {
                                        Image(nsImage: img)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                    } else {
                                        Color.white.opacity(0.08)
                                    }
                                }
                                .frame(width: 40, height: 28)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(
                                            drop.items.contains(where: { $0.url == shot.url }) ? NotchTheme.accent : Color.white.opacity(0.12),
                                            lineWidth: drop.items.contains(where: { $0.url == shot.url }) ? 1.4 : 0.5
                                        )
                                )
                            }
                            .buttonStyle(NotchPressStyle(scale: 0.94))
                            .draggable(shot.url)
                            .help("\(shot.name) (⌥+click to add to batch)")
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
        }
    }

    private var rightActionColumn: some View {
        VStack(spacing: 8) {
            if drop.isProcessing {
                processingCard
            } else if let result = drop.lastResult {
                resultCard(result)
            } else {
                actionGridPanel
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var processingCard: some View {
        VStack(spacing: 10) {
            ProgressView()
                .controlSize(.regular)
                .tint(NotchTheme.accent)
            Text(drop.activeActionTitle ?? "Processing…")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
            Text("Running 100% locally on your Mac")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(NotchTheme.subtleText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(NotchTheme.accent.opacity(0.28), lineWidth: 0.8)
        )
    }

    private func resultCard(_ result: FileActionResult) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(NotchTheme.emerald)

                VStack(alignment: .leading, spacing: 1) {
                    Text(result.headline)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(result.detail)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(NotchTheme.subtleText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Spacer(minLength: 4)

                Button {
                    drop.lastResult = nil
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 9.5, weight: .bold))
                        Text("Tools")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(NotchTheme.secondaryText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(Color.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(NotchPressStyle())
            }

            // Size savings pill if applicable
            if let badge = result.savingsBadge {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(NotchTheme.accent)
                    Text(badge)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(NotchTheme.accent)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(NotchTheme.accent.opacity(0.14), in: Capsule())
            }

            // Text preview (OCR / Markdown / TypeScript / SHA-256 / Base64) OR Draggable Output File Chip
            if let text = result.copiedText, !text.isEmpty {
                ScrollView(.vertical, showsIndicators: true) {
                    Text(text.prefix(1800))
                        .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.88))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
                )
            } else if let url = result.primaryURL {
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                        .resizable()
                        .frame(width: 30, height: 30)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(url.lastPathComponent)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text("Drag this chip into Slack, Chrome, Figma or Finder")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(NotchTheme.accent)
                    }

                    Spacer()

                    Image(systemName: "hand.draw")
                        .font(.system(size: 13))
                        .foregroundStyle(NotchTheme.accent.opacity(0.85))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(NotchTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(NotchTheme.accent.opacity(0.35), style: StrokeStyle(lineWidth: 0.9, dash: [4, 3]))
                )
                .draggable(url)
                .onTapGesture(count: 2) {
                    drop.openResultWithDefaultApp()
                }
                Spacer(minLength: 0)
            }

            // Action Buttons Row
            HStack(spacing: 7) {
                Button {
                    drop.copyResultToClipboard()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: drop.copiedFeedback ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .semibold))
                        Text(drop.copiedFeedback ? "Copied!" : "Copy")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(drop.copiedFeedback ? NotchTheme.emerald : NotchTheme.accent, in: Capsule())
                }
                .buttonStyle(NotchPressStyle())

                if !result.outputURLs.isEmpty {
                    Button {
                        drop.revealResultInFinder()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "folder")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("Reveal")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .background(NotchTheme.softSurfaceHover, in: Capsule())
                    }
                    .buttonStyle(NotchPressStyle())

                    SharePickerButton(items: result.outputURLs) {
                        HStack(spacing: 4) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("Share")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .background(NotchTheme.softSurfaceHover, in: Capsule())
                    }

                    Button {
                        drop.useResultAsInput()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("Chain")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundStyle(NotchTheme.accent)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(NotchTheme.accent.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(NotchPressStyle())
                    .help("Use this output as input for another tool")
                }

                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(NotchTheme.emerald.opacity(0.32), lineWidth: 0.8)
        )
    }

    private var actionGridPanel: some View {
        VStack(alignment: .leading, spacing: 7) {
            // Top Header + Group Filter Pills
            HStack(spacing: 6) {
                Text("\(drop.primaryCategoryLabel) Actions")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)

                Spacer(minLength: 4)

                HStack(spacing: 2) {
                    ForEach(drop.availableGroups) { group in
                        let selected = drop.selectedGroup == group
                        Button {
                            withAnimation(NotchMotion.micro) {
                                drop.selectedGroup = group
                            }
                        } label: {
                            Text(group.rawValue)
                                .font(.system(size: 10, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? .black : NotchTheme.secondaryText)
                                .padding(.horizontal, 7)
                                .frame(height: 21)
                                .background(selected ? NotchTheme.accent : Color.clear, in: Capsule())
                        }
                        .buttonStyle(NotchPressStyle())
                    }
                }
                .padding(2)
                .background(NotchTheme.graphite, in: Capsule())
            }

            if let err = drop.errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(NotchTheme.coral)
                    Text(err)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                    Spacer()
                    Button {
                        drop.errorMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(NotchTheme.subtleText)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(NotchTheme.coral.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
            }

            // 2-column grid of tailored tools
            ScrollView(.vertical, showsIndicators: false) {
                let columns = [
                    GridItem(.flexible(), spacing: 7),
                    GridItem(.flexible(), spacing: 7)
                ]
                LazyVGrid(columns: columns, spacing: 7) {
                    ForEach(drop.filteredActions) { action in
                        ActionTileButton(action: action, tint: accentColor(for: action.accent)) {
                            drop.runAction(action)
                        }
                    }
                }
                .padding(.bottom, 2)
            }
        }
    }

    // MARK: - Drag Overlay when files are already staged

    private var dragTargetOverlay: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black.opacity(0.76))
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(NotchTheme.accent, style: StrokeStyle(lineWidth: 1.6, dash: [6, 4]))
            VStack(spacing: 6) {
                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(NotchTheme.accent)
                Text("Drop to inspect file")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Hold ⌥ Option while dropping to add to current batch")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(NotchTheme.subtleText)
            }
        }
    }

    // MARK: - Visual Helpers

    private func fileThumbnailBox(_ item: DroppedFileItem, size: CGFloat) -> some View {
        ZStack {
            if let thumb = item.thumbnail, item.category == .image || item.category == .pdf || item.category == .video {
                Image(nsImage: thumb)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(accentColor(for: item.category).opacity(0.18))
                    .frame(width: size, height: size)
                    .overlay(
                        Image(systemName: item.category.symbol)
                            .font(.system(size: size * 0.42, weight: .semibold))
                            .foregroundStyle(accentColor(for: item.category))
                    )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
        )
    }

    private func typeTag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundStyle(color)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: Capsule())
    }

    private func accentColor(for accent: FileActionAccent) -> Color {
        switch accent {
        case .mint: return NotchTheme.accent
        case .amber: return NotchTheme.amber
        case .coral: return NotchTheme.coral
        case .sky: return Color(red: 0.45, green: 0.78, blue: 1.0)
        case .purple: return NotchTheme.purple
        }
    }

    private func accentColor(for category: DroppedFileCategory) -> Color {
        switch category {
        case .image: return NotchTheme.accent
        case .pdf: return NotchTheme.coral
        case .spreadsheet: return NotchTheme.emerald
        case .json: return NotchTheme.amber
        case .video: return NotchTheme.purple
        case .audio: return Color(red: 0.45, green: 0.78, blue: 1.0)
        case .document: return Color(red: 0.64, green: 0.80, blue: 1.0)
        case .archive: return NotchTheme.amber
        case .folder, .other: return Color.white.opacity(0.78)
        }
    }
}

// MARK: - Tactile Action Tile

private struct ActionTileButton: View {
    let action: FileAction
    let tint: Color
    let onTap: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 9) {
                Image(systemName: action.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 28, height: 28)
                    .background(tint.opacity(hovered ? 0.24 : 0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(action.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(action.subtitle)
                        .font(.system(size: 9.8, weight: .medium))
                        .foregroundStyle(NotchTheme.subtleText)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(hovered ? NotchTheme.raised : NotchTheme.graphite)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(hovered ? tint.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 0.7)
            )
        }
        .buttonStyle(NotchPressStyle(scale: 0.975))
        .onHover { hovered = $0 }
        .animation(NotchMotion.micro, value: hovered)
    }
}

// MARK: - Draggable Recent Screenshot Thumbnail Card

private struct ScreenshotCard: View {
    let item: DroppedFileItem
    let onSelect: () -> Void
    @State private var hovered = false

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    var body: some View {
        Button(action: onSelect) {
            ZStack(alignment: .bottomLeading) {
                if let img = item.thumbnail {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 98, height: 66)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(width: 98, height: 66)
                        .overlay(
                            Image(systemName: "photo")
                                .foregroundStyle(NotchTheme.subtleText)
                        )
                }

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.78)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                HStack(spacing: 3) {
                    Text(Self.relativeFormatter.localizedString(for: item.modified, relativeTo: Date()))
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if hovered {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(NotchTheme.accent)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
            }
            .frame(width: 98, height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(hovered ? NotchTheme.accent : Color.white.opacity(0.14), lineWidth: hovered ? 1.3 : 0.6)
            )
            .scaleEffect(hovered ? 1.03 : 1.0)
        }
        .buttonStyle(NotchPressStyle(scale: 0.95))
        .draggable(item.url)
        .onHover { hovered = $0 }
        .animation(NotchMotion.micro, value: hovered)
        .help("\(item.name) · Click for tools or drag anywhere")
    }
}

// MARK: - Native macOS Share Sheet / AirDrop Button

private struct SharePickerButton<Label: View>: View {
    let items: [URL]
    @ViewBuilder let label: () -> Label
    @State private var anchorView: NSView?

    var body: some View {
        Button {
            guard let anchorView, !items.isEmpty else { return }
            let picker = NSSharingServicePicker(items: items)
            picker.show(relativeTo: anchorView.bounds, of: anchorView, preferredEdge: .minY)
        } label: {
            label()
        }
        .buttonStyle(NotchPressStyle())
        .background(AnchorViewFinder(view: $anchorView))
        .help("Share or AirDrop")
    }

    private struct AnchorViewFinder: NSViewRepresentable {
        @Binding var view: NSView?
        func makeNSView(context: Context) -> NSView {
            let v = NSView()
            DispatchQueue.main.async { self.view = v }
            return v
        }
        func updateNSView(_ nsView: NSView, context: Context) {}
    }
}
