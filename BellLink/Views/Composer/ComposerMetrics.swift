import SwiftUI

enum ComposerMetrics {
    /// Screen margins around the floating composer.
    static let horizontalMargin: CGFloat = 14
    static let textSidePadding: CGFloat = 14
    static let editorTopPadding: CGFloat = 10
    static let editorBottomPadding: CGFloat = 0
    /// Extra writing-canvas insets applied only after the composer expands.
    /// The collapsed pill keeps its compact alignment with the adjacent controls.
    static let expandedTextHorizontalInset: CGFloat = 10
    static let expandedTextTopInset: CGFloat = 10
    static let controlRowPadding: CGFloat = 10
    static let controlSpacing: CGFloat = 8
    static let controlSize: CGFloat = 44
    /// Secondary controls look lighter while retaining a 44-point hit region.
    static let secondaryControlVisualSize: CGFloat = 40
    static let primarySize: CGFloat = 44
    static let attachmentChipHeight: CGFloat = 48
    static let attachmentRowVerticalPadding: CGFloat = 6
    static let attachmentRowHeight: CGFloat =
        attachmentChipHeight + attachmentRowVerticalPadding * 2

    /// Card height is content-driven: chrome + however tall the text actually is.
    /// Nothing here is a % of screen, and focusing never jumps to a fixed slab.
    static let editorLineHeight: CGFloat = 22

    /// Single-line well kept mounted in the collapsed pill.
    static let collapsedEditorHeight: CGFloat = 34
    /// A compact two-line writing canvas that grows with the draft instead of
    /// taking a large fixed slab as soon as the keyboard appears.
    static let focusedEditorHeight: CGFloat = 52
    /// Past this the editor scrolls internally instead of growing.
    static let editorMaximumHeight: CGFloat = 168

    /// Fixed chrome around the editor once expanded: editor padding + control row.
    static let expandedChrome: CGFloat =
        editorTopPadding + editorBottomPadding + controlRowHeight + controlRowPadding

    /// Single-row pill: just the control row and its padding.
    static let collapsedHeight: CGFloat = controlRowPadding * 2 + controlRowHeight
    static let unavailableHeight: CGFloat = collapsedHeight
    /// Focused with no text — a roomy writing canvas plus bottom controls.
    static let focusedEmptyHeight: CGFloat = expandedChrome + focusedEditorHeight
    static let expandedMaxHeight: CGFloat = expandedChrome + editorMaximumHeight
    /// Dictation is a transient control mode, not an editor canvas.
    static let recordingHeight: CGFloat = collapsedHeight
    /// Compact draft preview when the keyboard is dismissed but text remains.
    static let draftPreviewHeight: CGFloat = expandedChrome + editorLineHeight * 2

    static let collapsedCornerRadius: CGFloat = 28
    static let expandedCornerRadius: CGFloat = 28

    /// The composer stays subordinate to the transcript. Portrait usually only
    /// needs this clamp when attachments and a long draft are both present.
    static let portraitMaximumHeightRatio: CGFloat = 0.30
    static let landscapeMaximumHeightRatio: CGFloat = 0.42

    static let controlRowHeight: CGFloat = primarySize

    static func controlChrome(hasAttachments: Bool) -> CGFloat {
        controlRowPadding * 2
            + controlRowHeight
            + (hasAttachments ? attachmentRowHeight : 0)
    }

    static func collapsedCardHeight(hasAttachments: Bool) -> CGFloat {
        max(collapsedHeight, controlChrome(hasAttachments: hasAttachments))
    }

    static func cornerRadius(expanded: Bool) -> CGFloat {
        expanded ? expandedCornerRadius : collapsedCornerRadius
    }
}

enum ComposerControlPolicy {
    static func showsVoiceControl(
        draftIsEmpty: Bool,
        isRunning: Bool,
        isUnavailable: Bool
    ) -> Bool {
        draftIsEmpty && !isRunning && !isUnavailable
    }
}
