import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

private struct GridTextOwner: TextAttribute { let id: Int }
private final class GridTextCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var widths: [Int: [CGFloat]] = [:]
    private var sizeCount = 0
    private var appearances = 0
    private var changes = 0
    func lines(_ value: [CGFloat], owner: Int) { lock.lock(); defer { lock.unlock() }; widths[owner] = value }
    func measured() { lock.lock(); defer { lock.unlock() }; sizeCount += 1 }
    func appeared() { lock.lock(); defer { lock.unlock() }; appearances += 1 }
    func changed() { lock.lock(); defer { lock.unlock() }; changes += 1 }
    func snapshot() -> ([Int: [CGFloat]], Int, Int, Int) {
        lock.lock(); defer { lock.unlock() }; return (widths, sizeCount, appearances, changes)
    }
}
private struct GridTextRenderer: TextRenderer {
    let capture: GridTextCapture
    var nativeFloor = false
    var fixedNativeWidth: CGFloat?
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        capture.measured()
        if let fixedNativeWidth { return CGSize(width: fixedNativeWidth, height: 80) }
        let size = text.sizeThatFits(proposal)
        guard nativeFloor else { return size }
        return CGSize(width: proposal.width == 0 ? 200 : (proposal.width == nil ? max(200, size.width) : size.width), height: size.height)
    }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let owner = layout.lazy.flatMap { $0 }.compactMap { $0[GridTextOwner.self]?.id }.first ?? 0
        capture.lines(layout.map { $0.typographicBounds.rect.width }, owner: owner)
        for line in layout { context.draw(line) }
    }
}
@MainActor private func gridNativeWord(_ value: String, size: CGFloat) throws -> CGFloat {
    let capture = GridTextCapture()
    _ = try #require(ImageRenderer(content: Text(value).font(.system(size: size, design: .monospaced))
        .textRenderer(GridTextRenderer(capture: capture))).cgImage)
    return try #require(capture.snapshot().0[0]?.first)
}
@MainActor @Test func directGridTextHasANativeWordMinimumOnTheFirstFrame() throws {
    let font = Font.system(size: 20, design: .monospaced)
    let native = Text("Alpha beta").font(font)
    let word = try #require(ImageRenderer(content: Text("Alpha").font(font)).cgImage)
    let expected = try #require(ImageRenderer(content: native
        .frame(width: CGFloat(word.width), height: 80, alignment: .topLeading)
        .frame(width: 40, height: 80, alignment: .topLeading)).cgImage)
    let originalSmall = try #require(ImageRenderer(content: native
        .frame(width: 40, height: 80, alignment: .topLeading)).cgImage)
    let raw = try #require(ImageRenderer(content: TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
        native
    }.frame(width: 40, height: 80)).cgImage)
    let item = try #require(ImageRenderer(content: TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
        native.gridItem(stretchWidth: true)
        Color.clear
    }.frame(width: 40, height: 80)).cgImage)
    let expectedBytes = try #require(expected.dataProvider?.data) as Data
    #expect(expectedBytes.contains { $0 != 0 })
    let originalBytes = try #require(originalSmall.dataProvider?.data) as Data
    let rawBytes = try #require(raw.dataProvider?.data) as Data
    let itemBytes = try #require(item.dataProvider?.data) as Data
    #expect(originalBytes != expectedBytes)
    #expect(rawBytes == expectedBytes)
    #expect(itemBytes == expectedBytes)
}

@MainActor @Test func immutableTextSourceRefreshesItsNativeEnvironmentAndRejectsScaling() throws {
    let reader = TWImmutableTextSource()
    let number = Text(1234.5, format: FloatingPointFormatStyle<Double>.number.precision(.fractionLength(2)))
    for (locale, expected) in [("en_US", "1,234.50"), ("de_DE", "1.234,50"), ("en_US", "1,234.50")] {
        var environment = EnvironmentValues()
        environment.font = .system(size: 20, design: .monospaced)
        environment.locale = Locale(identifier: locale)
        let source = try #require(reader.attributedString(for: number, environment: environment))
        #expect(source.string == expected)
    }
    var environment = EnvironmentValues()
    environment.font = .system(size: 20, design: .monospaced)
    let space = try #require(reader.attributedString(for: Text("A B"), environment: environment))
    let nbsp = try #require(reader.attributedString(for: Text("A\u{00a0}B"), environment: environment))
    let a = try #require(twTextIntrinsicMetrics(space, locale: environment.locale, wrapping: .normal, hyphens: .manual))
    let b = try #require(twTextIntrinsicMetrics(nbsp, locale: environment.locale, wrapping: .normal, hyphens: .manual))
    #expect(a.minimum < b.minimum && a.maximum == b.maximum)
    environment.minimumScaleFactor = 0.4
    #expect(reader.attributedString(for: Text("A B"), environment: environment) == nil)
    environment.minimumScaleFactor = 1
    #expect(try #require(reader.attributedString(for: Text("restored"), environment: environment)).string == "restored")
}

