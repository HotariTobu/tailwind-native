import SwiftUI
import Testing
import Synchronization
@testable import swiftui

#if os(macOS)
private final class GridScopeSizes: Sendable {
    private let storage = Mutex<[String: [CGFloat]]>([:])
    func record(_ key: String, _ value: [CGFloat]) { storage.withLock { $0[key] = value } }
    func value(_ key: String) -> [CGFloat]? { storage.withLock { $0[key] } }
}
private struct GridScopeQuery: Layout {
    let key: String
    let width: CGFloat
    let sizes: GridScopeSizes
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let zero = subviews[0].sizeThatFits(ProposedViewSize(width: 0, height: nil))
        let ideal = subviews[0].sizeThatFits(.unspecified)
        let finite = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: 80))
        sizes.record(key, [zero.width, zero.height, ideal.width, ideal.height, finite.width, finite.height])
        return CGSize(width: width, height: 80)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: width, height: 80))
    }
}
@MainActor private func gridScopePixels<V: View>(_ view: V, key: String, width: CGFloat, sizes: GridScopeSizes) throws -> Data {
    let image = try #require(ImageRenderer(content: GridScopeQuery(key: key, width: width, sizes: sizes) { view }).cgImage)
    let bytes = try #require(image.dataProvider?.data) as Data
    try #require(bytes.contains { $0 != 0 })
    return bytes
}

@MainActor @Test func automaticGridMetadataLeavesNativeStacksUnchanged() throws {
    let text = Text("Alpha beta").font(.system(size: 20, design: .monospaced))
    for width: CGFloat in [40, 80, 120] {
        for horizontal in [true, false] {
            let sizes = GridScopeSizes()
            var pixels: [String: Data] = [:]
            for mode in ["native", "generic", "typed"] {
                let child: AnyView
                switch mode {
                case "generic": child = AnyView(AnyView(text).gridItem())
                case "typed": child = AnyView(text.gridItem())
                default: child = AnyView(text)
                }
                let sibling = Text("WW WW").font(.system(size: 20, design: .monospaced))
                let stack = horizontal
                    ? AnyView(HStack(alignment: .top, spacing: 0) { child; sibling })
                    : AnyView(VStack(alignment: .leading, spacing: 0) { child; sibling })
                pixels[mode] = try gridScopePixels(stack, key: mode, width: width, sizes: sizes)
            }
            #expect(pixels["typed"] == pixels["native"])
            #expect(pixels["generic"] == pixels["native"])
            #expect(sizes.value("typed") == sizes.value("native"))
            #expect(sizes.value("generic") == sizes.value("native"))
        }
    }
}

@MainActor @Test func automaticGridMinimumWorksWithAnyLayoutAndStaysOutOfNestedStacks() throws {
    let text = Text("Alpha beta").font(.system(size: 20, design: .monospaced))
    for width: CGFloat in [40, 80, 200] {
        let sizes = GridScopeSizes()
        let themed = try gridScopePixels(TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
            text.gridItem(stretchWidth: true)
            Color.clear
        }, key: "themed", width: width, sizes: sizes)
        let erased = try gridScopePixels(AnyLayout(TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)])) {
            text.gridItem(stretchWidth: true)
            Color.clear
        }, key: "erased", width: width, sizes: sizes)
        #expect(themed == erased)
        #expect(sizes.value("themed") == sizes.value("erased"))
        var nested: [String: Data] = [:]
        for mode in ["generic", "typed"] {
            let child = mode == "typed" ? AnyView(text.gridItem()) : AnyView(AnyView(text).gridItem())
            nested[mode] = try gridScopePixels(TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
                HStack(alignment: .top, spacing: 0) {
                    child
                    Text("WW WW").font(.system(size: 20, design: .monospaced))
                }
                Color.clear
            }, key: mode, width: width, sizes: sizes)
        }
        #expect(nested["typed"] == nested["generic"])
        #expect(sizes.value("typed") == sizes.value("generic"))
    }
}

