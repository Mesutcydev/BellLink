import SwiftUI

/// Compact Routing Profile chooser for Settings / model sheet / onboarding.
struct RoutingProfilePicker: View {
    @Binding var selection: RoutingStrategy
    var showsDetail: Bool = true

    var body: some View {
        VStack(spacing: Theme.Spacing.sm) {
            ForEach(RoutingStrategy.allCases) { profile in
                Button {
                    selection = profile
                } label: {
                    HStack(alignment: .top, spacing: Theme.Spacing.md) {
                        Image(systemName: selection == profile ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selection == profile ? Theme.interactive : .secondary)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.profileName)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            if showsDetail {
                                Text(profile.profileDetail)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(Theme.Spacing.md)
                    .background(
                        Theme.surface,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                            .strokeBorder(
                                selection == profile ? Theme.interactive.opacity(0.55) : .clear,
                                lineWidth: 1.5
                            )
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == profile ? .isSelected : [])
                .accessibilityLabel("\(profile.profileName). \(profile.profileDetail)")
            }
        }
    }
}
