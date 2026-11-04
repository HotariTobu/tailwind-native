import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
private struct ColumnSubgridScene: View {
    let first: Double
    let parentRTL: Bool
    let childRTL: Bool
    var enabled = true
    var body: some View {
        TWGridLayout(columns: [.points(20), .points(first), .points(100 - first)], rows: [.points(40)], gapX: 2) {
            TWGridLayout(columns: 1, rows: [.points(40)]) {
                Color(.sRGB, red: 1, green: 0, blue: 0).gridItem(column: 1)
                Color(.sRGB, red: 0, green: 0, blue: 1).gridItem(column: 2)
            }.subgridColumns(enabled).environment(\.layoutDirection, childRTL ? .rightToLeft : .leftToRight)
                .gridItem(column: 2, columnSpan: 2, stretchWidth: true, stretchHeight: true)
        }.frame(width: 136, height: 40).environment(\.layoutDirection, parentRTL ? .rightToLeft : .leftToRight)
    }
}

@MainActor @Test func subgridColumnsShareTrackSizesAndGuttersAcrossWritingDirections() throws {
    for parentRTL in [false, true] { for childRTL in [false, true] {
        let renderer = ImageRenderer(content: ColumnSubgridScene(first: 30, parentRTL: parentRTL, childRTL: childRTL))
        for first in [30.0, 60.0, 30.0] {
            renderer.content = ColumnSubgridScene(first: first, parentRTL: parentRTL, childRTL: childRTL)
            let image = try #require(renderer.cgImage)
            let origin = parentRTL ? 0 : 28
            let leftWidth = Int(parentRTL ? 100 - first : first)
            let left: [UInt8] = childRTL ? [0, 0, 255, 255] : [255, 0, 0, 255]
            let right: [UInt8] = childRTL ? [255, 0, 0, 255] : [0, 0, 255, 255]
            #expect(try pixel(image: image, x: origin + leftWidth - 2, y: 20) == left)
            #expect(try pixel(image: image, x: origin + leftWidth + 4, y: 20)[3] == 0)
            #expect(try pixel(image: image, x: origin + leftWidth + 10, y: 20) == right)
        }
    } }
}
@MainActor @Test func disablingSubgridColumnsRestoresTheNativeLocalTemplate() throws {
    let renderer = ImageRenderer(content: ColumnSubgridScene(first: 30, parentRTL: false, childRTL: false))
    #expect(try pixel(image: try #require(renderer.cgImage), x: 62, y: 20)[3] == 0)
    renderer.content = ColumnSubgridScene(first: 30, parentRTL: false, childRTL: false, enabled: false)
    #expect(try pixel(image: try #require(renderer.cgImage), x: 62, y: 20) == [255, 0, 0, 255])
    renderer.content = ColumnSubgridScene(first: 30, parentRTL: false, childRTL: false)
    #expect(try pixel(image: try #require(renderer.cgImage), x: 62, y: 20)[3] == 0)
}
#endif

#if os(macOS)
@MainActor @Test func subgridColumnsClampOutOfRangeAreasWithoutAddingTracks() throws {
    for rtl in [false, true] {
    for (column, span, expectedStart, expectedSpan) in [(3, 3, 1, 1), (2, 3, 1, 1), (-5, 2, 0, 1), (-4, 2, 0, 1), (-4, 4, 0, 2)] {
        let scene = TWGridLayout(columns: [.points(30), .points(70)], rows: [.points(40)], gapX: 2) {
            TWGridLayout(columns: 1, rows: [.points(40)]) {
                Color(.sRGB, red: 1, green: 0, blue: 0).gridItem(column: column, columnSpan: span)
            }.subgridColumns().gridItem(columnSpan: 2)
        }.frame(width: 108, height: 40).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: scene).cgImage)
        let first = try pixel(image: image, x: rtl ? 98 : 10, y: 20)[3]
        let last = try pixel(image: image, x: rtl ? 10 : 90, y: 20)[3]
        #expect(first == (expectedStart == 0 ? 255 : 0))
        #expect(last == (expectedStart == 1 || expectedSpan == 2 ? 255 : 0))
    }
    }
}
#endif

