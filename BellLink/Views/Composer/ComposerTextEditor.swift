import SwiftUI
#if os(iOS)
import UIKit
#endif

struct ComposerTextEditor: View {
    @Binding var draft: String
    @FocusState.Binding var focused: Bool
    let placeholder: String
    let editorHeight: CGFloat
    let ink: Color
    var placeholderColor: Color = Color.secondary
    var accent: Color = Theme.interactive
    var isEnabled: Bool = true
    let presentation: ComposerPresentationController

    @State private var measuredWidth: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isCompact: Bool {
        editorHeight <= ComposerMetrics.collapsedEditorHeight + 1
    }

    private var textAlignment: Alignment {
        isCompact ? .leading : .topLeading
    }

    private let textStyle: Font = .body

    private var horizontalTextInset: CGFloat {
        isCompact ? 0 : ComposerMetrics.expandedTextHorizontalInset
    }

    private var topTextInset: CGFloat {
        isCompact ? 0 : ComposerMetrics.expandedTextTopInset
    }

    private var measurementFont: UIFont {
        #if os(iOS)
        UIFont.preferredFont(
            forTextStyle: .body,
            compatibleWith: UITraitCollection(
                preferredContentSizeCategory: dynamicTypeSize.uiContentSizeCategory
            )
        )
        #else
        NSFont.preferredFont(forTextStyle: .body, options: [:])
        #endif
    }

    var body: some View {
        ZStack(alignment: textAlignment) {
            // Width probe only. Height is derived from string metrics instead of a
            // layout preference: the composer animates its height, so reading height
            // back out of layout would feed the animation its own output and spin.
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .onAppear { updateWidth(geo.size.width) }
                            .onChange(of: geo.size.width) { _, width in
                                updateWidth(width)
                            }
                    }
                )

            // Always mounted — disabling keeps the field's identity stable so the
            // responder is never torn down and rebuilt mid-update.
            TextField("", text: $draft, axis: .vertical)
                .font(textStyle)
                .foregroundStyle(ink)
                .tint(accent)
                .textFieldStyle(.plain)
                .lineLimit(isCompact ? 1...1 : 1...40)
                .focused($focused)
                .disabled(!isEnabled)
                .padding(.horizontal, horizontalTextInset)
                .padding(.top, topTextInset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: textAlignment)
                .accessibilityLabel(placeholder)
                .accessibilityHidden(!isEnabled)

            // Placeholder drawn above the field so disabled/empty states stay readable.
            if draft.isEmpty {
                Text(placeholder)
                    .font(textStyle)
                    .foregroundStyle(placeholderColor)
                    .padding(.horizontal, horizontalTextInset)
                    .padding(.top, topTextInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: textAlignment)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: editorHeight, maxHeight: editorHeight, alignment: textAlignment)
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture {
            guard isEnabled else { return }
            focused = true
        }
        .onChange(of: draft) { _, _ in publishHeight() }
        .onChange(of: isCompact) { _, _ in publishHeight() }
        .onChange(of: dynamicTypeSize) { _, _ in publishHeight() }
    }

    private func updateWidth(_ width: CGFloat) {
        guard width > 0, abs(width - measuredWidth) > 0.5 else { return }
        measuredWidth = width
        publishHeight()
    }

    private func publishHeight() {
        guard measuredWidth > 0 else { return }
        let font = measurementFont
        presentation.textHeightChanged(
            Self.measure(
                draft,
                width: max(measuredWidth - horizontalTextInset * 2, 1),
                font: font
            ),
            lineHeight: ceil(font.ascender - font.descender + font.leading)
        )
    }

    static func measure(_ text: String, width: CGFloat, fontSize: CGFloat = 17) -> CGFloat {
        measure(text, width: width, font: UIFont.systemFont(ofSize: fontSize))
    }

    static func measure(_ text: String, width: CGFloat, font: UIFont) -> CGFloat {
        let sample = text.isEmpty ? " " : text
        let rect = (sample as NSString).boundingRect(
            with: CGSize(width: max(width, 1), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font],
            context: nil
        )
        return ceil(rect.height)
    }
}

#if os(iOS)
private extension DynamicTypeSize {
    var uiContentSizeCategory: UIContentSizeCategory {
        switch self {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        @unknown default: .large
        }
    }
}
#endif
