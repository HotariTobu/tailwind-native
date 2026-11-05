import SwiftUI
import Testing
@testable import swiftui

#if os(macOS) || os(iOS) || os(visionOS)
private struct ExplicitGroupBoxStyle: GroupBoxStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            configuration.label
            configuration.content
        }.padding(3).background(Color.green)
    }
}

@MainActor private func groupBoxPixels<V: View>(_ view: V) throws -> (Int, Int, Data) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 1
    let image = try #require(renderer.cgImage)
    return (image.width, image.height, try #require(image.dataProvider?.data) as Data)
}

@MainActor @Test func preflightGroupBoxRemovesChromeInsetsAndSpacingButKeepsCallerPadding() throws {
    for padding in [CGFloat(0), 5] {
        let label = Color.red.frame(width: 12, height: 4)
        let content = Color.blue.frame(width: 20, height: 8).padding(padding)
        let actual = try groupBoxPixels(GroupBox { content } label: { label }.preflight())
        let native = try groupBoxPixels(VStack(alignment: .leading, spacing: 0) { label; content })
        #expect(actual.0 == Int(20 + padding * 2))
        #expect(actual.1 == Int(12 + padding * 2))
        #expect(actual == native)
    }
}

@MainActor @Test func preflightGroupBoxKeepsNativeExplicitStylePrecedenceInBothModifierOrders() throws {
    let group = GroupBox { Color.blue.frame(width: 20, height: 8) } label: { Color.red.frame(width: 12, height: 4) }
    let inside = try groupBoxPixels(group.groupBoxStyle(ExplicitGroupBoxStyle()).preflight())
    let nativeInside = try groupBoxPixels(group.groupBoxStyle(ExplicitGroupBoxStyle()).groupBoxStyle(TWPreflightGroupBoxStyle()))
    let outside = try groupBoxPixels(group.preflight().groupBoxStyle(ExplicitGroupBoxStyle()))
    let nativeOutside = try groupBoxPixels(group.groupBoxStyle(TWPreflightGroupBoxStyle()).groupBoxStyle(ExplicitGroupBoxStyle()))
    #expect(inside == nativeInside)
    #expect(outside == nativeOutside)
    #expect(inside.0 == 26 && inside.1 == 25)
    #expect(outside.0 == 20 && outside.1 == 12)
}

@MainActor @Test func preflightGroupBoxForwardsTheOriginalExplicitlyStyledAndChangingLabel() throws {
    for title in ["Settings", "Changed settings"] {
        let label = Text(title).font(.system(size: 11, weight: .bold)).foregroundStyle(Color.red)
        let content = Color.blue.frame(width: 20, height: 8)
        let actual = try groupBoxPixels(GroupBox { content } label: { label }.preflight().font(.system(size: 32)))
        let native = try groupBoxPixels(VStack(alignment: .leading, spacing: 0) { label; content }
            .font(.system(size: 32)).lineHeight(.exact(points: 48)))
        #expect(actual == native)
    }
}
#endif
