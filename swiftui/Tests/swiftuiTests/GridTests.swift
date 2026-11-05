import SwiftUI
import Testing
@testable import swiftui

@Test func gridReservesExplicitSpansBeforePlacingAutomaticCells() {
    let cells = [TWGridCell(), TWGridCell(row: 1, column: 1, rowSpan: 2, columnSpan: 2), TWGridCell(row: 1, column: 3)]
    let placement = twGridPlacement(cells, columns: 3, rows: 2, flow: .row)
    #expect(placement.cells == [TWGridPosition(row: 1, column: 2), TWGridPosition(row: 0, column: 0), TWGridPosition(row: 0, column: 2)])
    #expect(placement.columns == 3 && placement.rows == 2)
}

@Test func gridFlowKeepsSourceOrderAndDoesNotBackfillHoles() {
    let cells = [TWGridCell(columnSpan: 2), TWGridCell(columnSpan: 2), TWGridCell()]
    let row = twGridPlacement(cells, columns: 3, rows: 0, flow: .row)
    #expect(row.cells == [TWGridPosition(row: 0, column: 0), TWGridPosition(row: 1, column: 0), TWGridPosition(row: 1, column: 2)])
    #expect(row.rows == 2)
    let column = twGridPlacement(Array(repeating: TWGridCell(), count: 3), columns: 2, rows: 2, flow: .column)
    #expect(column.cells == [TWGridPosition(row: 0, column: 0), TWGridPosition(row: 1, column: 0), TWGridPosition(row: 0, column: 1)])
    let locked = twGridPlacement([TWGridCell(row: 3), TWGridCell(), TWGridCell()], columns: 2, rows: 0, flow: .row)
    #expect(locked.cells == [TWGridPosition(row: 2, column: 0), TWGridPosition(row: 0, column: 0), TWGridPosition(row: 0, column: 1)])
    #expect(locked.rows == 3)
}

#if os(macOS)
@MainActor @Test func gridRendersTwoAxisSpansAndExplicitPlacementInRTL() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    for rtl in [false, true] {
        let view = TWGridLayout(columns: 3, rows: 2, gapX: 2, gapY: 3) {
            blue
            red.gridItem(row: 1, column: 1, rowSpan: 2, columnSpan: 2)
            green.gridItem(row: 1, column: 3)
        }.frame(width: 136, height: 92).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == 136 && image.height == 92)
        #expect(try pixel(image: image, x: rtl ? 100 : 5, y: 70) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 10 : 100, y: 10) == [0, 255, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 10 : 100, y: 70) == [0, 0, 255, 255])
        #expect(try pixel(image: image, x: rtl ? 45 : 90, y: 10)[3] == 0)
        #expect(try pixel(image: image, x: rtl ? 10 : 100, y: 45)[3] == 0)
    }
}

@MainActor @Test func gridAutomaticRowsMeasureNativeChildrenWithoutChangingTheirFixedHeight() throws {
    let view = TWGridLayout(columns: 2, gapX: 1, gapY: 2) {
        Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).frame(height: 10)
        Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1).frame(height: 20)
        Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1).frame(height: 30)
    }.frame(width: 84)
    let image = try #require(ImageRenderer(content: view).cgImage)
    #expect(image.width == 84 && image.height == 58)
    #expect(try pixel(image: image, x: 2, y: 5) == [255, 0, 0, 255])
    #expect(try pixel(image: image, x: 2, y: 15)[3] == 0)
    #expect(try pixel(image: image, x: 46, y: 15) == [0, 255, 0, 255])
    #expect(try pixel(image: image, x: 2, y: 35) == [0, 0, 255, 255])
}
#endif

@Test func emptyGridDoesNotCreateImplicitTracks() {
    for flow in [TW.GridFlow.row, .column] {
        let placement = twGridPlacement([], columns: 3, rows: 0, flow: flow)
        #expect(placement.cells.isEmpty && placement.columns == 3 && placement.rows == 0)
    }
}

