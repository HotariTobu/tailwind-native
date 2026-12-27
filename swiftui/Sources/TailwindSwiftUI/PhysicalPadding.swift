import SwiftUI

public extension View {
    /// Physical left padding; use ps/pe for layout-direction-aware padding.
    func pl(_ value: Double) -> some View {
        TWPadding(content: self, edges: .physical(left: true), length: .points(TW.spacing(value)))
    }
    func pr(_ value: Double) -> some View {
        TWPadding(content: self, edges: .physical(left: false), length: .points(TW.spacing(value)))
    }
}
