#if os(macOS)
import SwiftUI
import Synchronization
import Testing
@testable import swiftui

private struct AbsoluteGridReceiverSample: Sendable {
    struct FlexRoles: Sendable {
        let alignment:TW.Align?, alignmentSafe:Bool?, order:Int?
        let grow:Double?, shrink:Double?, basis:TW.FlexBasis?
        init(_ traits:TWSizingTraits) {
            alignment=traits.alignment; alignmentSafe=traits.alignmentSafe; order=traits.order
            grow=traits.grow; shrink=traits.shrink; basis=traits.basis
        }
    }
    let directAbsolute: Bool
    let effectiveAbsolute: Bool
    let directGridColumn: Int?
    let effectiveGridColumn: Int?
    let hasSizingContext: Bool
    let gridStretchContext: TWPreferredSizeContext?
    let subgridRows: TWSubgridTracksContext?
    let subgridColumns: TWSubgridTracksContext?
    let flex: FlexRoles

    init(_ child: LayoutSubview) {
        let traits = TWSizingTraits(child)
        flex = FlexRoles(traits)
        directAbsolute = child[TWAbsoluteKey.self] != nil
        effectiveAbsolute = traits.absolutePosition != nil
        directGridColumn = child[TWGridCellKey.self]?.column
        effectiveGridColumn = traits.gridCell?.column
        gridStretchContext = traits.gridCell?.stretchContext
        subgridRows = traits.subgridRows
        subgridColumns = traits.subgridColumns
        hasSizingContext = child[TWFractionContextKey.self] != nil
    }
}

private final class AbsoluteGridReceiverTrace: Sendable {
    let samples = Mutex<[(cold: AbsoluteGridReceiverSample, warm: AbsoluteGridReceiverSample)]>([])
}

private struct AbsoluteGridReceiverProbe: Layout {
    let trace: AbsoluteGridReceiverTrace

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let child = subviews[0]
        let cold = AbsoluteGridReceiverSample(child)
        _ = child.sizeThatFits(.unspecified)
        let warm = AbsoluteGridReceiverSample(child)
        trace.samples.withLock { $0.append((cold, warm)) }
        return CGSize(width: 100, height: 80)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: 50, height: 40))
    }
}

@MainActor struct AbsoluteGridReceiverDiagnosticTests {
    private func sample<V: View>(_ content: V) throws -> (cold: AbsoluteGridReceiverSample, warm: AbsoluteGridReceiverSample) {
        let trace = AbsoluteGridReceiverTrace()
        let image = try #require(ImageRenderer(content: AbsoluteGridReceiverProbe(trace: trace) { content }).cgImage)
        #expect(image.width == 100 && image.height == 80)
        let first = try #require(trace.samples.withLock { $0.first })
        print("ABSOLUTE_GRID_RECEIVER", "cold", first.cold, "warm", first.warm)
        return first
    }

    @Test func absoluteBeforeAndAfterSizingExposeThePositionToTheFlexReceiver() throws {
        let source = Color.red
        let after = try sample(TWLayoutSizingContent(content: source.wFraction(0.5).hFraction(0.5).absolute(right: 0, bottom: 0)))
        let before = try sample(TWLayoutSizingContent(content: source.absolute(right: 0, bottom: 0).wFraction(0.5).hFraction(0.5)))
        #expect(after.warm.effectiveAbsolute)
        #expect(before.warm.effectiveAbsolute)
        #expect(before.cold.effectiveAbsolute || before.cold.hasSizingContext)
    }

    @Test func positionedGridItemPublishesItsCellWithoutASizingDeclaration() throws {
        let source = Color.red
        let ordinary = try sample(source.gridItem(column: 2))
        let absolute = try sample(source.gridItem(column: 2).absolute(top: 0, right: 0, bottom: 0, left: 0))
        #expect(ordinary.warm.effectiveGridColumn == 2)
        #expect(absolute.cold.effectiveAbsolute)
        #expect(absolute.warm.effectiveGridColumn == 2)
        #expect(absolute.cold.effectiveGridColumn == 2 || absolute.cold.hasSizingContext)
    }