@Test func denseGridBackfillsHolesInBothFlowDirections() {
    let horizontal = [TWGridCell(columnSpan: 2), TWGridCell(columnSpan: 2), TWGridCell()]
    let dense = twGridPlacement(horizontal, columns: 3, rows: 2, flow: .rowDense)
    #expect(dense.cells == [TWGridPosition(row: 0, column: 0), TWGridPosition(row: 1, column: 0), TWGridPosition(row: 0, column: 2)])
    let vertical = [TWGridCell(rowSpan: 2), TWGridCell(rowSpan: 2), TWGridCell()]
    let column = twGridPlacement(vertical, columns: 2, rows: 3, flow: .columnDense)
    #expect(column.cells == [TWGridPosition(row: 0, column: 0), TWGridPosition(row: 0, column: 1), TWGridPosition(row: 2, column: 0)])
    let sparse = twGridPlacement(vertical, columns: 2, rows: 3, flow: .column)
    #expect(sparse.cells.last == TWGridPosition(row: 2, column: 1))
}

#if os(macOS)
@MainActor @Test func denseGridRendersBackfilledCellsInBothAxesAndRTL() throws {
    for vertical in [false, true] { for dense in [false, true] { for rtl in [false, true] {
        let flow: TW.GridFlow = vertical ? (dense ? .columnDense : .column) : (dense ? .rowDense : .row)
        let view = TWGridLayout(columns: vertical ? 2 : 3, rows: vertical ? 3 : 2, flow: flow, gapX: 2, gapY: 3) {
            Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).gridItem(rowSpan: vertical ? 2 : 1, columnSpan: vertical ? 1 : 2)
            Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1).gridItem(rowSpan: vertical ? 2 : 1, columnSpan: vertical ? 1 : 2)
            Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
        }.frame(width: vertical ? 88 : 136, height: vertical ? 144 : 92)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        let column = vertical ? (dense ? 0 : 1) : 2
        let row = vertical ? 2 : (dense ? 0 : 1)
        let physicalColumn = rtl ? (vertical ? 1 : 2) - column : column
        #expect(try pixel(image: image, x: physicalColumn * 48 + 5, y: row * 52 + 5) == [0, 0, 255, 255])
        let holeColumn = vertical ? 1 - column : column
        let holeRow = vertical ? row : 1 - row
        let physicalHole = rtl ? (vertical ? 1 : 2) - holeColumn : holeColumn
        #expect(try pixel(image: image, x: physicalHole * 48 + 5, y: holeRow * 52 + 5)[3] == 0)
    } } }
}
#endif

#if os(macOS)
@MainActor @Test func gridCellAlignmentPositionsFixedSizeChildrenInRTL() throws {
    let alignments: [(UnitPoint, Int, Int)] = [(.topLeading, 0, 0), (.center, 30, 15), (.bottomTrailing, 60, 30)]
    for rtl in [false, true] { for (alignment, x, y) in alignments {
        let view = TWGridLayout(columns: 1, rows: 1) {
            Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).frame(width: 20, height: 10).gridItem(alignment: alignment)
        }.frame(width: 80, height: 40).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        let physicalX = rtl ? 60 - x : x
        #expect(try pixel(image: image, x: physicalX + 5, y: y + 5) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: physicalX + 25 < 80 ? physicalX + 25 : physicalX - 5, y: y + 5)[3] == 0)
    } }
}
#endif

