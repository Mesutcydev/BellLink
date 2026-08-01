import SwiftUI

/// Reusable provider mark — registry-driven, optically normalized, trademark-safe.
///
/// Bell Link controls containers, spacing, and selection chrome.
/// Provider marks are never stretched, recolored (unless officially monochrome), or reinvented.
struct ProviderLogoView: View {
    let providerID: String
    var size: ProviderLogoSize = .medium
    var presentation: ProviderLogoPresentation = .plain
    var state: ProviderLogoState = .normal
    /// When false, VoiceOver uses the brand accessibility label (for standalone marks).
    var accessibilityHidden: Bool = true

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let def = ProviderBrand.definition(for: providerID)
        let optical = def.opticalProfile
        let side = presentation == .plain ? size.pointSide : size.containerSide

        ZStack {
            containerBackground(for: def)

            mark(def)
                .scaleEffect(optical.scale)
                .offset(x: optical.horizontalOffset, y: optical.verticalOffset)
                .opacity(markOpacity)
                .padding(optical.minimumClearSpace * size.pointSide)
        }
        .frame(width: side, height: side)
        .overlay { selectionChrome }
        // Keep trademarks sharp — communicate unavailable/disabled via chrome & surrounding text, not by washing out the mark.
        .opacity(state == .disabled ? 0.72 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityHidden ? Text("") : Text(stateLabel(def)))
        .accessibilityHidden(accessibilityHidden)
    }

    // MARK: - Mark

    @ViewBuilder
    private func mark(_ def: ProviderBrandDefinition) -> some View {
        switch def.preferredLogoTreatment {
        case .systemSymbol:
            Image(systemName: def.systemSymbolName ?? "apple.logo")
                .font(.system(size: size.pointSide * 0.52, weight: .medium))
                .foregroundStyle(Color(uiColor: .label))
                .symbolRenderingMode(.monochrome)

        case .genericEndpoint:
            Image(systemName: def.systemSymbolName ?? "network")
                .font(.system(size: size.pointSide * 0.48, weight: .semibold))
                .foregroundStyle(Color(uiColor: .secondaryLabel))
                .symbolRenderingMode(.monochrome)

        case .fullColor, .adaptiveMonochrome, .fixedLight, .fixedDark, .wordmark:
            if let name = resolvedAssetName(def), UIImage(named: name) != nil {
                Image(name)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size.pointSide, height: size.pointSide)
            } else {
                // Fail closed to generic — never invent initials.
                Image(systemName: "network")
                    .font(.system(size: size.pointSide * 0.48, weight: .semibold))
                    .foregroundStyle(Color(uiColor: .secondaryLabel))
            }
        }
    }

    private func resolvedAssetName(_ def: ProviderBrandDefinition) -> String? {
        switch def.preferredLogoTreatment {
        case .fixedDark:
            return def.darkModeLogoAssetName ?? def.logoAssetName
        case .fixedLight:
            return def.logoAssetName
        case .adaptiveMonochrome:
            if colorScheme == .dark {
                return def.darkModeLogoAssetName ?? def.logoAssetName
            }
            return def.logoAssetName
        default:
            if colorScheme == .dark, let dark = def.darkModeLogoAssetName {
                return dark
            }
            return def.logoAssetName
        }
    }

    // MARK: - Container

    @ViewBuilder
    private func containerBackground(for def: ProviderBrandDefinition) -> some View {
        // Self-contained brand tiles (OpenAI green, Claude icon) skip outer plates —
        // Bell Link only adds selection/routing chrome around them.
        if hasSelfContainedTile(def), presentation != .selected, presentation != .routingNode {
            EmptyView()
        } else {
            switch presentation {
            case .plain:
                EmptyView()
            case .contained, .routingNode, .providerCard:
                RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
                    .fill(plateFill(for: def))
                    .overlay {
                        RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
                            .strokeBorder(plateStroke, lineWidth: contrast == .increased ? 1.2 : 0.6)
                    }
            case .selected:
                RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
                    .fill(plateFill(for: def))
                    .overlay {
                        RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
                            .strokeBorder(Theme.interactive.opacity(0.85), lineWidth: 1.5)
                    }
            }
        }
    }

    private func plateFill(for def: ProviderBrandDefinition) -> Color {
        if def.preferredLogoTreatment == .genericEndpoint
            || def.preferredLogoTreatment == .systemSymbol
            || def.preferredLogoTreatment == .adaptiveMonochrome {
            return Theme.chip
        }
        return Theme.chip.opacity(0.7)
    }

    private var plateStroke: Color {
        Color(uiColor: .separator).opacity(contrast == .increased ? 0.9 : 0.45)
    }

    private func hasSelfContainedTile(_ def: ProviderBrandDefinition) -> Bool {
        // Official marks that already ship a filled square tile.
        switch def.id {
        case ProviderID.openai, ProviderID.anthropic,
             ProviderID.opencode, ProviderID.kimiCode, ProviderID.grok:
            return true
        default:
            return false
        }
    }

    @ViewBuilder
    private var selectionChrome: some View {
        if state == .selected || presentation == .selected {
            RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
                .strokeBorder(Theme.interactive, lineWidth: differentiateWithoutColor ? 2.5 : 1.75)
        } else if state == .error {
            RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
                .strokeBorder(Color.red.opacity(0.85), lineWidth: 1.5)
        }
    }

    private var markOpacity: Double {
        switch state {
        case .disabled: return 0.85
        case .unavailable: return 1
        case .error: return 0.95
        default: return 1
        }
    }

    private func stateLabel(_ def: ProviderBrandDefinition) -> String {
        let base = def.accessibilityLabel
        switch state {
        case .selected: return "\(base), selected provider"
        case .disabled: return "\(base), disabled"
        case .unavailable: return "\(base), unavailable"
        case .error: return "\(base), error"
        case .normal: return base
        }
    }
}

