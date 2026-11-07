import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor private func intrinsicSource(_ text: String, size: CGFloat = 20) -> AttributedString {
    var source = AttributedString(text)
    source.font = .system(size: size, design: .monospaced)
    return source
}
@MainActor private func intrinsicMetrics(_ source: AttributedString, wrap: TW.TextIntrinsicWrap = .normal, hyphens: TW.TextIntrinsicHyphens = .manual) throws -> TWTextIntrinsicMetrics {
    try #require(twTextIntrinsicMetrics(twTextIntrinsicAttributedString(source, environment: EnvironmentValues()), locale: Locale(identifier: "en_US"), wrapping: wrap, hyphens: hyphens))
}
@MainActor @Test func sourceIntrinsicUsesNativeWordWidthsAndUnicodeBreaks() throws {
    for (text, word) in [("Alpha beta", "Alpha"), ("Alpha\u{00a0}beta", "Alpha\u{00a0}beta"), ("Alpha\u{200b}beta", "Alpha"), ("a\u{301}bc x", "a\u{301}bc"), ("漢字", "漢"), ("漢、字", "漢、"), ("（漢）字", "（漢）"), ("きゃく", "きゃ"), ("ภาษาไทย", "ภาษา"), ("👨‍👩‍👧‍👦", "👨‍👩‍👧‍👦")] {
        let source = intrinsicSource(text)
        let actual = try intrinsicMetrics(source)
        let reference = try intrinsicMetrics(intrinsicSource(word), wrap: .nowrap)
        #expect(abs(actual.minimum - reference.maximum) < 0.01)
        let original = String(source.characters)
        let rendered = try #require(ImageRenderer(content: Text(source).wMin(source)).cgImage)
        let nativeWord = try #require(ImageRenderer(content: Text(intrinsicSource(word))).cgImage)
        if text == "漢、字" || text == "（漢）字" {
            // Isolated terminal punctuation is compressed differently from the
            // same unit inside a paragraph. Keep its actual native context.
            let measured = SourceIntrinsicPolicyCapture(), control = SourceIntrinsicPolicyCapture()
            let measuredImage = try #require(ImageRenderer(content: Text(source)
                .textRenderer(SourceIntrinsicPolicyRenderer(capture: measured)).wMin(source)).cgImage)
            _ = try #require(ImageRenderer(content: Text(source).textRenderer(SourceIntrinsicPolicyRenderer(capture: control))
                .frame(width: CGFloat(rendered.width))).cgImage)
            #expect(measured.characters == [word.count, 1])
            #expect(control.characters == measured.characters)
            #expect(abs(measuredImage.width - rendered.width) <= 1)
            #expect(zip(measured.lines, control.lines).allSatisfy { abs($0 - $1) <= 1 })
        } else {
            #expect(abs(rendered.width - nativeWord.width) <= 1)
        }
        #expect(String(source.characters) == original)
    }
}
@MainActor @Test func sourceIntrinsicResolvesCurrentEnvironmentAndExplicitRunFonts() throws {
    let source = AttributedString("Alpha beta")
    var small = EnvironmentValues(), large = EnvironmentValues()
    small.font = .system(size: 10, design: .monospaced)
    large.font = .system(size: 30, design: .monospaced)
    func measured(_ source: AttributedString, _ environment: EnvironmentValues) throws -> CGFloat {
        try #require(twTextIntrinsicMetrics(twTextIntrinsicAttributedString(source, environment: environment), locale: Locale(identifier: "en_US"), wrapping: .normal, hyphens: .none)).minimum
    }
    #expect(abs(try measured(source, large) / measured(source, small) - 3) < 0.01)
    let explicit = intrinsicSource("Alpha beta")
    #expect(abs(try measured(explicit, large) - measured(explicit, small)) < 0.01)
}
@MainActor @Test func sourceIntrinsicMeasuresEveryRichRunRatherThanLongestCharacterTokens() throws {
    var source = intrinsicSource(Array(repeating: "aaaaaaaaaa", count: 12).joined(separator: " ") + " ", size: 5)
    source += intrinsicSource("WW", size: 100)
    let actual = try intrinsicMetrics(source)
    let reference = try intrinsicMetrics(intrinsicSource("WW", size: 100), wrap: .nowrap)
    #expect(abs(actual.minimum - reference.minimum) < 0.01)
    #expect(actual.maximum > actual.minimum)
    let rendered = try #require(ImageRenderer(content: Text(source).wMin(source)).cgImage)
    let nativeWord = try #require(ImageRenderer(content: Text(intrinsicSource("WW", size: 100))).cgImage)
    #expect(abs(rendered.width - nativeWord.width) <= 1)
}
@MainActor @Test func sourceIntrinsicNormalNoWrapAndManualHyphenAreDistinct() throws {
    let source = intrinsicSource("con\u{00ad}abc")
    let manual = try intrinsicMetrics(source)
    let none = try intrinsicMetrics(source, hyphens: .none)
    let noWrap = try intrinsicMetrics(source, wrap: .nowrap)
    let renderedHyphen = try intrinsicMetrics(intrinsicSource("con-"), wrap: .nowrap)
    #expect(abs(manual.minimum - renderedHyphen.maximum) < 0.01)
    #expect(none.minimum == noWrap.minimum)
    #expect(manual.minimum < noWrap.minimum)
}
@MainActor @Test func sourceIntrinsicNativeViewWidthUsesAttributedRunFontAndInactiveRestoresIdeal() throws {
    let source = intrinsicSource("Alpha beta")
    let minimum = try intrinsicMetrics(source).minimum
    let active = try #require(ImageRenderer(content: Text(source).wMin(source)).cgImage)
    let inactive = try #require(ImageRenderer(content: Text(source).wMin(source, false)).cgImage)
    let native = try #require(ImageRenderer(content: Text(source)).cgImage)
    #expect(abs(CGFloat(active.width) - minimum) <= 1)
    #expect(inactive.width == native.width)
    #expect(active.width < native.width)
}
#endif

