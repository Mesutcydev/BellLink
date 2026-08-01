import SwiftUI

/// Coherent product presentation for the bottom composer.
enum ComposerPresentationState: Equatable {
    case unavailable
    case collapsed
    case focused
    case expanded
    case generating
    case recording
}

/// Single source of truth for composer presentation. No chat business logic.
@MainActor
final class ComposerPresentationController: ObservableObject {
    @Published private(set) var state: ComposerPresentationState = .collapsed
    @Published var measuredTextHeight: CGFloat = ComposerMetrics.editorLineHeight
    @Published private(set) var measuredLineHeight: CGFloat = ComposerMetrics.editorLineHeight

    private(set) var isEditorFocused = false
    private(set) var isGenerating = false
    private(set) var isRecording = false
    private(set) var draftIsEmpty = true
    private(set) var hasConnectedProvider = true

    func sync(
        focused: Bool,
        isRunning: Bool,
        isRecording: Bool,
        draftIsEmpty: Bool,
        hasConnectedProvider: Bool
    ) {
        self.hasConnectedProvider = hasConnectedProvider
        // Provider-empty: never keep keyboard focus.
        let effectiveFocused = hasConnectedProvider ? focused : false
        isEditorFocused = effectiveFocused
        isGenerating = isRunning
        self.isRecording = isRecording
        self.draftIsEmpty = draftIsEmpty
        let next = Self.resolve(
            focused: effectiveFocused,
            isRunning: isRunning,
            isRecording: isRecording,
            draftIsEmpty: draftIsEmpty,
            hasConnectedProvider: hasConnectedProvider
        )
        // Publishing an unchanged state still re-runs the whole composer, including
        // the text field's UIKit update. Callers sync from many change handlers, so
        // only announce real transitions.
        guard next != state else { return }
        state = next
    }

    static func resolve(
        focused: Bool,
        isRunning: Bool,
        isRecording: Bool,
        draftIsEmpty: Bool,
        hasConnectedProvider: Bool
    ) -> ComposerPresentationState {
        guard hasConnectedProvider else { return .unavailable }
        if isRecording { return .recording }
        if isRunning && !focused { return .generating }
        if focused {
            return draftIsEmpty ? .focused : .expanded
        }
        if !draftIsEmpty { return .expanded }
        return .collapsed
    }

    /// Editor column is visible above the control row.
    var showsExpandedEditor: Bool {
        switch state {
        case .focused, .expanded:
            return true
        case .unavailable, .collapsed, .generating, .recording:
            return false
        }
    }

    var isVisuallyExpanded: Bool { showsExpandedEditor }

    func textHeightChanged(
        _ height: CGFloat,
        lineHeight: CGFloat = ComposerMetrics.editorLineHeight
    ) {
        let nextLineHeight = max(lineHeight, 1)
        if abs(nextLineHeight - measuredLineHeight) > 0.5 {
            measuredLineHeight = nextLineHeight
        }
        let next = min(
            max(height, ComposerMetrics.editorLineHeight),
            ComposerMetrics.editorMaximumHeight
        )
        guard abs(next - measuredTextHeight) > 0.5 else { return }
        measuredTextHeight = next
    }

    func didSend(stillFocused: Bool) {
        if abs(measuredTextHeight - ComposerMetrics.editorLineHeight) > 0.5 {
            measuredTextHeight = ComposerMetrics.editorLineHeight
        }
        draftIsEmpty = true
        let focused = hasConnectedProvider && stillFocused
        isEditorFocused = focused
        let next = Self.resolve(
            focused: focused,
            isRunning: isGenerating,
            isRecording: isRecording,
            draftIsEmpty: true,
            hasConnectedProvider: hasConnectedProvider
        )
        guard next != state else { return }
        state = next
    }

    /// Editor well height only — never derived from the full composer frame.
    func editorHeight(
        availableHeight: CGFloat,
        hasAttachments: Bool = false,
        isLandscape: Bool = false
    ) -> CGFloat {
        let focusedMinimum = min(
            max(ComposerMetrics.focusedEditorHeight, measuredLineHeight * 2),
            ComposerMetrics.editorMaximumHeight
        )
        let desired: CGFloat
        switch state {
        case .unavailable, .collapsed, .generating:
            desired = ComposerMetrics.collapsedEditorHeight
        case .recording:
            desired = ComposerMetrics.collapsedEditorHeight
        case .focused:
            desired = focusedMinimum
        case .expanded:
            if !isEditorFocused {
                // Draft preview — short.
                let previewMinimum = max(
                    ComposerMetrics.editorLineHeight * 2,
                    measuredLineHeight * 2
                )
                desired = min(
                    max(measuredTextHeight, previewMinimum),
                    max(64, previewMinimum)
                )
            } else {
                desired = clamp(
                    measuredTextHeight,
                    min: focusedMinimum,
                    max: ComposerMetrics.editorMaximumHeight
                )
            }
        }

        guard availableHeight > 0, showsExpandedEditor else {
            return desired
        }

        let attachmentBoost = hasAttachments ? ComposerMetrics.attachmentRowHeight : 0
        let maximumHeightRatio = isLandscape
            ? ComposerMetrics.landscapeMaximumHeightRatio
            : ComposerMetrics.portraitMaximumHeightRatio
        let minimumExpandedHeight = ComposerMetrics.expandedChrome
            + attachmentBoost
            + measuredLineHeight
        let totalCap = max(
            availableHeight * maximumHeightRatio,
            minimumExpandedHeight
        )
        let editorCap = max(
            measuredLineHeight,
            totalCap - ComposerMetrics.expandedChrome - attachmentBoost
        )
        return min(desired, editorCap)
    }

    /// Total composer card height — content-aware and bounded against the
    /// workspace so attachments and long drafts preserve transcript space.
    func resolvedHeight(
        hasAttachments: Bool,
        availableHeight: CGFloat,
        isLandscape: Bool
    ) -> CGFloat {
        let attachmentBoost: CGFloat = hasAttachments ? ComposerMetrics.attachmentRowHeight : 0
        let editor = editorHeight(
            availableHeight: availableHeight,
            hasAttachments: hasAttachments,
            isLandscape: isLandscape
        )

        let raw: CGFloat
        switch state {
        case .unavailable:
            raw = ComposerMetrics.unavailableHeight

        case .collapsed, .generating:
            raw = ComposerMetrics.collapsedCardHeight(hasAttachments: hasAttachments)

        case .recording:
            // Attachment chips are hidden behind the recording controls, so they
            // must not reserve invisible vertical space.
            raw = ComposerMetrics.recordingHeight

        case .focused:
            raw = ComposerMetrics.expandedChrome + editor + attachmentBoost

        case .expanded:
            // Chrome plus the editor's own content height, so the card tracks the
            // text line by line in both the focused and draft-preview cases.
            raw = ComposerMetrics.expandedChrome + editor + attachmentBoost
        }

        return raw
    }

    private func clamp(_ value: CGFloat, min lower: CGFloat, max upper: CGFloat) -> CGFloat {
        Swift.min(Swift.max(value, lower), Swift.max(lower, upper))
    }
}
