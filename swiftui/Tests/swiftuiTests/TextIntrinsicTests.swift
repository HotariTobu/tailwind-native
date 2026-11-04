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
    for (text, word) in [("Alpha beta", "Alpha"), ("Alpha\u{00a0}beta", "Alpha\u{00a0}beta"), ("Alpha\u{200b}beta", "Alpha"), ("a\u{301}bc def", "a\u{301}bc")] {
        let source = intrinsicSource(text)
        let actual = try intrinsicMetrics(source)
        let reference = try intrinsicMetrics(intrinsicSource(word), wrap: .nowrap)
        #expect(abs(actual.minimum - reference.maximum) < 0.01)
        let original = String(source.characters)
        _ = try #require(ImageRenderer(content: Text(source).wMin(source)).cgImage)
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
                .textIntrinsic(intrinsicSource(state.text), state.active)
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
        for active in [false, true, false] {
            state.active = active; host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(60))
            #expect(sourceIntrinsicField(host) === field)
            #expect(field.currentEditor() === editor && window.firstResponder === editor)
            #expect(editor.hasMarkedText() && editor.markedRange() == marked)
            #expect(editor.selectedRange() == selection && editor.string == original)
            #expect(field.accessibilityRole() == role && field.isEditable && field.isSelectable)
        }
        editor.unmarkText(); editor.insertText("!", replacementRange: editor.selectedRange())
        try #require(window.makeFirstResponder(nil))
        #expect(state.text == field.stringValue && state.text.contains("!"))
    }
}
#endif
