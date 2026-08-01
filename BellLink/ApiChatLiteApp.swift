import SwiftUI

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
            }
            .environmentObject(themeManager)
        }
        .defaultSize(width: 1180, height: 760)
        .windowResizability(.contentMinSize)
    }
}
