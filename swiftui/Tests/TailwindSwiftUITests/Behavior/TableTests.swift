import SwiftUI
@testable import TailwindSwiftUI
import Testing

@Suite
struct TableTests {
    #if os(macOS)
    @MainActor
    private func renderPixels<V: View>(_ view: V) -> (width: Int, height: Int, pixel: (Int, Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8))? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        guard let cgImage = renderer.cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (width, height, { x, y in
            let i = y * bytesPerRow + x * 4
            return (pixels[i], pixels[i + 1], pixels[i + 2], pixels[i + 3])
        })
    }

    @Test
    @MainActor
    func tableCellBackgroundFillsResolvedBoundsWithFixedWidthBordersAndSpans() {
        let border = TW.TableBorder(TW.Palette.slate400, width: 1, style: .solid)

        let table = TWTableLayout(
            columns: 3,
            mode: .fixed,
            width: 340,
            columnWidths: [.points(90), .percent(35), .auto],
            borderModel: .collapse
        ) {
            Text("Col A (90)").p(2).bg(TW.Palette.slate100).tableCell(borders: .init(border))
            Text("Col B (35%)").p(2).bg(TW.Palette.indigo100).tableCell(borders: .init(border))
            Text("Col C (auto)").p(2).bg(TW.Palette.rose100).tableCell(borders: .init(border))
            Text("RowSpan 2").p(2).bg(TW.Palette.amber100).tableCell(rowSpan: 2, borders: .init(border))
            Text("ColSpan 2 spanning B+C").p(2).bg(TW.Palette.emerald100).tableCell(columnSpan: 2, borders: .init(border))
            Text("R2 B").p(2).bg(TW.Palette.sky100).tableCell(borders: .init(border))
            Text("R2 C").p(2).bg(TW.Palette.purple100).tableCell(borders: .init(border))
        }

        guard let rendered = renderPixels(table.background(Color.white)) else {
            Issue.record("Failed to render table")
            return
        }
        let w = rendered.width
        let h = rendered.height
        #expect(w == 340)

        // Col B (35%) right edge (~x = 90 + 118 - 8 = 200, y = 10) should be indigo100, not white
        let colBRight = rendered.pixel(200, 10)
        #expect(!(colBRight.r > 250 && colBRight.g > 250 && colBRight.b > 250),
                "Col B right should be indigo100, got \(colBRight)")

        // Col C (auto) right edge (x = w - 8, y = 10) should be rose100, not white
        let colCRight = rendered.pixel(w - 8, 10)
        #expect(!(colCRight.r > 250 && colCRight.g > 250 && colCRight.b > 250),
                "Col C right should be rose100, got \(colCRight)")

        // ColSpan 2 right edge (x = w - 8, y = h / 2) should be emerald100, not white
        let colSpanRight = rendered.pixel(w - 8, h / 2)
        #expect(!(colSpanRight.r > 250 && colSpanRight.g > 250 && colSpanRight.b > 250),
                "ColSpan 2 right should be emerald100, got \(colSpanRight)")

        // RowSpan 2 bottom half (x = 20, y = h - 10) should be amber100, not white
        let rowSpanBottom = rendered.pixel(20, h - 10)
        #expect(!(rowSpanBottom.r > 250 && rowSpanBottom.g > 250 && rowSpanBottom.b > 250),
                "RowSpan 2 bottom should be amber100, got \(rowSpanBottom)")
    }

    @Test
    @MainActor
    func plainCellsWithoutTableCellModifierAlsoStretchBackgrounds() {
        var samples: [TWElementGeometrySample] = []

        let view = TWTableLayout(columns: 2, borderModel: .collapse) {
            Text("A").p(2).bg(.red)
            Text("Much wider cell text").p(2).bg(.blue)
            Text("Tall\nCell\nLine 3").p(2).bg(.green)
            Text("B").p(2).bg(.yellow)
        }
        .onPreferenceChange(TWElementGeometryPreference.self) { samples = $0 }
        .frame(width: 300, height: 200, alignment: .topLeading)

        _ = hostAndMeasure(view, size: CGSize(width: 300, height: 200))

        let boxes = samples.compactMap { $0.geometry.geometry?.borderBox }
        #expect(boxes.count == 4, "Expected 4 boxes, got \(boxes.count)")
        guard boxes.count == 4 else { return }

        #expect(abs(boxes[0].width - boxes[2].width) < 1, "Col 0 widths differ: cell0=\(boxes[0]) cell2=\(boxes[2])")
        #expect(abs(boxes[1].width - boxes[3].width) < 1, "Col 1 widths differ: cell1=\(boxes[1]) cell3=\(boxes[3])")
        #expect(abs(boxes[0].height - boxes[1].height) < 1, "Row 0 heights differ: cell0=\(boxes[0]) cell1=\(boxes[1])")
        #expect(abs(boxes[2].height - boxes[3].height) < 1, "Row 1 heights differ: cell2=\(boxes[2]) cell3=\(boxes[3])")
    }

    @Test
    @MainActor
    func tableCellPreservesInnerContentAlignmentWhileStretchingBackground() {
        var topLeadingOrigin: CGPoint = .zero
        var centerOrigin: CGPoint = .zero
        var bottomTrailingOrigin: CGPoint = .zero
        var samples: [TWElementGeometrySample] = []
        let border = TW.TableCellBorders(TW.TableBorder(.gray, width: 1))

        let view = TWTableLayout(columns: 3, mode: .fixed, width: 300, borderModel: .collapse) {
            Color.clear
                .frame(width: 10, height: 10)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("table")) } action: { topLeadingOrigin = $0.origin }
                .p(2)
                .bg(.red)
                .tableCell(borders: border, alignment: .topLeading)
            Color.clear
                .frame(width: 10, height: 10)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("table")) } action: { centerOrigin = $0.origin }
                .p(2)
                .bg(.blue)
                .tableCell(borders: border, alignment: .center)
            Color.clear
                .frame(width: 10, height: 80)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("table")) } action: { bottomTrailingOrigin = $0.origin }
                .p(2)
                .bg(.green)
                .tableCell(borders: border, alignment: .bottomTrailing)
        }
        .coordinateSpace(name: "table")
        .onPreferenceChange(TWElementGeometryPreference.self) { samples = $0 }
        .frame(width: 300, height: 120, alignment: .topLeading)

        _ = hostAndMeasure(view, size: CGSize(width: 300, height: 120))

        let boxes = samples.compactMap { $0.geometry.geometry?.borderBox }
        #expect(boxes.count == 3, "Expected 3 boxes, got \(boxes.count)")
        guard boxes.count == 3 else { return }

        // All 3 cells should stretch to the same row height (~96pt = 80 + 16 padding)
        #expect(abs(boxes[0].height - boxes[2].height) < 1, "Cell 0 height did not stretch: \(boxes[0]) vs \(boxes[2])")
        #expect(abs(boxes[1].height - boxes[2].height) < 1, "Cell 1 height did not stretch: \(boxes[1]) vs \(boxes[2])")

        // Cell 1's 10x10 child should be centered vertically (y > topLeadingOrigin.y + 30)
        // and centered horizontally inside col 1 (x around 100 + 50 - 5 = 145)
        #expect(centerOrigin.y > topLeadingOrigin.y + 30,
                "Center-aligned cell child was not vertically centered: center=\(centerOrigin) topLeading=\(topLeadingOrigin)")
        #expect(centerOrigin.x > 135 && centerOrigin.x < 155,
                "Center-aligned cell child was not horizontally centered: center=\(centerOrigin)")
        // Cell 2's 10x80 child should be trailing-aligned inside col 2 (x around 300 - 1 - 8 - 10 = 281)
        #expect(bottomTrailingOrigin.x > 270,
                "Trailing-aligned cell child was not trailing-aligned: bottomTrailing=\(bottomTrailingOrigin)")
    }
    #endif
}
