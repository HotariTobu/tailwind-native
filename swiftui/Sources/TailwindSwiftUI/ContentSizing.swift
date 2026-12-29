import SwiftUI

extension View {
    /// Uses the native content's ideal width without optional line wrapping.
    public func wMax() -> some View { TWPreferredSize(content: self, options: TWSizeOptions(width: .maxContent)) }
    /// Uses the native content's full height at the resolved width.
    public func hMax() -> some View { TWPreferredSize(content: self, options: TWSizeOptions(height: .maxContent)) }
}
