import SwiftUI
import UniformTypeIdentifiers

struct ThemeStudioView: View {
    @ObservedObject var manager: ThemeManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var editDarkSide = false
    @State private var showDiscardConfirm = false
    @State private var exportDocument: ThemeJSONDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var importError: String?

    var body: some View {
        List {
            Section {
                ThemeLivePreview(
                    theme: manager.activeTheme,
                    colorScheme: previewScheme,
                    backgroundImage: manager.cachedBackgroundImage
                )
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                .listRowBackground(Color.clear)

                Picker("Preview", selection: $editDarkSide) {
                    Text("Light").tag(false)
                    Text("Dark").tag(true)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Live Preview")
            }

            Section {
                ForEach(ThemePresets.allSelectable) { preset in
                    Button {
                        manager.selectPreset(preset)
                    } label: {
                        HStack {
                            Text(preset.displayName)
                                .foregroundStyle(.primary)
                            Spacer()
                            if manager.activeTheme.presetID == preset {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(manager.activeTheme.color(.accent, dark: editDarkSide).color)
                                    .fontWeight(.semibold)
                            }
                        }
                    }
                }
                HStack {
                    Text(ThemePresetID.custom.displayName)
                    Spacer()
                    if manager.activeTheme.presetID == .custom {
                        Image(systemName: "checkmark")
                            .foregroundStyle(manager.activeTheme.color(.accent, dark: editDarkSide).color)
                            .fontWeight(.semibold)
                    }
                }
                .foregroundStyle(.secondary)
            } header: {
                Text("Presets")
            } footer: {
                Text("Brand pepper art stays yellow — themes only tint interactive chrome.")
            }

            ForEach(ThemeEditorSection.allCases) { section in
                Section(section.title) {
                    ForEach(ThemeRole.allCases.filter { $0.editorSection == section }) { role in
                        let color = manager.activeTheme.color(role, dark: editDarkSide)
                        let against = contrastBackground(for: role)
                        ThemeColorEditorRow(
                            role: role,
                            color: color,
                            against: against,
                            showsContrast: shouldShowContrast(role),
                            onChange: { manager.setColor($0, role: role, dark: editDarkSide) },
                            onUseRecommended: { manager.setColor($0, role: role, dark: editDarkSide) }
                        )
                    }
                }
            }

            Section {
                Button("Export Theme JSON") {
                    Task { await exportTheme() }
                }
                Button("Import Theme JSON") {
                    showImporter = true
                }
            } header: {
                Text("Share")
            } footer: {
                Text("Exports exclude background photos. Re-add images after import.")
            }
        }
        .listStyle(.insetGrouped)
        .bellListScreen(title: "Theme Studio")
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { attemptCancel() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Apply") {
                    manager.applyEditing()
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
        .onAppear {
            if !manager.isEditing { manager.beginEditing() }
        }
        .confirmationDialog("Discard theme changes?", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
            Button("Discard Changes", role: .destructive) {
                manager.cancelEditing()
                dismiss()
            }
            Button("Keep Editing", role: .cancel) {}
        }
        .fileExporter(
            isPresented: $showExporter,
            document: exportDocument ?? ThemeJSONDocument(data: Data("{}".utf8)),
            contentType: .json,
            defaultFilename: "BellLink-Theme"
        ) { _ in
            exportDocument = nil
        }
        .background {
            // JSON-only file import — never mix with folder UTIs.
            FilesImportPresenter(
                isPresented: $showImporter,
                kind: .file,
                contentTypes: [.json],
                allowsMultipleSelection: false,
                onPick: { urls in
                    guard let url = urls.first else { return }
                    Task { await importTheme(from: url) }
                },
                onCancel: {}
            )
        }
        .alert("Import Failed", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK", role: .cancel) { importError = nil }
        } message: {
            Text(importError ?? "")
        }
    }

    private var previewScheme: ColorScheme {
        editDarkSide ? .dark : .light
    }

    private func shouldShowContrast(_ role: ThemeRole) -> Bool {
        switch role {
        case .userBubbleForeground, .assistantBubbleForeground, .composerForeground,
             .toolbarForeground, .drawerForeground, .codeForeground, .accent, .drawerAccent,
             .accentOnAccent, .secondaryLabel:
            return true
        default:
            return false
        }
    }

    private func contrastBackground(for role: ThemeRole) -> ThemeColor {
        let dark = editDarkSide
        let theme = manager.activeTheme
        switch role {
        case .userBubbleForeground: return theme.color(.userBubbleBackground, dark: dark)
        case .assistantBubbleForeground:
            let bg = theme.color(.assistantBubbleBackground, dark: dark)
            return bg.a < 0.2 ? theme.color(.chatBackground, dark: dark) : bg
        case .composerForeground: return theme.color(.composerBackground, dark: dark)
        case .toolbarForeground: return theme.color(.toolbarBackground, dark: dark)
        case .drawerForeground: return theme.color(.drawerBackground, dark: dark)
        case .codeForeground: return theme.color(.codeBackground, dark: dark)
        case .accent, .drawerAccent: return theme.color(.chatBackground, dark: dark)
        case .accentOnAccent: return theme.color(.accent, dark: dark)
        case .secondaryLabel: return theme.color(.chatBackground, dark: dark)
        default: return theme.color(.chatBackground, dark: dark)
        }
    }

    private func attemptCancel() {
        if manager.hasUnsavedDraft {
            showDiscardConfirm = true
        } else {
            manager.cancelEditing()
            dismiss()
        }
    }

    private func exportTheme() async {
        do {
            let data = try await manager.exportJSON()
            exportDocument = ThemeJSONDocument(data: data)
            showExporter = true
        } catch {
            importError = error.localizedDescription
        }
    }

    private func importTheme(from url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            try await manager.importJSON(data)
            manager.beginEditing()
        } catch {
            importError = error.localizedDescription
        }
    }
}

struct ThemeJSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        .init(regularFileWithContents: data)
    }
}
