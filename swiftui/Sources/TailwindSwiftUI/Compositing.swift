import SwiftUI

extension View {
    /// Blends this view with its backdrop, delegating to SwiftUI's native `blendMode(_:)`.
    public func mixBlend(_ mode: BlendMode) -> some View { blendMode(mode) }

    /// Limits descendant blend modes to this group's own backdrop.
    public func isolate() -> some View { compositingGroup() }
}
