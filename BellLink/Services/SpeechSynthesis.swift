import Foundation
import AVFoundation
import OSLog

/// Speaks assistant responses. Only one utterance plays at a time.
@MainActor
final class SpeechSynthesis: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = SpeechSynthesis()

    @Published private(set) var speakingMessageID: UUID?
    @Published var includeCodeBlocks = false
    @Published var rate: Float = AVSpeechUtteranceDefaultSpeechRate

    private let synthesizer = AVSpeechSynthesizer()
    private let log = Logger(subsystem: "uk.mesut.ApiChatLite", category: "SpeechSynthesis")

    private override init() {
        super.init()
        synthesizer.delegate = self
    }

    var isSpeaking: Bool { speakingMessageID != nil }

    func isSpeaking(messageID: UUID) -> Bool {
        speakingMessageID == messageID
    }

    func toggle(messageID: UUID, text: String) {
        if speakingMessageID == messageID {
            stop()
            return
        }
        speak(messageID: messageID, text: text)
    }

    func speak(messageID: UUID, text: String) {
        stop()
        let spoken = Self.prepareForSpeech(text, includeCode: includeCodeBlocks)
        guard !spoken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            log.error("audio session: \(error.localizedDescription, privacy: .public)")
        }

        let utterance = AVSpeechUtterance(string: spoken)
        utterance.rate = rate
        utterance.pitchMultiplier = 1.0
        speakingMessageID = messageID
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        speakingMessageID = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func restart(messageID: UUID, text: String) {
        stop()
        speak(messageID: messageID, text: text)
    }

    /// Strip code fences unless opted in; drop light markdown noise.
    static func prepareForSpeech(_ text: String, includeCode: Bool) -> String {
        var result = text
        if !includeCode {
            result = result.replacingOccurrences(
                of: #"```[\s\S]*?```"#,
                with: " ",
                options: .regularExpression
            )
        }
        result = result.replacingOccurrences(of: #"#{1,6}\s*"#, with: "", options: .regularExpression)
        result = result.replacingOccurrences(of: #"[*_`~]+"#, with: "", options: .regularExpression)
        result = result.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.speakingMessageID = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.speakingMessageID = nil
        }
    }
}