#if os(macOS)
@MainActor @Test func gridFixedAndWeightedColumnsShareOnlyRemainingWidth() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    for rtl in [false, true] {
        let view = TWGridLayout(columns: [.points(40), .fr(1), .fr(2)], rows: 1, gapX: 2) {
            red; green; blue
        }.frame(width: 200, height: 40).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(try pixel(image: image, x: rtl ? 195 : 5, y: 10) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 145 : 55, y: 10) == [0, 255, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 50 : 150, y: 10) == [0, 0, 255, 255])
        #expect(try pixel(image: image, x: rtl ? 156 : 44, y: 10)[3] == 0)
    }
    let span = TWGridLayout(columns: [.points(40), .fr(1), .fr(2)], rows: 1, gapX: 2) {
        red.gridItem(columnSpan: 2)
        blue.gridItem(column: 3)
    }.frame(width: 200, height: 40)
    #expect(try pixel(span, x: 90, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(span, x: 100, y: 10)[3] == 0)
    let partial = TWGridLayout(columns: [.points(20), .fr(0.5)], rows: 1, gapX: 2) { red; green }
        .frame(width: 200, height: 40)
    #expect(try pixel(partial, x: 110, y: 10) == [0, 255, 0, 255])
    #expect(try pixel(partial, x: 120, y: 10)[3] == 0)
    let intrinsic = TWGridLayout(columns: [.points(40), .fr(1), .fr(2)], rows: 1, gapX: 2) {
        red.frame(width: 10); green.frame(width: 20); blue.frame(width: 20)
    }.frame(height: 20)
    #expect(try #require(ImageRenderer(content: intrinsic).cgImage).width == 116)
    let fractionalIntrinsic = TWGridLayout(columns: [.points(20), .fr(0.5)], rows: 1, gapX: 2) {
        red.frame(width: 10)
        green.frame(idealWidth: 20)
    }.frame(height: 20).fixedSize(horizontal: true, vertical: false)
    let fractionalImage = try #require(ImageRenderer(content: fractionalIntrinsic).cgImage)
    #expect(fractionalImage.width == 38)
    #expect(try pixel(image: fractionalImage, x: 30, y: 5) == [0, 255, 0, 255])
    #expect(try pixel(image: fractionalImage, x: 36, y: 5)[3] == 0)

}
#endif

#if os(macOS)
@MainActor @Test func gridFixedAndWeightedRowsDistributeHeightAndKeepSpans() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    for rtl in [false, true] {
        let view = TWGridLayout(columns: 1, rows: [.points(40), .fr(1), .fr(2)], gapY: 2) { red; green; blue }
            .frame(width: 40, height: 200).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(try pixel(image: image, x: 5, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: 5, y: 55) == [0, 255, 0, 255])
        #expect(try pixel(image: image, x: 5, y: 150) == [0, 0, 255, 255])
        #expect(try pixel(image: image, x: 5, y: 44)[3] == 0)
    }
    let span = TWGridLayout(columns: 1, rows: [.points(40), .fr(1), .fr(2)], gapY: 2) {
        red.gridItem(rowSpan: 2); blue.gridItem(row: 3)
    }.frame(width: 40, height: 200)
    #expect(try pixel(span, x: 5, y: 90) == [255, 0, 0, 255])
    #expect(try pixel(span, x: 5, y: 100)[3] == 0)
    let partial = TWGridLayout(columns: 1, rows: [.points(20), .fr(0.5)], gapY: 2) { red; green }
        .frame(width: 40, height: 200)
    #expect(try pixel(partial, x: 5, y: 110) == [0, 255, 0, 255])
    #expect(try pixel(partial, x: 5, y: 120)[3] == 0)
    let intrinsic = TWGridLayout(columns: 1, rows: [.points(40), .fr(1), .fr(2)], gapY: 2) {
        red.frame(height: 10); green.frame(height: 20); blue.frame(height: 20)
    }.frame(width: 20).fixedSize(horizontal: false, vertical: true)
    #expect(try #require(ImageRenderer(content: intrinsic).cgImage).height == 116)
    let fractional = TWGridLayout(columns: 1, rows: [.points(20), .fr(0.5)], gapY: 2) {
        red.frame(height: 10); green.frame(idealHeight: 20)
    }.frame(width: 20).fixedSize(horizontal: false, vertical: true)
    let fractionalImage = try #require(ImageRenderer(content: fractional).cgImage)
    #expect(fractionalImage.height == 38)
    #expect(try pixel(image: fractionalImage, x: 5, y: 30) == [0, 255, 0, 255])
    #expect(try pixel(image: fractionalImage, x: 5, y: 36)[3] == 0)
}
#endif

