import SwiftUI

// MARK: - Design tokens (secondary screens)

enum BellUI {
    enum Space {
        static let micro: CGFloat = 4
        static let compact: CGFloat = 8
        /// Gap between interactive items (10–14).
        static let item: CGFloat = 12
        static let row: CGFloat = 12
        /// Internal padding inside L2/L3 surfaces (16–18).
        static let padding: CGFloat = 16
        static let standard: CGFloat = 16
        /// Horizontal screen inset (~20).
        static let inset: CGFloat = 20
        /// Section-to-section gap (26–32).
        static let section: CGFloat = 28
        static let major: CGFloat = 28
    }

    enum Radius {
        static let badge: CGFloat = 6
        static let control: CGFloat = 10
        /// L3 interactive item (~14–18).
        static let item: CGFloat = 16
        static let group: CGFloat = 16
        /// L2 section surface (~20–24).
        static let section: CGFloat = 22
        static let panel: CGFloat = 22
    }

    /// Compact selectable row target (still ≥ 44 pt with padding).
    static let rowMinHeight: CGFloat = 52
}

// MARK: - List screen shell

extension View {
    /// Standard secondary-screen chrome: brand canvas, semantic cards, inline title.
    func bellListScreen(title: String) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .tint(Theme.interactive)
    }

    /// Form counterpart to `bellListScreen`; keeps every settings destination on-brand.
    func bellFormScreen(title: String) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .tint(Theme.interactive)
    }
}

extension ToolbarContent {
    /// Prefer plain toolbar text over iOS 26+ liquid-glass capsules.
    @ToolbarContentBuilder
    func bellPlainToolbarBackground() -> some ToolbarContent {
        if #available(iOS 26.0, macOS 26.0, *) {
            self.sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}

// MARK: - Section header

struct BellSectionHeader: View {
    let title: String
    var trailing: String? = nil
    var trailingProminent: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: BellUI.Space.compact) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.5)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(trailingProminent ? Theme.interactive : .secondary)
                    .textCase(.none)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Compact identity header for top-level modal and settings screens.
struct BellScreenIdentityHeader: View {
    let title: String
    let subtitle: String
    var systemImage: String = "bell.and.waves.left.and.right.fill"

    var body: some View {
        HStack(alignment: .center, spacing: BellUI.Space.item) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.interactive)
                .frame(width: 40, height: 40)
                .background(Theme.interactive.opacity(0.11), in: RoundedRectangle(
                    cornerRadius: BellUI.Radius.control,
                    style: .continuous
                ))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Footer

struct BellFooterText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Navigation row

struct BellNavigationRow: View {
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var systemImage: String? = nil
    var valueTint: Color = .secondary
    /// Set false inside `NavigationLink` — the system already draws a chevron.
    var showsChevron: Bool = true

    var body: some View {
        HStack(alignment: .center, spacing: BellUI.Space.row) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.interactive)
                    .frame(width: 26, alignment: .center)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: BellUI.Space.compact)

            if let value, !value.isEmpty {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(valueTint)
                    .lineLimit(1)
            }

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: BellUI.rowMinHeight - 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Toggle row

struct BellToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    var disabled: Bool = false

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Theme.interactive)
        .disabled(disabled)
        .frame(minHeight: BellUI.rowMinHeight - 12)
    }
}

// MARK: - Status row (non-navigating)

struct BellStatusRow: View {
    let title: String
    var subtitle: String? = nil
    var status: String
    var systemImage: String? = nil
    var statusTint: Color = .secondary

    var body: some View {
        HStack(alignment: .center, spacing: BellUI.Space.row) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.interactive)
                    .frame(width: 26, alignment: .center)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: BellUI.Space.compact)

            Text(status)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(statusTint)
        }
        .frame(minHeight: BellUI.rowMinHeight - 12)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Model row (legacy Settings / misc)

struct BellModelRow: View {
    let title: String
    let subtitle: String
    var selected: Bool = false
    var needsSetup: Bool = false
    var unavailable: Bool = false
    var showsMemory: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: BellUI.Space.row) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(selected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: BellUI.Space.compact)

            if showsMemory {
                Image(systemName: "brain.head.profile")
                    .font(.caption)
                    .foregroundStyle(Theme.interactive)
                    .accessibilityLabel("Has instructions")
            }

            if needsSetup {
                Image(systemName: "key.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("API key required")
            } else if unavailable {
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Unavailable")
            } else if selected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.interactive)
                    .accessibilityLabel("Selected")
            }
        }
        .frame(minHeight: BellUI.rowMinHeight - 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Compatibility alias

typealias SettingsDestinationLabel = BellNavigationRowCompat

struct BellNavigationRowCompat: View {
    let title: String
    var value: String? = nil
    var valueMultiline: Bool = false

    var body: some View {
        BellNavigationRow(
            title: title,
            subtitle: valueMultiline ? value : nil,
            value: valueMultiline ? nil : value,
            showsChevron: false
        )
    }
}