    @Test func firstMeasurementSeesGridCellAndOriginalStretchContextInEitherOrder() throws {
        let source = Color.red
        let before = try sample(source.gridItem(column:2,stretchWidth:true).h(5))
        let after = try sample(source.h(5).gridItem(column:2,stretchWidth:true))
        for result in [before,after] {
            #expect(result.cold.effectiveGridColumn == 2)
            let mounted = try #require(result.cold.gridStretchContext)
            #expect(result.warm.gridStretchContext === mounted)
        }
    }

    @Test func laterAbsoluteResetDoesNotReviveAnInheritedPosition() throws {
        let result = try sample(TWLayoutSizingContent(content:
            Color.red.absolute(right:0).w(5).absolute(enabled:false)))
        #expect(!result.cold.effectiveAbsolute)
        #expect(!result.warm.effectiveAbsolute)
    }

    @Test func flexRolesReachTheFirstMeasurementOnBothSidesOfSizing() throws {
        let source = Color.red
        let before = try sample(TWLayoutSizingContent(content:
            source.selfAlign(.end,safe:true).order(3).flex(2,shrink:0,basis:.spacing(7)).w(5)))
        let after = try sample(TWLayoutSizingContent(content:
            source.w(5).selfAlign(.end,safe:true).order(3).flex(2,shrink:0,basis:.spacing(7))))
        for result in [before,after] {
            for traits in [result.cold.flex,result.warm.flex] {
                #expect(traits.alignment == .end && traits.alignmentSafe == true)
                #expect(traits.order == 3 && traits.grow == 2 && traits.shrink == 0)
                #expect(traits.basis == .spacing(7))
            }
        }
    }

    @Test func laterFlexDefaultsOverrideEarlierValuesAcrossNativeFrame() throws {
        let authored = Color.red.selfAlign(.center,safe:true).order(3).flex(2,shrink:0,basis:.spacing(7)).w(5)
        let result = try sample(TWLayoutSizingContent(content: authored.frame(width:200,height:20)
            .selfAlign(.end).order(0).flexInitial()))
        for traits in [result.cold.flex,result.warm.flex] {
            #expect(traits.alignment == .end && traits.alignmentSafe == false)
            #expect(traits.order == 0 && traits.grow == 0 && traits.shrink == 1)
            #expect(traits.basis == .auto)
        }
    }

    @Test func measuredFlexRolesSurviveANativeObserverAroundTheOriginalText() throws {
        let text = AttributedString("Alpha beta")
        let observed = Text(text).textIntrinsic(text).wFraction(0.5).basis(0).selfAlign(.end,safe:true)
            .onGeometryChange(for:CGSize.self,of:{$0.size}) { _ in }
        let result = try sample(TWLayoutSizingContent(content:observed))
        #expect(result.warm.flex.basis == .spacing(0))
        #expect(result.warm.flex.alignment == .end && result.warm.flex.alignmentSafe == true)
    }

    @Test func mountedSubgridContextsReachParentBeforeMeasurementOnBothSidesOfGridItem() throws {
        let source = TWGridLayout(columns:2,rows:2) { Color.red.w(5).h(5) }
        let before = try sample(source.subgridRows().subgridColumns().gridItem(rowSpan:2,columnSpan:2))
        let after = try sample(source.gridItem(rowSpan:2,columnSpan:2).subgridRows().subgridColumns())
        for result in [before,after] {
            let rows = try #require(result.cold.subgridRows)
            let columns = try #require(result.cold.subgridColumns)
            #expect(rows !== columns)
            #expect(result.warm.subgridRows === rows)
            #expect(result.warm.subgridColumns === columns)
        }
        let disabled = try sample(source.subgridRows(false).subgridColumns(false).gridItem(rowSpan:2,columnSpan:2))
        #expect(disabled.cold.subgridRows == nil && disabled.cold.subgridColumns == nil)
        #expect(disabled.warm.subgridRows == nil && disabled.warm.subgridColumns == nil)
    }
}
#endif
