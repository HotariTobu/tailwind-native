import SwiftUI
import Testing

@testable import TailwindSwiftUI

@Suite
struct FloatTests {
    #if os(macOS)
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
    #endif
}
