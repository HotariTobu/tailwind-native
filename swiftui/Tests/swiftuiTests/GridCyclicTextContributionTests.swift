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
@MainActor private func cyclicTrack<V: View>(_ child: V, key: String) throws -> CGFloat {
    let sizes = CyclicTextSizes()
    let grid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
        child
        Color.clear.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(key)) }) { value in sizes.track.withLock { $0 = value.minX } }
    }.frame(width: 20, height: 80).coordinateSpace(name: key)
    _ = try #require(ImageRenderer(content: grid).cgImage)
    return sizes.track.withLock { $0 }
}
@MainActor @Test func cyclicAuthoredNoWrapPacketKeepsItsPriorityBeforeAndAfterPreferredWidths() throws {
    var source = AttributedString("Alpha beta")
    source.font = .system(size: 20, design: .monospaced)
    let whole = CGFloat(try #require(ImageRenderer(content: Text(source)).cgImage).width)
    for fraction: Double in [0, 0.5, 1] {
        let before = Text(source).textIntrinsic(source, wrapping: .nowrap).wFraction(fraction).gridItem(stretchWidth: true)
        let after = Text(source).wFraction(fraction).textIntrinsic(source, wrapping: .nowrap).gridItem(stretchWidth: true)
        #expect(try cyclicTrack(before, key: "nowrap-before.\(fraction)") == whole)
        #expect(try cyclicTrack(after, key: "nowrap-after.\(fraction)") == whole)
    }
}

@MainActor @Test func inactiveAuthoredTextSourceKeepsTheOriginalOrEarlierContribution() throws {
    var source = AttributedString("Alpha beta")
    let font = Font.system(size:20,design:.monospaced)
    source.font = font
    let word = CGFloat(try renderedImage(Text("Alpha").font(font)).width)
    let whole = CGFloat(try renderedImage(Text(source)).width)
    let base = Text(source).wFraction(0.5)
    let inactive = base.textIntrinsic(source,wrapping:.nowrap,false).gridItem(stretchWidth:true)
    let earlier = base.textIntrinsic(source,wrapping:.nowrap)
        .textIntrinsic(source,wrapping:.normal,false).gridItem(stretchWidth:true)
    let latest = base.textIntrinsic(source,wrapping:.nowrap)
        .textIntrinsic(source,wrapping:.normal).gridItem(stretchWidth:true)
    #expect(try cyclicTrack(inactive,key:"intrinsic-inactive") == word)
    #expect(try cyclicTrack(earlier,key:"intrinsic-earlier") == whole)
    #expect(try cyclicTrack(latest,key:"intrinsic-latest") == word)
}
@MainActor @Test func cyclicKnownNativeFrameAndPaddingKeepExactFractionalCoordinates() throws {
    var source = AttributedString(String(repeating: "W", count: 40))
    source.font = .system(size: 20, design: .monospaced)
    let word = CGFloat(try #require(ImageRenderer(content: Text(source)).cgImage).width)
    for fraction: Double in [0, 0.5, 1] {
        for inset: CGFloat in [0.1, 1 / 3, 7.25] {
            let minimum = Text(source).wFraction(fraction).frame(minWidth: 100.1).textIntrinsic(source).gridItem(stretchWidth: true).padding(.horizontal, inset)
            let capped = Text(source).wFraction(fraction).frame(maxWidth: 100.1).textIntrinsic(source).gridItem(stretchWidth: true).padding(.horizontal, inset)
            let minReference = try cyclicTrack(Color.clear.frame(width: word).padding(.horizontal, inset), key: "min-reference.\(fraction).\(inset)")
            let capReference = try cyclicTrack(Color.clear.frame(width: 100.1).padding(.horizontal, inset), key: "cap-reference.\(fraction).\(inset)")
            let actualMin = try cyclicTrack(minimum, key: "min.\(fraction).\(inset)")
            let actualCap = try cyclicTrack(capped, key: "cap.\(fraction).\(inset)")
            #expect(actualMin == minReference)
            #expect(actualCap == capReference)
        }
    }
}
private final class SharedSourceResult: Sendable { let values = Mutex<[CGFloat?]>([]) }
private struct SharedSourceQuery: Layout {
    let result: SharedSourceResult
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let minimum = twTextIntrinsicContentMinimum(subviews[0])
        let width = TWSizingTraits(subviews[0]).width
        result.values.withLock { $0 = [minimum, width] }
        return subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { subviews[0].place(at: bounds.origin, proposal: proposal) }
}
@MainActor @Test func sharedSourceRootSuppliesRawNativeTextMinimumBeforePreferredSizing() throws {
    let text = Text("Alpha beta").font(.system(size: 20, design: .monospaced))
    let word = CGFloat(try #require(ImageRenderer(content: Text("Alpha").font(.system(size: 20, design: .monospaced))).cgImage).width)
    let values: [(AnyView, CGFloat?, CGFloat)] = [
        (AnyView(TWLayoutSourceRoot(content: text.basis(0).onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in })), nil, word),
        (AnyView(TWLayoutSourceRoot(content: text.w(25).padding(.horizontal, 7))), 114, word + 14),
        (AnyView(TWLayoutSourceRoot(content: text.padding(.horizontal, 7).w(25))), 100, word + 14)
    ]
    for (child, preferred, minimum) in values {
        let result = SharedSourceResult()
        _ = try #require(ImageRenderer(content: SharedSourceQuery(result: result) { child }.frame(width: 20, height: 80)).cgImage)
        let actual = result.values.withLock { $0 }
        #expect(actual[0] == minimum)
        #expect(actual[1] == preferred)
    }
}
#endif
