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
@MainActor private final class CornerTransformCalls { var value = 0 }
private struct MountedCornerTransformReference: View {
    @Environment(\.layoutDirection) private var direction
    var body: some View {
        Color.clear.frame(width:48,height:40).background(
            UnevenRoundedRectangle(topLeadingRadius: direction == .rightToLeft ? 0 : 12,
                bottomLeadingRadius: direction == .rightToLeft ? 0 : 12,
                bottomTrailingRadius: direction == .rightToLeft ? 12 : 0,
                topTrailingRadius: direction == .rightToLeft ? 12 : 0, style: .circular).fill(.black))
            .environment(\.layoutDirection, .leftToRight)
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
    @Test func nativeTransformIsEvaluatedOnceBySwiftUIAndReusedNativePayloadDoesNotSupplyForegroundRadius() throws {
        let actualCalls = CornerTransformCalls(), nativeCalls = CornerTransformCalls()
        let shared = Color.clear.frame(width:48,height:40).roundedS(12.0)
        let actual = shared.transformEnvironment(\.layoutDirection) { actualCalls.value += 1; $0 = .rightToLeft }
            .overlay { shared.environment(\.layoutDirection, .leftToRight) }.bg(.black)
        let expected = MountedCornerTransformReference()
            .transformEnvironment(\.layoutDirection) { nativeCalls.value += 1; $0 = .rightToLeft }
        let first = try renderedImage(actual), reference = try renderedImage(expected)
        #expect(try #require(first.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
        #expect(nativeCalls.value > 0 && actualCalls.value == nativeCalls.value)
    }
    @Test func laterLogicalDeclarationRetainsItsOwnNativeEnvironmentAcrossAnEarlierBackgroundConsumer() throws {
        let actual = Color.clear.frame(width:48,height:40).roundedS(12.0)
            .transformEnvironment(\.layoutDirection) { $0 = .rightToLeft }.bg(.black)
            .roundedE(8.0).environment(\.layoutDirection, .leftToRight)
        let reference = Color.clear.frame(width:48,height:40)
            .background(UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0,
                bottomTrailingRadius: 8, topTrailingRadius: 8, style: .circular).fill(.black))
            .environment(\.layoutDirection, .leftToRight)
        let image = try renderedImage(actual), expected = try renderedImage(reference)
        #expect(try #require(image.dataProvider?.data) as Data == #require(expected.dataProvider?.data) as Data)
    }

    @Test func twoOwnedBackgroundConsumersKeepTheirOwnForegroundRegistrationScopes() throws {
        let actual = Color.clear.frame(width:48,height:40).roundedS(12.0)
            .transformEnvironment(\.layoutDirection) { $0 = .rightToLeft }.bg(.black)
            .padding(4).bg(Color.blue)
        let shape = UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0,
            bottomTrailingRadius: 12, topTrailingRadius: 12, style: .circular)
        let reference = Color.clear.frame(width:48,height:40).background(shape.fill(.black))
            .padding(4).background(shape.fill(.blue)).environment(\.layoutDirection, .leftToRight)
        let image = try renderedImage(actual), expected = try renderedImage(reference)
        #expect(try #require(image.dataProvider?.data) as Data == #require(expected.dataProvider?.data) as Data)
    }
}
#endif