private struct GridTextReaderBoundary: View {
    let capture: GridTextCapture
    let result: GridTextCapture
    @Environment(\.self) private var environment
    private let reader = TWImmutableTextSource()
    var body: some View {
        let before = capture.snapshot().1
        let source = reader.attributedString(for: Text("Alpha beta"), environment: environment)
        let after = capture.snapshot().1
        result.lines([CGFloat(after - before), source == nil ? 0 : 1], owner: 0)
        return Text("Alpha beta")
    }
}
@MainActor @Test func directTextMeasurementDoesNotCloneAncestorRendererCallbacks() throws {
    let callbacks = GridTextCapture(), result = GridTextCapture()
    _ = try #require(ImageRenderer(content: GridTextReaderBoundary(capture: callbacks, result: result)
        .font(.system(size: 20, design: .monospaced))
        .textRenderer(GridTextRenderer(capture: callbacks, nativeFloor: true))).cgImage)
    #expect(result.snapshot().0[0] == [0, 1])
    #expect(callbacks.snapshot().1 > 0)
}

private struct GridTextOwnersScene: View {
    let value: String
    let size: CGFloat
    let capture: GridTextCapture
    var body: some View {
        TWGridLayout(columns: [.auto, .auto, .fr(1)], rows: [.points(80)]) {
            Text(value).gridItem(stretchWidth: true)
                .background { GeometryReader { proxy in Color.clear
                    .onAppear { capture.lines([proxy.size.width], owner: 1) }
                    .onChange(of: proxy.size) { _, size in capture.lines([size.width], owner: 1) }
                } }
            Text("WW i").font(.system(size: 12, design: .monospaced))
                .gridItem(stretchWidth: true)
                .background { GeometryReader { proxy in Color.clear
                    .onAppear { capture.lines([proxy.size.width], owner: 2) }
                    .onChange(of: proxy.size) { _, size in capture.lines([size.width], owner: 2) }
                } }
            Color.clear
        }.font(.system(size: size, design: .monospaced))
            .onAppear { capture.appeared() }
            .onChange(of: value) { _, _ in capture.changed() }
    }
}
@MainActor @Test func directTextOwnersKeepTheirFontsSourcesAndOriginalCallbacksSeparate() throws {
    let capture = GridTextCapture()
    let host = NSHostingView(rootView: GridTextOwnersScene(value: "Alpha beta", size: 20, capture: capture))
    host.frame = CGRect(x: 0, y: 0, width: 40, height: 80)
    for (value, word, size) in [("Alpha beta", "Alpha", CGFloat(20)), ("Extraordinary beta", "Extraordinary", 30), ("Alpha beta", "Alpha", 20)] {
        host.rootView = GridTextOwnersScene(value: value, size: size, capture: capture)
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        let nativeWord = try #require(ImageRenderer(content: Text(word)
            .font(.system(size: size, design: .monospaced))).cgImage)
        let secondWord = try #require(ImageRenderer(content: Text("WW")
            .font(.system(size: 12, design: .monospaced))).cgImage)
        #expect(capture.snapshot().0[1]?.first == CGFloat(nativeWord.width))
        #expect(capture.snapshot().0[2]?.first == CGFloat(secondWord.width))
    }
    #expect(host.window == nil)
    #expect(capture.snapshot().2 == 1 && capture.snapshot().3 == 2)
}
private struct ReusedGridTextContextProbe: Layout {
    let capture: GridTextCapture
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let first = subviews[0][TWGridCellKey.self]?.stretchContext
        let second = subviews[1][TWGridCellKey.self]?.stretchContext
        capture.lines([first != nil && second != nil ? 1 : 0, first === second ? 1 : 0], owner: -1)
        for index in subviews.indices {
            capture.lines([subviews[index].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width], owner: index)
        }
        let firstMounted = TWSizingTraits(subviews[0]).gridCell?.stretchContext
        let secondMounted = TWSizingTraits(subviews[1]).gridCell?.stretchContext
        capture.lines([firstMounted != nil && secondMounted != nil ? 1 : 0, firstMounted === secondMounted ? 1 : 0], owner:-2)
        return CGSize(width: 200, height: 80)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for index in subviews.indices {
            subviews[index].place(at: CGPoint(x: bounds.minX + CGFloat(index) * 100, y: bounds.minY),
                                  anchor: .topLeading, proposal: ProposedViewSize(width: 100, height: 80))
        }
    }
}

