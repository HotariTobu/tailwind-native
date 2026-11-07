import SwiftUI
import Testing
import Observation
@testable import swiftui

@Test func tableAutomaticTrackDistributionUsesAllRowsAndNeverShrinksBelowNativeMinima() {
    #expect(twTableAutoWidths(minima: [20, 40], maxima: [40, 100], available: 100, explicit: false) == [30, 70])
    #expect(twTableAutoWidths(minima: [20, 40], maxima: [40, 100], available: 30, explicit: false) == [20, 40])
    #expect(twTableAutoWidths(minima: [20, 40], maxima: [40, 100], available: 200, explicit: false) == [40, 100])
    let expanded = twTableAutoWidths(minima: [20, 40], maxima: [40, 100], available: 200, explicit: true)
    #expect(abs(expanded[0] - 400 / 7) < 0.0001 && abs(expanded[1] - 1000 / 7) < 0.0001)
    #expect(twTableAutoWidths(minima: [20, 20], maxima: [20, 20], available: 200, explicit: true, percentages: [100, nil], constrained: [false, false]) == [100, 100])
    #expect(twTableAutoWidths(minima: [0, 40], maxima: [10, 40], available: 50, explicit: true, percentages: [25, nil], constrained: [false, true]) == [10, 40])
    #expect(twTableAutoWidths(minima: [20, 40], maxima: [40, 100], available: nil, explicit: false) == [40, 100])
}
@Test func tableCollapsedBorderConflictsHonorHiddenWidthStyleAndSourcePosition() {
    func candidate(_ width: CGFloat, _ style: TW.TableBorderStyle, row: Int = 0, column: Int = 0, table: Bool = false) -> TWTableBorderCandidate {
        TWTableBorderCandidate(border: TW.TableBorder(.red, width: width, style: style), row: row, column: column, table: table)
    }
    #expect(twTableWinningBorder(candidate(20, .double), candidate(1, .hidden)).border.style == .hidden)
    #expect(twTableWinningBorder(candidate(20, .none), candidate(1, .solid)).border.style == .solid)
    #expect(twTableWinningBorder(candidate(4, .dotted), candidate(2, .double)).border.width == 4)
    #expect(twTableWinningBorder(candidate(4, .solid), candidate(4, .double)).border.style == .double)
    #expect(twTableWinningBorder(candidate(4, .solid, row: 0), candidate(4, .solid, row: 1)).row == 0)
    #expect(twTableWinningBorder(candidate(4, .solid, column: 1), candidate(4, .solid, column: 0)).column == 0)
    #expect(!twTableWinningBorder(candidate(4, .solid, table: true), candidate(4, .solid)).table)
}
@Test func tableSpansResolveOnceAndSharedBordersReserveHalfTheWinningWidth() {
    let red = TW.TableBorder(.red, width: 2)
    let blue = TW.TableBorder(.blue, width: 6)
    let input = [TWTableCell(row: 1, column: 1, rowSpan: 2, borders: TW.TableCellBorders(red)),
                 TWTableCell(row: 1, column: 2, borders: TW.TableCellBorders(start: blue)),
                 TWTableCell(row: 2, column: 2, borders: TW.TableCellBorders(start: TW.TableBorder(.black, width: 20, style: .hidden)))]
    let resolved = twTableResolve(input, columns: 2)
    #expect(resolved.rows == 2 && resolved.columns == 2)
    let edges = twTableCollapsedBorders(resolved, tableBorder: .none)
    let left = twTableInsets(resolved.cells[0], model: .collapse, edges: edges)
    #expect(left.trailing == 3)
    let top = twTableInsets(resolved.cells[1], model: .collapse, edges: edges)
    let bottom = twTableInsets(resolved.cells[2], model: .collapse, edges: edges)
    #expect(top.leading == 3 && bottom.leading == 0)
    #expect(edges[TWTableEdge(horizontal: false, line: 1, slot: 1)]?.border.style == .hidden)
}

#if os(macOS)
import AppKit

