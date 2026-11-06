import SwiftUI

public extension View {
    func invisible(_ hidden: Bool = true) -> some View {
        TWVisibilityDeclaration(content: self, hidden: hidden)
    }
}
