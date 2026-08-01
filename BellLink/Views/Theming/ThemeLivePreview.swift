import SwiftUI

/// Compact chat chrome preview for Theme Studio — not a full ChatView rebuild.
struct ThemeLivePreview: View {
    let theme: AppTheme
    var colorScheme: ColorScheme
    var backgroundImage: UIImage?

    var body: some View {
        let resolved = ResolvedTheme(
            from: theme,
            dark: colorScheme == .dark,
            increaseContrast: false,
            reduceTransparency: false,
            backgroundImage: backgroundImage
        )

        VStack(spacing: 0) {
            HStack {
                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(resolved.toolbarForeground)
                Spacer()
                Text("Preview")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(resolved.toolbarForeground)
                Spacer()
                Image(systemName: "ellipsis")
                    .foregroundStyle(resolved.toolbarForeground)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background {
                BellGlassBarBackground(
                    tint: resolved.toolbarBackground,
                    separator: resolved.separator,
                    tintOpacity: 0.28,
                    reduceTransparency: false
                )
            }

            ZStack {
                ChatBackgroundView(
                    theme: resolved,
                    colorSchemeOverride: colorScheme
                )
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Spacer(minLength: 40)
                        Text("How’s the contrast?")
                            .font(.caption)
                            .foregroundStyle(resolved.userBubbleForeground)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                resolved.userBubbleBackground,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }
                    Text("Looks good — accent and bubbles stay readable.")
                        .font(.caption)
                        .foregroundStyle(resolved.assistantBubbleForeground)
                        .padding(.horizontal, 4)
                    Text("let ratio = 4.5")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(resolved.codeForeground)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            resolved.codeBackground,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                    Spacer(minLength: 0)
                }
                .padding(12)
            }

            HStack(spacing: 8) {
                Text("Message")
                    .font(.caption)
                    .foregroundStyle(resolved.composerForeground.opacity(0.55))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        resolved.composerBackground,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                Circle()
                    .fill(resolved.accent)
                    .frame(width: 28, height: 28)
                    .overlay {
                        Image(systemName: "arrow.up")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(resolved.accentOnAccent)
                    }
            }
            .padding(10)
            .background {
                BellGlassBarBackground(
                    tint: resolved.toolbarBackground,
                    separator: resolved.separator,
                    tintOpacity: 0.28,
                    reduceTransparency: false
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .frame(height: 220)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Live theme preview")
    }
}
