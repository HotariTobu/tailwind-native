import SwiftUI

public extension View {
    func invisible(_ hidden: Bool = true) -> some View {
        opacity(hidden ? 0 : 1).allowsHitTesting(!hidden).disabled(hidden).accessibilityHidden(true, isEnabled: hidden)
    }
}