#if os(macOS)
import AppKit
import Observation
@MainActor @Observable private final class SourceIntrinsicState {
    var active = true
    var text = "Alpha beta"
    var overflowWrap = TW.OverflowWrap.normal
    var width: CGFloat = 0
}
@MainActor @Test func sourceIntrinsicFeedsNativeGridAndTableAutoMinima() throws {
    let source = intrinsicSource("Alpha beta")
    let minimum = try intrinsicMetrics(source).minimum
    let gridState = SourceIntrinsicState()
    let grid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
        Text(source).onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { gridState.width = $0 }
            .textIntrinsic(source).gridItem(stretchWidth: true)
        Color.clear
    }.frame(width: 40, height: 80)
    _ = try #require(ImageRenderer(content: grid).cgImage)
    #expect(gridState.width >= minimum - 0.01)
    let tableState = SourceIntrinsicState()
    let table = TWTableLayout(columns: 2, width: 40) {
        Text(source).onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { tableState.width = $0 }
            .textIntrinsic(source).tableCell()
        Color.clear.frame(width: 1, height: 10).tableCell()
    }
    _ = try #require(ImageRenderer(content: table).cgImage)
    #expect(tableState.width >= minimum - 0.01)
}
@MainActor @Test func sourceIntrinsicGridNativeFrameIncludesNativePaddingFontAndActiveChanges() throws {
    let state = SourceIntrinsicState()
    let source = intrinsicSource("Alpha beta")
    for active in [true, false, true] {
        let grid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
            Text(source).onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.width = $0 }
                .textIntrinsic(source, active).padding(.horizontal, 7).gridItem(stretchWidth: true)
            Color.clear
        }.frame(width: 40, height: 80)
        _ = try #require(ImageRenderer(content: grid).cgImage)
        if active { #expect(state.width >= (try intrinsicMetrics(source).minimum) - 0.01) }
        else { #expect(state.width <= 40) }
    }
    let rawSource = AttributedString("Alpha beta")
    let grid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
        Text(rawSource).onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.width = $0 }
            .textIntrinsic(rawSource).font(.system(size: 30, design: .monospaced)).gridItem(stretchWidth: true)
        Color.clear
    }.frame(width: 40, height: 80)
    _ = try #require(ImageRenderer(content: grid).cgImage)
    #expect(state.width >= (try intrinsicMetrics(intrinsicSource("Alpha beta", size: 30)).minimum) - 0.01)
}
@MainActor @Test func sourceIntrinsicInactiveGridUsesTheRawNativeTextAndTrack() throws {
    struct Snapshot: Equatable {
        let textWidth: CGFloat
        let trackWidth: CGFloat
        let glyphBounds: CGRect
        let trackBounds: CGRect
        let rgba: [UInt8]
    }

    func capture<Cell: View>(_ cell: Cell, state: SourceIntrinsicState) throws -> Snapshot {
        let track = SourceIntrinsicState()
        let unchanged = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
            cell
            Color.clear
        }.frame(width: 40, height: 80).environment(\.colorScheme, .light)
        _ = try #require(ImageRenderer(content: unchanged).cgImage)
        let originalWidth = state.width
        try #require(originalWidth > 0)

        let marker = Color(.sRGB, red: 1, green: 0, blue: 1)
        let marked = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80), .points(8)]) {
            cell
            Color.clear
            marker.onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { track.width = $0 }
                .gridItem(row: 2, column: 1, stretchWidth: true)
        }.frame(width: 40, height: 88).padding(.horizontal, 100).background(.white)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: marked)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        var bitmap: CGContext?
        renderer.render { size, draw in
            let width = Int(ceil(size.width)), height = Int(ceil(size.height))
            guard let context = CGContext(data: nil, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.clear(CGRect(origin: .zero, size: size))
            draw(context)
            bitmap = context
        }
        try #require(state.width == originalWidth, "The independent track marker changed the original text width")
        let context = try #require(bitmap)
        let data = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
        let rgba = withExtendedLifetime(context) {
            Array(UnsafeBufferPointer(start: data, count: context.bytesPerRow * context.height))
        }
        var glyphBounds = CGRect.null
        var trackBounds = CGRect.null
        for y in 0..<context.height {
            for x in 0..<context.width {
                let start = y * context.bytesPerRow + x * 4
                let (r, g, b, a) = (rgba[start], rgba[start + 1], rgba[start + 2], rgba[start + 3])
                guard a == 255 else { continue }
                let pixel = CGRect(x: x, y: y, width: 1, height: 1)
                if r < 128 && g < 128 && b < 128 { glyphBounds = glyphBounds.union(pixel) }
                if r == 255 && g == 0 && b == 255 { trackBounds = trackBounds.union(pixel) }
            }
        }
        try #require(!glyphBounds.isNull && !trackBounds.isNull)
        try #require(track.width > 0)
        return Snapshot(textWidth: originalWidth, trackWidth: track.width, glyphBounds: glyphBounds,
            trackBounds: trackBounds, rgba: rgba)
    }

    func snapshot(active: Bool?, source: AttributedString, font: Font? = nil) throws -> Snapshot {
        let state = SourceIntrinsicState()
        let text = Text(source).onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.width = $0 }
        if let active {
            let intrinsic = text.textIntrinsic(source, active)
            if let font {
                return try capture(intrinsic.font(font).padding(.horizontal, 7).gridItem(stretchWidth: true), state: state)
            }
            return try capture(intrinsic.padding(.horizontal, 7).gridItem(stretchWidth: true), state: state)
        }
        if let font {
            return try capture(text.font(font).padding(.horizontal, 7).gridItem(stretchWidth: true), state: state)
        }
        return try capture(text.padding(.horizontal, 7).gridItem(stretchWidth: true), state: state)
    }

    func report(_ label: String, _ result: Snapshot) {
        print("INTRINSIC_GRID \(label): text=\(result.textWidth) track=\(result.trackWidth)"
            + " glyphs=\(result.glyphBounds) marker=\(result.trackBounds)")
    }

    let source = intrinsicSource("Alpha beta")
    let active = try snapshot(active: true, source: source)
    let inactive = try snapshot(active: false, source: source)
    let restored = try snapshot(active: true, source: source)
    let raw = try snapshot(active: nil, source: source)
    for (name, result) in [("active", active), ("inactive", inactive), ("restored", restored), ("raw", raw)] {
        report(name, result)
    }
    #expect(active.textWidth >= (try intrinsicMetrics(source).minimum) - 0.01)
    let restoredMatches = restored == active
    print("INTRINSIC_GRID restored different RGBA bytes: \(zip(restored.rgba, active.rgba).filter { $0.0 != $0.1 }.count)")
    #expect(restoredMatches)
    #expect(inactive.textWidth == raw.textWidth)
    #expect(inactive.trackWidth == raw.trackWidth)
    #expect(inactive.glyphBounds == raw.glyphBounds && inactive.trackBounds == raw.trackBounds)
    let inactiveRasterMatches = inactive.rgba == raw.rgba
    print("INTRINSIC_GRID inactive different RGBA bytes: \(zip(inactive.rgba, raw.rgba).filter { $0.0 != $0.1 }.count)")
    #expect(inactiveRasterMatches)

    let bareRawState = SourceIntrinsicState()
    let bareRaw = try capture(Text(source).gridItem(stretchWidth: true)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { bareRawState.width = $0 },
        state: bareRawState)
    let bareInactiveState = SourceIntrinsicState()
    let bareInactive = try capture(Text(source).textIntrinsic(source, false).gridItem(stretchWidth: true)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { bareInactiveState.width = $0 },
        state: bareInactiveState)
    report("bare raw", bareRaw)
    report("bare inactive", bareInactive)
    let bareMatches = bareInactive == bareRaw
    #expect(bareMatches)

    let rawSource = AttributedString("Alpha beta")
    let font = Font.system(size: 30, design: .monospaced)
    let large = try snapshot(active: true, source: rawSource, font: font)
    let largeInactive = try snapshot(active: false, source: rawSource, font: font)
    let largeRaw = try snapshot(active: nil, source: rawSource, font: font)
    report("large active", large)
    report("large inactive", largeInactive)
    report("large raw", largeRaw)
    #expect(large.textWidth >= (try intrinsicMetrics(intrinsicSource("Alpha beta", size: 30)).minimum) - 0.01)
    let largeInactiveMatches = largeInactive == largeRaw
    print("INTRINSIC_GRID large inactive different RGBA bytes: \(zip(largeInactive.rgba, largeRaw.rgba).filter { $0.0 != $0.1 }.count)")
    #expect(largeInactiveMatches)
}
@MainActor @Test func sourceIntrinsicGridNativeFramePreservesNumericMinmaxAndSubgridContributions() throws {
    let source = intrinsicSource("Alpha beta")
    let state = SourceIntrinsicState()
    let bounded = TWGridLayout(columns: [.minmax(minimum: 10, maximum: 20), .fr(1)], rows: [.points(80)]) {
        Text(source).onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.width = $0 }
                .textIntrinsic(source).gridItem(stretchWidth: true)
        Color.clear
    }.frame(width: 40, height: 80)
    _ = try #require(ImageRenderer(content: bounded).cgImage)
    #expect(state.width <= 20)
    let subgrid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
        TWGridLayout(columns: 1, rows: [.points(80)]) {
            Text(source).onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.width = $0 }
                .textIntrinsic(source).gridItem(stretchWidth: true)
        }.subgridColumns().gridItem(row: 1, column: 1, stretchWidth: true)
        Color.clear.gridItem(row: 1, column: 2)
    }.frame(width: 40, height: 80)
    _ = try #require(ImageRenderer(content: subgrid).cgImage)
    let expectedMinimum = try intrinsicMetrics(source).minimum
    #expect(state.width >= expectedMinimum - 0.01)
}
private struct SourceIntrinsicGridStretchFixture: Layout {
    let report: @MainActor @Sendable (CGFloat, Bool, Bool) -> Void
    private let grid = TWGridLayout(columns: [.points(20), .points(20)], rows: [.points(20)])
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        grid.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        grid.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
        let child = subviews[0], cell = TWSizingTraits(subviews[0]).gridCell
        let width = child.dimensions(in: ProposedViewSize(width: 20, height: 20)).width
        MainActor.assumeIsolated { report(width, cell?.stretchWidth == true, cell?.stretchContext?.axes.contains(.horizontal) == true) }
    }
}
@MainActor @Test func sourceIntrinsicGridNativeFrameKeepsAllocatedStretchBoxAroundFixedNativeContent() throws {
    let state = SourceIntrinsicState()
    let fixture = SourceIntrinsicGridStretchFixture(report: { width, declared, configured in
        state.width = width
        #expect(declared && configured)
    }) {
        Color.clear.frame(width: 80, height: 10).gridItem(stretchWidth: true)
        Color.clear
    }
    let renderer = ImageRenderer(content: fixture)
    _ = try #require(renderer.cgImage)
    _ = try #require(renderer.cgImage)
    #expect(state.width == 20)
}
@MainActor @Test func sourceIntrinsicKeepsDeclaredSizingInBothNativeModifierOrders() throws {
    let source = intrinsicSource("Alpha beta")
    for outer in [false, true] {
        let state = SourceIntrinsicState()
        let fixture = SourceIntrinsicGridStretchFixture(report: { width, declared, configured in
            state.width = width
            #expect(declared && !configured)
        }) {
            if outer {
                Text(source).textIntrinsic(source).w(20).minW(15).maxW(25).gridItem(stretchWidth: true)
            } else {
                Text(source).w(20).minW(15).maxW(25).textIntrinsic(source).gridItem(stretchWidth: true)
            }
            Color.clear
        }
        _ = try #require(ImageRenderer(content: fixture).cgImage)
        #expect(state.width == 80)
        let table = TWTableLayout(columns: 2, mode: .fixed, width: 120) {
            if outer { Text(source).textIntrinsic(source).w(20).tableCell(row: 1, column: 1) }
            else { Text(source).w(20).textIntrinsic(source).tableCell(row: 1, column: 1) }
            Color(.sRGB, red: 0, green: 1, blue: 0).frame(height: 10).tableCell(row: 1, column: 2)
        }
        let image = try #require(ImageRenderer(content: table).cgImage)
        #expect(image.width == 120)
        let rightCellPixel = try pixel(image: image, x: 81, y: 5)
        #expect(rightCellPixel == [0, 255, 0, 255])
    }
}
@MainActor @Test func sourceIntrinsicGridNativeFramePreservesNativeSpacingAndExplicitBaselines() throws {
    let native = HStack(alignment: .firstTextBaseline) {
        Text("Tall").font(.system(size: 30))
        Text("small").font(.system(size: 10)).alignmentGuide(.firstTextBaseline) { $0[.firstTextBaseline] + 3 }
    }
    let wrapped = HStack(alignment: .firstTextBaseline) {
        Text("Tall").font(.system(size: 30))
        Text("small").font(.system(size: 10)).alignmentGuide(.firstTextBaseline) { $0[.firstTextBaseline] + 3 }.gridItem()
    }
    let reference = try #require(ImageRenderer(content: native).cgImage)
    let actual = try #require(ImageRenderer(content: wrapped).cgImage)
    #expect(actual.width == reference.width && actual.height == reference.height)
    #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
}
private struct SourceIntrinsicInputScene: View {
    @Bindable var state: SourceIntrinsicState
    var body: some View {
        TWGridLayout(columns: [.auto], rows: [.points(40)]) {
            TextField("Input", text: $state.text).textFieldStyle(.plain)
                .textIntrinsic(intrinsicSource(state.text), overflowWrap: state.overflowWrap, state.active)
                .font(.system(size: 20, design: .monospaced)).gridItem(stretchWidth: true)
        }.frame(width: 180, height: 40)
    }
}
@MainActor private func sourceIntrinsicField(_ view: NSView) -> NSTextField? {
    if let field = view as? NSTextField, field.isEditable { return field }
    return view.subviews.lazy.compactMap(sourceIntrinsicField).first
}
extension NativeControlTests {
    @Test func sourceIntrinsicKeepsNativeInputIdentitySelectionAndMarkedTextAcrossPolicyChanges() async throws {
        _ = NSApplication.shared
        let state = SourceIntrinsicState()
        let host = NSHostingView(rootView: SourceIntrinsicInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 180, height: 40), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        let field = try #require(sourceIntrinsicField(host))
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        let role = field.accessibilityRole()
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: 1, length: 2))
        let marked = editor.markedRange(), selection = editor.selectedRange(), original = editor.string
        try #require(editor.hasMarkedText())
        for policy in [TW.OverflowWrap.normal, .breakWord, .anywhere] {
            for active in [false, true, false] {
                state.overflowWrap = policy
                state.active = active; host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(60))
                #expect(sourceIntrinsicField(host) === field)
                #expect(field.currentEditor() === editor && window.firstResponder === editor)
                #expect(editor.hasMarkedText() && editor.markedRange() == marked)
                #expect(editor.selectedRange() == selection && editor.string == original)
                #expect(field.accessibilityRole() == role && field.isEditable && field.isSelectable)
            }
        }
        editor.unmarkText(); editor.insertText("!", replacementRange: editor.selectedRange())
        try #require(window.makeFirstResponder(nil))
        #expect(state.text == field.stringValue && state.text.contains("!"))
    }
}
#endif

