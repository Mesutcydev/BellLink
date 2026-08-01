import SwiftUI

struct ThemeColorEditorRow: View {
    let role: ThemeRole
    let color: ThemeColor
    let against: ThemeColor
    var showsContrast: Bool = true
    var onChange: (ThemeColor) -> Void
    var onUseRecommended: ((ThemeColor) -> Void)?

    @State private var hexText: String = ""
    @State private var pickerColor: Color = .blue

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(color.color)
                    .frame(width: 28, height: 28)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(role.displayName)
                        .font(.body)
                    if showsContrast {
                        let result = ContrastEngine.evaluate(foreground: contrastForeground, background: against)
                        Text(result.summary)
                            .font(.caption)
                            .foregroundStyle(result.passesAALarge ? Color.secondary : Theme.danger)
                    }
                }
                Spacer()
                ColorPicker(
                    role.displayName,
                    selection: Binding(
                        get: { pickerColor },
                        set: { newValue in
                            pickerColor = newValue
                            let next = ThemeColor(color: newValue)
                            hexText = next.hexString
                            onChange(next)
                        }
                    ),
                    supportsOpacity: true
                )
                .labelsHidden()
            }

            HStack(spacing: 8) {
                TextField("Hex", text: $hexText)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(.subheadline, design: .monospaced))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .onSubmit { commitHex() }

                Button("Set") { commitHex() }
                    .buttonStyle(.bordered)

                if showsContrast,
                   let onUseRecommended,
                   !ContrastEngine.evaluate(foreground: contrastForeground, background: against).passesAA {
                    Button("Use Recommended") {
                        let recommended: ThemeColor
                        if role == .accent || role == .drawerAccent {
                            recommended = ContrastEngine.recommendedAccent(current: color, against: against)
                        } else {
                            recommended = ContrastEngine.recommendedForeground(for: against, preferring: color)
                        }
                        pickerColor = recommended.color
                        hexText = recommended.hexString
                        onUseRecommended(recommended)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.interactive)
                    .font(.caption)
                }
            }

            if showsContrast,
               !ContrastEngine.evaluate(foreground: contrastForeground, background: against).passesAALarge {
                Text("Low contrast may make this hard to read.")
                    .font(.caption)
                    .foregroundStyle(Theme.danger)
            }
        }
        .padding(.vertical, 4)
        .onAppear {
            hexText = color.hexString
            pickerColor = color.color
        }
        .onChange(of: color) { _, newValue in
            hexText = newValue.hexString
            pickerColor = newValue.color
        }
    }

    private var contrastForeground: ThemeColor {
        switch role {
        case .userBubbleBackground, .assistantBubbleBackground, .composerBackground,
             .chatBackground, .toolbarBackground, .drawerBackground, .codeBackground, .chipFill:
            // For fills, evaluate typical text against the fill.
            return against
        default:
            return color
        }
    }

    private func commitHex() {
        guard let next = ThemeColor(validatedHex: hexText) else {
            // Keep the last valid value visible instead of silently replacing a
            // typo with black.
            hexText = color.hexString
            pickerColor = color.color
            return
        }
        hexText = next.hexString
        pickerColor = next.color
        onChange(next)
    }
}
