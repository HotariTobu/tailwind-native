import SwiftUI
@testable import TailwindSwiftUI
import Testing

@Suite
struct ParagraphTests {
    @Test
    func alignSubAndAlignSuperSetExpectedBaselineOffsets() {
        let sub = AttributedString("2").alignSub(parentFontSize: 15)
        let sup = AttributedString("2").alignSuper(parentFontSize: 15)
        let inactiveSub = AttributedString("2").alignSub(parentFontSize: 15, active: false)
        let baseline = sub.alignBaseline()

        #expect(sub.swiftUI.baselineOffset == -3.0)
        #expect(sup.swiftUI.baselineOffset == 5.0)
        #expect(inactiveSub.swiftUI.baselineOffset == nil)
        #expect(baseline.swiftUI.baselineOffset == 0.0)
    }

    #if os(macOS)
    @Test
    @MainActor
    func paragraphFragmentationAndIndentInTwoColumnFloatBalancesWithoutOverflow() {
        let source = NSAttributedString(
            string: "First paragraph demonstrates first-line indentation together with fragmentation rules so short paragraphs stay intact across column breaks.\n" +
                "Second paragraph verifies widows and orphans enforcement when balancing two columns with an explicit paragraph break between blocks."
        )

        let view = TW.float(
            source,
            count: 2,
            columnGap: 24,
            selectable: false,
            fragmentation: TW.ParagraphFragmentation(avoidInside: true, widows: 2, orphans: 2)
        ) {
            EmptyView()
        }
        .indent(6)
        .font(.system(size: 12))
        .frame(width: 480)

        let fitting = NSHostingView(rootView: view).fittingSize
        let host = hostAndMeasure(view, size: fitting)

        func findColumnsViews(_ root: NSView) -> [TWNativeParagraphColumnsView] {
            var result: [TWNativeParagraphColumnsView] = []
            if let columns = root as? TWNativeParagraphColumnsView { result.append(columns) }
            for subview in root.subviews { result.append(contentsOf: findColumnsViews(subview)) }
            return result
        }

        let columnsViews = findColumnsViews(host)
        #expect(columnsViews.count == 1)
        let columnsView = columnsViews[0]
        #expect(columnsView.textViews.count == 2)
        #expect(columnsView.committedPlan?.columnHeights.count == 2)
        if let plan = columnsView.committedPlan {
            #expect(plan.usedRects.count == 2)
            #expect(plan.usedRects.allSatisfy { !$0.isEmpty })
            #expect(plan.columnHeights.allSatisfy { $0 > 0 })
            let maxHeight = plan.columnHeights.max() ?? 0
            let minHeight = plan.columnHeights.min() ?? 0
            #expect(maxHeight - minHeight <= 40)
        }
        #expect(host.bounds.width <= 480.5)
        #expect(host.bounds.height > 0)
    }

    @Test
    @MainActor
    func alignSubAndAlignSuperHostCleanly() {
        var combined = AttributedString("H")
        combined.append(AttributedString("2").alignSub(parentFontSize: 16))
        combined.append(AttributedString("O and x"))
        combined.append(AttributedString("2").alignSuper(parentFontSize: 16))

        let view = Text(combined)
            .font(.system(size: 16))
            .padding(8)

        let fitting = NSHostingView(rootView: view).fittingSize
        let host = hostAndMeasure(view, size: fitting)
        #expect(host.bounds.width > 0)
        #expect(host.bounds.height > 0)
    }

    @Test
    @MainActor
    func listOutsideUnderRTLLayoutHostsCleanlyWithoutReservingExtraWidth() {
        let plain = Text("مرحبا بالعالم")
            .font(.system(size: 14))
            .environment(\.layoutDirection, .rightToLeft)

        let withOutsideMarker = Text("مرحبا بالعالم")
            .font(.system(size: 14))
            .listOutside { TW.listDecimal(1) }
            .environment(\.layoutDirection, .rightToLeft)

        let plainSize = NSHostingView(rootView: plain).fittingSize
        let markedSize = NSHostingView(rootView: withOutsideMarker).fittingSize

        let rtlList = VStack(alignment: .leading, spacing: 8) {
            Text("العنصر الأول")
                .listOutside { TW.listDecimal(1) }
            Text("العنصر الثاني")
                .listOutside { TW.listDisc() }
        }
        .font(.system(size: 14))
        .padding(.horizontal, 28)
        .environment(\.layoutDirection, .rightToLeft)

        let listSize = NSHostingView(rootView: rtlList).fittingSize
        let hosted = hostAndMeasure(rtlList, size: listSize)

        #expect(plainSize.width > 0)
        #expect(abs(markedSize.width - plainSize.width) < 1.0)
        #expect(hosted.bounds.width > 0)
        #expect(hosted.bounds.height > 0)
    }
    #endif
}
