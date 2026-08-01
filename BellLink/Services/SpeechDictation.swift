import Foundation
import Speech
import AVFoundation
import OSLog

@MainActor
final class SpeechDictation: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var transcript = ""
    @Published private(set) var completedTranscript: String?
    @Published var lastError: String?

    private let log = Logger(subsystem: "uk.mesut.ApiChatLite", category: "Speech")
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var sessionGeneration = 0
    private let recognizer = SFSpeechRecognizer(locale: Locale.current)

    var isAvailable: Bool {
        recognizer?.isAvailable == true
    }

    func requestPermissions() async -> Bool {
        let speech = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status == .authorized)
            }
        }
        guard speech else {
            lastError = "Speech recognition permission is required for dictation."
            return false
        }
        let mic = await AVAudioApplication.requestRecordPermission()
        if !mic {
            lastError = "Microphone permission is required for dictation."
        }
        return mic
    }

    func toggle(appendingTo existing: String) async {
        if isRecording {
            stop()
            return
        }
        guard await requestPermissions() else { return }
        start(seed: existing)
    }

    private func start(seed: String) {
        stop()
        let generation = sessionGeneration
        completedTranscript = nil
        guard let recognizer, recognizer.isAvailable else {
            lastError = "Speech recognition is unavailable right now."
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if #available(iOS 17, *) {
            request.addsPunctuation = true
        }
        self.request = request

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            lastError = "Could not start audio session."
            log.error("audio session: \(error.localizedDescription, privacy: .public)")
            stop()
            return
        }

        let input = audioEngine.inputNode
        // On macOS, outputFormat(forBus:) can still report the speaker format
        // when there is no microphone/default input device. Installing a tap
        // with that format raises an Objective-C exception inside AVFAudio, so
        // validate the actual input side before touching the tap API.
        let format = input.inputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            lastError = "No microphone input is available. Connect or enable a microphone and try again."
            log.error("No usable microphone input format was available.")
            stop()
            return
        }

        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.request?.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            lastError = "Microphone failed to start."
            stop()
            return
        }

        isRecording = true
        transcript = seed
        let prefix = seed.trimmingCharacters(in: .whitespacesAndNewlines)
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                guard self.sessionGeneration == generation else { return }
                if let result {
                    let spoken = result.bestTranscription.formattedString
                    if prefix.isEmpty {
                        self.transcript = spoken
                    } else {
                        self.transcript = prefix + (prefix.hasSuffix(" ") ? "" : " ") + spoken
                    }
                }
                if error != nil || result?.isFinal == true {
                    // Publish an explicit terminal value before leaving recording
                    // state; SwiftUI may otherwise coalesce the final partial and
                    // the stop notification into one update.
                    self.completedTranscript = self.transcript
                    self.stop()
                }
            }
        }
    }

    func stop() {
        sessionGeneration &+= 1
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        // Removing a tap is safe when no tap exists and also cleans up the
        // installTap-success/start-failure path.
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
