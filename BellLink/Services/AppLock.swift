import Foundation
import LocalAuthentication
import OSLog

@MainActor
final class AppLock: ObservableObject {
    static let shared = AppLock()

    @Published private(set) var isUnlocked = false
    @Published var lastError: String?

    private let log = Logger(subsystem: "uk.mesut.ApiChatLite", category: "AppLock")
    private let defaultsKey = "faceIDLockEnabled"

    var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: defaultsKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: defaultsKey)
            CloudPrefs.set(newValue, forKey: defaultsKey)
            objectWillChange.send()
            if !newValue { isUnlocked = true }
            else { isUnlocked = false }
        }
    }

    var biometryLabel: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        #if os(visionOS)
        case .opticID: return "Optic ID"
        #endif
        default: return "Device Passcode"
        }
    }

    func lockIfNeeded() {
        guard isEnabled else {
            isUnlocked = true
            return
        }
        isUnlocked = false
    }

    func unlock() async {
        guard isEnabled else {
            isUnlocked = true
            return
        }
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        var error: NSError?
        let policy = LAPolicy.deviceOwnerAuthentication
        guard context.canEvaluatePolicy(policy, error: &error) else {
            lastError = error?.localizedDescription ?? "Authentication is unavailable."
            log.error("canEvaluate failed: \(self.lastError ?? "", privacy: .public)")
            return
        }
        do {
            let ok = try await context.evaluatePolicy(
                policy,
                localizedReason: "Unlock Bell Link"
            )
            isUnlocked = ok
            if !ok { lastError = "Authentication failed." }
        } catch {
            lastError = error.localizedDescription
        }
    }
}
