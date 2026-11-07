import SwiftUI
import Testing
import Synchronization
@testable import swiftui

#if os(macOS)
@MainActor @Observable private final class AbsoluteGridAllocationState {
    var absolute = false
    var grid = true
    var width = 300.0
    var height = 120.0
    var rtl = false
    var text = "Kept"
}

private struct AbsoluteGridAllocationScene<Content: View>: View {
    @Bindable var state: AbsoluteGridAllocationState
    let content: Content
    var body: some View {
        let layout = state.grid ? AnyLayout(TWGridLayout(columns: 2, rows: 2))
            : AnyLayout(TWFlexLayout(direction: .row, wrap: .nowrap, gapX: 0, gapY: 0,
                                    justify: .start, items: .start, contentAlignment: .start))
        layout {
            content.gridItem(row: 1, column: state.absolute ? 2 : 0, rowEnd: 2, columnEnd: state.absolute ? 3 : 0)
                .absolute(top: 5, start: 2.5, enabled: state.absolute).wFraction(0.5).hFraction(1)
            Color.clear.size(5)
        }.frame(width: state.width, height: state.height)
            .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}

@MainActor private func absoluteGridAllocationField(_ view: NSView) -> NSTextField? {
    if let field = view as? NSTextField, field.isEditable { return field }
    return view.subviews.lazy.compactMap(absoluteGridAllocationField).first
}

private let absoluteGridAllocationCases: [(Bool, Bool, Double, Double)] = [
    (true, false, 300.0, 120.0), (true, true, 300, 120),
    (true, true, 400, 160), (false, true, 400, 160),
    (false, true, 320, 140), (true, true, 320, 140),
    (true, false, 320, 140), (false, false, 320, 140),
    (true, false, 300, 120), (true, true, 300, 120), (true, false, 300, 120)
]

private final class AbsoluteGridAllocationSamples: Sendable {
    let value = Mutex(CGSize.zero)
}
private struct AbsoluteGridAllocationProbe: Layout {
    let samples: AbsoluteGridAllocationSamples
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        samples.value.withLock { $0 = bounds.size }
        subviews[0].place(at: bounds.origin, proposal: proposal)
    }
}

@MainActor @Test func absoluteGridFractionAllocationsMatchTheirSelectedAreaAndNormalFlow() throws {
    let state = AbsoluteGridAllocationState()
    for rtl in [false, true] {
        for (grid, absolute, width, height) in absoluteGridAllocationCases {
            state.rtl = rtl; state.grid = grid; state.absolute = absolute
            state.width = width; state.height = height
            let samples = AbsoluteGridAllocationSamples()
            let view = AbsoluteGridAllocationScene(state: state,
                content: AbsoluteGridAllocationProbe(samples: samples) { Color.red })
            let image = try #require(ImageRenderer(content: view).cgImage)
            #expect(image.width == Int(width) && image.height == Int(height))
            let placed = samples.value.withLock { $0 }
            let expected = CGSize(width: width * (grid ? 0.25 : 0.5), height: height * (grid ? 0.5 : 1))
            #expect(placed == expected, "grid=\(grid), absolute=\(absolute), rtl=\(rtl), container=\(width)×\(height)")
        }
    }
}

private func absoluteGridPixelRow(_ image: CGImage, y: Int) throws -> [UInt8] {
    let row = try #require(image.cropping(to: CGRect(x: 0, y: y, width: image.width, height: 1)))
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try #require(CGContext(data: nil, width: image.width, height: 1, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setBlendMode(.copy)
    context.draw(row, in: CGRect(x: 0, y: 0, width: image.width, height: 1))
    let data = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
    return withExtendedLifetime(context) { Array(UnsafeBufferPointer(start: data, count: image.width * 4)) }
}

private func absoluteGridRedIndices(_ bytes: [UInt8]) -> [Int] {
    (0..<(bytes.count / 4)).filter { x in
        let start = x * 4
        return bytes[start..<(start + 4)].elementsEqual([255, 0, 0, 255])
    }
}