@MainActor @Test func tableFixedUsesFirstRowWidthsAndIgnoresLaterContentWhileAutoMeasuresAllRows() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    for fixed in [false, true] {
        let view = TWTableLayout(columns: 2, mode: fixed ? .fixed : .auto, width: 120) {
            red.frame(height: 10).tableCell(row: 1, column: 1, width: 30)
            green.frame(height: 10).tableCell(row: 1, column: 2)
            blue.frame(width: 80, height: 10).tableCell(row: 2, column: 1)
        }
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == 120 && image.height == 20)
        #expect(try pixel(image: image, x: fixed ? 29 : 79, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: fixed ? 31 : 100, y: 5) == [0, 255, 0, 255])
    }
    let fallback = TWTableLayout(columns: 2, mode: .fixed) {
        red.frame(width: 20, height: 10).tableCell()
        green.frame(width: 40, height: 10).tableCell()
    }
    let fallbackImage = try #require(ImageRenderer(content: fallback).cgImage)
    #expect(fallbackImage.width == 60)
}

@MainActor @Observable private final class TableInputState {
    var changed = false
    var text = "Kept"
    var clicks = 0
    var buttonBounds = CGRect.zero
}
private struct TableInputScene: View {
    @Bindable var state: TableInputState
    var body: some View {
        TWTableLayout(columns: 2, mode: state.changed ? .fixed : .auto, width: 240,
                      borderModel: state.changed ? .separate : .collapse, borderSpacing: state.changed ? 1 : 0) {
            TextField("Input", text: $state.text).textFieldStyle(.plain)
                .frame(height: 30).tableCell(row: 1, column: 1, borders: TW.TableCellBorders(TW.TableBorder(.red, width: 2)))
            Button { state.clicks += 1 } label: { Color.green.frame(width: 40, height: 30) }.buttonStyle(.plain)
                .accessibilityLabel("Click")
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("table-test")) }) { state.buttonBounds = $0 }
                .frame(height: 30).tableCell(row: 1, column: 2, borders: TW.TableCellBorders(TW.TableBorder(.blue, width: 4)))
        }.environment(\.layoutDirection, state.changed ? .rightToLeft : .leftToRight).coordinateSpace(name: "table-test")
    }
}
@MainActor private func tableField(in view: NSView) -> NSTextField? {
    if let field = view as? NSTextField, field.isEditable { return field }
    return view.subviews.lazy.compactMap { tableField(in: $0) }.first
}
extension NativeControlTests {
    @Test func tableLayoutModeBordersAndRTLKeepNativeFieldIdentityFocusSelectionAndComposition() async throws {
        _ = NSApplication.shared
        let state = TableInputState()
        let host = NSHostingView(rootView: TableInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        let field = try #require(tableField(in: host))
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        let originalRole = field.accessibilityRole(), originalAXElement = field.isAccessibilityElement()
        let reference = NSHostingView(rootView: TextField("Input", text: .constant("Kept")).textFieldStyle(.plain).frame(width: 120, height: 30))
        let referenceWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 30), styleMask: [.titled], backing: .buffered, defer: false)
        referenceWindow.isReleasedWhenClosed = false; referenceWindow.contentView = reference
        defer { referenceWindow.close() }
        reference.layoutSubtreeIfNeeded()
        let referenceField = try #require(tableField(in: reference))
        #expect(originalRole == referenceField.accessibilityRole() && originalAXElement == referenceField.isAccessibilityElement())
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: 1, length: 2))
        try #require(editor.hasMarkedText())
        let selection = editor.selectedRange(), marked = editor.markedRange(), text = editor.string
        for changed in [true, false, true] {
            state.changed = changed; host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(60))
            #expect(tableField(in: host) === field)
            #expect(field.currentEditor() === editor && window.firstResponder === editor)
            #expect(editor.hasMarkedText() && editor.markedRange() == marked)
            #expect(editor.selectedRange() == selection && editor.string == text)
            #expect(field.isEditable && field.isSelectable)
            #expect(field.accessibilityRole() == originalRole && field.isAccessibilityElement() == originalAXElement)
        }
        editor.unmarkText(); editor.insertText("!", replacementRange: editor.selectedRange())
        try #require(window.makeFirstResponder(nil))
        #expect(state.text == field.stringValue && state.text.contains("!"))
        let bounds = state.buttonBounds
        try #require(bounds.width > 0 && bounds.height > 0)
        let rootOffset = (host.bounds.height - host.fittingSize.height) / 2
        let point = host.convert(CGPoint(x: bounds.midX, y: host.isFlipped ? rootOffset + bounds.midY : host.bounds.height - rootOffset - bounds.midY), to: nil)
        let time = ProcessInfo.processInfo.systemUptime
        let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [], timestamp: time,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        let up = try #require(NSEvent.mouseEvent(with: .leftMouseUp, location: point, modifierFlags: [], timestamp: time + 0.02,
            windowNumber: window.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 0))
        window.sendEvent(down); window.sendEvent(up)
        try await Task.sleep(for: .milliseconds(20))
        #expect(state.clicks == 1)
    }
}
#endif
#if os(macOS)
@MainActor private func tableSnapshot<V: View>(_ content: V) async throws -> CGImage {
    let host = NSHostingView(rootView: content)
    host.frame = CGRect(origin: .zero, size: host.fittingSize)
    let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = host
    defer { window.close() }
    host.layoutSubtreeIfNeeded()
    try await Task.sleep(for: .milliseconds(60))
    host.layoutSubtreeIfNeeded()
    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: bitmap)
    let source = try #require(bitmap.cgImage)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let width = Int(host.bounds.width.rounded()), height = Int(host.bounds.height.rounded())
    let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.interpolationQuality = .none
    context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
    return try #require(context.makeImage())
}
extension NativeControlTests {
    @Test func tableCollapsedSharedEdgesRenderTheWinningColorOnceInBothDirections() async throws {
        _ = NSApplication.shared
        let red = TW.TableBorder(Color(.sRGB, red: 1, green: 0, blue: 0), width: 4)
        for rtl in [false, true] {
            for width: CGFloat in [4, 8] {
                let blue = TW.TableBorder(Color(.sRGB, red: 0, green: 0, blue: 1), width: width)
                let image = try await tableSnapshot(TWTableLayout(columns: 2, mode: .fixed, width: 120) {
                    Color.white.frame(height: 20).tableCell(borders: TW.TableCellBorders(red))
                    Color.white.frame(height: 20).tableCell(borders: TW.TableCellBorders(blue))
                }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight).background(Color.white))
                #expect(image.width == 120)
                let center = width == 4 ? 60 : (rtl ? 61 : 59)
                let expected: [UInt8] = width == 4 ? [255, 0, 0, 255] : [0, 0, 255, 255]
                for x in (center - Int(width / 2))..<(center + Int(width / 2)) {
                    #expect(try pixel(image: image, x: x, y: image.height / 2) == expected, "RTL \(rtl), width \(width), x \(x)")
                }
                #expect(try pixel(image: image, x: center - Int(width / 2) - 1, y: image.height / 2) == [255, 255, 255, 255])
                #expect(try pixel(image: image, x: center + Int(width / 2), y: image.height / 2) == [255, 255, 255, 255])
            }
        }
    }
    @Test func tableSeparateBordersUseTailwindSpacingOnBothAxesAndAtThePerimeter() async throws {
        _ = NSApplication.shared
        let red = TW.TableBorder(Color(.sRGB, red: 1, green: 0, blue: 0), width: 4)
        let blue = TW.TableBorder(Color(.sRGB, red: 0, green: 0, blue: 1), width: 8)
        for rtl in [false, true] {
            let image = try await tableSnapshot(TWTableLayout(columns: 2, mode: .fixed, width: 120,
                borderModel: .separate, borderSpacing: 1, tableBorder: TW.TableBorder(.black, width: 2)) {
                Color.white.frame(height: 20).tableCell(borders: TW.TableCellBorders(red))
                Color.white.frame(height: 20).tableCell(borders: TW.TableCellBorders(blue))
            }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight).background(Color.white))
            #expect(image.width == 120 && image.height == 48)
            #expect(try pixel(image: image, x: 0, y: 24) == [0, 0, 0, 255])
            #expect(try pixel(image: image, x: 3, y: 24) == [255, 255, 255, 255])
            #expect(try pixel(image: image, x: 60, y: 24) == [255, 255, 255, 255])
            #expect(try pixel(image: image, x: rtl ? 64 : 56, y: 24) == [255, 0, 0, 255])
            #expect(try pixel(image: image, x: rtl ? 56 : 64, y: 24) == [0, 0, 255, 255])
            #expect(try pixel(image: image, x: 20, y: 3) == [255, 255, 255, 255])
        }
    }
    @Test func tableHiddenSharedBorderSuppressesTheAdjacentVisibleBorder() async throws {
        _ = NSApplication.shared
        let image = try await tableSnapshot(TWTableLayout(columns: 2, mode: .fixed, width: 120) {
            Color.white.frame(height: 20).tableCell(borders: TW.TableCellBorders(end: TW.TableBorder(.red, width: 1, style: .hidden)))
            Color.white.frame(height: 20).tableCell(borders: TW.TableCellBorders(start: TW.TableBorder(.blue, width: 8)))
        }.background(Color.white))
        #expect(image.width == 120 && image.height == 20)
        for x in 56...64 { #expect(try pixel(image: image, x: x, y: 10) == [255, 255, 255, 255]) }
    }
}
#endif
#if os(macOS)
extension NativeControlTests {
    @Test func tableCollapsedTranslucentSharedBordersAreCompositedOnlyOnce() async throws {
        _ = NSApplication.shared
        let border = TW.TableBorder(Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 0.5), width: 4)
        let image = try await tableSnapshot(TWTableLayout(columns: 2, mode: .fixed, width: 120) {
            Color.white.frame(height: 20).tableCell(borders: TW.TableCellBorders(border))
            Color.white.frame(height: 20).tableCell(borders: TW.TableCellBorders(border))
        }.background(Color.white))
        let color = try pixel(image: image, x: 60, y: image.height / 2)
        let once = try pixel(image: image, x: 2, y: image.height / 2)
        #expect(color == once)
        #expect(color[0] == 255 && color[1] > 0 && color[1] < 255 && color[3] == 255)
    }
}
#endif
#if os(macOS)
@MainActor @Test func tableAutoHonorsExplicitCellMinimumAndSpanMeasurementsDoNotDependOnSourceOrder() throws {
    let narrow = TWTableLayout(columns: 1, width: 40) {
        Color.red.frame(height: 10).tableCell(width: 80)
    }
    #expect(try #require(ImageRenderer(content: narrow).cgImage).width == 80)
    for reversed in [false, true] {
        let columns = TWTableLayout(columns: 2) {
            ForEach(reversed ? [1, 0] : [0, 1], id: \.self) { index in
                Color.red.frame(height: 10).tableCell(row: index + 1, column: 1, columnSpan: index == 0 ? 2 : 1, width: 100)
            }
        }
        #expect(try #require(ImageRenderer(content: columns).cgImage).width == 100)
        let rows = TWTableLayout(columns: 2, mode: .fixed, width: 100) {
            ForEach(reversed ? [1, 0] : [0, 1], id: \.self) { index in
                Color.red.frame(height: 100).tableCell(row: 1, column: index + 1, rowSpan: index == 0 ? 2 : 1)
            }
        }
        #expect(try #require(ImageRenderer(content: rows).cgImage).height == 100)
    }
}
extension NativeControlTests {
    @Test func tableCollapsedTranslucentIntersectionsAndOuterCornersAreCompositedOnce() async throws {
        _ = NSApplication.shared
        let border = TW.TableBorder(Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 0.5), width: 4)
        for rtl in [false, true] {
            let image = try await tableSnapshot(TWTableLayout(columns: 2, mode: .fixed, width: 120) {
                ForEach(0..<4) { _ in Color.white.frame(height: 20).tableCell(borders: TW.TableCellBorders(border)) }
            }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight).background(Color.white))
            #expect(image.width == 120 && image.height == 52)
            let edge = try pixel(image: image, x: 60, y: 14)
            #expect(try pixel(image: image, x: 60, y: 26) == edge)
            for point in [(0, 0), (image.width - 1, 0), (0, image.height - 1), (image.width - 1, image.height - 1)] {
                #expect(try pixel(image: image, x: point.0, y: point.1) == edge, "RTL \(rtl), corner \(point)")
            }
            #expect(edge[1] > 0 && edge[1] < 255)
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func tablePercentColumnsUseAssignableWidthAndYieldToOtherCellMinima() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0), green = Color(.sRGB, red: 0, green: 1, blue: 0)
    for width: CGFloat in [50, 200] {
        let image = try #require(ImageRenderer(content: TWTableLayout(columns: 2, width: width, columnWidths: [.percent(50), .auto]) {
            red.frame(height: 10).tableCell()
            green.frame(height: 10).tableCell(width: width == 50 ? 40 : nil)
        }).cgImage)
        let boundary = width == 50 ? 10 : 100
        #expect(image.width == Int(width))
        #expect(try pixel(image: image, x: boundary - 1, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: boundary + 1, y: 5) == [0, 255, 0, 255])
    }
    let fixed = try #require(ImageRenderer(content: TWTableLayout(columns: 2, mode: .fixed, width: 200, columnWidths: [.points(40), .percent(50)]) {
        red.frame(height: 10).tableCell()
        green.frame(height: 10).tableCell()
    }).cgImage)
    #expect(try pixel(image: fixed, x: 39, y: 5) == [255, 0, 0, 255])
    #expect(try pixel(image: fixed, x: 41, y: 5) == [0, 255, 0, 255])
}
#endif

