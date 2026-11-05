import SwiftUI
import Testing
import Synchronization
@testable import swiftui
#if os(macOS)
private final class CyclicTextSizes: Sendable {
    let item = Mutex<CGSize>(.zero)
    let track = Mutex<CGFloat>(0)
}
@MainActor @Test func cyclicPreferredTextWidthsKeepTheSourceMinimumOnlyForAutomaticMinimums() throws {
    var source = AttributedString("Alpha beta")
    source.font = .system(size: 20, design: .monospaced)
    let word = CGFloat(try #require(ImageRenderer(content: Text("Alpha").font(.system(size: 20, design: .monospaced))).cgImage).width)
    for order in ["automatic", "sourceBeforePreferred", "sourceAfterPreferred"] {
        for fraction: Double in [0, 0.5, 1] {
            for zeroMinimum in [false, true] {
                let text = Text(source)
                let base: AnyView
                switch order {
                case "automatic":
                    base = zeroMinimum ? AnyView(text.gridItem(stretchWidth: true).wFraction(fraction).minW(0)) : AnyView(text.gridItem(stretchWidth: true).wFraction(fraction))
                case "sourceBeforePreferred":
                    base = zeroMinimum ? AnyView(text.textIntrinsic(source).wFraction(fraction).minW(0).gridItem(stretchWidth: true)) : AnyView(text.textIntrinsic(source).wFraction(fraction).gridItem(stretchWidth: true))
                default:
                    base = zeroMinimum ? AnyView(text.wFraction(fraction).textIntrinsic(source).minW(0).gridItem(stretchWidth: true)) : AnyView(text.wFraction(fraction).textIntrinsic(source).gridItem(stretchWidth: true))
                }
                let sizes = CyclicTextSizes()
                let space = "\(order).\(fraction).\(zeroMinimum)"
                let grid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
                    base.background {
                        GeometryReader { geometry in
                            Color.clear.onGeometryChange(for: CGSize.self, of: { _ in geometry.size }) { value in sizes.item.withLock { $0 = value } }
                        }
                    }
                    Color.clear.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(space)) }) { value in sizes.track.withLock { $0 = value.minX } }
                }.frame(width: 20, height: 80).coordinateSpace(name: space)
                _ = try #require(ImageRenderer(content: grid).cgImage)
                let expectedTrack: CGFloat = zeroMinimum ? 20 : word
                #expect(sizes.track.withLock { $0 } == expectedTrack, "\(space): cyclic percentage contributes its source word; explicit min-width replaces automatic minimum")
                let actualItem: CGFloat = sizes.item.withLock { $0.width }
                let expectedItem: CGFloat = expectedTrack * CGFloat(fraction)
                let itemMatches: Bool = actualItem == expectedItem
                #expect(itemMatches, "\(space): native preferred percentage still determines the actual item; bits \(Double(actualItem).bitPattern)/\(Double(expectedItem).bitPattern)")
            }
        }
    }
}
@MainActor @Test func cyclicTextKnownFrameValuesKeepNativeFloorsAndCapsBeforeGridErasure() throws {
    let value = String(repeating: "W", count: 40)
    var source = AttributedString(value)
    source.font = .system(size: 20, design: .monospaced)
    let word = CGFloat(try #require(ImageRenderer(content: Text(source)).cgImage).width)
    for fraction: Double in [0, 0.5, 1] {
        let cases: [(AnyView, CGFloat)] = [
            (AnyView(Text(source).wFraction(fraction).frame(minWidth: 100).textIntrinsic(source).gridItem(stretchWidth: true).padding(.horizontal, 10)), word + 20),
            (AnyView(Text(source).wFraction(fraction).frame(width: 100).textIntrinsic(source).gridItem(stretchWidth: true).padding(.horizontal, 10)), 120),
            (AnyView(Text(source).wFraction(fraction).frame(maxWidth: 100).textIntrinsic(source).gridItem(stretchWidth: true).padding(.horizontal, 10)), 120)
        ]
        for (index, pair) in cases.enumerated() {
            let sizes = CyclicTextSizes()
            let space = "native-frame.\(fraction).\(index)"
            let grid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
                pair.0
                Color.clear.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(space)) }) { value in sizes.track.withLock { $0 = value.minX } }
            }.frame(width: 20, height: 80).coordinateSpace(name: space)
            _ = try #require(ImageRenderer(content: grid).cgImage)
            #expect(sizes.track.withLock { $0 } == pair.1)
        }
    }
}
#endif