@MainActor @Test func absoluteGridAndFlexRenderNativeHalfAreaAtLogicalInset() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    for grid in [true, false] {
        for rtl in [false, true] {
            let state = AbsoluteGridAllocationState()
            state.grid = grid; state.absolute = true; state.rtl = rtl
            let areaWidth = grid ? 150.0 : 300.0
            let areaHeight = grid ? 60.0 : 120.0
            let expectedWidth = areaWidth / 2
            let logicalX = (grid ? areaWidth : 0) + 10
            let reference = Color.clear.frame(width: 300, height: 120)
                .overlay(alignment: .topLeading) {
                    red.frame(width: expectedWidth, height: areaHeight)
                        .padding(.leading, logicalX).padding(.top, 20)
                }
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            let native = try renderedImage(reference)
            let actual = try renderedImage(AbsoluteGridAllocationScene(state: state, content: red))
            #expect(actual.width == 300 && actual.height == 120)
            for y in [19, 21] {
                let nativeRow = try absoluteGridPixelRow(native, y: y)
                let actualRow = try absoluteGridPixelRow(actual, y: y)
                let nativeRed = absoluteGridRedIndices(nativeRow)
                let actualRed = absoluteGridRedIndices(actualRow)
                let physicalX = rtl ? 300 - Int(logicalX + expectedWidth) : Int(logicalX)
                let expectedRed = y == 19 ? [] : Array(physicalX..<(physicalX + Int(expectedWidth)))
                let label = Comment(rawValue: "grid=\(grid), rtl=\(rtl), y=\(y), actual red=\(actualRed.first as Any)...\(actualRed.last as Any) (\(actualRed.count)), native red=\(nativeRed.first as Any)...\(nativeRed.last as Any) (\(nativeRed.count))")
                #expect(nativeRed == expectedRed, label)
                #expect(actualRow == nativeRow, label)
            }
        }
    }
}

@MainActor @Test func absoluteGridChangingPhasesPaintTheOriginalLayoutAtNativeWidth() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let state = AbsoluteGridAllocationState()
    for rtl in [false, true] {
        for (grid, absolute, width, height) in absoluteGridAllocationCases {
            state.rtl = rtl; state.grid = grid; state.absolute = absolute
            state.width = width; state.height = height
            let expectedWidth = width * (grid ? 0.25 : 0.5)
            let expectedHeight = height * (grid ? 0.5 : 1)
            let x = absolute ? (grid ? width / 2 : 0) + 10 : 0
            let y = absolute ? 20.0 : 0
            let reference = Color.clear.frame(width: width, height: height)
                .overlay(alignment: .topLeading) {
                    red.frame(width: expectedWidth, height: expectedHeight)
                        .padding(.leading, x).padding(.top, y)
                }
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            let samples = AbsoluteGridAllocationSamples()
            let native = try renderedImage(reference)
            let actual = try renderedImage(AbsoluteGridAllocationScene(state: state,
                content: AbsoluteGridAllocationProbe(samples: samples) { red }))
            #expect(actual.width == Int(width) && actual.height == Int(height))
            let physicalX = rtl ? Int(width - x - expectedWidth) : Int(x)
            let expectedRed = Array(physicalX..<(physicalX + Int(expectedWidth)))
            for row in [Int(y + 1), min(Int(height) - 1, Int(y + expectedHeight) - 1)] {
                let nativeRow = try absoluteGridPixelRow(native, y: row)
                let actualRow = try absoluteGridPixelRow(actual, y: row)
                let nativeRed = absoluteGridRedIndices(nativeRow)
                let actualRed = absoluteGridRedIndices(actualRow)
                let sampled = samples.value.withLock { $0 }
                let label = Comment(rawValue: "grid=\(grid), absolute=\(absolute), rtl=\(rtl), container=\(width)×\(height), y=\(row), original placement=\(sampled), actual red=\(actualRed.first as Any)...\(actualRed.last as Any) (\(actualRed.count)), native red=\(nativeRed.first as Any)...\(nativeRed.last as Any) (\(nativeRed.count))")
                #expect(nativeRed == expectedRed, label)
                #expect(actualRow == nativeRow, label)
            }
        }
    }
}

