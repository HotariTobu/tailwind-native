import SwiftUI

public extension TW {
    static func listDisc() -> Text { Text(verbatim: "•\u{00A0}") }
    static func listCircle() -> Text { Text(verbatim: "◦\u{00A0}") }
    static func listSquare() -> Text { Text(verbatim: "▪\u{FE0E}\u{00A0}") }
    static func listNone() -> Text { Text(verbatim: "") }
    static func listDecimal(_ itemNumber: Int = 1) -> Text { Text(verbatim: "\(itemNumber).\u{00A0}") }
}

public extension View {
    /// Place a native marker outside the content without reserving layout space.
    /// Apply shared font and color modifiers outside this modifier to style both.
    func listOutside<Marker: View>(@ViewBuilder marker: () -> Marker) -> some View {
        overlay(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
            marker().fixedSize()
                .alignmentGuide(.leading) { $0[.trailing] }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