#if os(macOS)
@MainActor private func sourceIntrinsicImageBytes<V: View>(_ view: V) throws -> (Int, Int, Data) {
    let image = try #require(ImageRenderer(content: view).cgImage)
    return (image.width, image.height, try #require(image.dataProvider?.data as Data?))
}

func sourceIntrinsicPaintBounds(_ image: CGImage) throws -> String {
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let canvas = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    canvas.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let normalized = try #require(canvas.makeImage())
    let pixels = try #require(normalized.dataProvider?.data) as Data
    var red = CGRect.null, blue = CGRect.null, ink = CGRect.null
    for y in 0..<image.height {
        for x in 0..<image.width {
            let index = y * normalized.bytesPerRow + x * 4
            guard pixels[index + 3] > 0 else { continue }
            let pixel = CGRect(x: x, y: y, width: 1, height: 1)
            if Int(pixels[index]) - Int(pixels[index + 2]) > 64 { red = red.union(pixel) }
            else if Int(pixels[index + 2]) - Int(pixels[index]) > 64 { blue = blue.union(pixel) }
            else { ink = ink.union(pixel) }
        }
    }
    return "red=\(red), blue=\(blue), text=\(ink)"
}

@MainActor @Test func sourceIntrinsicDisplayRemovesItsCellAndGapInBothModifierOrdersAndRestoresOrderSizing() throws {
    let source = intrinsicSource("Kept", size: 10)
    let absent = TWGridLayout(columns: [.points(20), .points(20)], gap: 2) {
        Color.red.frame(width: 20, height: 20)
        Color.blue.frame(width: 20, height: 20)
    }
    let present = TWGridLayout(columns: [.points(20), .points(20)], gap: 2) {
        Color.red.frame(width: 20, height: 20)
        Text(source).textIntrinsic(source).w(10).minW(5).maxW(15).order(-20).gridItem(columnSpan: 2, stretchWidth: true)
        Color.blue.frame(width: 20, height: 20)
    }
    let missingBytes = try sourceIntrinsicImageBytes(absent)
    let visibleBytes = try sourceIntrinsicImageBytes(present)
    let nativeMissing = HStack(spacing: 8) {
        Color.red.frame(width: 20, height: 20)
        Color.blue.frame(width: 20, height: 20)
    }
    let nativeVisible = VStack(alignment: .leading, spacing: 8) {
        Text(source).frame(width: 40)
        nativeMissing
    }
    let nativeHiddenImage = try renderedImage(nativeMissing)
    let nativeVisibleImage = try renderedImage(nativeVisible)
    #expect(nativeHiddenImage.width == 48 && nativeHiddenImage.height == 20)
    #expect(nativeVisibleImage.width == 48 && nativeVisibleImage.height == 41)
    for (control, reference) in [(try renderedImage(absent), nativeHiddenImage), (try renderedImage(present), nativeVisibleImage)] {
        #expect(try #require(control.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data,
                "Unstyled Grid control must match independently laid out native siblings")
    }
    for reverse in [false, true] {
        for hidden in [true, false, true] {
            let sample = TWGridLayout(columns: [.points(20), .points(20)], gap: 2) {
                Color.red.frame(width: 20, height: 20)
                if reverse {
                    Text(source).displayNone(hidden).textIntrinsic(source).w(10).minW(5).maxW(15).order(-20)
                        .gridItem(columnSpan: 2, stretchWidth: true)
                } else {
                    Text(source).textIntrinsic(source).displayNone(hidden).w(10).minW(5).maxW(15).order(-20)
                        .gridItem(columnSpan: 2, stretchWidth: true)
                }
                Color.blue.frame(width: 20, height: 20)
            }
            let actual = try sourceIntrinsicImageBytes(sample)
            let label = Comment(rawValue: "display before source=\(reverse), hidden=\(hidden)")
            #expect(actual == (hidden ? missingBytes : visibleBytes), label)
            let painted = try renderedImage(sample)
            let reference = hidden ? nativeHiddenImage : nativeVisibleImage
            print("SOURCE_DISPLAY_PAINT", label.rawValue, try sourceIntrinsicPaintBounds(painted),
                  "native", try sourceIntrinsicPaintBounds(reference))
            #expect(try #require(painted.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data, label)
            #expect(String(source.characters) == "Kept")
        }
    }
}
#endif

