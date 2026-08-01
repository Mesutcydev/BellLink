import SwiftUI
import PhotosUI

struct ChatBackgroundEditorView: View {
    @ObservedObject var manager: ThemeManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var photoItem: PhotosPickerItem?
    @State private var isImporting = false
    @State private var localError: String?
    @State private var startedEditing = false

    var body: some View {
        let config = manager.activeTheme.background
        let resolved = manager.resolve(
            colorScheme: colorScheme,
            increaseContrast: false,
            reduceTransparency: false
        )

        List {
            Section {
                ThemeLivePreview(
                    theme: manager.activeTheme,
                    colorScheme: colorScheme,
                    backgroundImage: manager.cachedBackgroundImage
                )
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                .listRowBackground(Color.clear)
            } header: {
                Text("Preview")
            }

            Section {
                Picker("Style", selection: Binding(
                    get: { config.kind },
                    set: { newKind in
                        var next = config
                        next.kind = newKind
                        manager.setBackground(next)
                    }
                )) {
                    ForEach(ChatBackgroundKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Background")
            }

            if config.kind == .solid {
                Section("Solid Color") {
                    ThemeColorEditorRow(
                        role: .chatBackground,
                        color: config.solid,
                        against: manager.activeTheme.color(.assistantBubbleForeground, dark: colorScheme == .dark),
                        showsContrast: false,
                        onChange: { color in
                            var next = config
                            next.solid = color
                            manager.setBackground(next)
                        }
                    )
                }
            }

            if config.kind == .gradient {
                Section("Gradient") {
                    ThemeColorEditorRow(
                        role: .chatBackground,
                        color: config.gradientStart,
                        against: ThemeColor(hex: "FFFFFF"),
                        showsContrast: false,
                        onChange: { color in
                            var next = config
                            next.gradientStart = color
                            manager.setBackground(next)
                        }
                    )
                    ThemeColorEditorRow(
                        role: .chatBackground,
                        color: config.gradientEnd,
                        against: ThemeColor(hex: "FFFFFF"),
                        showsContrast: false,
                        onChange: { color in
                            var next = config
                            next.gradientEnd = color
                            manager.setBackground(next)
                        }
                    )
                    Text("Gradients are static — no animated mesh backgrounds.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if config.kind == .image {
                Section {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(
                            config.imageFileName == nil ? "Choose Photo" : "Replace Photo",
                            systemImage: "photo.on.rectangle"
                        )
                    }
                    .disabled(isImporting)

                    if config.imageFileName != nil {
                        Button("Remove Photo", role: .destructive) {
                            manager.clearBackgroundImage()
                        }
                    }

                    if isImporting {
                        ProgressView("Preparing image…")
                    }
                } header: {
                    Text("Photo")
                } footer: {
                    Text("Photos stay on this device in app storage. They are not uploaded, not synced via iCloud Key-Value, and not embedded in theme exports.")
                }

                if config.imageFileName != nil {
                    Section("Reposition") {
                        VStack(alignment: .leading, spacing: 12) {
                            labeledSlider("Zoom", value: Binding(
                                get: { config.imageTransform.scale },
                                set: { scale in
                                    var next = config
                                    next.imageTransform.scale = scale
                                    manager.setBackground(next)
                                }
                            ), range: 0.8...2.4)

                            labeledSlider("Horizontal", value: Binding(
                                get: { config.imageTransform.offsetX },
                                set: { x in
                                    var next = config
                                    next.imageTransform.offsetX = x
                                    manager.setBackground(next)
                                }
                            ), range: -1...1)

                            labeledSlider("Vertical", value: Binding(
                                get: { config.imageTransform.offsetY },
                                set: { y in
                                    var next = config
                                    next.imageTransform.offsetY = y
                                    manager.setBackground(next)
                                }
                            ), range: -1...1)

                            Button("Reset Position") {
                                var next = config
                                next.imageTransform = .identity
                                manager.setBackground(next)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    Section {
                        Picker("Readability", selection: Binding(
                            get: { config.readability },
                            set: { mode in
                                var next = config
                                next.readability = mode
                                manager.setBackground(next)
                            }
                        )) {
                            ForEach(ChatReadabilityMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                    } header: {
                        Text("Readability")
                    } footer: {
                        Text("Scrims keep message text readable over busy photos. Increase Contrast and Reduce Transparency still apply.")
                    }
                }
            }

            // Tiny resolved preview strip so users see chat surface colors with overlay.
            Section {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(resolved.chatBackground)
                    .frame(height: 36)
                    .overlay {
                        Text("Chat surface")
                            .font(.caption)
                            .foregroundStyle(resolved.assistantBubbleForeground)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }
        }
        .listStyle(.insetGrouped)
        .bellListScreen(title: "Chat Background")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    if manager.isEditing { manager.applyEditing() }
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
        .onAppear {
            if !manager.isEditing {
                manager.beginEditing()
                startedEditing = true
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await importPhoto(item) }
        }
        .alert("Background", isPresented: Binding(
            get: { localError != nil || manager.lastError != nil },
            set: { if !$0 { localError = nil; manager.lastError = nil } }
        )) {
            Button("OK", role: .cancel) {
                localError = nil
                manager.lastError = nil
            }
        } message: {
            Text(localError ?? manager.lastError ?? "")
        }
    }

    private func labeledSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue, format: .number.precision(.fractionLength(2)))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
                .tint(Theme.interactive)
        }
    }

    private func importPhoto(_ item: PhotosPickerItem) async {
        isImporting = true
        defer {
            isImporting = false
            photoItem = nil
        }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                localError = "Could not load that photo."
                return
            }
            await manager.importBackgroundImage(data: data)
        } catch {
            localError = error.localizedDescription
        }
    }
}
