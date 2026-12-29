import SwiftUI

extension View {
    /// Limits descendant blend modes to this group's own backdrop.
    public func isolate() -> some View { compositingGroup() }
}
