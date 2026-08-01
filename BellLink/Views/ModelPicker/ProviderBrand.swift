import SwiftUI

/// Stable provider identifiers used across picker, settings, and Smart Route UI.
enum ProviderID {
    static let anthropic = "anthropic"
    static let openai = "openai"
    static let deepseek = "deepseek"
    static let grok = "grok"
    static let mistral = "mistral"
    static let opencode = "opencode"
    static let openrouter = "openrouter"
    static let longCat = "longcat"
    static let groq = "groq"
    static let qwenCode = "qwen-code"
    static let kimiCode = "kimi-code"
    static let gemini = "gemini"
    static let custom = "custom"
    static let appleOnDevice = "apple-ondevice"
    static let applePCC = "apple-pcc"
    static let appleAuto = "apple-auto"

    static func isApple(_ id: String) -> Bool { id.hasPrefix("apple") }
    static func isCustomEndpoint(_ id: String) -> Bool { id == custom }
    static func isLocalCompute(_ id: String) -> Bool {
        id == appleOnDevice || id == "local"
    }

    /// All known picker provider IDs for logo gallery / audit.
    static let allKnown: [String] = [
        anthropic, openai, deepseek, grok, mistral, opencode, openrouter, longCat,
        groq, qwenCode, kimiCode, gemini, custom, appleOnDevice, applePCC, appleAuto
    ]
}

// MARK: - Logo sizing & presentation

enum ProviderLogoSize: String, CaseIterable, Sendable {
    case compact   // 16–18 pt
    case small     // 20–22 pt
    case medium    // 28–32 pt
    case large     // 40–48 pt
    case hero      // onboarding
    /// Legacy aliases used by existing call sites.
    case header
    case list

    var pointSide: CGFloat {
        switch self {
        case .compact: return 18
        case .small: return 22
        case .medium: return 30
        case .large, .header: return 42
        case .list: return 36
        case .hero: return 56
        }
    }

    var containerSide: CGFloat {
        switch self {
        case .compact: return 28
        case .small: return 32
        case .medium: return 40
        case .large, .header: return 46
        case .list: return 40
        case .hero: return 64
        }
    }

    var cornerRadius: CGFloat {
        switch self {
        case .compact: return 7
        case .small: return 8
        case .medium: return 10
        case .large, .header, .list: return 12
        case .hero: return 14
        }
    }

    /// Back-compat with prior optical frame API.
    var layoutSide: CGFloat { containerSide }
    var markSide: CGFloat { pointSide }
}

enum ProviderLogoPresentation: String, CaseIterable, Sendable {
    case plain
    case contained
    case selected
    case routingNode
    case providerCard
}

enum ProviderLogoState: String, CaseIterable, Sendable {
    case normal
    case selected
    case disabled
    case unavailable
    case error
}

enum ProviderLogoTreatment: String, Sendable {
    case fullColor
    case adaptiveMonochrome
    case fixedLight
    case fixedDark
    case wordmark
    case genericEndpoint
    case systemSymbol
}

enum ProviderAssetStatus: String, Sendable {
    case official
    case unresolved
    case bellLinkNeutral
    case systemProvided
}

struct ProviderAssetProvenance: Sendable {
    let status: ProviderAssetStatus
    let sourceSummary: String
    let retrievalDate: String
    let notes: String
}

struct ProviderLogoOpticalProfile: Sendable {
    let scale: CGFloat
    let horizontalOffset: CGFloat
    let verticalOffset: CGFloat
    let minimumClearSpace: CGFloat

    static let identity = ProviderLogoOpticalProfile(
        scale: 1,
        horizontalOffset: 0,
        verticalOffset: 0,
        minimumClearSpace: 0.08
    )
}

/// Authoritative provider-brand definition (single source of truth).
struct ProviderBrandDefinition: Identifiable, Sendable {
    let id: String
    let displayName: String
    let companyName: String?
    let logoAssetName: String?
    let darkModeLogoAssetName: String?
    let systemSymbolName: String?
    let preferredLogoTreatment: ProviderLogoTreatment
    let officialBrandColor: Color?
    let opticalProfile: ProviderLogoOpticalProfile
    let assetProvenance: ProviderAssetProvenance
    let accessibilityLabel: String

