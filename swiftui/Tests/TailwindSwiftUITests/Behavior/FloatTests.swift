import SwiftUI
import Testing

@testable import TailwindSwiftUI

@Suite
struct FloatTests {
    #if os(macOS)
        @Test
        @MainActor
        func multiColumnFloatInStyledCardsBalancesIntoTwoColumnsWithoutOverflow() {
            let multiColFloatSource: NSAttributedString = {
                let base = NSMutableAttributedString(
                    string:
                        "Tailwind Native flows a single native attributed paragraph across multiple columns while respecting floated children and clear boundaries. "
                        + "Visit the Tailwind Native Docs for full API coverage across SwiftUI and Jetpack Compose. "
                        + "Each column balances remaining lines cleanly without breaking native text selection or link hit targets across column breaks."
                )
                let linkRange = (base.string as NSString).range(of: "Tailwind Native Docs")
                if linkRange.location != NSNotFound {
                    base.addAttribute(.link, value: URL(string: "https://example.com/docs")!, range: linkRange)
                    base.addAttribute(.foregroundColor, value: NSColor.systemIndigo, range: linkRange)
                    base.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: linkRange)
                }
                return base
            }()

            let fragmentedSource = NSAttributedString(
                string:
                    "First paragraph demonstrates first-line indentation together with fragmentation rules so short paragraphs stay intact across column breaks.\n"
                    + "Second paragraph verifies widows and orphans enforcement when balancing two columns with an explicit paragraph break between blocks."
            )

            let section1 = VStack(alignment: .leading, spacing: 8) {
                Text("Multi-Column Float (2 Columns) + Inline Link")
                    .font(.system(size: 12, weight: .bold))
                    .uppercase()
                    .tracking(.wider, size: .xs)
                    .text(TW.Palette.slate500)
                TW.float(multiColFloatSource, count: 2, columnGap: 24, selectable: false) {
                    Text("FL")
                        .font(.system(size: 14, weight: .bold))
                        .text(TW.Palette.white)
                        .frame(width: 48, height: 48)
                        .bg(TW.Palette.indigo600)
                        .rounded(.lg)
                        .floatLeft()
                    Text("FR")
                        .font(.system(size: 12, weight: .bold))
                        .text(TW.Palette.emerald900)
                        .frame(width: 56, height: 34)
                        .bg(TW.Palette.emerald100)
                        .border(TW.Palette.emerald400, width: 1)
                        .rounded(.md)
                        .floatRight()
                    Text("CLEARED")
                        .font(.system(size: 9, weight: .bold))
                        .text(TW.Palette.amber900)
                        .px(2).py(1)
                        .bg(TW.Palette.amber200)
                        .rounded(.sm)
                        .clearBoth()
                        .floatLeft()
                }
                .font(.system(size: 12))
                .text(TW.Palette.slate800)
            }
            .p(4)
            .bg(TW.Palette.white)
            .border(TW.Palette.slate200, width: 1)
            .rounded(.xl)

            let section2 = VStack(alignment: .leading, spacing: 8) {
                Text("ParagraphFragmentation (avoidInside, orphans/widows=2) + indent(6)")
                    .font(.system(size: 12, weight: .bold))
                    .uppercase()
                    .tracking(.wider, size: .xs)
                    .text(TW.Palette.slate500)
                TW.float(
                    fragmentedSource,
                    count: 2,
                    columnGap: 24,
                    selectable: false,
                    fragmentation: TW.ParagraphFragmentation(avoidInside: true, widows: 2, orphans: 2)
                ) {
                    EmptyView()
                }
                .indent(6)
                .font(.system(size: 12))
                .text(TW.Palette.slate800)
            }
            .p(4)
            .bg(TW.Palette.white)
            .border(TW.Palette.slate200, width: 1)
            .rounded(.xl)

            let root = VStack(alignment: .leading, spacing: 20) {
                section1
                section2
            }
            .p(5)
            .frame(width: 760)
            .bg(TW.Palette.slate100)