@MainActor @Test func gridFlowFractionsKeepBothAxesWhenAlignedToTheEndWithStretchRequested() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    for rtl in [false, true] {
        let direction: LayoutDirection = rtl ? .rightToLeft : .leftToRight
        let samples = AbsoluteGridAllocationSamples()
        let nativeSamples = AbsoluteGridAllocationSamples()
        let actual = TWGridLayout(columns: [.points(100)], rows: [.points(80)]) {
            AbsoluteGridAllocationProbe(samples: samples) { red }
                .gridItem(alignment: .bottomTrailing, stretchWidth: true, stretchHeight: true)
                .absolute(enabled: false).wFraction(0.5).hFraction(0.5)
        }.padding(.bottom, 20).environment(\.layoutDirection, direction)
        let native = Color.clear.frame(width: 100, height: 80)
            .overlay(alignment: .bottomTrailing) {
                AbsoluteGridAllocationProbe(samples: nativeSamples) { red }.frame(width: 50, height: 40)
            }
            .padding(.bottom, 20)
            .environment(\.layoutDirection, direction)
        let actualImage = try renderedImage(actual)
        let nativeImage = try renderedImage(native)
        #expect(actualImage.width == 100 && actualImage.height == 100)
        for row in [39, 40, 79, 80] {
            let reference = try absoluteGridPixelRow(nativeImage, y: row)
            let rendered = try absoluteGridPixelRow(actualImage, y: row)
            let expectedRed = row == 39 || row == 80 ? [] : rtl ? Array(0..<50) : Array(50..<100)
            #expect(absoluteGridRedIndices(reference) == expectedRed)
            #expect(rendered == reference, "rtl=\(rtl), row=\(row), actual red=\(absoluteGridRedIndices(rendered))")
        }
    }
}

extension NativeControlTests {
    @Test func absoluteGridAllocationSettlesAndRefreshesAcrossNativeOwners() async throws {
        _ = NSApplication.shared
        let state = AbsoluteGridAllocationState()
        let host = NSHostingView(rootView: AbsoluteGridAllocationScene(state: state,
            content: TextField("Input", text: Binding(get: { state.text }, set: { state.text = $0 })).textFieldStyle(.plain)))
        let baseline = NSHostingView(rootView: AnyView(TextField("Input", text: .constant("Kept")).textFieldStyle(.plain)))
        baseline.frame.size = CGSize(width: 500, height: 240)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 500, height: 240),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let field = try #require(absoluteGridAllocationField(host))
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
                             replacementRange: NSRange(location: 1, length: 2))
        let text = editor.string, marked = editor.markedRange(), selection = editor.selectedRange()
        try #require(marked.location != NSNotFound)
        for rtl in [false, true] {
            for (grid, absolute, width, height) in absoluteGridAllocationCases {
                state.rtl = rtl; state.grid = grid; state.absolute = absolute
                state.width = width; state.height = height
                let expected = CGSize(width: width * (grid ? 0.25 : 0.5), height: height * (grid ? 0.5 : 1))
                baseline.rootView = AnyView(TextField("Input", text: .constant("Kept")).textFieldStyle(.plain)
                    .frame(width: expected.width, height: expected.height))
                try await Task.sleep(for: .milliseconds(30))
                host.layoutSubtreeIfNeeded()
                #expect(absoluteGridAllocationField(host) === field)
                #expect(window.firstResponder === editor)
                #expect(editor.string == text && editor.markedRange() == marked && editor.selectedRange() == selection)
                // AppKit retains native text insets and line height inside the SwiftUI allocation.
                baseline.layoutSubtreeIfNeeded()
                let standardField = try #require(absoluteGridAllocationField(baseline))
                #expect(field.bounds.size == standardField.bounds.size)
                #expect(field.bounds.width > 0 && field.bounds.height > 0)
            }
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.text == expected)
        #expect(window.firstResponder === editor)
    }
}
#endif