#if os(macOS)
extension NativeControlTests {
    @Test func tableExplicitCellWidthsIncludeSeparateAndCollapsedBorders() async throws {
        _ = NSApplication.shared
        let border = TW.TableCellBorders(TW.TableBorder(.black, width: 2))
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        let green = Color(.sRGB, red: 0, green: 1, blue: 0)
        for fixed in [false, true] {
            for separate in [false, true] {
                for rtl in [false, true] {
                    let image = try await tableSnapshot(TWTableLayout(columns: 2, mode: fixed ? .fixed : .auto, width: 120,
                        borderModel: separate ? .separate : .collapse) {
                        red.frame(height: 20).tableCell(width: 40, borders: border)
                        green.frame(height: 20).tableCell(borders: border)
                    }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight).background(Color.white))
                    #expect(image.width == 120 && image.height == 24)
                    let y = image.height / 2
                    let redPixels = try (0..<image.width).filter { try pixel(image: image, x: $0, y: y) == [255, 0, 0, 255] }
                    #expect(redPixels.count == (separate ? 36 : 38), "Fixed \(fixed), separate \(separate), RTL \(rtl)")
                    let firstPhysical = rtl ? 120 - (separate ? 38 : 40) : 2
                    #expect(redPixels.first == firstPhysical)
                    let sharedBorder = rtl ? 120 - 41 : (separate ? 39 : 41)
                    #expect(try pixel(image: image, x: sharedBorder, y: y) == [0, 0, 0, 255])
                }
            }
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func tableNativeSizingDeclarationsReachFixedColumnsInBothModifierOrders() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    for outside in [false, true] {
        for bounded in [false, true] {
            let image = try #require(ImageRenderer(content: TWTableLayout(columns: 2, mode: .fixed, width: 120) {
                if outside {
                    red.frame(height: 10).tableCell(row: 1, column: 1).w(10).minW(bounded ? 15 : 0).maxW(20)
                } else {
                    red.frame(height: 10).w(10).minW(bounded ? 15 : 0).maxW(20).tableCell(row: 1, column: 1)
                }
                green.frame(height: 10).tableCell(row: 1, column: 2)
            }).cgImage)
            let boundary = bounded ? 60 : 40
            #expect(image.width == 120)
            #expect(try pixel(image: image, x: boundary - 1, y: 5) == [255, 0, 0, 255])
            #expect(try pixel(image: image, x: boundary + 1, y: 5) == [0, 255, 0, 255])
        }
    }
}
@MainActor @Test func tableAutoUsesDeclaredMaximumAndMinimumWithoutInferringAWidthFromText() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    for outside in [false, true] {
        let image = try #require(ImageRenderer(content: TWTableLayout(columns: 2) {
            if outside {
                red.frame(height: 10).tableCell(row: 1, column: 1).w(30).minW(10).maxW(20)
            } else {
                red.frame(height: 10).w(30).minW(10).maxW(20).tableCell(row: 1, column: 1)
            }
            green.frame(height: 10).w(10).tableCell(row: 1, column: 2)
        }).cgImage)
        #expect(image.width == 120)
        #expect(try pixel(image: image, x: 79, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: 81, y: 5) == [0, 255, 0, 255])
    }
}
@MainActor @Test func tableDeclaredWidthOrderAndMinimumWinningOverMaximumArePreserved() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0), green = Color(.sRGB, red: 0, green: 1, blue: 0)
    for outerWidth in [false, true] {
        let image = try #require(ImageRenderer(content: TWTableLayout(columns: 2, mode: .fixed, width: 120) {
            if outerWidth { red.frame(height: 10).tableCell(row: 1, column: 1, width: 80).w(10) }
            else { red.frame(height: 10).w(10).tableCell(row: 1, column: 1, width: 80) }
            green.frame(height: 10).tableCell(row: 1, column: 2)
        }).cgImage)
        let boundary = outerWidth ? 40 : 80
        #expect(try pixel(image: image, x: boundary - 1, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: boundary + 1, y: 5) == [0, 255, 0, 255])
    }
    let image = try #require(ImageRenderer(content: TWTableLayout(columns: 2, mode: .fixed, width: 120) {
        red.frame(height: 10).tableCell(row: 1, column: 1).w(30).minW(20).maxW(10)
        green.frame(height: 10).tableCell(row: 1, column: 2)
    }).cgImage)
    #expect(try pixel(image: image, x: 79, y: 5) == [255, 0, 0, 255])
    #expect(try pixel(image: image, x: 81, y: 5) == [0, 255, 0, 255])
}

