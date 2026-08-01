import SwiftUI

/// Shows the Smart Route intro once, then reveals chat. Skip is always available in the intro.
///
/// Instant swap (no animated ZStack) — animating both branches left intro+chat
/// composited together and the history drawer mid-open, which ate all taps.
struct SmartRouteIntroGate<Content: View>: View {
    @ObservedObject var engine: AgentEngine
    @AppStorage("hasSeenSmartRouteIntro") private var hasSeenSmartRouteIntro = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        Group {
            if hasSeenSmartRouteIntro {
                content()
            } else {
                SmartRouteIntroView(
                    engine: engine,
                    onFinished: {
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            hasSeenSmartRouteIntro = true
                        }
                        CloudPrefs.set(true, forKey: "hasSeenSmartRouteIntro")
                    }
                )
            }
        }
    }
}
