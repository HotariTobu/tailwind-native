import SwiftUI

/// The actual native parent subview's mounted controller. It carries layout
/// configuration, never a sibling's measured proposal or authored CSS style.
struct TWElementSizingReceiver: Sendable {
    let context: TWPreferredSizeContext
    var nativeBoundary = false
    var projectionToken: UUID? = nil
    var configuration: TWSizingConfiguration {
        nativeBoundary ? TWSizingConfiguration() : context.configuration
    }
}
private struct TWElementSizingReceiverKey: EnvironmentKey {
    static let defaultValue: TWElementSizingReceiver? = nil
}
extension EnvironmentValues {
    var twElementSizingReceiver: TWElementSizingReceiver? {
        get { self[TWElementSizingReceiverKey.self] }
        set { self[TWElementSizingReceiverKey.self] = newValue }
    }
}

extension TWNativeSizingRoot: TWElementDeclarationSource {
    var twHasElementScope: Bool { (source as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.source = twElementAppending(source, records)
        return copy
    }
}
