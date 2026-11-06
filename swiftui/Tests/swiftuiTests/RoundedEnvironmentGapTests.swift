import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
private struct TransformedCornerReference: Shape {
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0,
            bottomTrailingRadius: 12, topTrailingRadius: 12, style: .circular).path(in: rect)
    }
}
@MainActor struct RoundedEnvironmentGapTests {
    @Test func nativeEnvironmentTransformIsNotEquivalentToReadingAPublishedWriterValue() throws {
        let actual = try renderedImage(Color.clear.frame(width:48,height:40).roundedS(12.0)
            .transformEnvironment(\.layoutDirection) { $0 = .rightToLeft }.bg(.black))
        let reference = try renderedImage(Color.clear.frame(width:48,height:40)
            .background(TransformedCornerReference().fill(.black)))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
    }
}
#endif