#if os(macOS)
@MainActor @Test func absoluteChildrenResolveNegativeLinesAgainstInheritedColumns() throws {
    for rtl in [false, true] {
        let scene = TWGridLayout(columns: [.points(30), .points(70)], rows: [.points(40)], gapX: 2) {
            TWGridLayout(columns: 1, rows: [.points(40)]) {
                Color(.sRGB, red: 1, green: 0, blue: 0).absolute(top: 0, bottom: 0, start: 0, end: 0)
                    .gridItem(row: 1, column: -2, rowEnd: -1, columnEnd: -1)
            }.subgridColumns().gridItem(columnSpan: 2)
        }.frame(width: 108, height: 40).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: scene).cgImage)
        #expect(try pixel(image: image, x: rtl ? 98 : 10, y: 20)[3] == 0)
        #expect(try pixel(image: image, x: rtl ? 10 : 90, y: 20) == [255, 0, 0, 255])
    }
}
#endif

#if os(macOS)
@MainActor @Test func subgridClampsDefiniteColumnsBeforeReservingAutomaticRows() throws {
    for rtl in [false, true] {
        let scene = TWGridLayout(columns: [.points(30), .points(70)], rows: [.points(80)], gapX: 2) {
            TWGridLayout(columns: 1, rows: [.points(40), .points(40)]) {
                Color(.sRGB, red: 1, green: 0, blue: 0).gridItem(column: 2)
                Color(.sRGB, red: 0, green: 0, blue: 1).gridItem(column: 3)
            }.subgridColumns().gridItem(columnSpan: 2)
        }.frame(width: 108, height: 80).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: scene).cgImage)
        #expect(try pixel(image: image, x: rtl ? 10 : 90, y: 20) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 10 : 90, y: 60) == [0, 0, 255, 255])
    }
}
#endif

#if os(macOS)
private struct RowSubgridScene: View {
    let first: Double
    var enabled = true
    var bothAxes = false
    var body: some View {
        TWGridLayout(columns: [.points(20), .points(30), .points(70)],
                     rows: [.points(20), .points(first), .points(100 - first)], gap: 2) {
            TWGridLayout(columns: 1, rows: 1) {
                Color(.sRGB, red: 1, green: 0, blue: 0).gridItem(row: 1, column: 1)
                Color(.sRGB, red: 0, green: 0, blue: 1).gridItem(row: 2, column: bothAxes ? 2 : 1)
            }.subgridRows(enabled).subgridColumns(bothAxes)
                .gridItem(row: 2, column: 2, rowSpan: 2, columnSpan: 2)
        }.frame(width: 136, height: 136)
    }
}

@MainActor @Test func subgridRowsShareSelectedTracksAndGuttersAndRestoreLocalRows() throws {
    let renderer = ImageRenderer(content: RowSubgridScene(first: 30))
    for first in [30.0, 60.0, 30.0] {
        renderer.content = RowSubgridScene(first: first)
        let image = try #require(renderer.cgImage)
        #expect(try pixel(image: image, x: 40, y: 28 + Int(first) - 2) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: 40, y: 28 + Int(first) + 4)[3] == 0)
        #expect(try pixel(image: image, x: 40, y: 28 + Int(first) + 10) == [0, 0, 255, 255])
    }
    renderer.content = RowSubgridScene(first: 30, enabled: false)
    #expect(try pixel(image: try #require(renderer.cgImage), x: 40, y: 62) == [255, 0, 0, 255])
    renderer.content = RowSubgridScene(first: 30)
    #expect(try pixel(image: try #require(renderer.cgImage), x: 40, y: 62)[3] == 0)
}