    /// True when an official mark could not be sourced — UI must use generic treatment.
    var usesGenericMark: Bool {
        preferredLogoTreatment == .genericEndpoint || assetProvenance.status == .unresolved
    }

    var summary: String { ProviderBrand.description(for: id) }
}

/// Single source of truth for provider visual identity.
enum ProviderBrand {
    /// Legacy identity shape retained for call-site compatibility.
    struct Identity {
        let friendlyName: String
        let companyName: String?
        let monogram: String
        let accent: Color
        let markKind: MarkKind
        let needsOfficialAsset: Bool
        let isWideMark: Bool
    }

    enum MarkKind {
        case asset(String)
        case systemSymbol(String)
        case monogram
        case generic
    }

    static func definition(for providerID: String) -> ProviderBrandDefinition {
        registry[providerID] ?? unresolvedDefinition(for: providerID)
    }

    static func identity(for providerID: String) -> Identity {
        let def = definition(for: providerID)
        let mark: MarkKind
        switch def.preferredLogoTreatment {
        case .systemSymbol:
            mark = .systemSymbol(def.systemSymbolName ?? "apple.logo")
        case .genericEndpoint:
            mark = .generic
        case .fullColor, .adaptiveMonochrome, .fixedLight, .fixedDark, .wordmark:
            if let asset = def.logoAssetName {
                mark = .asset(asset)
            } else {
                mark = .generic
            }
        }
        return Identity(
            friendlyName: def.displayName,
            companyName: def.companyName,
            monogram: String(def.displayName.prefix(2)).uppercased(),
            accent: def.officialBrandColor ?? Theme.interactive,
            markKind: mark,
            needsOfficialAsset: def.assetProvenance.status == .unresolved,
            isWideMark: def.preferredLogoTreatment == .wordmark
        )
    }

    static func assetName(for providerID: String, colorScheme: ColorScheme) -> String? {
        let def = definition(for: providerID)
        if colorScheme == .dark, let dark = def.darkModeLogoAssetName {
            return dark
        }
        return def.logoAssetName
    }

    static func friendlyName(for provider: any LLMProvider) -> String {
        let brand = definition(for: provider.id)
        if provider.id == ProviderID.gemini { return brand.displayName }
        if provider.id == ProviderID.grok { return brand.displayName }
        if ProviderID.isApple(provider.id) { return brand.displayName }
        return provider.displayName
    }

    static func friendlyName(forID id: String) -> String {
        definition(for: id).displayName
    }

    /// Short, user-facing description used by provider selection surfaces.
    /// Keep this in the brand registry so onboarding and Settings describe the
    /// same provider without inventing a second catalog.
    static func description(for providerID: String) -> String {
        switch providerID {
        case ProviderID.openai:
            return "GPT models for general-purpose work and reasoning."
        case ProviderID.anthropic:
            return "Claude models for thoughtful analysis and writing."
        case ProviderID.gemini:
            return "Google models for fast, multimodal assistance."
        case ProviderID.grok:
            return "Grok models from xAI for general-purpose chat."
        case ProviderID.deepseek:
            return "Reasoning and general-purpose models from DeepSeek."
        case ProviderID.mistral:
            return "Open and hosted models from Mistral AI."
        case ProviderID.openrouter:
            return "Access models from many providers through one API."
        case ProviderID.longCat:
            return "Long-context models from Meituan."
        case ProviderID.groq:
            return "Fast inference for supported open models."
        case ProviderID.opencode:
            return "Models available through OpenCode's gateway."
        case ProviderID.qwenCode:
            return "Qwen coding models from Alibaba Cloud."
        case ProviderID.kimiCode:
            return "Kimi coding models from Moonshot AI."
        case ProviderID.custom:
            return "Your configured OpenAI-compatible endpoint."
        default:
            if ProviderID.isApple(providerID) { return "Apple intelligence on this Mac." }
            return "Connect your API key to use this provider."
        }
    }

    static func companyLine(for provider: any LLMProvider) -> String? {
        definition(for: provider.id).companyName
    }

    static func opticalProfile(for providerID: String) -> ProviderLogoOpticalProfile {
        definition(for: providerID).opticalProfile
    }

