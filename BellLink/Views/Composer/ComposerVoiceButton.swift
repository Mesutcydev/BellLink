import SwiftUI

struct ComposerVoiceButton: View {
    let isRecording: Bool
    let ink: Color
    let fill: Color
    let reduceMotion: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(isRecording ? Theme.danger.opacity(0.16) : fill)
                    .overlay {
                        Circle()
                            .strokeBorder(
                                isRecording ? Theme.danger.opacity(0.35) : Color.primary.opacity(0.08),
                                lineWidth: 0.7
                            )
                    }
                    .frame(
                        width: ComposerMetrics.secondaryControlVisualSize,
                        height: ComposerMetrics.secondaryControlVisualSize
                    )

                Image(systemName: isRecording ? "waveform" : "mic.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(isRecording ? Theme.danger : ink)
                    .symbolEffect(.variableColor.iterative, isActive: isRecording && !reduceMotion)
            }
            .frame(width: ComposerMetrics.controlSize, height: ComposerMetrics.controlSize)
            .contentShape(Circle())
        }
        .buttonStyle(ComposerCircularButtonStyle())
        .accessibilityLabel(isRecording ? "Stop dictation" : "Start dictation")
    }
}