@MainActor @Test func fixedTableDeclarationOrderMatchesNativeTwoCellRasters() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    let cases = [("width before cell", 40), ("width after cell", 40),
        ("minimum before cell", 60), ("minimum after cell", 60),
        ("cell width last", 80), ("utility width last", 40),
        ("minimum above maximum before cell", 80), ("minimum above maximum after cell", 80)]
    for (index, test) in cases.enumerated() {
        let (label, boundary) = test
        let expected = try renderedImage(HStack(spacing: 0) {
            red.frame(width: CGFloat(boundary), height: 10)
            green.frame(width: CGFloat(120 - boundary), height: 10)
        })
        let actual = try renderedImage(TWTableLayout(columns: 2, mode: .fixed, width: 120) {
            switch index {
            case 0: red.frame(height: 10).w(10).maxW(20).tableCell(row: 1, column: 1)
            case 1: red.frame(height: 10).tableCell(row: 1, column: 1).w(10).maxW(20)
            case 2: red.frame(height: 10).w(10).minW(15).maxW(20).tableCell(row: 1, column: 1)
            case 3: red.frame(height: 10).tableCell(row: 1, column: 1).w(10).minW(15).maxW(20)
            case 4: red.frame(height: 10).w(10).tableCell(row: 1, column: 1, width: 80)
            case 5: red.frame(height: 10).tableCell(row: 1, column: 1, width: 80).w(10)
            case 6: red.frame(height: 10).w(30).minW(20).maxW(10).tableCell(row: 1, column: 1)
            default: red.frame(height: 10).tableCell(row: 1, column: 1).w(30).minW(20).maxW(10)
            }
            green.frame(height: 10).tableCell(row: 1, column: 2)
        })
        #expect(actual.width == expected.width && actual.height == expected.height, "\(label)")
        let row = try (0..<actual.width).map { try pixel(image: actual, x: $0, y: 5) }
        let reds = row.indices.filter { row[$0] == [255, 0, 0, 255] }
        let greens = row.indices.filter { row[$0] == [0, 255, 0, 255] }
        let actualPixels = try #require(actual.dataProvider?.data) as Data
        let expectedPixels = try #require(expected.dataProvider?.data) as Data
        #expect(actualPixels == expectedPixels,
            "\(label): expected transition \(boundary), red \(String(describing: reds.first))...\(String(describing: reds.last)), green \(String(describing: greens.first))...\(String(describing: greens.last))")
    }
}

