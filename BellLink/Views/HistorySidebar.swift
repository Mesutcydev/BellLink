import SwiftUI

/// Navigation sidebar revealed when the chat panel slides aside.
struct HistorySidebar: View {
    @ObservedObject var engine: AgentEngine
    @ObservedObject private var store = ConversationStore.shared
    var progress: CGFloat = 1
    var onClose: () -> Void
    var onShowSettings: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.resolvedTheme) private var theme

    @State private var renameTarget: SavedConversation?
    @State private var renameText = ""
    @State private var query = ""
    @State private var isSearching = false
    @State private var showArchived = false

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            if isSearching {
                searchHeader
            } else {
                header
            }

            recentsList
                .opacity(bodyOpacity)

            bottomBar
                .opacity(footerOpacity)
        }
        // Parallax: sidebar drifts trailing as the drawer opens, adding depth
        // without an extra layer. ~10pt at full open; none when closed.
        .offset(x: reduceMotion ? 0 : 10 * (1 - progress))
        .background(theme.drawerBackground)
        .safeAreaPadding(.top)
        .safeAreaPadding(.bottom)
        .alert("Rename Conversation", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Title", text: $renameText)
            Button("Cancel", role: .cancel) { renameTarget = nil }
            Button("Save") { commitRename() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Chats")
    }

    // MARK: - Staging

    private var bodyOpacity: Double {
        Double(HistoryDrawerProgress.normalized(progress, from: 0.12, to: 0.55))
    }

    private var footerOpacity: Double {
        Double(HistoryDrawerProgress.normalized(progress, from: 0.35, to: 0.85))
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(Theme.appShortName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button {
                onShowSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 32, height: 32)
                    .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(BellToolbarIconButtonStyle())
            .accessibilityLabel("Settings")
            .disabled(progress < 0.55)
            .opacity(progress < 0.55 ? 0.45 : 1)
        }
        #if os(macOS)
        .padding(.leading, 76)
        #else
        .padding(.leading, 22)
        #endif
        .padding(.trailing, 12)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background {
            BellTitlebarGlassBackground(
                tint: theme.drawerBackground,
                separator: theme.separator,
                tintOpacity: colorScheme == .dark ? 0.12 : 0.08,
                reduceTransparency: theme.reduceTransparency
            )
        }
    }

    private var searchHeader: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .font(.body)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(theme.chipFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Button("Cancel") {
                withAnimation(reduceMotion ? .easeOut(duration: 0.12) : Theme.snappy) {
                    isSearching = false
                    query = ""
                }
            }
            .font(.body.weight(.medium))
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    // MARK: - List

    private var recentsList: some View {
        List {
            Section {
                newConversationRow
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 2, leading: 12, bottom: 2, trailing: 12))
                    .listRowSeparator(.hidden)

                    if showsEmptyRecentsPlaceholder {
                    VStack(alignment: .leading, spacing: 4) {
                        Image(systemName: query.isEmpty ? "bubble.left.and.bubble.right" : "magnifyingglass")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(theme.secondaryLabel)
                        Text(query.isEmpty ? "No conversations yet" : emptyPlaceholderText)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(theme.drawerForeground)
                        if query.isEmpty {
                            Text("New chats will appear here.")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.secondaryLabel)
                        }
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 4)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }

            if !pinnedFiltered.isEmpty {
                Section {
                    ForEach(pinnedFiltered) { conversation in
                        conversationRow(conversation)
                    }
                } header: {
                    sectionHeader("Pinned", systemImage: "pin.fill")
                }
            }

            if !recentFiltered.isEmpty || (query.isEmpty && !store.savedConversations.isEmpty && pinnedFiltered.isEmpty) {
                Section {
                    if recentFiltered.isEmpty && query.isEmpty {
                        Text("No recent chats")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    } else {
                        ForEach(recentFiltered) { conversation in
                            conversationRow(conversation)
                        }
                    }
                } header: {
                    sectionHeader("Recents", systemImage: nil)
                }
            }

            if !archivedFiltered.isEmpty || (!store.archivedConversations.isEmpty && query.isEmpty) {
                Section {
                    if query.isEmpty {
                        Button {
                            withAnimation(reduceMotion ? .easeOut(duration: 0.12) : Theme.snappy) {
                                showArchived.toggle()
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(showArchived ? "Hide archived" : "Show archived")
                                    .font(.subheadline.weight(.medium))
                                Text("\(store.archivedConversations.count)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(theme.chipFill, in: Capsule())
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .rotationEffect(.degrees(showArchived ? 90 : 0))
                            }
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 2, leading: 12, bottom: 2, trailing: 12))
                        .listRowSeparator(.hidden)
                        .accessibilityLabel(showArchived ? "Hide archived chats" : "Show archived chats")
                    }

                    if showArchived || !query.isEmpty {
                        ForEach(archivedFiltered) { conversation in
                            conversationRow(conversation)
                        }
                    }
                } header: {
                    sectionHeader("Archived", systemImage: "archivebox")
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private func conversationRow(_ conversation: SavedConversation) -> some View {
        SidebarConversationRow(
            conversation: conversation,
            isCurrent: conversation.id == engine.conversationID,
            relativeDate: Self.relativeFormatter.localizedString(
                for: conversation.date,
                relativeTo: Date()
            ),
            modelName: conversation.modelID.map { ModelDisplayName.shortFriendly($0) }
        ) {
            UISelectionFeedbackGenerator().selectionChanged()
            engine.load(conversation)
            onClose()
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 2, leading: 12, bottom: 2, trailing: 12))
        .listRowSeparator(.hidden)
        .contextMenu { conversationContextMenu(conversation) }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if conversation.isArchived {
                Button {
                    store.setArchived(conversation.id, false)
                } label: {
                    Label("Unarchive", systemImage: "tray.and.arrow.up")
                }
                .tint(theme.drawerAccent)
            } else {
                Button {
                    store.setPinned(conversation.id, !conversation.isPinned)
                } label: {
                    Label(
                        conversation.isPinned ? "Unpin" : "Pin",
                        systemImage: conversation.isPinned ? "pin.slash" : "pin"
                    )
                }
                .tint(.orange)

                Button {
                    store.setArchived(conversation.id, true)
                } label: {
                    Label("Archive", systemImage: "archivebox")
                }
                .tint(.indigo)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                store.delete(conversation.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func conversationContextMenu(_ conversation: SavedConversation) -> some View {
        if conversation.isArchived {
            Button {
                store.setArchived(conversation.id, false)
            } label: {
                Label("Unarchive", systemImage: "tray.and.arrow.up")
            }
        } else {
            Button {
                store.setPinned(conversation.id, !conversation.isPinned)
            } label: {
                Label(
                    conversation.isPinned ? "Unpin" : "Pin",
                    systemImage: conversation.isPinned ? "pin.slash.fill" : "pin.fill"
                )
            }

            Button {
                store.setArchived(conversation.id, true)
            } label: {
                Label("Archive", systemImage: "archivebox")
            }
        }

        Button {
            renameTarget = conversation
            renameText = conversation.title
        } label: {
            Label("Rename", systemImage: "pencil")
        }

        Divider()

        Button(role: .destructive) {
            store.delete(conversation.id)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private func sectionHeader(_ title: String, systemImage: String?) -> some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                .font(.system(size: 10.5, weight: .semibold))
            }
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
        }
        .foregroundStyle(.secondary)
        .textCase(nil)
        .tracking(0.7)
    }

    private var newConversationRow: some View {
        Button {
            startNewChat()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.drawerAccent)
                    .frame(width: 22)
                Text("New conversation")
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(
                Color.clear,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(progress < 0.55)
        .accessibilityLabel("New conversation")
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(reduceMotion ? .easeOut(duration: 0.12) : Theme.snappy) {
                    isSearching = true
                }
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 36, height: 36)
                    .background(theme.chipFill, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Search conversations")
            .disabled(progress < 0.55)
            .opacity(progress < 0.55 ? 0.45 : 1)

            Spacer(minLength: 8)

            Button {
                startNewChat()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 15, weight: .semibold))
                    Text("New Chat")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Theme.primaryActionForeground)
                    .padding(.horizontal, 15)
                    .frame(height: 38)
                    .background(Theme.primaryActionFill, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("New Chat")
            .disabled(progress < 0.55)
            .opacity(progress < 0.55 ? 0.45 : 1)
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .background {
            BellGlassBarBackground(
                tint: theme.drawerBackground,
                separator: theme.separator,
                tintOpacity: colorScheme == .dark ? 0.24 : 0.16,
                reduceTransparency: theme.reduceTransparency,
                separatorEdge: .top
            )
        }
    }

    // MARK: - Data

    private var pinnedFiltered: [SavedConversation] {
        filter(store.pinnedConversations)
    }

    private var recentFiltered: [SavedConversation] {
        filter(store.recentConversations)
    }

    private var archivedFiltered: [SavedConversation] {
        filter(store.archivedConversations)
    }

    private var showsEmptyRecentsPlaceholder: Bool {
        if !query.isEmpty {
            return pinnedFiltered.isEmpty && recentFiltered.isEmpty && archivedFiltered.isEmpty
        }
        return store.savedConversations.isEmpty
    }

    private var emptyPlaceholderText: String {
        if !query.isEmpty { return "No matches" }
        return "Your conversations will appear here."
    }

    private func filter(_ conversations: [SavedConversation]) -> [SavedConversation] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return conversations }
        return conversations.filter {
            $0.title.lowercased().contains(q)
            || ($0.modelID?.lowercased().contains(q) ?? false)
            || ($0.providerID?.lowercased().contains(q) ?? false)
            || ($0.transcript.first(where: { $0.role == .user })?.text.lowercased().contains(q) ?? false)
        }
    }

    private func startNewChat() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        engine.newChat()
        onClose()
    }

    private func commitRename() {
        guard var target = renameTarget else { return }
        let next = ConversationTitle.make(from: renameText, limit: 48)
        target.title = next.isEmpty ? ConversationTitle.emptyPlaceholder : next
        _ = store.save(target)
        if engine.conversationID == target.id {
            engine.conversationTitle = target.title
        }
        renameTarget = nil
    }
}

// MARK: - Row

private struct SidebarConversationRow: View {
    let conversation: SavedConversation
    let isCurrent: Bool
    let relativeDate: String
    let modelName: String?
    let action: () -> Void

    @Environment(\.resolvedTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 10) {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(theme.drawerAccent)
                        .frame(width: 3, height: 28)
                } else {
                    Color.clear.frame(width: 3, height: 28)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(displayTitle)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if conversation.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                                .accessibilityHidden(true)
                        }
                        if conversation.isArchived {
                            Image(systemName: "archivebox.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                    }

                    Text(metadataLine)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                        .animation(.easeOut(duration: 0.2), value: metadataLine)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(
                isCurrent
                    ? theme.drawerAccent.opacity(colorScheme == .dark ? 0.18 : 0.12)
                    : (isHovered ? theme.accent.opacity(colorScheme == .dark ? 0.10 : 0.06) : Color.clear),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(theme.drawerAccent.opacity(0.28), lineWidth: 0.7)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityHint("Opens this conversation")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private var displayTitle: String {
        let t = conversation.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? ConversationTitle.emptyPlaceholder : t
    }

    private var metadataLine: String {
        let parts = [relativeDate, modelName].compactMap { value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        return parts.joined(separator: " · ")
    }

    private var accessibilityLabelText: String {
        var parts = [displayTitle, metadataLine]
        if conversation.isPinned { parts.append("Pinned") }
        if conversation.isArchived { parts.append("Archived") }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

#Preview("Sidebar") {
    HistorySidebar(engine: AgentEngine(), progress: 1, onClose: {}, onShowSettings: {})
}