@MainActor @Test func subgridCanInheritBothAxesSimultaneously() throws {
    for rtl in [false, true] {
        let image = try #require(ImageRenderer(content: RowSubgridScene(first: 30, bothAxes: true)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)).cgImage)
        #expect(try pixel(image: image, x: rtl ? 90 : 40, y: 40) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 10 : 90, y: 90) == [0, 0, 255, 255])
        #expect(try pixel(image: image, x: rtl ? 74 : 62, y: 90)[3] == 0)
        #expect(try pixel(image: image, x: rtl ? 10 : 90, y: 62)[3] == 0)
    }
}

@MainActor @Test func subgridRowsClampAreasAndResolveNegativeAbsoluteLines() throws {
    for (row, span, start, count) in [(3, 3, 1, 1), (2, 3, 1, 1), (-5, 2, 0, 1), (-4, 4, 0, 2)] {
        let scene = TWGridLayout(columns: [.points(40)], rows: [.points(30), .points(70)], gapY: 2) {
            TWGridLayout(columns: 1, rows: 1) {
                Color(.sRGB, red: 1, green: 0, blue: 0).gridItem(row: row, rowSpan: span)
            }.subgridRows().gridItem(rowSpan: 2)
        }.frame(width: 40, height: 108)
        let image = try #require(ImageRenderer(content: scene).cgImage)
        #expect(try pixel(image: image, x: 20, y: 10)[3] == (start == 0 ? 255 : 0))
        #expect(try pixel(image: image, x: 20, y: 90)[3] == (start == 1 || count == 2 ? 255 : 0))
    }
    let absolute = TWGridLayout(columns: [.points(40)], rows: [.points(30), .points(70)], gapY: 2) {
        TWGridLayout(columns: 1, rows: 1) {
            Color(.sRGB, red: 1, green: 0, blue: 0).absolute(top: 0, bottom: 0, start: 0, end: 0)
                .gridItem(row: -2, column: 1, rowEnd: -1, columnEnd: -1)
        }.subgridRows().gridItem(rowSpan: 2)
    }.frame(width: 40, height: 108)
    let image = try #require(ImageRenderer(content: absolute).cgImage)
    #expect(try pixel(image: image, x: 20, y: 10)[3] == 0)
    #expect(try pixel(image: image, x: 20, y: 90) == [255, 0, 0, 255])
}
#endif

#if os(macOS)
@MainActor @Test func subgridRowsInheritResolvedFractionalTracksAndChangingGaps() throws {
    for gap in [1.0, 3.0, 1.0] {
        let scene = TWGridLayout(columns: 1, rows: [.fr(1), .fr(3)], gapY: gap) {
            TWGridLayout(columns: 1, rows: 1) {
                Color(.sRGB, red: 1, green: 0, blue: 0).gridItem(row: 1)
                Color(.sRGB, red: 0, green: 0, blue: 1).gridItem(row: 2)
            }.subgridRows().gridItem(rowSpan: 2)
        }.frame(width: 40, height: 108)
        let image = try #require(ImageRenderer(content: scene).cgImage)
        let first = Int((108 - gap * 4) / 4)
        #expect(try pixel(image: image, x: 20, y: first - 2) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: 20, y: first + 2)[3] == 0)
        #expect(try pixel(image: image, x: 20, y: first + Int(gap * 4) + 2) == [0, 0, 255, 255])
    }
}
#endif

#if os(macOS)
@MainActor @Test func subgridDescendantsSizeParentAutoColumnsIndividually() throws {
    for rtl in [false, true] {
        let scene = TWGridLayout(columns: [.auto, .auto], rows: [.points(20), .points(20)], gapX: 2) {
            TWGridLayout(columns: 1, rows: [.points(20)]) {
                Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 30, height: 20).gridItem(column: 1)
                Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: 70, height: 20).gridItem(column: 2)
            }.subgridColumns().gridItem(row: 1, columnSpan: 2)
            Color(.sRGB, red: 0, green: 1, blue: 0).frame(width: 60, height: 20).gridItem(row: 2, column: 1)
        }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: scene).cgImage)
        #expect(image.width == 138)
        #expect(try pixel(image: image, x: rtl ? 10 : 128, y: 10) == [0, 0, 255, 255])
        #expect(try pixel(image: image, x: rtl ? 128 : 10, y: 30) == [0, 255, 0, 255])
    }
}
#endif