private struct TableNativeSizingInputScene: View {
    @Bindable var state: TableInputState
    let outside: Bool
    private var input: some View {
        TextField("Input", text: $state.text).textFieldStyle(.plain).frame(height: 30)
    }
    var body: some View {
        TWTableLayout(columns: 2, mode: state.changed ? .fixed : .auto, width: 240,
                      borderModel: state.changed ? .separate : .collapse) {
            if outside {
                input.tableCell(row: 1, column: 1, borders: TW.TableCellBorders(TW.TableBorder(.red, width: 2)))
                    .w(state.changed ? 20 : 10).minW(15).maxW(18)
            } else {
                input.w(state.changed ? 20 : 10).minW(15).maxW(18)
                    .tableCell(row: 1, column: 1, borders: TW.TableCellBorders(TW.TableBorder(.red, width: 2)))
            }
            Color.green.frame(height: 30).tableCell(row: 1, column: 2)
        }.environment(\.layoutDirection, state.changed ? .rightToLeft : .leftToRight)
    }
}
extension NativeControlTests {
    @Test func tableSizingChangesInBothOrdersPreserveNativeEditorIdentityAndActiveComposition() async throws {
        _ = NSApplication.shared
        for outside in [false, true] {
            let state = TableInputState()
            let host = NSHostingView(rootView: TableNativeSizingInputScene(state: state, outside: outside))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(60))
            let field = try #require(tableField(in: host))
            try #require(window.makeFirstResponder(field))
            let editor = try #require(field.currentEditor() as? NSTextView)
            let role = field.accessibilityRole()
            editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: 1, length: 2))
            try #require(editor.hasMarkedText())
            let selection = editor.selectedRange(), marked = editor.markedRange(), text = editor.string
            for changed in [true, false, true, false] {
                state.changed = changed; host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(60))
                #expect(tableField(in: host) === field)
                #expect(field.currentEditor() === editor && window.firstResponder === editor)
                #expect(editor.hasMarkedText() && editor.markedRange() == marked)
                #expect(editor.selectedRange() == selection && editor.string == text)
                #expect(field.isEditable && field.isSelectable && field.accessibilityRole() == role)
            }
            editor.unmarkText(); editor.insertText("!", replacementRange: editor.selectedRange())
            try #require(window.makeFirstResponder(nil))
            #expect(state.text == field.stringValue && state.text.contains("!"))
        }
    }
}
#endif
#if os(macOS)
@MainActor @Test func tableStandaloneWidthBoundsReachAutoSizingInBothOrders() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0), green = Color(.sRGB, red: 0, green: 1, blue: 0)
    for outside in [false, true] {
        let minimum = try #require(ImageRenderer(content: TWTableLayout(columns: 2) {
            if outside { red.frame(height: 10).tableCell().minW(15) }
            else { red.frame(height: 10).minW(15).tableCell() }
            green.frame(height: 10).w(10).tableCell()
        }).cgImage)
        #expect(minimum.width == 100)
        #expect(try pixel(image: minimum, x: 59, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(image: minimum, x: 61, y: 5) == [0, 255, 0, 255])
        let maximum = try #require(ImageRenderer(content: TWTableLayout(columns: 2) {
            if outside { red.frame(width: 100, height: 10).tableCell().maxW(20) }
            else { red.frame(width: 100, height: 10).maxW(20).tableCell() }
            green.frame(height: 10).w(10).tableCell()
        }).cgImage)
        #expect(maximum.width == 120)
        #expect(try pixel(image: maximum, x: 79, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(image: maximum, x: 81, y: 5) == [0, 255, 0, 255])
    }
}
@MainActor @Test func tableFixedAllocationKeepsNativeStandaloneMaximumInsideItsCell() throws {
    let image = try #require(ImageRenderer(content: TWTableLayout(columns: 2, mode: .fixed, width: 120) {
        Color(.sRGB, red: 1, green: 0, blue: 0).frame(height: 10).tableCell().maxW(10)
        Color(.sRGB, red: 0, green: 1, blue: 0).frame(height: 10).tableCell()
    }.background(Color.white)).cgImage)
    #expect(image.width == 120)
    #expect(try pixel(image: image, x: 39, y: 5) == [255, 0, 0, 255])
    #expect(try pixel(image: image, x: 41, y: 5) == [255, 255, 255, 255])
    #expect(try pixel(image: image, x: 61, y: 5) == [0, 255, 0, 255])
}
#endif
