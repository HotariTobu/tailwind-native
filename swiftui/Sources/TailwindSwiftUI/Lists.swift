import SwiftUI

public extension TW {
    static func listDisc() -> Text { Text(verbatim: "•\u{00A0}") }
    static func listCircle() -> Text { Text(verbatim: "◦\u{00A0}") }
    static func listSquare() -> Text { Text(verbatim: "▪\u{FE0E}\u{00A0}") }
    static func listNone() -> Text { Text(verbatim: "") }
    static func listDecimal(_ itemNumber: Int = 1) -> Text { Text(verbatim: "\(itemNumber).\u{00A0}") }
}

public extension Text {
    /// Insert a marker into the first line of this native text paragraph.
    func listInside(_ marker: Text?) -> Text {
        guard let marker else { return self }
        let isolate = Text(verbatim: "\u{2068}")
        let end = Text(verbatim: "\u{2069}")
        return Text("\(isolate)\(marker)\(end)\(self)")
    }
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