            let start = CFAbsoluteTimeGetCurrent()
            let hosting = NSHostingView(rootView: root)
            let fit = hosting.fittingSize
            let host = hostAndMeasure(root, size: fit)
            let elapsed = CFAbsoluteTimeGetCurrent() - start

            func findColumnsViews(_ view: NSView) -> [TWNativeParagraphColumnsView] {
                var result: [TWNativeParagraphColumnsView] = []
                if let c = view as? TWNativeParagraphColumnsView { result.append(c) }
                for sub in view.subviews { result.append(contentsOf: findColumnsViews(sub)) }
                return result
            }
            let views = findColumnsViews(host)
            #expect(elapsed < 2.0)
            #expect(views.count == 2)
            for v in views {
                #expect(v.textViews.count == 2)
                #expect(v.committedPlan?.columnHeights.count == 2)
                #expect(v.committedPlan?.usedRects.first?.isEmpty == false)
                #expect(v.committedPlan?.usedRects.last?.isEmpty == false)
            }
            #expect(views[0].committedPlan?.floatPlacements.count == 3)
            #expect(views[0].committedPlan?.floatPlacements.allSatisfy { $0.column == 0 } == true)
        }

        @Test
        @MainActor
        func multiColumnFloatWithLeftRightClearBothAndLinkDoesNotOverflowOrStall() {
            let source = NSMutableAttributedString(
                string:
                    "Lorem ipsum dolor sit amet, consectetur adipiscing elit. Visit Tailwind Native Docs for complete guides and examples. Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat."
            )
            let linkRange = (source.string as NSString).range(of: "Tailwind Native Docs")
            source.addAttribute(.link, value: URL(string: "https://example.com")!, range: linkRange)

            let card = VStack(alignment: .leading, spacing: 8) {
                Text("Multi-column Float")
                TW.float(source, count: 2, columnGap: 24, selectable: false) {
                    Text("FL").frame(width: 48, height: 48).floatLeft()
                    Text("FR").frame(width: 56, height: 34).floatRight()
                    Text("CLEARED").px(2).py(1).clearBoth().floatLeft()
                }
                .font(.system(size: 12))
            }
            .p(4)
            let root = VStack(alignment: .leading, spacing: 16) {
                card
            }
            .p(5)
            .frame(width: 760, alignment: .topLeading)

            let start = CFAbsoluteTimeGetCurrent()
            let hosting = NSHostingView(rootView: root)
            let fit = hosting.fittingSize
            let host = hostAndMeasure(root, size: CGSize(width: 760, height: max(200, fit.height)))
            let elapsed = CFAbsoluteTimeGetCurrent() - start

            func findColumnsView(_ view: NSView) -> TWNativeParagraphColumnsView? {
                if let columnsView = view as? TWNativeParagraphColumnsView { return columnsView }
                for subview in view.subviews {
                    if let found = findColumnsView(subview) { return found }
                }
                return nil
            }

            let columnsView = findColumnsView(host)
            let plan = columnsView?.committedPlan
            #expect(elapsed < 2.0)
            #expect(plan != nil)
            if let plan {
                #expect(plan.columnHeights.count <= 2)
                #expect(plan.columnHeights.count == 2)
                #expect(columnsView?.textViews.count == 2)
                #expect(!plan.usedRects[0].isEmpty)
                #expect(plan.usedRects[0].height > 0)
                #expect(plan.floatPlacements.count == 3)
                #expect(plan.floatPlacements.allSatisfy { $0.column == 0 })
                let maxFloatY = plan.floatPlacements.map(\.frame.maxY).max() ?? 0
                #expect(plan.size.height >= maxFloatY)
                #expect(plan.size.height >= (plan.usedRects.map(\.maxY).max() ?? 0))
            }

            // Verify zero-size SwiftUI probes (min-size measurement) stay fast and do not collapse height.
            let font = NSFont.systemFont(ofSize: 12)
            let resolved = twNativeParagraphSource(
                source, font: font, foreground: .labelColor,
                paragraph: NSParagraphStyle.default, modernLineHeight: false)
            let children = [
                TWFloatColumnChild(size: CGSize(width: 48, height: 48), side: .left, clear: .none),
                TWFloatColumnChild(size: CGSize(width: 56, height: 34), side: .right, clear: .none),
                TWFloatColumnChild(size: CGSize(width: 70.5, height: 23), side: .left, clear: .both),
            ]
            let probeStart = CFAbsoluteTimeGetCurrent()
            let zeroHeightPlan = twNativeParagraphPlan(
                resolved, proposal: ProposedViewSize(width: 688, height: 0),
                count: 2, preferredWidth: nil, gap: 24, fill: .balance, floatChildren: children, direction: .leftToRight
            )
            let zeroSizePlan = twNativeParagraphPlan(
                resolved, proposal: ProposedViewSize(width: 0, height: 0),
                count: 2, preferredWidth: nil, gap: 24, fill: .balance, floatChildren: children, direction: .leftToRight
            )
            let probeElapsed = CFAbsoluteTimeGetCurrent() - probeStart

            #expect(probeElapsed < 1.0)
            #expect(zeroHeightPlan.columnHeights.count <= 2)
            #expect(zeroHeightPlan.size.height >= 71)
            #expect(!zeroHeightPlan.usedRects[0].isEmpty)
            #expect(zeroSizePlan.columnHeights.count <= 2)
        }

        @Test
        @MainActor
        func floatWithLeftRightAndClearBothLaysOutAndIncreasesHeight() {
            let paragraph = NSAttributedString(
                string:
                    "Lorem ipsum dolor sit amet, consectetur adipiscing elit. Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat."
            )

            var heightWithoutClear: CGFloat = 0
            var widthWithoutClear: CGFloat = 0
            let withoutClearView = TW.float(paragraph) {
                Color.blue
                    .frame(width: 80, height: 80)
                    .floatLeft()
                Color.green
                    .frame(width: 60, height: 100)
                    .floatRight()
            }
            .frame(width: 320, alignment: .topLeading)
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: { size in
                widthWithoutClear = size.width
                heightWithoutClear = size.height
            }

            _ = hostAndMeasure(
                VStack(alignment: .leading, spacing: 0) {
                    withoutClearView
                    Spacer(minLength: 0)
                }.frame(width: 320, height: 600, alignment: .topLeading),
                size: CGSize(width: 320, height: 600)
            )

            var heightWithClear: CGFloat = 0
            var widthWithClear: CGFloat = 0
            let withClearView = TW.float(paragraph) {
                Color.blue
                    .frame(width: 80, height: 80)
                    .floatLeft()
                Color.green
                    .frame(width: 60, height: 100)
                    .floatRight()
                Color.orange
                    .frame(width: 140, height: 48)
                    .clearBoth()
            }
            .frame(width: 320, alignment: .topLeading)
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: { size in
                widthWithClear = size.width
                heightWithClear = size.height
            }

            _ = hostAndMeasure(
                VStack(alignment: .leading, spacing: 0) {
                    withClearView
                    Spacer(minLength: 0)
                }.frame(width: 320, height: 600, alignment: .topLeading),
                size: CGSize(width: 320, height: 600)
            )

            #expect(widthWithoutClear == 320)
            #expect(heightWithoutClear >= 100)
            #expect(widthWithClear == 320)
            #expect(heightWithClear >= 148)
            #expect(heightWithClear > heightWithoutClear)
        }

        @Test
        @MainActor
        func paragraphFragmentationAndIndentInTwoColumnFloatBalancesWithoutOverflow() {
            let source = NSAttributedString(
                string:
                    "First paragraph demonstrates first-line indentation together with fragmentation rules so short paragraphs stay intact across column breaks.\n"
                    + "Second paragraph verifies widows and orphans enforcement when balancing two columns with an explicit paragraph break between blocks."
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
    #endif
}