#if os(macOS)
@MainActor @Test func subgridDescendantsSizeParentAutoRowsIndividually() throws {
    let scene = TWGridLayout(columns: [.points(20), .points(20)], rows: [.auto, .auto], gapY: 2) {
        TWGridLayout(columns: [.points(20)], rows: 1) {
            Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 20, height: 30).gridItem(row: 1)
            Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: 20, height: 70).gridItem(row: 2)
        }.subgridRows().gridItem(column: 1, rowSpan: 2)
        Color(.sRGB, red: 0, green: 1, blue: 0).frame(width: 20, height: 60).gridItem(row: 1, column: 2)
    }
    let image = try #require(ImageRenderer(content: scene).cgImage)
    #expect(image.height == 138)
    #expect(try pixel(image: image, x: 10, y: 128) == [0, 0, 255, 255])
    #expect(try pixel(image: image, x: 30, y: 10) == [0, 255, 0, 255])
}
#endif

#if os(macOS)
private struct IntrinsicNestedSubgridScene: View {
    let second: CGFloat
    var body: some View {
        TWGridLayout(columns: [.auto, .auto], rows: [.auto, .auto], gap: 2) {
            TWGridLayout(columns: 1, rows: 1) {
                TWGridLayout(columns: 1, rows: 1) {
                    Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 30, height: 30).gridItem(row: 1, column: 1)
                    Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: second, height: second).gridItem(row: 2, column: 2)
                }.subgridColumns().subgridRows().gridItem(row: 1, column: 1, rowSpan: 2, columnSpan: 2)
            }.subgridColumns().subgridRows().gridItem(row: 1, column: 1, rowSpan: 2, columnSpan: 2)
            Color(.sRGB, red: 0, green: 1, blue: 0).frame(width: 60, height: 60).gridItem(row: 1, column: 1)
        }
    }
}

@MainActor @Test func nestedSubgridContributionsUpdateBothParentAxes() throws {
    for rtl in [false, true] {
        let renderer = ImageRenderer(content: IntrinsicNestedSubgridScene(second: 70)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight))
        for size in [70, 90, 70] {
            renderer.content = IntrinsicNestedSubgridScene(second: CGFloat(size))
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            let image = try #require(renderer.cgImage)
            #expect(image.width == 68 + size)
            #expect(image.height == 68 + size)
            #expect(try pixel(image: image, x: rtl ? 10 : 58 + size, y: 58 + size) == [0, 0, 255, 255])
        }
    }
}

@MainActor @Test func spanningSubgridContributionsFollowSingleTrackContributions() throws {
    let scene = TWGridLayout(columns: [.auto, .auto], rows: [.points(40), .points(20)], gapX: 2) {
        TWGridLayout(columns: 1, rows: [.points(20), .points(20)]) {
            Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 30, height: 20).gridItem(row: 1, column: 1)
            Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: 70, height: 20).gridItem(row: 1, column: 2)
            Color.clear.frame(width: 146, height: 20).gridItem(row: 2, columnSpan: 2)
        }.subgridColumns().gridItem(row: 1, columnSpan: 2)
        Color(.sRGB, red: 0, green: 1, blue: 0).frame(width: 60, height: 20).gridItem(row: 2, column: 1)
    }
    let image = try #require(ImageRenderer(content: scene).cgImage)
    #expect(image.width == 146)
    #expect(try pixel(image: image, x: 70, y: 10)[3] == 0)
    #expect(try pixel(image: image, x: 73, y: 10) == [0, 0, 255, 255])
}
#endif

