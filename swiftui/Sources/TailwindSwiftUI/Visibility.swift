import SwiftUI

extension View {
    public func invisible(_ hidden: Bool = true) -> some View {
        TWVisibilityDeclaration(content: self, hidden: hidden)
    }
}