@MainActor @Test func reusedCompletedGridTextOwnsItsNativeLocationAndFont() throws {
    let capture = GridTextCapture()
    let completed = Text("Alpha beta").gridItem(stretchWidth: true)
    _ = try #require(ImageRenderer(content: ReusedGridTextContextProbe(capture: capture) {
        completed.font(.system(size: 10, design: .monospaced))
        completed.font(.system(size: 30, design: .monospaced))
    }).cgImage)
    #expect(capture.snapshot().0[-1] == [1, 0])
    #expect(capture.snapshot().0[-2] == [1, 0])
    #expect(capture.snapshot().0[0] == [0])
    #expect(capture.snapshot().0[1] == [0])
    let grid = TWGridLayout(columns: [.auto, .auto, .fr(1)], rows: [.points(80)]) {
        completed.font(.system(size: 10, design: .monospaced))
            .background { GeometryReader { proxy in Color.clear.onAppear { capture.lines([proxy.size.width], owner: 0) } } }
        completed.font(.system(size: 30, design: .monospaced))
            .background { GeometryReader { proxy in Color.clear.onAppear { capture.lines([proxy.size.width], owner: 1) } } }
        Color.clear
    }.frame(width: 40, height: 80)
    let host = NSHostingView(rootView: grid)
    host.frame = CGRect(x: 0, y: 0, width: 40, height: 80)
    host.layoutSubtreeIfNeeded()
    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: bitmap)
    RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    let firstWord = try #require(ImageRenderer(content: Text("Alpha").font(.system(size: 10, design: .monospaced))).cgImage)
    let secondWord = try #require(ImageRenderer(content: Text("Alpha").font(.system(size: 30, design: .monospaced))).cgImage)
    #expect(capture.snapshot().0[0] == [CGFloat(firstWord.width)])
    #expect(capture.snapshot().0[1] == [CGFloat(secondWord.width)])
}
@MainActor @Test func immutableTextSourceReleasesItsOwnedNativeHost() throws {
    weak var released: TWImmutableTextSource?
    try autoreleasepool {
        let source = TWImmutableTextSource()
        released = source
        var environment = EnvironmentValues()
        environment.font = .system(size: 20, design: .monospaced)
        let resolved = try #require(source.attributedString(for: Text("Alpha beta"), environment: environment))
        #expect(resolved.string == "Alpha beta")
    }
    #expect(released == nil)
}
private struct DirectGridZeroProbe: Layout {
    let capture: GridTextCapture
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews[0].sizeThatFits(ProposedViewSize(width: 0, height: nil))
        capture.lines([size.width], owner: -1)
        return size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}

@MainActor @Test func automaticGridTextPreservesTheOriginalNativeRendererFloor() throws {
    let capture = GridTextCapture()
    _ = try #require(ImageRenderer(content: DirectGridZeroProbe(capture: capture) {
        Text("Alpha beta").font(.system(size: 20, design: .monospaced)).gridItem(stretchWidth: true)
    }.textRenderer(GridTextRenderer(capture: capture, nativeFloor: true))).cgImage)
    #expect(capture.snapshot().0[-1] == [200])
}

@MainActor @Test func automaticGridTextScalingFallsBackToTheOriginalNativePixels() throws {
    let native = Text("Alpha beta").font(.system(size: 20, design: .monospaced))
    let automatic = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) { native }
        .frame(width: 40, height: 80).lineLimit(1).minimumScaleFactor(0.4)
    let original = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) { AnyView(native) }
        .frame(width: 40, height: 80).lineLimit(1).minimumScaleFactor(0.4)
    let measured = try #require(ImageRenderer(content: automatic).cgImage)
    let reference = try #require(ImageRenderer(content: original).cgImage)
    #expect(measured.width == reference.width && measured.height == reference.height)
    let measuredBytes = try #require(measured.dataProvider?.data) as Data
    let referenceBytes = try #require(reference.dataProvider?.data) as Data
    #expect(measuredBytes == referenceBytes)
    #expect(measuredBytes.contains { $0 != 0 })
}
@MainActor @Test func automaticGridTextRespectsNativeRendererIntrinsicDomainForLongWords() throws {
    for value in ["Alpha beta", String(repeating: "W", count: 40)] {
        let original = GridTextCapture(), automatic = GridTextCapture()
        let native = Text(value).font(.system(size: 20, design: .monospaced))
        _ = try #require(ImageRenderer(content: DirectGridZeroProbe(capture: original) {
            AnyView(native).gridItem()
        }.textRenderer(GridTextRenderer(capture: original, fixedNativeWidth: 200))).cgImage)
        _ = try #require(ImageRenderer(content: DirectGridZeroProbe(capture: automatic) {
            native.gridItem()
        }.textRenderer(GridTextRenderer(capture: automatic, fixedNativeWidth: 200))).cgImage)
        #expect(original.snapshot().0[-1] == [200])
        #expect(automatic.snapshot().0[-1] == original.snapshot().0[-1])
    }
}
#endif
