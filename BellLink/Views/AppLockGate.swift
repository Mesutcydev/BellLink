import SwiftUI

/// Gate that presents Face ID / passcode when App Lock is enabled.
struct AppLockGate<Content: View>: View {
    @ObservedObject private var lock = AppLock.shared
    @Environment(\.scenePhase) private var scenePhase
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ZStack {
            content
                .allowsHitTesting(lock.isUnlocked || !lock.isEnabled)

            if lock.isEnabled && !lock.isUnlocked {
                lockScreen
                    .transition(.opacity)
                    .zIndex(20)
            }
        }
        .motion(Theme.snappy, value: lock.isUnlocked)
        .onAppear {
            lock.lockIfNeeded()
            if lock.isEnabled && !lock.isUnlocked {
                Task { await lock.unlock() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background || phase == .inactive {
                lock.lockIfNeeded()
            } else if phase == .active, lock.isEnabled, !lock.isUnlocked {
                Task { await lock.unlock() }
            }
        }
    }

    private var lockScreen: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            VStack(spacing: 22) {
                Image(systemName: lock.biometryLabel == "Face ID" ? "faceid" : "lock.fill")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(Theme.brandGradient)
                    .symbolEffect(.pulse, options: .repeating)

                Text("Bell Link is locked")
                    .font(.display(24, .bold))

                Text("Use \(lock.biometryLabel) to open your chats and keys on this device.")
                    .font(.ui(15))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                if let err = lock.lastError {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(Theme.danger)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                Button {
                    Task { await lock.unlock() }
                } label: {
                    Text("Unlock with \(lock.biometryLabel)")
                        .font(.ui(16, .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Theme.brandGradient, in: Capsule())
                }
                .padding(.horizontal, 40)
                .padding(.top, 8)
            }
        }
    }
}