@MainActor @Test func automaticGridMinimumPreservesAuthoredWidthsInBothOrders() throws {
    let text = Text("Alpha beta").font(.system(size: 20, design: .monospaced))
    for width: CGFloat in [40, 80, 200] {
        for operation in ["fixedOuter", "fixedInner", "zeroOuter", "zeroInner", "nativeFixedOuter", "nativeFixedInner", "nativeMaxOuter", "nativeMaxInner", "utilityMaxOuter", "utilityMaxInner"] {
            let sizes = GridScopeSizes()
            var pixels: [String: Data] = [:]
            for typed in [true, false] {
                let child: AnyView
                switch operation {
                case "fractionOuter": child = typed ? AnyView(text.gridItem(stretchWidth: true).wFraction(0.5)) : AnyView(AnyView(text).gridItem(stretchWidth: true).wFraction(0.5))
                case "fractionInner": child = typed ? AnyView(text.wFraction(0.5).gridItem(stretchWidth: true)) : AnyView(AnyView(text).wFraction(0.5).gridItem(stretchWidth: true))
                case "fullFractionOuter": child = typed ? AnyView(text.gridItem(stretchWidth: true).wFraction(1)) : AnyView(AnyView(text).gridItem(stretchWidth: true).wFraction(1))
                case "fullFractionInner": child = typed ? AnyView(text.wFraction(1).gridItem(stretchWidth: true)) : AnyView(AnyView(text).wFraction(1).gridItem(stretchWidth: true))
                case "zeroOuter": child = typed ? AnyView(text.gridItem(stretchWidth: true).w(0)) : AnyView(AnyView(text).gridItem(stretchWidth: true).w(0))
                case "zeroInner": child = typed ? AnyView(text.w(0).gridItem(stretchWidth: true)) : AnyView(AnyView(text).w(0).gridItem(stretchWidth: true))
                case "fixedOuter": child = typed ? AnyView(text.gridItem(stretchWidth: true).w(2.5)) : AnyView(AnyView(text).gridItem(stretchWidth: true).w(2.5))
                case "fixedInner": child = typed ? AnyView(text.w(2.5).gridItem(stretchWidth: true)) : AnyView(AnyView(text).w(2.5).gridItem(stretchWidth: true))
                case "nativeFixedOuter": child = typed ? AnyView(text.gridItem(stretchWidth: true).frame(width: 10)) : AnyView(AnyView(text).gridItem(stretchWidth: true).frame(width: 10))
                case "nativeFixedInner": child = typed ? AnyView(text.frame(width: 10).gridItem(stretchWidth: true)) : AnyView(AnyView(text).frame(width: 10).gridItem(stretchWidth: true))
                case "nativeMaxOuter": child = typed ? AnyView(text.gridItem(stretchWidth: true).frame(maxWidth: 10)) : AnyView(AnyView(text).gridItem(stretchWidth: true).frame(maxWidth: 10))
                case "nativeMaxInner": child = typed ? AnyView(text.frame(maxWidth: 10).gridItem(stretchWidth: true)) : AnyView(AnyView(text).frame(maxWidth: 10).gridItem(stretchWidth: true))
                case "utilityMaxOuter": child = typed ? AnyView(text.gridItem(stretchWidth: true).maxW(2.5)) : AnyView(AnyView(text).gridItem(stretchWidth: true).maxW(2.5))
                default: child = typed ? AnyView(text.maxW(2.5).gridItem(stretchWidth: true)) : AnyView(AnyView(text).maxW(2.5).gridItem(stretchWidth: true))
                }
                let key = typed ? "typed" : "generic"
                pixels[key] = try gridScopePixels(TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
                    child
                    Color.blue
                }, key: key, width: width, sizes: sizes)
            }
            #expect(pixels["typed"] == pixels["generic"], "\(operation), width \(width)")
            #expect(sizes.value("typed") == sizes.value("generic"), "\(operation), width \(width)")
        }
    }
}
@MainActor @Test func automaticGridSourceKeepsPreferredPercentagesNativeOutsideTheGrid() throws {
    let text = Text("Alpha beta").font(.system(size: 20, design: .monospaced))
    for width: CGFloat in [40, 80, 200] {
        for fraction: Double in [0, 0.5, 1] {
            for outer in [false, true] {
                let sizes = GridScopeSizes()
                let typed = outer ? AnyView(text.gridItem(stretchWidth: true).wFraction(fraction)) : AnyView(text.wFraction(fraction).gridItem(stretchWidth: true))
                let native = outer ? AnyView(AnyView(text).gridItem(stretchWidth: true).wFraction(fraction)) : AnyView(AnyView(text).wFraction(fraction).gridItem(stretchWidth: true))
                let typedPixels = try gridScopePixels(HStack(spacing: 0) { typed; Color.blue.frame(width: 2, height: 2) }, key: "typed", width: width, sizes: sizes)
                let nativePixels = try gridScopePixels(HStack(spacing: 0) { native; Color.blue.frame(width: 2, height: 2) }, key: "native", width: width, sizes: sizes)
                #expect(typedPixels == nativePixels)
                #expect(sizes.value("typed") == sizes.value("native"))
            }
        }
    }
}
#endif
