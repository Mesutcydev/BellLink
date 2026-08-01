import SwiftUI

/// Locally-style workspace: sidebar sits underneath; chat is a trailing rounded panel.
///
/// Everything is driven by a single `progress` (0…1). The sidebar does not slide
/// over the chat — the chat moves aside to reveal the navigation workspace.
struct BellWorkspaceContainer<Content: View>: View {
    @Binding var isOpen: Bool
    @ViewBuilder var content: () -> Content
    @ViewBuilder var sidebar: (_ progress: CGFloat) -> HistorySidebar

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var progress: CGFloat = 0
    @State private var isDragging = false
    @State private var isSettling = false
    @State private var dragStartProgress: CGFloat = 0
    @State private var dragAxis: HistoryDrawerDragAxis = .undecided
    @State private var settleGeneration = 0
    @State private var sidebarResetGeneration = 0

    private var isRTL: Bool { layoutDirection == .rightToLeft }
    private var leadingSign: CGFloat { isRTL ? -1 : 1 }

    var body: some View {
        GeometryReader { geo in
            let width = Self.sidebarWidth(for: geo.size.width, regular: sizeClass == .regular)
            let clamped = min(max(progress, 0), 1)
            let sidebarIsInteractive = isOpen && !isDragging && !isSettling && clamped > 0.99

            ZStack(alignment: isRTL ? .trailing : .leading) {
                // Sidebar is always mounted underneath the chat panel.
                sidebar(clamped)
                    // Recreate UIKit's List host after a close so a revealed
                    // swipe action cannot remain latched behind the chat panel.
                    .id(sidebarResetGeneration)
                    .frame(width: width, alignment: isRTL ? .trailing : .leading)
                    .frame(maxHeight: .infinity, alignment: isRTL ? .trailing : .leading)
                    .background(theme.drawerBackground.ignoresSafeArea())
                    // UIKit's List swipe recognizers must not join an in-flight
                    // edge pan or spring. Let rows become interactive only after
                    // the workspace has reached its stable open state.
                    .allowsHitTesting(sidebarIsInteractive)
                    .accessibilityHidden(!sidebarIsInteractive)
                    .zIndex(0)

                chatPanel(clamped: clamped, sidebarWidth: width, screenWidth: geo.size.width)
                    .zIndex(1)

                // When open, offset does not shrink the chat panel's layout hit box.
                // A dedicated peek strip owns dismiss/drag; the sidebar keeps the rest.
                if clamped > 0.55 {
                    peekDismissStrip(clamped: clamped, sidebarWidth: width, screenWidth: geo.size.width)
                        .zIndex(2)
                }

                // Keep the edge-pan strip mounted for the whole open gesture.
                // Tearing it down as soon as progress crosses ~0.02 cancels the
                // recognizer mid-swipe, leaves isDragging stuck, and freezes the
                // chat under an invisible mid-open overlay. Button open is fine
                // because it never touches this path.
                if (!isOpen && progress < 0.02) || isDragging {
                    HStack(spacing: 0) {
                        if isRTL {
                            Spacer(minLength: 0)
                                .allowsHitTesting(false)
                        }
                        LeadingEdgePanGesture(
                            onChanged: { tx in
                                beginInteractiveIfNeeded(from: 0)
                                progress = HistoryDrawerProgress.rubberBanded(tx / max(width, 1))
                            },
                            onEnded: { tx, vx in
                                finishFromEdgeOpen(width: width, translation: tx, velocity: vx)
                            },
                            isRightToLeft: isRTL
                        )
                        .frame(width: 22)
                        .padding(.top, 110)
                        .padding(.bottom, 200)
                        if !isRTL {
                            Spacer(minLength: 0)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(!isOpen || isDragging)
                    .zIndex(3)
                }
            }
            .environment(\.workspaceProgress, clamped)
            #if os(macOS)
            // Window controls must stay at the actual window edge while the
            // chat panel slides aside to reveal the history drawer.
            .overlay(alignment: .topLeading) {
                BellWindowControls()
                    .padding(.leading, 12)
                    .safeAreaPadding(.top)
                    .zIndex(10)
            }
            #endif
        }
        .onAppear {
            progress = isOpen ? 1 : 0
        }
        .onChange(of: isOpen) { _, open in
            // Programmatic open/close (toolbar button) must win over a stuck drag.
            if isDragging {
                isDragging = false
                dragAxis = .undecided
            }
            let target: CGFloat = open ? 1 : 0
            guard abs(progress - target) > 0.04 else { return }
            animateProgress(to: target, opening: open)
        }
        .accessibilityAction(.escape) {
            if isOpen || progress > 0.2 {
                settle(open: false)
            }
        }
    }

    // MARK: - Chat panel

    @ViewBuilder
    private func chatPanel(clamped: CGFloat, sidebarWidth: CGFloat, screenWidth: CGFloat) -> some View {
        let offset = sidebarWidth * clamped
        let availableWidth = max(screenWidth - offset, 0)

        content()
            // The chat pane owns only the visible width. Keeping a full-width
            // view here made the drawer look like a second rounded window and
            // pushed the title/composer out of the pane when it opened.
            .frame(width: availableWidth)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .background(theme.chatBackground)
            .offset(x: leadingSign * offset)
            .overlay(alignment: isRTL ? .trailing : .leading) {
                if clamped > 0.01 {
                    Rectangle()
                        .fill(theme.separator.opacity(0.5))
                        .frame(width: 0.5)
                        .allowsHitTesting(false)
                }
            }
            // Offset keeps the layout hit box in place — disable chat hits once the
            // drawer owns the leading region so New conversation / rows stay tappable.
            .allowsHitTesting(clamped <= 0.55)
            // Mid-open: full-panel dismiss/drag while sidebar hits are still gated.
            .overlay {
                if clamped > 0.08 && clamped <= 0.55 {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { settle(open: false) }
                        .gesture(panelDrag(width: sidebarWidth))
                }
            }
            .accessibilityHidden(clamped > 0.85)
    }

    /// Trailing chat peek only — dismiss + close-drag without covering the sidebar.
    @ViewBuilder
    private func peekDismissStrip(clamped: CGFloat, sidebarWidth: CGFloat, screenWidth: CGFloat) -> some View {
        let peekWidth = max(screenWidth - sidebarWidth * clamped, 88)
        HStack(spacing: 0) {
            if !isRTL {
                Spacer(minLength: 0)
                    .allowsHitTesting(false)
            }
            Color.clear
                .frame(width: peekWidth)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { settle(open: false) }
                .gesture(panelDrag(width: sidebarWidth))
            if isRTL {
                Spacer(minLength: 0)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Close sidebar")
        .accessibilityHint("Return to the current conversation")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default) {
            settle(open: false)
        }
    }

    // MARK: - Gestures

    private func panelDrag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { value in
                let dx = isRTL ? -value.translation.width : value.translation.width
                let dy = value.translation.height

                if dragAxis == .undecided {
                    if abs(dx) > abs(dy) * 1.2 && abs(dx) > 8 {
                        dragAxis = .horizontal
                        beginInteractiveIfNeeded(from: min(max(progress, 0), 1))
                    } else if abs(dy) > 12 {
                        dragAxis = .vertical
                    }
                }

                guard dragAxis == .horizontal else { return }
                // Dragging chat toward leading closes (negative dx).
                let raw = dragStartProgress + dx / max(width, 1)
                progress = HistoryDrawerProgress.rubberBanded(raw)
            }
            .onEnded { value in
                let axis = dragAxis
                dragAxis = .undecided
                guard axis == .horizontal || isDragging else { return }

                let dx = isRTL ? -value.translation.width : value.translation.width
                let vx = isRTL ? -value.velocity.width : value.velocity.width
                finishFromCloseDrag(width: width, translation: dx, velocity: vx)
            }
    }

    private func beginInteractiveIfNeeded(from current: CGFloat) {
        guard !isDragging else { return }
        isDragging = true
        isSettling = false
        dragStartProgress = current
        settleGeneration += 1
    }

    private func finishFromEdgeOpen(width: CGFloat, translation: CGFloat, velocity: CGFloat) {
        guard isDragging || translation > 0 || abs(velocity) > 0 else {
            dragAxis = .undecided
            return
        }
        isDragging = false
        dragAxis = .undecided
        let projected = (translation + velocity * 0.12) / max(width, 1)
        settle(open: projected > 0.42 || velocity > 720)
    }

    private func finishFromCloseDrag(width: CGFloat, translation: CGFloat, velocity: CGFloat) {
        isDragging = false
        dragAxis = .undecided
        let projected = dragStartProgress + (translation + velocity * 0.12) / max(width, 1)
        if velocity < -720 {
            settle(open: false)
            return
        }
        settle(open: projected > 0.42 || velocity > 720)
    }

    // MARK: - Animation

    private func spring(forOpening open: Bool) -> Animation {
        if reduceMotion {
            return .easeOut(duration: 0.16)
        }
        return .spring(duration: open ? 0.38 : 0.34, bounce: 0.06)
    }

    private func settle(open: Bool) {
        if open {
            ConversationStore.shared.loadAll()
        }
        if open != isOpen {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        animateProgress(to: open ? 1 : 0, opening: open)
        isOpen = open
    }

    private func animateProgress(to value: CGFloat, opening: Bool) {
        settleGeneration += 1
        let generation = settleGeneration
        isSettling = true
        if !opening {
            sidebarResetGeneration += 1
        }
        withAnimation(spring(forOpening: opening)) {
            progress = value
        }
        let duration = reduceMotion ? 0.18 : 0.45
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            guard generation == settleGeneration, !isDragging else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                progress = value
                isSettling = false
            }
        }
    }

    /// Compact, readable navigation rail capped near 300 pt; keeps a useful chat peek.
    static func sidebarWidth(for available: CGFloat, regular: Bool = false) -> CGFloat {
        if regular {
            return min(max(available * 0.28, 280), 320)
        }
        let cap: CGFloat = available >= 430 ? 300 : 292
        let proposed = min(available * 0.32, cap)
        // Ensure trailing chat peek is at least ~88 pt.
        let maxWidth = available - 88
        return min(max(proposed, 252), maxWidth)
    }
}

// MARK: - Programmatic open/close

enum WorkspaceMotion {
    @MainActor
    static func settle(_ isOpen: Binding<Bool>, open: Bool, reduceMotion: Bool) {
        if open {
            ConversationStore.shared.loadAll()
        }
        if open != isOpen.wrappedValue {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        let spring: Animation = reduceMotion
            ? .easeOut(duration: 0.16)
            : .spring(duration: open ? 0.38 : 0.34, bounce: 0.06)
        withAnimation(spring) {
            isOpen.wrappedValue = open
        }
    }
}

/// Compatibility alias for existing call sites.
typealias HistoryDrawerMotion = WorkspaceMotion