#if os(macOS)
private struct SourceIntrinsicReuseScene<First: View, Second: View>: View {
    let first: First
    let second: Second
    let size: CGFloat
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            TWGridLayout(columns: [.auto, .points(10)], rows: [.points(80)], gap: 2) {
                first
                Color.red.frame(width: 10, height: 10)
            }.font(.system(size: size, design: .monospaced)).frame(width: size * 2, height: 80)
            TWGridLayout(columns: [.auto, .points(10)], rows: [.points(80)], gap: 2) {
                second
                Color.blue.frame(width: 10, height: 10)
            }.font(.system(size: size * 3, design: .monospaced)).frame(width: size * 6, height: 80)
        }.coordinateSpace(name: "source-intrinsic-reuse")
    }
}
@MainActor private final class SourceIntrinsicReuseMeasurements {
    var widths: [CGFloat: CGFloat] = [:]
}
@MainActor private func sourceIntrinsicNativeWordMinimum(_ size: CGFloat) throws -> CGFloat {
    let state = SourceIntrinsicState()
    _ = try #require(ImageRenderer(content: Text("Alpha").font(.system(size: size, design: .monospaced))
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.width = $0 }).cgImage)
    return state.width
}
@MainActor @Test func sourceIntrinsicReusedViewHasIndependentNativeFontMeasurementsAtBothLocations() throws {
    let source = AttributedString("Alpha beta")
    let measurements = SourceIntrinsicReuseMeasurements()
    let reused = Text(source).onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("source-intrinsic-reuse")) }) {
        measurements.widths[$0.minY.rounded()] = $0.width
    }.textIntrinsic(source).gridItem(stretchWidth: true)
    let independentFirst = Text(source).textIntrinsic(source).gridItem(stretchWidth: true)
    let independentSecond = Text(source).textIntrinsic(source).gridItem(stretchWidth: true)
    let renderer = ImageRenderer(content: SourceIntrinsicReuseScene(first: reused, second: reused, size: 10))
    let independent = ImageRenderer(content: SourceIntrinsicReuseScene(first: independentFirst, second: independentSecond, size: 10))
    for size: CGFloat in [10, 20, 10] {
        measurements.widths.removeAll()
        renderer.content = SourceIntrinsicReuseScene(first: reused, second: reused, size: size)
        independent.content = SourceIntrinsicReuseScene(first: independentFirst, second: independentSecond, size: size)
        let actual = try #require(renderer.cgImage)
        let distinct = try #require(independent.cgImage)
        #expect(actual.width == distinct.width && actual.height == distinct.height)
        #expect(try #require(actual.dataProvider?.data) as Data == #require(distinct.dataProvider?.data) as Data)
        let widths = Array(measurements.widths.values)
        try #require(widths.count >= 2)
        let nativeSmall = try sourceIntrinsicNativeWordMinimum(size)
        let nativeLarge = try sourceIntrinsicNativeWordMinimum(size * 3)
        #expect(widths.contains { abs($0 - nativeSmall) <= 1 })
        #expect(widths.contains { abs($0 - nativeLarge) <= 1 })
        #expect(String(source.characters) == "Alpha beta")
    }
}
#endif

