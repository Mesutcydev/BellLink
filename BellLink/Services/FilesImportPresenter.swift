import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// File-import modes for the system open panel.
/// Mixing folder + file UTIs greys out directories (and can disable opaque
/// files) in Files / open panels — keep modes strictly separate.
enum FilesImportKind: Equatable {
    /// Byte-stream attachments / packages. Never includes folder UTIs.
    case file
    /// Directory selection only (`public.folder` + `public.directory`).
    case folder
}

enum FilesImportTypes {
    static func allowedContentTypes(for kind: FilesImportKind) -> [UTType] {
        switch kind {
        case .folder:
            return [.folder, .directory]
        case .file:
            // `public.item` alone can leave opaque files disabled. Prefer
            // `public.data` plus common attachment UTIs — never mix with folder.
            return [
                .data,
                .image,
                .pdf,
                .plainText,
                .text,
                .json,
                .sourceCode,
                .commaSeparatedText,
            ]
        }
    }
}

/// Presents `NSOpenPanel` from the key window when `isPresented` becomes true,
/// avoiding fragile nesting of SwiftUI `.fileImporter` inside sheets.
struct FilesImportPresenter: NSViewRepresentable {
    @Binding var isPresented: Bool
    var kind: FilesImportKind = .file
    /// When set, replaces the default UTI list for `kind` (still never mix
    /// folder + file callers — pick one kind).
    var contentTypes: [UTType]? = nil
    var allowsMultipleSelection: Bool = false
    var onPick: ([URL]) -> Void
    var onCancel: () -> Void = {}

    func makeNSView(context: Context) -> NSView {
        NSView(frame: .zero)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.parent = self
        if isPresented {
            context.coordinator.presentIfNeeded(from: nsView)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator {
        var parent: FilesImportPresenter
        private var isPresenting = false

        init(parent: FilesImportPresenter) {
            self.parent = parent
        }

        func presentIfNeeded(from host: NSView) {
            guard !isPresenting else { return }
            isPresenting = true

            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = parent.allowsMultipleSelection
            panel.canChooseFiles = parent.kind == .file
            panel.canChooseDirectories = parent.kind == .folder
            panel.allowedContentTypes = parent.contentTypes
                ?? FilesImportTypes.allowedContentTypes(for: parent.kind)
            panel.treatsFilePackagesAsDirectories = false
            panel.canCreateDirectories = false

            let window = host.window
                ?? NSApp.keyWindow
                ?? NSApp.windows.first(where: \.isVisible)

            let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
                guard let self else { return }
                self.isPresenting = false
                self.parent.isPresented = false
                if response == .OK {
                    self.parent.onPick(panel.urls)
                } else {
                    self.parent.onCancel()
                }
            }

            if let window {
                panel.beginSheetModal(for: window, completionHandler: finish)
            } else {
                panel.begin(completionHandler: finish)
            }
        }
    }
}
