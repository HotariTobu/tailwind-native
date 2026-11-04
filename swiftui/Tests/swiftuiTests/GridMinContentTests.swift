import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
private struct NativeGridTrackProbe: Layout {
    let report: (CGFloat) -> Void
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        report(bounds.width)
        subviews[0].place(at: bounds.origin, proposal: proposal)
    }
}

@MainActor @Test func gridAutoTracksHaveAnUnresolvedNativeWordMinimum() throws {
    let font = Font.system(size: 20, design: .monospaced)
    let word = try #require(ImageRenderer(content: Text("Alpha").font(font)).cgImage)
    var trackWidth: CGFloat = 0
    let grid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
        NativeGridTrackProbe(report: { trackWidth = $0 }) {
            Text("Alpha beta").font(font)
        }.gridItem(stretchWidth: true)
        Color.clear
    }.frame(width: 40, height: 80)
    _ = try #require(ImageRenderer(content: grid).cgImage)
    #expect(word.width > 40)
    withKnownIssue("SwiftUI's zero-width proposal reports zero instead of the longest unbreakable word; auto-track minimum sizing is incomplete") {
        #expect(trackWidth >= CGFloat(word.width) - 1)
    }
}
#endif
