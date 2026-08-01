#if os(macOS)
import AppKit
import SwiftUI

// MARK: - UIKit -> AppKit type aliases

typealias UIImage = NSImage
typealias UIColor = NSColor
typealias UIFont = NSFont
typealias UIApplication = NSApplication
typealias UIBackgroundTaskIdentifier = UIBackgroundTaskToken
typealias UIPasteboard = NSPasteboard

struct UIBackgroundTaskToken: Equatable {
    static let invalid = UIBackgroundTaskToken(rawValue: UInt.max)
    let rawValue: UInt
}

// MARK: - UIColor (NSColor) system color shims

extension NSColor {
    convenience init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.init(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    static var systemBackground: NSColor { .windowBackgroundColor }
    static var secondarySystemBackground: NSColor { .controlBackgroundColor }
    static var systemGroupedBackground: NSColor { .underPageBackgroundColor }
    static var secondarySystemGroupedBackground: NSColor { .controlBackgroundColor }
    static var tertiarySystemFill: NSColor { .quaternarySystemFill }

    static var systemGray6: NSColor {
        NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return dark ? NSColor(white: 0.11, alpha: 1) : NSColor(white: 0.95, alpha: 1)
        }
    }

    static var label: NSColor { .labelColor }
    static var secondaryLabel: NSColor { .secondaryLabelColor }
    static var separator: NSColor { .separatorColor }
}

// MARK: - SwiftUI bridging

extension Image {
    init(uiImage: UIImage) { self.init(nsImage: uiImage) }
}

extension Color {
    init(uiColor: UIColor) { self.init(nsColor: uiColor) }
}

// MARK: - UIImage (NSImage) helpers

extension NSImage {
    convenience init(cgImage: CGImage) {
        self.init(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    func pngData() -> Data? {
        encoded(as: .png, properties: [:])
    }

    func jpegData(compressionQuality: CGFloat) -> Data? {
        encoded(as: .jpeg, properties: [.compressionFactor: compressionQuality])
    }

    private func encoded(
        as format: NSBitmapImageRep.FileType,
        properties: [NSBitmapImageRep.PropertyKey: Any]
    ) -> Data? {
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: format, properties: properties)
    }
}

// MARK: - UIPasteboard (NSPasteboard)

extension NSPasteboard {
    var string: String? {
        get { string(forType: .string) }
        set {
            clearContents()
            if let newValue { setString(newValue, forType: .string) }
        }
    }
}

// MARK: - Haptics (trackpad feedback via NSHapticFeedbackManager)

final class UIImpactFeedbackGenerator {
    enum FeedbackStyle { case light, medium, heavy, soft, rigid }
    init(style: FeedbackStyle = .light) {}
    func impactOccurred(intensity: CGFloat = 1) {
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }
}

final class UISelectionFeedbackGenerator {
    init() {}
    func selectionChanged() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}

// MARK: - UIApplication (NSApplication) lifecycle shims

enum UIApplicationState { case active, inactive, background }

extension NSApplication {
    var applicationState: UIApplicationState { isActive ? .active : .inactive }

    func beginBackgroundTask(
        withName taskName: String?,
        expirationHandler handler: (() -> Void)? = nil
    ) -> UIBackgroundTaskIdentifier {
        UIBackgroundTaskToken(rawValue: 1)
    }

    func endBackgroundTask(_ identifier: UIBackgroundTaskIdentifier = .invalid) {}

    static let didEnterBackgroundNotification = Notification.Name("BellLink.didEnterBackgroundNeverPosted")
}

// MARK: - AVAudioSession shim (macOS manages the audio session itself)

final class AVAudioSession {
    static func sharedInstance() -> AVAudioSession { AVAudioSession() }
    private init() {}

    func setCategory(_ category: Category, mode: Mode = .default, options: CategoryOptions = []) throws {}
    func setActive(_ active: Bool, options: SetActiveOptions = []) throws {}

    enum Category { case ambient, soloAmbient, playback, record, playAndRecord }

    struct Mode: Equatable {
        static let `default` = Mode()
        static let measurement = Mode()
        static let spokenAudio = Mode()
        static let videoRecording = Mode()
    }

    struct CategoryOptions: OptionSet {
        let rawValue: UInt
        static let mixWithOthers = CategoryOptions(rawValue: 1 << 0)
        static let duckOthers = CategoryOptions(rawValue: 1 << 1)
    }

    struct SetActiveOptions: OptionSet {
        let rawValue: UInt
        static let notifyOthersOnDeactivation = SetActiveOptions(rawValue: 1 << 0)
    }
}

// MARK: - iOS-only SwiftUI modifier shims

enum NavigationBarItemTitleDisplayMode { case automatic, inline, large }

enum HoverEffectKind { case automatic, highlight, lift }

struct PageTabViewStyle {
    enum IndexDisplayMode { case automatic, always, never }
    init(indexDisplayMode: IndexDisplayMode = .automatic) {}
}

extension ListStyle where Self == InsetListStyle {
    static var insetGrouped: InsetListStyle { .inset }
}

struct TextInputAutocapitalizationShim {
    static let never = TextInputAutocapitalizationShim()
    static let characters = TextInputAutocapitalizationShim()
}

extension View {
    func textInputAutocapitalization(_ style: TextInputAutocapitalizationShim?) -> some View { self }

    func navigationBarTitleDisplayMode(_ mode: NavigationBarItemTitleDisplayMode) -> some View { self }

    func fullScreenCover<Content: View>(
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss, content: content)
    }

    func hoverEffect(_ effect: HoverEffectKind = .automatic) -> some View { self }
}
#endif