@Test func gridFractionFreezesMinimaAndRedistributesRemainingSpace() {
    #expect(twGridFraction(bases: [80, 0], factors: [1, 2], space: 200) == 60)
    #expect(twGridFraction(bases: [80, 0], factors: [1, 2], space: 100) == 10)
    #expect(twGridFraction(bases: [80, 40], factors: [1, 2], space: 100) == 0)
    #expect(twGridFraction(bases: [80, 0], factors: [1, 2], space: 300) == 100)
}
#if os(macOS)
@MainActor @Test func gridMinmaxRespectsMinimumOnBothAxes() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    for size in [100.0, 200.0, 300.0] {
        let boundary = max(80, size / 3)
        let horizontal = TWGridLayout(columns: [.minmax(minimum: 80, fr: 1), .fr(2)], rows: 1) { red; green }
            .frame(width: size, height: 20)
        #expect(try pixel(horizontal, x: Int(boundary) - 1, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(horizontal, x: Int(boundary) + 1, y: 5) == [0, 255, 0, 255])
        let vertical = TWGridLayout(columns: 1, rows: [.minmax(minimum: 80, fr: 1), .fr(2)]) { red; green }
            .frame(width: 20, height: size)
        #expect(try pixel(vertical, x: 5, y: Int(boundary) - 1) == [255, 0, 0, 255])
        #expect(try pixel(vertical, x: 5, y: Int(boundary) + 1) == [0, 255, 0, 255])
    }
}
#endif

#if os(macOS)
@MainActor @Test func gridMinmaxIntrinsicSizeIncludesMinimaAndSpanningContent() throws {
    for spanning in [false, true] {
        let horizontal = TWGridLayout(columns: [.minmax(minimum: 80, fr: 1), .fr(2)], rows: 1, gapX: 2) {
            if spanning { Color.red.frame(idealWidth: 320).gridItem(columnSpan: 2) }
            else { Color.red.frame(idealWidth: 10); Color.green.frame(idealWidth: 20) }
        }.frame(height: 20).fixedSize(horizontal: true, vertical: false)
        #expect(try #require(ImageRenderer(content: horizontal).cgImage).width == (spanning ? 320 : 248))
        let vertical = TWGridLayout(columns: 1, rows: [.minmax(minimum: 80, fr: 1), .fr(2)], gapY: 2) {
            if spanning { Color.red.frame(idealHeight: 320).gridItem(rowSpan: 2) }
            else { Color.red.frame(idealHeight: 10); Color.green.frame(idealHeight: 20) }
        }.frame(width: 20).fixedSize(horizontal: false, vertical: true)
        #expect(try #require(ImageRenderer(content: vertical).cgImage).height == (spanning ? 320 : 248))
    }
}
#endif

@Test func gridLinesResolveEndsNegativeIndicesAndPrecedingImplicitTracks() {
    let result = twGridResolve([
        TWGridCell(row: 1, column: 1, rowEnd: -1, columnEnd: -1),
        TWGridCell(row: -2, column: -2),
        TWGridCell(column: 4, columnEnd: 2),
        TWGridCell(column: 2, columnSpan: 3, columnEnd: 2),
        TWGridCell(columnSpan: 2, columnEnd: 1)
    ], columns: 3, rows: 2)
    #expect(result.columnOffset == 2 && result.rowOffset == 0)
    #expect(result.items[0].column == 3 && result.items[0].columnSpan == 3 && result.items[0].rowSpan == 2)
    #expect(result.items[1].column == 5 && result.items[1].row == 2)
    #expect(result.items[2].column == 4 && result.items[2].columnSpan == 2)
    #expect(result.items[3].column == 4 && result.items[3].columnSpan == 1)
    #expect(result.items[4].column == 1 && result.items[4].columnSpan == 2)
}
#if os(macOS)
@MainActor @Test func gridEndLinesSizeNativeCellsAndReserveBeforeAutos() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    for rtl in [false, true] {
        let view = TWGridLayout(columns: 3, rows: 2) {
            green
            red.gridItem(row: 1, column: 2, rowEnd: -1, columnEnd: -1)
        }.frame(width: 120, height: 80).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(view, x: rtl ? 100 : 20, y: 20) == [0, 255, 0, 255])
        #expect(try pixel(view, x: rtl ? 20 : 100, y: 60) == [255, 0, 0, 255])
    }
    let before = TWGridLayout(columns: [.points(40)], rows: 1) {
        red.gridItem(columnEnd: 1)
        green.gridItem(column: 1)
    }.frame(width: 100, height: 20)
    #expect(try pixel(before, x: 59, y: 5) == [255, 0, 0, 255])
    #expect(try pixel(before, x: 61, y: 5) == [0, 255, 0, 255])
}
#endif