/// Back-compatible wrapper used throughout existing views.
struct ProviderLogo: View {
    let providerID: String
    var size: ProviderLogoSize = .header
    var presentation: ProviderLogoPresentation = .contained
    var state: ProviderLogoState = .normal
    var showsAccessibilityLabel: Bool = false

    var body: some View {
        ProviderLogoView(
            providerID: providerID,
            size: mappedSize,
            presentation: presentation,
            state: state,
            accessibilityHidden: !showsAccessibilityLabel
        )
    }

    private var mappedSize: ProviderLogoSize {
        switch size {
        case .header: return .large
        case .compact: return .medium
        default: return size
        }
    }
}

#if DEBUG
/// Visual audit of every provider mark across sizes, modes, and states.
struct ProviderLogoGallery: View {
    @Environment(\.colorScheme) private var colorScheme

    private let previewSizes: [ProviderLogoSize] = [.compact, .small, .medium, .large]

    var body: some View {
        List {
            Section {
                Text("Official marks keep original geometry. Unresolved providers use the Bell Link generic endpoint treatment — never initials or invented logos.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Registry (\(ProviderBrand.allDefinitions.count))") {
                ForEach(ProviderBrand.allDefinitions) { def in
                    NavigationLink {
                        providerDetail(def)
                    } label: {
                        HStack(spacing: 12) {
                            ProviderLogoView(
                                providerID: def.id,
                                size: .large,
                                presentation: .providerCard,
                                accessibilityHidden: true
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(def.displayName)
                                    .font(.body.weight(.medium))
                                Text(statusLine(def))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let asset = ProviderBrand.assetName(for: def.id, colorScheme: colorScheme) {
                                    Text(asset)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            Spacer(minLength: 0)
                            statusChip(def)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            Section("Sizes") {
                ForEach(ProviderID.allKnown.prefix(6), id: \.self) { id in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ProviderBrand.friendlyName(forID: id))
                            .font(.caption.weight(.semibold))
                        HStack(spacing: 12) {
                            ForEach(previewSizes, id: \.self) { sz in
                                VStack(spacing: 4) {
                                    ProviderLogoView(providerID: id, size: sz, presentation: .contained)
                                    Text("\(Int(sz.pointSide))")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("States · OpenAI") {
                stateRow(.normal, "Normal")
                stateRow(.selected, "Selected")
                stateRow(.disabled, "Disabled")
                stateRow(.unavailable, "Unavailable")
                stateRow(.error, "Error")
            }

            Section("Presentations · Gemini") {
                presentationRow(.plain, "Plain")
                presentationRow(.contained, "Contained")
                presentationRow(.selected, "Selected")
                presentationRow(.routingNode, "Routing node")
                presentationRow(.providerCard, "Provider card")
            }

            Section("Custom must not impersonate OpenAI") {
                HStack(spacing: 16) {
                    VStack {
                        ProviderLogoView(providerID: ProviderID.custom, size: .large, presentation: .providerCard)
                        Text("Custom")
                            .font(.caption2)
                    }
                    VStack {
                        ProviderLogoView(providerID: ProviderID.openai, size: .large, presentation: .providerCard)
                        Text("OpenAI")
                            .font(.caption2)
                    }
                    Spacer()
                }
                Text("Custom endpoints always use the generic server mark.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Provider logos")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func providerDetail(_ def: ProviderBrandDefinition) -> some View {
        List {
            Section {
                HStack {
                    Spacer()
                    ProviderLogoView(providerID: def.id, size: .hero, presentation: .providerCard)
                    Spacer()
                }
                .listRowBackground(Color.clear)
            }
            LabeledContent("ID", value: def.id)
            LabeledContent("Display", value: def.displayName)
            LabeledContent("Treatment", value: def.preferredLogoTreatment.rawValue)
            LabeledContent("Status", value: def.assetProvenance.status.rawValue)
            LabeledContent("Source") {
                Text(def.assetProvenance.sourceSummary)
                    .font(.caption)
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("Retrieved", value: def.assetProvenance.retrievalDate)
            LabeledContent("Notes") {
                Text(def.assetProvenance.notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("Optical scale", value: String(format: "%.2f", def.opticalProfile.scale))
            if let light = def.logoAssetName {
                LabeledContent("Light asset", value: light)
            }
            if let dark = def.darkModeLogoAssetName {
                LabeledContent("Dark asset", value: dark)
            }
        }
        .navigationTitle(def.displayName)
    }

    private func statusLine(_ def: ProviderBrandDefinition) -> String {
        switch def.assetProvenance.status {
        case .official: return "Official asset"
        case .unresolved: return "Unresolved · generic"
        case .bellLinkNeutral: return "Bell Link neutral"
        case .systemProvided: return "System symbol"
        }
    }

    @ViewBuilder
    private func statusChip(_ def: ProviderBrandDefinition) -> some View {
        Text(def.assetProvenance.status == .official ? "Official" : def.assetProvenance.status.rawValue)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(def.assetProvenance.status == .official ? Theme.ok : .orange)
    }

    private func stateRow(_ state: ProviderLogoState, _ title: String) -> some View {
        HStack {
            ProviderLogoView(
                providerID: ProviderID.openai,
                size: .large,
                presentation: .contained,
                state: state
            )
            Text(title)
            Spacer()
        }
    }

    private func presentationRow(_ presentation: ProviderLogoPresentation, _ title: String) -> some View {
        HStack {
            ProviderLogoView(
                providerID: ProviderID.gemini,
                size: .large,
                presentation: presentation,
                state: presentation == .selected ? .selected : .normal
            )
            Text(title)
            Spacer()
        }
    }
}

#Preview("ProviderLogoGallery") {
    NavigationStack { ProviderLogoGallery() }
}

#Preview("ProviderLogoGallery Dark") {
    NavigationStack { ProviderLogoGallery() }
        .preferredColorScheme(.dark)
}
#endif
