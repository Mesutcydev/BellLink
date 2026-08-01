import SwiftUI

struct ModelPickerFilterBar: View {
    @Binding var selection: ModelCapabilityFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: BellUI.Space.item) {
                ForEach(ModelCapabilityFilter.allCases) { filter in
                    filterChip(filter)
                }
            }
            // Trailing inset so the last chip never clips against the sheet edge.
            .padding(.leading, 2)
            .padding(.trailing, BellUI.Space.inset)
            .padding(.vertical, 4)
        }
        .listRowInsets(EdgeInsets(
            top: BellUI.Space.compact,
            leading: BellUI.Space.inset,
            bottom: BellUI.Space.compact,
            trailing: 0
        ))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Model filters")
    }

    private func filterChip(_ filter: ModelCapabilityFilter) -> some View {
        let selected = selection == filter
        return Button {
            selection = filter
        } label: {
            Text(filter.label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? Color.white : Color.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule(style: .continuous)
                        .fill(selected ? Theme.interactive : Theme.chip)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel(filter.label)
    }
}