#if os(macOS)
@MainActor @Test func gridImplicitRowsRepeatTrackDefinitionsAroundExplicitRows() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let view = TWGridLayout(columns: 1, rows: [.points(20)], autoRows: [.points(30), .points(50)]) {
        red.gridItem(rowEnd: 1)
        green.gridItem(row: 1)
        blue.gridItem(row: 2, rowEnd: 4)
    }.frame(width: 20).fixedSize(horizontal: false, vertical: true)
    let image = try #require(ImageRenderer(content: view).cgImage)
    #expect(image.height == 150)
    #expect(try pixel(image: image, x: 5, y: 49) == [255, 0, 0, 255])
    #expect(try pixel(image: image, x: 5, y: 51) == [0, 255, 0, 255])
    #expect(try pixel(image: image, x: 5, y: 71) == [0, 0, 255, 255])
    let flexible = TWGridLayout(columns: 1, autoRows: [.minmax(minimum: 80, fr: 1), .fr(2)]) { red; green }
        .frame(width: 20, height: 200)
    #expect(try pixel(flexible, x: 5, y: 79) == [255, 0, 0, 255])
    #expect(try pixel(flexible, x: 5, y: 81) == [0, 255, 0, 255])
}
#endif

#if os(macOS)
@MainActor @Test func gridImplicitColumnsRepeatInBothDirectionsAndRespectRTL() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    for rtl in [false, true] {
        let view = TWGridLayout(columns: [.points(20)], rows: 1, autoColumns: [.points(30), .points(50)]) {
            red.gridItem(columnEnd: 1)
            green.gridItem(column: 1)
            blue.gridItem(column: 2, columnEnd: 4)
        }.frame(height: 20).fixedSize(horizontal: true, vertical: false)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == 150)
        #expect(try pixel(image: image, x: rtl ? 130 : 20, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 90 : 60, y: 5) == [0, 255, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 30 : 120, y: 5) == [0, 0, 255, 255])
    }
    let flow = TWGridLayout(columns: [.points(20)], rows: 1, flow: .column, autoColumns: [.points(30), .points(50)]) { red; green; blue }
        .frame(height: 20).fixedSize(horizontal: true, vertical: false)
    #expect(try #require(ImageRenderer(content: flow).cgImage).width == 100)
}
#endif

#if os(macOS)
@MainActor @Test func gridMaxContentTracksUseNativeMeasurementsAndSpans() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let horizontal = TWGridLayout(columns: [.points(40), .maxContent, .fr(1)], rows: 2, gapX: 2) {
        Color.clear.frame(width: 132).gridItem(row: 1, column: 1, columnSpan: 2)
        red.gridItem(row: 2, column: 1)
        green.gridItem(row: 2, column: 2)
        blue.gridItem(row: 2, column: 3)
    }.frame(width: 200, height: 40)
    #expect(try pixel(horizontal, x: 131, y: 30) == [0, 255, 0, 255])
    #expect(try pixel(horizontal, x: 135, y: 30)[3] == 0)
    #expect(try pixel(horizontal, x: 141, y: 30) == [0, 0, 255, 255])
    let vertical = TWGridLayout(columns: 2, rows: [.points(40), .maxContent, .fr(1)], gapY: 2) {
        Color.clear.frame(height: 132).gridItem(row: 1, column: 1, rowSpan: 2)
        red.gridItem(row: 1, column: 2)
        green.gridItem(row: 2, column: 2)
        blue.gridItem(row: 3, column: 2)
    }.frame(width: 40, height: 200)
    #expect(try pixel(vertical, x: 30, y: 131) == [0, 255, 0, 255])
    #expect(try pixel(vertical, x: 30, y: 135)[3] == 0)
    #expect(try pixel(vertical, x: 30, y: 141) == [0, 0, 255, 255])
    let text = Text("Native unwrapped content").font(.system(size: 16))
    let natural = try #require(ImageRenderer(content: text.fixedSize()).cgImage).width
    let content = TWGridLayout(columns: [.maxContent], rows: 1) { text }.fixedSize()
    #expect(try #require(ImageRenderer(content: content).cgImage).width == natural)
}
#endif

