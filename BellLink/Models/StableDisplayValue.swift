import Foundation

/// Gives content-driven SwiftUI rows stable, duplicate-safe identity while
/// keeping their display position available as ordinary row data.
struct StableDisplayValue<Value: Hashable>: Identifiable {
    struct ID: Hashable {
        let value: Value
        let occurrence: Int
    }

    let id: ID
    let index: Int
    let value: Value
}

func stableDisplayValues<Value: Hashable>(
    _ values: [Value]
) -> [StableDisplayValue<Value>] {
    var occurrences: [Value: Int] = [:]
    return values.enumerated().map { index, value in
        let occurrence = occurrences[value, default: 0]
        occurrences[value] = occurrence + 1
        return StableDisplayValue(
            id: .init(value: value, occurrence: occurrence),
            index: index,
            value: value
        )
    }
}