#if os(macOS)
private struct SubgridGapScene: View {
    let gap: Double?
    var body: some View {
        TWGridLayout(columns: [.points(20), .points(30), .points(70)], rows: [.points(20), .points(30), .points(70)], gap: 2) {
            TWGridLayout(columns: 1, rows: 1, gap: gap) {
                Color(.sRGB, red: 1, green: 0, blue: 0).gridItem(row: 1, column: 1)
                Color(.sRGB, red: 0, green: 0, blue: 1).gridItem(row: 2, column: 2)
            }.subgridColumns().subgridRows().gridItem(row: 2, column: 2, rowSpan: 2, columnSpan: 2)
        }.frame(width: 136, height: 136)
    }
}

@MainActor @Test func explicitSubgridGapsKeepParentGutterCentersAligned() throws {
    for rtl in [false, true] {
        let renderer = ImageRenderer(content: SubgridGapScene(gap: nil).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight))
        for gap: Double? in [nil, 0, 4, nil, 0] {
            renderer.content = SubgridGapScene(gap: gap).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            let image = try #require(renderer.cgImage)
            let used = Int((gap ?? 2) * 4)
            let first = 30 + (8 - used) / 2
            let edge = rtl ? 108 - first : 28 + first - 1
            #expect(try pixel(image: image, x: edge, y: 30) == [255, 0, 0, 255])
            #expect(try pixel(image: image, x: rtl ? edge - 1 : edge + 1, y: 30)[3] == 0)
            #expect(try pixel(image: image, x: rtl ? 73 : 63, y: 90)[3] == (used == 0 ? 255 : 0))
            #expect(try pixel(image: image, x: rtl ? 10 : 90, y: 63)[3] == (used == 0 ? 255 : 0))
        }
    }
}

@MainActor @Test func customSubgridGapAdjustsBothEdgesOfInteriorTracks() throws {
    for rtl in [false, true] {
        let scene = TWGridLayout(columns: [.points(30), .points(50), .points(70)], rows: [.points(20)], gapX: 2) {
            TWGridLayout(columns: 1, rows: [.points(20)], gapX: 0) {
                Color(.sRGB, red: 1, green: 0, blue: 0).gridItem(column: 1)
                Color(.sRGB, red: 0, green: 1, blue: 0).gridItem(column: 2)
                Color(.sRGB, red: 0, green: 0, blue: 1).gridItem(column: 3)
            }.subgridColumns().gridItem(columnSpan: 3)
        }.frame(width: 166, height: 20).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: scene).cgImage)
        #expect(try pixel(image: image, x: rtl ? 75 : 35, y: 10) == [0, 255, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 131 : 91, y: 10) == [0, 255, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 73 : 93, y: 10) == [0, 0, 255, 255])
    }
}

private struct IntrinsicSubgridGapScene: View {
    let gap: Double?
    var body: some View {
        TWGridLayout(columns: [.auto, .auto], rows: [.auto, .auto], gap: 2) {
            TWGridLayout(columns: 1, rows: 1, gap: gap) {
                Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 30, height: 30).gridItem(row: 1, column: 1)
                Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: 70, height: 70).gridItem(row: 2, column: 2)
            }.subgridColumns().subgridRows().gridItem(row: 1, column: 1, rowSpan: 2, columnSpan: 2)
            Color(.sRGB, red: 0, green: 1, blue: 0).frame(width: 60, height: 60).gridItem(row: 1, column: 1)
        }
    }
}

@MainActor @Test func customSubgridGapsContributeToParentAutoTrackSizes() throws {
    let renderer = ImageRenderer(content: IntrinsicSubgridGapScene(gap: nil))
    for gap: Double? in [nil, 0, 4, nil, 0] {
        renderer.content = IntrinsicSubgridGapScene(gap: gap)
        let image = try #require(renderer.cgImage)
        let used = Int((gap ?? 2) * 4)
        #expect(image.width == 134 + used / 2)
        #expect(image.height == 134 + used / 2)
        let start = 64 + used / 2
        #expect(try pixel(image: image, x: start + 1, y: start + 1) == [0, 0, 255, 255])
        #expect(try pixel(image: image, x: start - 1, y: start + 1)[3] == 0)
    }
}
#endif