@Test func gridFixedMaximaGrowEquallyAndFreezeAtTheirLimits() {
    var bases: [CGFloat] = [20, 50]
    twGridMaximize(bases: &bases, limits: [100, 80], space: 100)
    #expect(bases == [35, 65])
    bases = [20, 50]
    twGridMaximize(bases: &bases, limits: [100, 80], space: 200)
    #expect(bases == [100, 80])
    bases = [20, 50]
    twGridMaximize(bases: &bases, limits: [100, 80], space: nil)
    #expect(bases == [100, 80])
}
#if os(macOS)
@MainActor @Test func gridFixedMinmaxLeavesRemainingSpaceForFlexibleTracks() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    for size in [50.0, 200.0] {
        let columns = TWGridLayout(columns: [.minmax(minimum: 20, maximum: 80), .fr(1)], rows: 1) { red; green }
            .frame(width: size, height: 20)
        #expect(try pixel(columns, x: Int(min(size, 80)) - 1, y: 5) == [255, 0, 0, 255])
        let rows = TWGridLayout(columns: 1, rows: [.minmax(minimum: 20, maximum: 80), .fr(1)]) { red; green }
            .frame(width: 20, height: size)
        #expect(try pixel(rows, x: 5, y: Int(min(size, 80)) - 1) == [255, 0, 0, 255])
        if size > 80 {
            #expect(try pixel(columns, x: 81, y: 5) == [0, 255, 0, 255])
            #expect(try pixel(rows, x: 5, y: 81) == [0, 255, 0, 255])
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func gridContentDistributionPositionsTracksAndIncludesGapsInSpans() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let cases: [(TW.Justify, Int, Int)] = [(.start, 0, 20), (.end, 60, 80), (.center, 30, 50), (.between, 0, 80), (.around, 15, 65), (.evenly, 20, 60)]
    for (mode, first, second) in cases {
        for rtl in [false, true] {
            let columns = TWGridLayout(columns: [.points(20), .points(20)], rows: 1, justifyContent: mode) { red; green }
                .frame(width: 100, height: 20).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            #expect(try pixel(columns, x: rtl ? 90 - first : first + 10, y: 10) == [255, 0, 0, 255])
            #expect(try pixel(columns, x: rtl ? 90 - second : second + 10, y: 10) == [0, 255, 0, 255])
        }
        let rows = TWGridLayout(columns: 1, rows: [.points(20), .points(20)], alignContent: mode) { red; green }
            .frame(width: 20, height: 100)
        #expect(try pixel(rows, x: 10, y: first + 10) == [255, 0, 0, 255])
        #expect(try pixel(rows, x: 10, y: second + 10) == [0, 255, 0, 255])
    }
    let spanning = TWGridLayout(columns: [.points(20), .points(20)], rows: [.points(20), .points(20)], justifyContent: .between, alignContent: .between) {
        red.gridItem(rowSpan: 2, columnSpan: 2)
    }.frame(width: 100, height: 100)
    #expect(try pixel(spanning, x: 50, y: 50) == [255, 0, 0, 255])
}
#endif

#if os(macOS)
@MainActor @Test func gridContentDistributionAlsoPositionsAutomaticContentRows() throws {
    let view = TWGridLayout(columns: 1, alignContent: .between) {
        Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).frame(height: 20)
        Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1).frame(height: 20)
    }.frame(width: 20, height: 100)
    #expect(try pixel(view, x: 5, y: 5) == [255, 0, 0, 255])
    #expect(try pixel(view, x: 5, y: 50)[3] == 0)
    #expect(try pixel(view, x: 5, y: 95) == [0, 255, 0, 255])
}
#endif

