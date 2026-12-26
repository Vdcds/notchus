import AppKit
import ApplicationServices
import AVFoundation
import Carbon.HIToolbox
import Foundation
import Speech

@MainActor
@Observable
final class DictationService {
    var isRecording: Bool = false
    var liveTranscript: String = ""
    var statusMessage: String? = nil
    var waveformLevels: [CGFloat] = Array(repeating: 0.12, count: 9)
    var needsAccessibilityForAutoPaste: Bool = false

    @ObservationIgnored private var audioEngine = AVAudioEngine()
    @ObservationIgnored private var speechRecognizer: SFSpeechRecognizer?
    @ObservationIgnored private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var recognitionTask: SFSpeechRecognitionTask?
    @ObservationIgnored private var lastCommittedText: String = ""
    @ObservationIgnored private var statusDismissTask: Task<Void, Never>?

    init() {
        speechRecognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    }

    func toggleDictation() {
        if isRecording {
            stopAndInsert()
        } else {
            startDictation()
        }
    }

    func startDictation() {
        guard !isRecording else { return }
        statusDismissTask?.cancel()
        statusMessage = nil
        needsAccessibilityForAutoPaste = false

        Task { @MainActor in
            let micOK = await requestMicrophonePermission()
            guard micOK else {
                showTransientStatus("Microphone access denied in System Settings")
                return
            }

            let speechOK = await requestSpeechPermission()
            guard speechOK else {
                showTransientStatus("Speech Recognition access denied")
                return
            }

            beginAudioAndRecognition()
        }
    }

    private func requestMicrophonePermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { cont in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    cont.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }

    private func requestSpeechPermission() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { cont in
                SFSpeechRecognizer.requestAuthorization { status in
                    cont.resume(returning: status == .authorized)
                }
            }
        default:
            return false
        }
    }

    private func beginAudioAndRecognition() {
        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            showTransientStatus("Speech recognizer unavailable")
            return
        }

        cleanupEngine()

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if #available(macOS 13.0, *) {
            request.addsPunctuation = true
        }
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        recognitionRequest = request

        liveTranscript = ""
        waveformLevels = Array(repeating: 0.14, count: 9)

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            showTransientStatus("No microphone input available")
            return
        }

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            request.append(buffer)

            // Compute normalized RMS level for reactive waveform in notch
            let level = Self.computeRMSLevel(buffer: buffer)
            Task { @MainActor [weak self] in
                guard let self, self.isRecording else { return }
                var next = self.waveformLevels
                next.removeFirst()
                next.append(level)
                self.waveformLevels = next
            }
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isRecording = true
        } catch {
            cleanupEngine()
            showTransientStatus("Mic start failed: \(error.localizedDescription)")
            return
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    if !text.isEmpty {
                        self.liveTranscript = text
                    }
                }
                if error != nil && self.isRecording {
                    // Gracefully keep whatever was transcribed so far
                    if self.liveTranscript.isEmpty {
                        self.cleanupEngine()
                        self.isRecording = false
                    }
                }
            }
        }
    }

    func stopAndInsert() {
        guard isRecording else { return }
        let finalText = liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        cleanupEngine()
        isRecording = false
        waveformLevels = Array(repeating: 0.12, count: 9)

        guard !finalText.isEmpty else {
            liveTranscript = ""
            return
        }

        lastCommittedText = finalText
        insertAtActiveCursor(finalText)
    }

    func cancel() {
        cleanupEngine()
        isRecording = false
        liveTranscript = ""
        waveformLevels = Array(repeating: 0.12, count: 9)
        statusMessage = nil
    }

    private func cleanupEngine() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    // MARK: - Insert Text at Focused Cursor (Preserving User Clipboard)

    private func insertAtActiveCursor(_ text: String) {
        let pasteboard = NSPasteboard.general
        let savedItems: [[NSPasteboard.PasteboardType: Data]] = (pasteboard.pasteboardItems ?? []).map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type] = data
                }
            }
            return dict
        }

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        if AXIsProcessTrusted() {
            needsAccessibilityForAutoPaste = false
            // Synthesize Cmd+V into the currently focused app (Notchus never stole focus!)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                Self.sendCommandV()

                // Restore the user's previous clipboard shortly after paste completes
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                    if !savedItems.isEmpty {
                        pasteboard.clearContents()
                        for entry in savedItems {
                            let newItem = NSPasteboardItem()
                            for (type, data) in entry {
                                newItem.setData(data, forType: type)
                            }
                            pasteboard.writeObjects([newItem])
                        }
                    }
                }
            }
            showTransientStatus("Inserted at cursor")
        } else {
            // Keep on clipboard if Accessibility isn't granted yet
            needsAccessibilityForAutoPaste = true
            showTransientStatus("Copied — press ⌘V (or enable Accessibility for auto-type)")
        }
    }

    private nonisolated static func sendCommandV() {
        guard let src = CGEventSource(stateID: .hidSystemState) else { return }
        let vKey = CGKeyCode(kVK_ANSI_V)
        guard let keyDown = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: false) else {
            return
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    private nonisolated static func computeRMSLevel(buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let channelData = buffer.floatChannelData?[0] else { return 0.12 }
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return 0.12 }
        var sum: Float = 0
        for i in 0..<frameCount {
            let s = channelData[i]
            sum += s * s
        }
        let rms = sqrt(sum / Float(frameCount))
        // Map typical voice RMS (0.005 ... 0.18) smoothly to 0.12 ... 1.0
        let scaled = min(1.0, max(0.12, CGFloat(rms) * 8.5))
        return scaled
    }

    private func showTransientStatus(_ msg: String) {
        statusDismissTask?.cancel()
        statusMessage = msg
        statusDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.statusMessage = nil
            }
        }
    }
}
