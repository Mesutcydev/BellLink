# Bell Link for macOS

Website: https://mesut.uk/apps/belllink  
Support: https://mesut.uk/apps/belllink/support  
Source: https://github.com/Mesutcydev/BellLink

Desktop port of the Bell Link iOS app — a BYOK AI chat client for Anthropic,
Gemini, OpenAI-compatible and other providers, with smart model routing.

Built for direct website distribution: **no App Store, no paid Apple Developer
account required**.

## Requirements

- macOS 15.0+
- Xcode 16+ (built with Xcode 26)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

## Build

```sh
xcodegen generate
xcodebuild -project BellLink.xcodeproj -scheme BellLink -configuration Release -derivedDataPath build build
```

## Package for your website

```sh
./Scripts/package.sh
```

Produces `dist/Bell Link.app`, `dist/BellLink-macOS.zip` and
`dist/BellLink-macOS.dmg` (ad-hoc signed).

Host the zip or dmg on your site. Because the app is **not notarized** (that
requires a paid Developer ID), first-time users will see
"Bell Link can't be opened" from Gatekeeper. They must:

1. Right-click the app (or the unzipped `.app`) and choose **Open**, then
2. Click **Open** in the confirmation dialog.

This is a one-time step per Mac. Optionally document `xattr -dr com.apple.quarantine "Bell Link.app"` for tech-savvy users.

## What changed vs the iOS app

- UIKit/AppKit bridging in `BellLink/Platform/UIKitBridge.swift` (UIImage/UIColor/UIApplication/AVAudioSession shims, haptics → trackpad feedback).
- Share extension dropped (iOS-only).
- Face ID lock → Touch ID / passcode (LocalAuthentication).
- iCloud preference sync is local-only (no iCloud entitlement for direct distribution); API keys still use the Keychain with local fallback.
- Voice dictation and speech synthesis work as on iOS (mic permission prompt).
- Edge-pan history drawer reimplemented with NSPanGestureRecognizer.

## Notes

- Bundle ID is `uk.mesut.ApiChatLite` (matches the iOS app so Keychain/UserDefaults keys stay consistent).
- The original iOS project is untouched; this is a full copy with platform adaptations.
- No entitlements/sandbox — appropriate for direct distribution. Revisit if you later add App Store or Developer ID distribution.
