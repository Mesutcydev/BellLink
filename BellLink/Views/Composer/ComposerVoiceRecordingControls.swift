import SwiftUI

struct VoiceRecordingControls: View {
    let ink: Color
    let controlFill: Color
    let reduceMotion: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        HStack(spacing: ComposerMetrics.controlSpacing) {
            Button(action: onCancel) {
                ZStack {
                    Circle()
                        .fill(controlFill)
                        .overlay {
                            Circle()
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.7)
                        }
                        .frame(
                            width: ComposerMetrics.secondaryControlVisualSize,
                            height: ComposerMetrics.secondaryControlVisualSize
                        )

                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(ink)
                }
                .frame(width: ComposerMetrics.controlSize, height: ComposerMetrics.controlSize)
                .contentShape(Circle())
            }
            .buttonStyle(ComposerCircularButtonStyle())
            .accessibilityLabel("Cancel dictation")

            HStack(spacing: 8) {
                Image(systemName: "waveform")
                    .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                    .foregroundStyle(Theme.danger)
                    Text("Listening…")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(ink)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)

            Button(action: onConfirm) {
                Image(systemName: "checkmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(GlassChrome.pepperOnYellow)
                    .frame(width: ComposerMetrics.primarySize, height: ComposerMetrics.primarySize)
                    .background(GlassChrome.pepperYellow, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(ComposerCircularButtonStyle())
            .accessibilityLabel("Confirm dictation")
        }
        .padding(.horizontal, ComposerMetrics.textSidePadding)
        .padding(.vertical, ComposerMetrics.controlRowPadding)
    }
}