#if os(macOS)
@MainActor @Test func gridDistributedOverflowFallsBackToSafeStart() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    for mode in [TW.Justify.between, .around, .evenly] {
        for rtl in [false, true] {
            let horizontal = TWGridLayout(columns: [.points(80), .points(80)], rows: 1, justifyContent: mode) { red; green }
                .frame(width: 100, height: 20).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            #expect(try pixel(horizontal, x: rtl ? 45 : 55, y: 10) == [255, 0, 0, 255])
            #expect(try pixel(horizontal, x: rtl ? 10 : 90, y: 10) == [0, 255, 0, 255])
        }
        let vertical = TWGridLayout(columns: 1, rows: [.points(80), .points(80)], alignContent: mode) { red; green }
            .frame(width: 20, height: 100)
        #expect(try pixel(vertical, x: 10, y: 55) == [255, 0, 0, 255])
        #expect(try pixel(vertical, x: 10, y: 90) == [0, 255, 0, 255])
    }
    for mode in [TW.Justify.around, .evenly] {
        let single = TWGridLayout(columns: [.points(20)], rows: [.points(20)], justifyContent: mode, alignContent: mode) { red }
            .frame(width: 100, height: 100)
        #expect(try pixel(single, x: 50, y: 50) == [255, 0, 0, 255])
        #expect(try pixel(single, x: 10, y: 10)[3] == 0)
    }
}
#endif

#if os(macOS)
@MainActor @Test func gridSafeAlignmentPreservesStartOnlyWhenOverflowing() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    for mode in [TW.Justify.center, .end] {
        for safe in [false, true] {
            let horizontal = TWGridLayout(columns: [.points(80), .points(80)], rows: 1, justifyContent: mode, justifySafe: safe) { red; green }
                .frame(width: 100, height: 20)
            #expect(try pixel(horizontal, x: 55, y: 10) == (safe ? [255, 0, 0, 255] : [0, 255, 0, 255]))
            let vertical = TWGridLayout(columns: 1, rows: [.points(80), .points(80)], alignContent: mode, alignSafe: safe) { red; green }
                .frame(width: 20, height: 100)
            #expect(try pixel(vertical, x: 10, y: 55) == (safe ? [255, 0, 0, 255] : [0, 255, 0, 255]))
        }
        let fitting = TWGridLayout(columns: [.points(20)], rows: [.points(20)], justifyContent: mode, alignContent: mode, justifySafe: true, alignSafe: true) { red }
            .frame(width: 100, height: 100)
        #expect(try pixel(fitting, x: mode == .center ? 50 : 90, y: mode == .center ? 50 : 90) == [255, 0, 0, 255])
    }
}
#endif

@Test func gridStretchSharesOnlyPositiveSpaceAcrossAutoTracks() {
    var sizes: [CGFloat] = [20, 40, 10]
    twGridStretch(bases: &sizes, eligible: [true, false, true], space: 110)
    #expect(sizes == [40, 40, 30])
    twGridStretch(bases: &sizes, eligible: [true, true, true], space: 50)
    #expect(sizes == [40, 40, 30])
    twGridStretch(bases: &sizes, eligible: [false, false, false], space: 200)
    #expect(sizes == [40, 40, 30])
}

@Test func stickyOffsetsRespectSpecifiedEdgesAndContainingBounds() {
    #expect(twStickyAxis(size: 20, viewportStart: 30, viewportEnd: 130, containerStart: -40, containerEnd: 80, before: 0, after: nil) == 30)
    #expect(twStickyAxis(size: 20, viewportStart: 100, viewportEnd: 200, containerStart: -40, containerEnd: 80, before: 0, after: nil) == 60)
    #expect(twStickyAxis(size: 20, viewportStart: -100, viewportEnd: -10, containerStart: -10, containerEnd: 80, before: nil, after: 0) == -10)
    #expect(twStickyAxis(size: 20, viewportStart: 30, viewportEnd: 130, containerStart: nil, containerEnd: nil, before: nil, after: nil) == 0)
    #expect(twStickyAxis(size: 200, viewportStart: 0, viewportEnd: 100, containerStart: nil, containerEnd: nil, before: 20, after: 0) == 20)
    #expect(twStickyAxis(size: 200, viewportStart: 0, viewportEnd: 100, containerStart: nil, containerEnd: nil, before: 0, after: 20, reversed: true) == -120)
}
