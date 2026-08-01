import SwiftUI

#if os(macOS)
import AppKit
#endif

@main
struct ApiChatLiteApp: App {
    @StateObject private var engine = AgentEngine()
    @ObservedObject private var themeManager = ThemeManager.shared
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    init() {
        CloudPrefs.start()
        CandidateCatalogBuilder.bootstrapFromBundledIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            BellLinkAgentsSplashGate {
                Group {
                    if hasCompletedOnboarding && LegalAcceptance.hasAcceptedCurrent {
                        AppLockGate {
                            SmartRouteIntroGate(engine: engine) {
                                ChatView(engine: engine)
                            }
                        }
                    } else {
                        OnboardingFlow(engine: engine) {
                            hasCompletedOnboarding = true
                        }
                    }
            }
            .withThemeManager(themeManager)
            .frame(minWidth: 920, minHeight: 600)
            #if os(macOS)
            // SwiftUI hides the window toolbar for the custom chat chrome, but
            // AppKit can still paint its opaque titlebar backing. Keep the
            // native window itself transparent so the header owns the full top
            // edge instead of leaving a grey strip behind it.
            .overlay(alignment: .topLeading) {
                BellWindowChromeConfigurator()
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)
            }
            #endif
        }
        .environmentObject(themeManager)
        }
        .defaultSize(width: 1180, height: 760)
        .windowResizability(.contentMinSize)
    }
}

#if os(macOS)
/// Applies the window-level chrome that SwiftUI does not expose on WindowGroup.
/// The tiny representable is attached to each root window, including windows
/// created for settings or onboarding content.
struct BellWindowChromeConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> BellWindowChromeProbe {
        BellWindowChromeProbe()
    }

    func updateNSView(_ nsView: BellWindowChromeProbe, context: Context) {
        nsView.configureWindowIfNeeded()
    }
}

final class BellWindowChromeProbe: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        configureWindowIfNeeded()
    }

    func configureWindowIfNeeded() {
        guard let window else { return }

        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.styleMask.insert(.fullSizeContentView)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView?.wantsLayer = true
        window.contentView?.layer?.backgroundColor = NSColor.clear.cgColor
        window.isMovableByWindowBackground = true
        // A hidden SwiftUI toolbar can leave an NSToolbar host behind as a
        // blank titlebar-sized rectangle. Removing it lets the custom glass
        // header paint continuously into the top edge.
        window.toolbar = nil
        installBehindWindowTitlebarMaterial(in: window)
    }

    private func installBehindWindowTitlebarMaterial(in window: NSWindow) {
        guard let titlebarContainer = window.standardWindowButton(.closeButton)?.superview?.superview else {
            return
        }

        titlebarContainer.wantsLayer = true
        titlebarContainer.layer?.backgroundColor = NSColor.clear.cgColor

        let identifier = NSUserInterfaceItemIdentifier("BellLink.titlebarMaterial")
        let materialView: NSVisualEffectView
        if let existing = titlebarContainer.subviews.first(where: { $0.identifier == identifier }) as? NSVisualEffectView {
            materialView = existing
        } else {
            materialView = NSVisualEffectView(frame: titlebarContainer.bounds)
            materialView.identifier = identifier
            materialView.autoresizingMask = [.width, .height]
            titlebarContainer.addSubview(materialView, positioned: .below, relativeTo: nil)
        }

        materialView.material = .titlebar
        materialView.blendingMode = .behindWindow
        materialView.state = .active
        materialView.alphaValue = 0.74
        materialView.wantsLayer = true
        materialView.layer?.backgroundColor = NSColor.clear.cgColor
    }
}
#endif
