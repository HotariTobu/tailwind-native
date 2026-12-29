import SwiftUI
import Testing

@testable import TailwindSwiftUI

#if os(macOS)
    import AppKit
#endif

@Suite
struct ParagraphLinksTests {
    #if os(macOS)
        @Test
        @MainActor
        func twoColumnParagraphLinksRenderBalancedWithGlobalAndRangeStyles() {
            let prefix = "Read the "
            let link1Text = "Tailwind Native docs"
            let middle =
                " for an overview of multi-column typography, automatic column balancing, and native text shaping across columns. Then inspect the "
            let link2Text = "multi-column specification"
            let suffix =
                " to verify that links spanning the second column preserve independent range-scoped styling without clipping or overflowing."

            let fullText = prefix + link1Text + middle + link2Text + suffix
            let link1Range = NSRange(location: (prefix as NSString).length, length: (link1Text as NSString).length)
            let link2Start = (prefix as NSString).length + (link1Text as NSString).length + (middle as NSString).length
            let link2Range = NSRange(location: link2Start, length: (link2Text as NSString).length)

            let mutable = NSMutableAttributedString(string: fullText)
            mutable.addAttribute(.link, value: URL(string: "https://example.com/alpha")!, range: link1Range)
            mutable.addAttribute(.link, value: URL(string: "https://example.com/beta")!, range: link2Range)

            let globalStyles = TW.LinkStyles(
                style: [
                    .foregroundColor: NSColor.systemBlue,
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                ],
                hovered: [
                    .foregroundColor: NSColor.systemIndigo
                ]
            )
            let rangeStyles = TW.LinkStyles(
                style: [
                    .foregroundColor: NSColor.systemPink,
                    .underlineStyle: NSUnderlineStyle.double.rawValue,
                ],
                pressed: [
                    .foregroundColor: NSColor.systemRed
                ]
            )

            let columns = TW.columns(NSAttributedString(attributedString: mutable), count: 2, columnGap: 24)
                .linkStyles(globalStyles)
                .linkStyles(rangeStyles, in: link2Range)

            let declarations = twNativeParagraphLinkDeclarations(columns.source)
            #expect(declarations.count == 2)
            #expect(
                declarations[0].key
                    == TWNativeParagraphLinkKey(location: link1Range.location, length: link1Range.length, occurrence: 0)
            )
            #expect(
                declarations[1].key
                    == TWNativeParagraphLinkKey(location: link2Range.location, length: link2Range.length, occurrence: 0)
            )

            let defaultStyled = twNativeParagraphStyledLinks(
                columns.source,
                declarations: declarations,
                focused: nil,
                hovered: nil,
                pressed: nil
            )
            let link1Paint =
                defaultStyled.attribute(twNativeParagraphLinkPaintKey, at: link1Range.location, effectiveRange: nil)
                as? TWNativeParagraphLinkPaintValue
            let link2Paint =
                defaultStyled.attribute(twNativeParagraphLinkPaintKey, at: link2Range.location, effectiveRange: nil)
                as? TWNativeParagraphLinkPaintValue
            #expect((link1Paint?.attributes[.foregroundColor] as? NSColor) == NSColor.systemBlue)
            #expect((link1Paint?.attributes[.underlineStyle] as? Int) == NSUnderlineStyle.single.rawValue)
            #expect((link2Paint?.attributes[.foregroundColor] as? NSColor) == NSColor.systemPink)
            #expect((link2Paint?.attributes[.underlineStyle] as? Int) == NSUnderlineStyle.double.rawValue)

            let interactiveStyled = twNativeParagraphStyledLinks(
                columns.source,
                declarations: declarations,
                focused: nil,
                hovered: declarations[0].key,
                pressed: declarations[1].key
            )
            let link1HoveredPaint =
                interactiveStyled.attribute(twNativeParagraphLinkPaintKey, at: link1Range.location, effectiveRange: nil)
                as? TWNativeParagraphLinkPaintValue
            let link2PressedPaint =
                interactiveStyled.attribute(twNativeParagraphLinkPaintKey, at: link2Range.location, effectiveRange: nil)
                as? TWNativeParagraphLinkPaintValue
            #expect((link1HoveredPaint?.attributes[.foregroundColor] as? NSColor) == NSColor.systemIndigo)
            #expect((link2PressedPaint?.attributes[.foregroundColor] as? NSColor) == NSColor.systemRed)

            let view =
                columns
                .font(.system(size: 12))
                .frame(width: 480)

            let fitting = NSHostingView(rootView: view).fittingSize
            let host = hostAndMeasure(view, size: fitting)

            func findColumnsViews(_ root: NSView) -> [TWNativeParagraphColumnsView] {
                var result: [TWNativeParagraphColumnsView] = []
                if let col = root as? TWNativeParagraphColumnsView { result.append(col) }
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
