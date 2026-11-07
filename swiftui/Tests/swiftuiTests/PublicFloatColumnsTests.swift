#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor private final class FloatColumnsState: ObservableObject {
    @Published var field = "Original floating input"
    @Published var height: CGFloat = 54
    @Published var direction = LayoutDirection.leftToRight
    @Published var clear = true
    var frames: [Int: CGRect] = [:]
    let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
    let text = "aa bb cc dd ee ff gg hh ii jj"
    let link = URL(string: "https://example.com/float-columns-source")!
}

private struct FloatColumnsHalfWidthChild: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: (proposal.width ?? 0) / 2, height: 54)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
            proposal: ProposedViewSize(bounds.size))
    }
}

private struct FloatColumnsScene: View {
    @ObservedObject var state: FloatColumnsState
    var body: some View {
        let source = NSAttributedString(string: state.text, attributes: [.font: state.font, .link: state.link])
        TW.float(source, count: 2, columnGap: 10, fill: .auto) {
            FloatColumnsHalfWidthChild {
                TextField("Original floating input", text: $state.field).textFieldStyle(.plain)
            }
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("public-float-columns")) }) { state.frames[0] = $0 }
            .floatStart()
            Color.blue.frame(width: 60, height: 36)
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("public-float-columns")) }) { state.frames[1] = $0 }
                .floatEnd().clearBoth(state.clear)
        }
        .coordinateSpace(name: "public-float-columns")
        .environment(\.layoutDirection, state.direction)
        .frame(width: 250, height: state.height)
    }
}

@MainActor private func publicFloatDescendants(_ root: NSView) -> [NSView] {
    [root] + root.subviews.flatMap(publicFloatDescendants)
}

@MainActor @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
func floatColumnChildrenClearAndKeepOriginalSourceOrder(direction: LayoutDirection) {
    let children: [TWFloatColumnChild] = [
        .init(size: CGSize(width: 60, height: 36), side: .start, clear: .none),
        .init(size: CGSize(width: 60, height: 24), side: .end, clear: .both),
        .init(size: CGSize(width: 32, height: 10), side: .none, clear: .end),
    ]
    let result = twFloatColumnChildren(children, width: 120, height: 54, direction: direction)
    let rtl = direction == .rightToLeft
    #expect(result.placements == [
        .init(column: 0, frame: CGRect(x: rtl ? 60 : 0, y: 0, width: 60, height: 36)),
        .init(column: 1, frame: CGRect(x: rtl ? 0 : 60, y: 0, width: 60, height: 24)),
        .init(column: 1, frame: CGRect(x: rtl ? 88 : 0, y: 24, width: 32, height: 10)),
    ])
    #expect(result.exclusions[0] == [CGRect(x: 0, y: 0, width: 120, height: 54)])
    #expect(result.exclusions[1]?.contains(CGRect(x: 0, y: 0, width: 120, height: 34)) == true)
    #expect(result.exclusions[1]?.contains(CGRect(x: rtl ? 0 : 60, y: 0, width: 60, height: 24)) == true)
}

@MainActor @Test func floatColumnBalanceIncludesTheAtomicChildAndNativeText() {
    let source = NSAttributedString(string: "aa bb cc dd ee ff gg hh ii jj",
        attributes: [.font: NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)])
    let children: [TWFloatColumnChild] = [.init(size: CGSize(width: 60, height: 45), side: .left, clear: .none)]
    let auto = twNativeParagraphPlan(source, proposal: .init(width: 250, height: nil),
        count: 2, preferredWidth: nil, gap: 10, fill: .auto, floatChildren: children)
    let balanced = twNativeParagraphPlan(source, proposal: .init(width: 250, height: nil),
        count: 2, preferredWidth: nil, gap: 10, fill: .balance, floatChildren: children)
    #expect(auto.columnCount == 1 && balanced.columnCount == 2)
    #expect(balanced.size.height >= 45 && balanced.size.height < auto.size.height)
    #expect(balanced.floatPlacements == [.init(column: 0, frame: CGRect(x: 0, y: 0, width: 60, height: 45))])
    #expect(balanced.floatColumnExclusions?[0] == [CGRect(x: 0, y: 0, width: 60, height: 45)])
    #expect(balanced.usedRects.allSatisfy { !$0.isEmpty })
}

extension NativeControlTests {
    @Test func publicFloatColumnsKeepOriginalParagraphAndMarkedInputAcrossPlacement() async throws {
        _ = NSApplication.shared
        let state = FloatColumnsState()
        let host = NSHostingView(rootView: FloatColumnsScene(state: state))
        host.sizingOptions = []
        host.frame = CGRect(x: 0, y: 0, width: 250, height: 108)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        func settle() async throws {
            for _ in 0..<4 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
        }
        try await settle()
        let native = try #require(publicFloatDescendants(host).compactMap { $0 as? TWNativeParagraphColumnsView }.first)
        let body = try #require(native.textViews.first)
        let field = try #require(publicFloatDescendants(host).compactMap { $0 as? NSTextField }.first)
        let manager = native.manager, storage = native.storage
        let firstPlan = try #require(native.committedPlan)
        #expect(firstPlan.columnWidth == 120 && firstPlan.size.height == 54)
        #expect(firstPlan.floatPlacements.map(\.column) == [0, 1])
        #expect(firstPlan.floatPlacements.first?.frame.width == 60)
        #expect(state.frames[0]?.minX == 0 && state.frames[0]?.width == 60 && state.frames[1]?.minX == 190)
        try #require(manager.textContainers.count >= 2)
        #expect(manager.glyphRange(for: manager.textContainers[0]).length == 0)
        #expect(manager.textContainers[1].exclusionPaths.contains { $0.bounds == CGRect(x: 60, y: 0, width: 60, height: 36) })
        #expect(body.accessibilityRole() == .textArea && body.accessibilityValue() == state.text)
        try #require(window.makeFirstResponder(body))
        body.setSelectedRange(NSRange(location: 2, length: 9))
        let selection = body.selectedRange()
        state.height = 108
        try await settle()
        #expect(native.committedPlan?.floatPlacements.map(\.column) == [0, 0])
        #expect(native.manager === manager && native.storage === storage && native.textViews.first === body)
        #expect(window.firstResponder === body && body.selectedRange() == selection)
        #expect(storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == state.font)
        #expect(storage.attribute(.link, at: 0, effectiveRange: nil) as? URL == state.link)
        try #require(window.makeFirstResponder(field))
        let input = try #require(field.currentEditor() as? NSTextView)
        input.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
        let marked = input.markedRange(), inputSelection = input.selectedRange(), text = input.string
        state.direction = .rightToLeft; state.clear = false; state.height = 54
        try await settle()
        #expect(publicFloatDescendants(host).contains { $0 === field })
        #expect(field.currentEditor() === input && window.firstResponder === input)
        #expect(input.hasMarkedText() && input.markedRange() == marked && input.selectedRange() == inputSelection && input.string == text)
        #expect(state.frames[0]?.minX == 190 && state.frames[1]?.minX == 130)
        #expect(native.manager === manager && native.storage === storage && native.textViews.first === body)
        #expect(storage.string == state.text)
        var end = 0
        for box in manager.textContainers {
            let glyphs = manager.glyphRange(for: box)
            guard glyphs.length > 0 else { continue }
            let range = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            #expect(range.location == end); end = NSMaxRange(range)
        }
        #expect(end == storage.length)
    }
}
#endif
