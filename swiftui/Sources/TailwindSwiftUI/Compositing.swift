import SwiftUI

public extension View {
    /// Limits descendant blend modes to this group's own backdrop.
    func isolate() -> some View { compositingGroup() }
}
