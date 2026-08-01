# Bell Link — Privacy Policy

**Effective date:** July 28, 2026
**Developer:** Mesut Can Yagci  
**Bundle ID:** `uk.mesut.ApiChatLite`  
**Contact:** [mesut.uk/apps/belllink/support](https://mesut.uk/apps/belllink/support)

## 1. Summary

Bell Link is a bring-your-own-key (BYOK) AI chat client. The developer does **not** operate a chat backend, account system, analytics SDK, advertising network, or server that receives your prompts, replies, attachments, or API keys.

Chat content is processed on your Apple devices and, when you send a message, transmitted **directly from your device** to the AI providers **you** configure and select.

## 2. What the developer does not receive

The developer of Bell Link does **not**:

- Access, read, store, or review your chat history
- Receive your API keys
- Operate a proxy that sees your prompts or model responses
- Sell or share your personal data with advertisers
- Require an app account with the developer

Preferences may sync through iCloud Key-Value storage. On iOS, keys may sync through iCloud Keychain when that Apple service is available; the direct macOS build stores keys in the local macOS Keychain. Saved chat bodies remain in file-protected storage on your device.

## 3. Data stored on your devices

Depending on features you use, the app may store locally:

| Data | Where | Notes |
|---|---|---|
| API keys | iOS Keychain; local macOS Keychain | Never written to UserDefaults |
| Chat transcripts & tool events | App Documents (file-protected) | On-device; secrets are redacted before save |
| Model memory notes | App Documents (file-protected) | Per provider + model; injected into that model’s system prompt |
| Preferences | UserDefaults / iCloud Key-Value storage | Theme, routing, spend caps, etc. |
| Token / cost estimates | UserDefaults | On-device meter only |
| Shared text from Share Extension | App Group container | Draft text handed to the main app |

Deleting the app removes local data (Keychain items may remain until cleared in Settings or Keychain).

## 4. Third-party AI providers

When you send a chat (or a tool-assisted turn), prompts, conversation context, attachments you include, and related metadata are sent **directly** from your device to the provider endpoint you chose, for example:

- Anthropic, OpenAI, Google Gemini, DeepSeek, xAI (Grok), Mistral, Groq, OpenRouter, and other OpenAI-compatible URLs you enter

Those providers process data under **their own** privacy policies and terms. Bell Link does not control how a provider retains or trains on data you send. Review each provider’s policy before using a key.

For App Store privacy disclosure, Bell Link conservatively declares Other User Content and Photos or Videos sent to a provider for App Functionality. It marks that content as linked to you because a provider may associate requests with the account behind your API key. Bell Link itself has no developer account that identifies you and does not use this content for advertising or tracking.

## 5. Optional tools

Tools have a global switch and an individual switch for each capability. If enabled, the model may request:

- Current time (on-device)
- Calculator (on-device)
- Web search (public Instant Answer–style endpoints)
- URL Reader (bounded HTTPS fetch of a URL you/the model request; off by default)

Web Search and URL Reader activity is conservatively disclosed as Search History and Browsing History for App Functionality. Tool traffic goes from your device to those destinations — not through a developer backend.

URL Reader resolves each destination before connecting, rejects private, local, reserved, and metadata address ranges, rejects URLs containing credentials, revalidates every redirect, and stops downloads over 512 KB before returning a truncated text result to the model. These controls reduce risk but do not make untrusted websites safe; leave URL Reader off unless you need it.

## 6. Speech dictation

If you use voice-to-text, the app uses Apple’s Speech framework and the microphone. Depending on device settings and language, recognition may be processed by Apple. Audio is used for dictation into the composer; the app does not upload recordings to the developer.

## 7. Notifications

With permission, the app may show **local** notifications (for example when a run is interrupted because the app moved to the background). Notifications are scheduled on-device and are not relayed through developer servers.

## 8. Face ID / device passcode

If you enable App Lock, Bell Link uses Local Authentication (Face ID, Touch ID, or device passcode) on your device only. Biometric templates never leave the Secure Enclave and are not available to the developer.

## 9. Share Extension

The Share Extension can accept text or links you share from other apps and place them in an App Group for Bell Link to open as a draft. That handoff stays on your device.

## 10. Children

The app is not directed at children under 13. Do not provide personal information of children through third-party AI providers.

## 11. Changes

We may update this policy. The effective date above will change when we do. Continued use after an update means you accept the revised policy.

## 12. Contact

Privacy questions: [https://mesut.uk/apps/belllink/support](https://mesut.uk/apps/belllink/support) or email via the support page contact options published there.