    /// Every registered brand — used by tests and the debug gallery.
    static var allDefinitions: [ProviderBrandDefinition] {
        ProviderID.allKnown.map(definition(for:))
    }

    // MARK: - Registry

    private static let retrievalDate = "2026-07-25"

    private static let registry: [String: ProviderBrandDefinition] = {
        var map: [String: ProviderBrandDefinition] = [:]
        for def in builtInDefinitions {
            map[def.id] = def
        }
        return map
    }()

    private static var builtInDefinitions: [ProviderBrandDefinition] {
        [
            ProviderBrandDefinition(
                id: ProviderID.openai,
                displayName: "OpenAI",
                companyName: nil,
                logoAssetName: "ProviderLogo.OpenAI",
                darkModeLogoAssetName: nil,
                systemSymbolName: nil,
                preferredLogoTreatment: .fullColor,
                officialBrandColor: Color(hex: "10A37F"),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 1.0, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.06
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "Wikimedia Commons ChatGPT_logo.svg (OpenAI blossom mark); matches OpenAI brand symbol guidance",
                    retrievalDate: retrievalDate,
                    notes: "Full-color symbol with official green tile. Do not tint or invert."
                ),
                accessibilityLabel: "OpenAI"
            ),
            ProviderBrandDefinition(
                id: ProviderID.anthropic,
                displayName: "Claude",
                companyName: "Anthropic",
                logoAssetName: "ProviderLogo.Anthropic",
                darkModeLogoAssetName: nil,
                systemSymbolName: nil,
                preferredLogoTreatment: .fullColor,
                officialBrandColor: Color(hex: "D97757"),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 1.0, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.0
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "Anthropic official press kit — Claude logos / 4 Claude icon / ClaudeIcon-Square.svg (anthropic.com/press-kit)",
                    retrievalDate: retrievalDate,
                    notes: "Official Claude icon with brand gradient. Container may provide spacing; mark is unmodified."
                ),
                accessibilityLabel: "Anthropic Claude"
            ),
            ProviderBrandDefinition(
                id: ProviderID.gemini,
                displayName: "Gemini",
                companyName: "Google",
                logoAssetName: "ProviderLogo.Gemini",
                darkModeLogoAssetName: nil,
                systemSymbolName: nil,
                preferredLogoTreatment: .fullColor,
                officialBrandColor: Color(hex: "4285F4"),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 1.12, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.10
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "Google gstatic — gemini_sparkle_v002_d4735304ff6292a690345.svg (www.gstatic.com/lamda/images/…)",
                    retrievalDate: retrievalDate,
                    notes: "Official Gemini sparkle symbol. Slight optical scale-up for open geometry."
                ),
                accessibilityLabel: "Google Gemini"
            ),
            ProviderBrandDefinition(
                id: ProviderID.mistral,
                displayName: "Mistral",
                companyName: "Mistral AI",
                logoAssetName: "ProviderLogo.Mistral",
                darkModeLogoAssetName: nil,
                systemSymbolName: nil,
                preferredLogoTreatment: .fullColor,
                officialBrandColor: Color(hex: "FFAF00"),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 0.96, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.08
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "Wikimedia Commons Mistral_AI_logo_(2025–).svg (Mistral geometric mark)",
                    retrievalDate: retrievalDate,
                    notes: "Geometric mark; keep original colors."
                ),
                accessibilityLabel: "Mistral AI"
            ),
            ProviderBrandDefinition(
                id: ProviderID.groq,
                displayName: "Groq",
                companyName: nil,
                logoAssetName: "ProviderLogo.Groq.Light",
                darkModeLogoAssetName: "ProviderLogo.Groq.Dark",
                systemSymbolName: nil,
                preferredLogoTreatment: .adaptiveMonochrome,
                officialBrandColor: Color(hex: "F55036"),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 0.92, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.10
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "Groq.com Sanity CDN mark (41×40 SVG served from cdn.sanity.io on groq.com)",
                    retrievalDate: retrievalDate,
                    notes: "Official monochrome mark. Light = near-black; dark = near-white. Geometry unchanged."
                ),
                accessibilityLabel: "Groq"
            ),
            ProviderBrandDefinition(
                id: ProviderID.openrouter,
                displayName: "OpenRouter",
                companyName: nil,
                logoAssetName: "ProviderLogo.OpenRouter.Light",
                darkModeLogoAssetName: "ProviderLogo.OpenRouter.Dark",
                systemSymbolName: nil,
                preferredLogoTreatment: .adaptiveMonochrome,
                officialBrandColor: Color(hex: "6566F1"),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 0.90, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.10
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "OpenRouterTeam/sign-in-with-openrouter public/openrouter-logo.svg (provider-owned GitHub)",
                    retrievalDate: retrievalDate,
                    notes: "Official monochrome OR mark. Light/dark fills only — no redesign."
                ),
                accessibilityLabel: "OpenRouter"
            ),
            ProviderBrandDefinition(
                id: ProviderID.longCat,
                displayName: "LongCat",
                companyName: "Meituan",
                logoAssetName: "ProviderLogo.LongCat",
                darkModeLogoAssetName: nil,
                systemSymbolName: nil,
                preferredLogoTreatment: .fullColor,
                officialBrandColor: Color(hex: "29E154"),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 1.0, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.0
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "LongCat official site favicon — s3plus.meituan.net/aigc-media-resources/longcat/yeqian-logo.svg",
                    retrievalDate: "2026-07-26",
                    notes: "Official green LongCat mark on its white rounded tile. Keep original colors and geometry."
                ),
                accessibilityLabel: "Meituan LongCat"
            ),
            ProviderBrandDefinition(
                id: ProviderID.grok,
                displayName: "Grok",
                companyName: "xAI",
                logoAssetName: "ProviderLogo.Grok",
                darkModeLogoAssetName: nil,
                systemSymbolName: nil,
                preferredLogoTreatment: .fullColor,
                officialBrandColor: Color(uiColor: .label),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 1.0, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.0
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "Wikimedia Commons Grok logo without text.svg (credited to xAI; public domain)",
                    retrievalDate: retrievalDate,
                    notes: "Self-contained black tile with white slash. Do not recolor or crop the tile."
                ),
                accessibilityLabel: "xAI Grok"
            ),
            ProviderBrandDefinition(
                id: ProviderID.deepseek,
                displayName: "DeepSeek",
                companyName: nil,
                logoAssetName: "ProviderLogo.DeepSeek",
                darkModeLogoAssetName: nil,
                systemSymbolName: nil,
                preferredLogoTreatment: .fullColor,
                officialBrandColor: Color(hex: "4D6BFE"),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 1.05, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.08
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "Wikimedia Commons DeepSeek-icon.svg (credit: chat.deepseek.com; MIT)",
                    retrievalDate: retrievalDate,
                    notes: "Official DeepSeek whale symbol (#4D6BFE). Keep original blue; no tint."
                ),
                accessibilityLabel: "DeepSeek"
            ),
            ProviderBrandDefinition(
                id: ProviderID.opencode,
                displayName: "OpenCode Go",
                companyName: "OpenCode",
                logoAssetName: "ProviderLogo.OpenCode.Light",
                darkModeLogoAssetName: "ProviderLogo.OpenCode.Dark",
                systemSymbolName: nil,
                preferredLogoTreatment: .fullColor,
                officialBrandColor: Color(hex: "211E1E"),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 1.0, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.0
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "OpenCode brand kit square logos — opencode.ai/brand (anomalyco/opencode packages/console/app/src/asset/brand)",
                    retrievalDate: retrievalDate,
                    notes: "Official square O mark. Light/dark tiles from brand page; geometry unchanged."
                ),
                accessibilityLabel: "OpenCode Go"
            ),
            ProviderBrandDefinition(
                id: ProviderID.qwenCode,
                displayName: "Qwen Code",
                companyName: "Alibaba Cloud",
                logoAssetName: "ProviderLogo.QwenCode",
                darkModeLogoAssetName: nil,
                systemSymbolName: nil,
                preferredLogoTreatment: .fullColor,
                officialBrandColor: Color(hex: "6D44E8"),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 1.08, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.08
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "QwenLM/qwen-code packages/desktop/.../brands/qwen-code/icon.svg (official product icon)",
                    retrievalDate: retrievalDate,
                    notes: "Official Qwen Code geometric mark (#6D44E8). Do not invent Alibaba-orange substitutes."
                ),
                accessibilityLabel: "Qwen Code"
            ),
            ProviderBrandDefinition(
                id: ProviderID.kimiCode,
                displayName: "Kimi Code",
                companyName: "Moonshot",
                logoAssetName: "ProviderLogo.KimiCode",
                darkModeLogoAssetName: nil,
                systemSymbolName: nil,
                preferredLogoTreatment: .fullColor,
                officialBrandColor: Color(hex: "1783FF"),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 1.0, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.0
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .official,
                    sourceSummary: "MoonshotAI/Branding-Guide scenarios/03-icon-without-kimi/kimi-icon-right-angle.png (moonshotai.github.io/Branding-Guide)",
                    retrievalDate: retrievalDate,
                    notes: "Official KIMI right-angle icon from Moonshot brand guidelines. Self-contained tile."
                ),
                accessibilityLabel: "Kimi Code"
            ),
            ProviderBrandDefinition(
                id: ProviderID.custom,
                displayName: "Custom",
                companyName: "OpenAI-compatible",
                logoAssetName: nil,
                darkModeLogoAssetName: nil,
                systemSymbolName: "server.rack",
                preferredLogoTreatment: .genericEndpoint,
                officialBrandColor: Color(uiColor: .secondaryLabel),
                opticalProfile: ProviderLogoOpticalProfile(
                    scale: 0.88, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.12
                ),
                assetProvenance: ProviderAssetProvenance(
                    status: .bellLinkNeutral,
                    sourceSummary: "Bell Link generic endpoint identity (SF Symbol server.rack)",
                    retrievalDate: retrievalDate,
                    notes: "Must never display the OpenAI mark. Secondary label communicates OpenAI-compatible."
                ),
                accessibilityLabel: "Custom OpenAI-compatible endpoint"
            ),
            apple(
                id: ProviderID.appleOnDevice,
                company: "On-Device",
                label: "Apple On-Device"
            ),
            apple(
                id: ProviderID.applePCC,
                company: "Private Cloud",
                label: "Apple Private Cloud Compute"
            ),
            apple(
                id: ProviderID.appleAuto,
                company: "Automatic",
                label: "Apple Automatic"
            )
        ]
    }

    private static func unresolved(
        id: String,
        displayName: String,
        companyName: String?,
        accent: Color,
        needed: String
    ) -> ProviderBrandDefinition {
        ProviderBrandDefinition(
            id: id,
            displayName: displayName,
            companyName: companyName,
            logoAssetName: nil,
            darkModeLogoAssetName: nil,
            systemSymbolName: "network",
            preferredLogoTreatment: .genericEndpoint,
            officialBrandColor: accent,
            opticalProfile: ProviderLogoOpticalProfile(
                scale: 0.88, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.12
            ),
            assetProvenance: ProviderAssetProvenance(
                status: .unresolved,
                sourceSummary: "Unresolved — neutral generic endpoint mark (no invented logo)",
                retrievalDate: retrievalDate,
                notes: needed
            ),
            accessibilityLabel: displayName
        )
    }

    private static func apple(id: String, company: String, label: String) -> ProviderBrandDefinition {
        ProviderBrandDefinition(
            id: id,
            displayName: "Apple",
            companyName: company,
            logoAssetName: nil,
            darkModeLogoAssetName: nil,
            systemSymbolName: "apple.logo",
            preferredLogoTreatment: .systemSymbol,
            officialBrandColor: Color(uiColor: .label),
            opticalProfile: ProviderLogoOpticalProfile(
                scale: 0.92, horizontalOffset: 0, verticalOffset: 0, minimumClearSpace: 0.10
            ),
            assetProvenance: ProviderAssetProvenance(
                status: .systemProvided,
                sourceSummary: "Apple SF Symbol apple.logo (system-provided Apple mark)",
                retrievalDate: retrievalDate,
                notes: "Uses Apple’s system symbol; not a third-party recreation."
            ),
            accessibilityLabel: label
        )
    }

    private static func unresolvedDefinition(for providerID: String) -> ProviderBrandDefinition {
        unresolved(
            id: providerID,
            displayName: providerID,
            companyName: nil,
            accent: Theme.interactive,
            needed: "Unknown provider — supply official brand assets before shipping a custom mark"
        )
    }
}