#if os(macOS)
@MainActor private final class SourceIntrinsicPolicyCapture {
    var lines: [CGFloat] = []
    var characters: [Int] = []
}
private struct SourceIntrinsicPolicyRenderer: TextRenderer {
    let capture: SourceIntrinsicPolicyCapture
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let widths = layout.map { $0.typographicBounds.rect.width }
        let characters = layout.map { Set($0.flatMap { $0.characterIndices }).count }
        MainActor.assumeIsolated { capture.lines = widths; capture.characters = characters }
        for line in layout { context.draw(line) }
    }
}
@MainActor private func sourceIntrinsicNativeIdeal(_ source: AttributedString) throws -> CGFloat {
    let state = SourceIntrinsicState()
    _ = try #require(ImageRenderer(content: Text(source)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.width = $0 }).cgImage)
    return state.width
}
@MainActor @Test func sourceIntrinsicDefaultPoliciesMatchNativeTrailingSpaceAndForcedBreakOracles() throws {
    let wordWidth = try sourceIntrinsicNativeIdeal(intrinsicSource("con"))
    for value in ["Alpha ", "Alpha\u{00a0}", "Alpha\nbeta", "con\u{00ad}\na", "con\u{00ad} a", " Alpha"] {
        let source = intrinsicSource(value)
        let normal = try intrinsicMetrics(source)
        let nowrap = try intrinsicMetrics(source, wrap: .nowrap)
        let native = try sourceIntrinsicNativeIdeal(source)
        let capture = SourceIntrinsicPolicyCapture()
        _ = try #require(ImageRenderer(content: Text(source).textRenderer(SourceIntrinsicPolicyRenderer(capture: capture))
            .frame(width: wordWidth)).cgImage)
        print("SOURCE_POLICY_NATIVE text=\(value.debugDescription) min=\(normal.minimum) max=\(normal.maximum) nowrap=\(nowrap.minimum) native=\(native) lines=\(capture.lines)")
        #expect(abs(normal.maximum - native) <= 1)
        #expect(abs(nowrap.maximum - native) <= 1)
        if value == "con\u{00ad}\na" {
            #expect(abs(normal.minimum - wordWidth) <= 1)
            #expect(abs(try #require(capture.lines.first) - wordWidth) <= 1)
        } else if value == "con\u{00ad} a" {
            // CSS intrinsic sizing considers the optional SHY even though a
            // particular native line can instead choose the later space break.
            let hyphenated = try sourceIntrinsicNativeIdeal(intrinsicSource("con-"))
            #expect(abs(normal.minimum - hyphenated) <= 1)
        }
        #expect(String(source.characters) == value)
    }
    var short = AttributedString("i\u{00ad}l")
    short.font = .system(size: 20)
    let actual = try intrinsicMetrics(short)
    let native = try sourceIntrinsicNativeIdeal(short)
    let capture = SourceIntrinsicPolicyCapture()
    _ = try #require(ImageRenderer(content: Text(short).textRenderer(SourceIntrinsicPolicyRenderer(capture: capture))
        .frame(width: native)).cgImage)
    print("SOURCE_POLICY_NATIVE_SHORT min=\(actual.minimum) max=\(actual.maximum) native=\(native) lines=\(capture.lines)")
    var prefix = AttributedString("i-")
    prefix.font = .system(size: 20)
    let nativePrefix = try sourceIntrinsicNativeIdeal(prefix)
    #expect(abs(actual.minimum - nativePrefix) <= 1)
    #expect(actual.maximum == actual.minimum)
    #expect(abs(try intrinsicMetrics(short, wrap: .nowrap).minimum - native) <= 1)
}
#endif

#if os(macOS)
@MainActor @Test func sourceIntrinsicNativeUnicodeProposalPrecisionProbe() throws {
    for value in ["Alpha\u{200b}beta", "漢字"] {
        let source = intrinsicSource(value)
        let minimum = try intrinsicMetrics(source).minimum
        for scale: CGFloat in [1, 2, 3] {
            for width in [minimum, ceil(minimum * scale) / scale, ceil(minimum)] {
                let state = SourceIntrinsicState()
                let view = Text(source).onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.width = $0 }
                    .frame(width: width).environment(\.displayScale, scale)
                let renderer = ImageRenderer(content: view)
                renderer.scale = scale
                _ = try #require(renderer.cgImage)
                print("SOURCE_NATIVE_PRECISION text=\(value.debugDescription) scale=\(scale) proposed=\(width) actual=\(state.width)")
                #expect(state.width < (try sourceIntrinsicNativeIdeal(source)) - 1)
            }
        }
    }
}
#endif
