import SwiftUI

public extension View {
    /// Uses the native content's ideal width without optional line wrapping.
    func wMax() -> some View { TWPreferredSize(content: self, options: TWSizeOptions(width: .maxContent)) }
    /// Uses the native content's full height at the resolved width.
    func hMax() -> some View { TWPreferredSize(content: self, options: TWSizeOptions(height: .maxContent)) }
}
