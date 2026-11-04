import SwiftUI
import Testing
@testable import swiftui

@Test func proximitySnapKeepsDistantRestingPositionsAndAcceptsNearbyTargets() throws {
    let frames = (0..<20).map { CGRect(x: 0, y: $0 * 80, width: 120, height: 80) }
    for offset in [CGFloat(10), 40] {
        let natural = 240 + offset
        let snapped = try #require(twMeasuredSnapOffset(frames: frames, horizontal: false,
            proposed: natural, viewport: 100, alignment: .start, before: 0, after: 0))
        let result = twProximitySnapOffset(proposed: natural, candidate: snapped, viewport: 100)
        #expect(result == (offset == 10 ? 240 : natural))
    }
    #expect(twProximitySnapOffset(proposed: 40, candidate: 80, viewport: 100) == 40)
    #expect(twProximitySnapOffset(proposed: 30, candidate: 0, viewport: 100) == 0)
}

@Test func scrollPaddingResolvesTheSpacingScaleAndEdgePrecedence() {
    let padding = TW.scrollPadding(1, x: 2, y: 3, top: 4, end: 5)
    #expect(padding == EdgeInsets(top: 16, leading: 8, bottom: 12, trailing: 20))
    #expect(TW.scrollPadding(0.5) == EdgeInsets(top: 2, leading: 2, bottom: 2, trailing: 2))
}

@Test func scrollMarginsExpandOnlyTheSnapAreaAndUseSignedLogicalSpacing() throws {
    let frame = CGRect(x: 100, y: 200, width: 80, height: 40)
    let margin = TW.scrollMargin(1, x: 2, y: 3, top: -1, end: 5)
    #expect(margin == EdgeInsets(top: -4, leading: 8, bottom: 12, trailing: 20))
    let ltr = twSnapArea(frame, margin: margin, rtl: false)
    let rtl = twSnapArea(frame, margin: margin, rtl: true)
    #expect(ltr == CGRect(x: 92, y: 204, width: 108, height: 48))
    #expect(rtl == CGRect(x: 80, y: 204, width: 108, height: 48))
    #expect(twSnapArea(frame, margin: EdgeInsets(), rtl: false) == frame)
    for (alignment, expected) in zip(TW.SnapAlign.allCases, [CGFloat(92), 86, 80]) {
        #expect(try #require(twMeasuredSnapOffset(frames: [ltr], horizontal: true,
            proposed: expected, viewport: 120, alignment: alignment, before: 0, after: 0)) == expected)
    }
}

@Test func measuredSnapUsesEachItemsOwnSizeAndPadding() throws {
    let frames = [CGRect(x: 0, y: 0, width: 100, height: 40), CGRect(x: 0, y: 40, width: 100, height: 80),
                  CGRect(x: 0, y: 120, width: 100, height: 60), CGRect(x: 0, y: 180, width: 100, height: 100)]
    for alignment in TW.SnapAlign.allCases {
        let offset = twMeasuredSnapOffset(frames: frames, horizontal: false, proposed: 100, viewport: 100,
            alignment: alignment, before: 12, after: 24)
        let fraction: CGFloat = switch alignment { case .start: 0; case .center: 0.5; case .end: 1 }
        let port = 12 + 64 * fraction
        let resolved = try #require(offset)
        #expect(frames.contains { abs($0.minY + $0.height * fraction - (resolved + port)) < 0.001 })
    }
}

@Test func measuredSnapUsesLogicalHorizontalContentCoordinates() throws {
    let frames = (0..<30).map { CGRect(x: $0 * 40, y: 0, width: 40, height: 100) }
    let expected: [CGFloat] = [148, 136, 124]
    for (alignment, value) in zip(TW.SnapAlign.allCases, expected) {
        let offset = twMeasuredSnapOffset(frames: frames, horizontal: true, proposed: 133, viewport: 100,
            alignment: alignment, before: 12, after: 24)
        #expect(try #require(offset) == value)
    }
}

@Test func measuredSnapMirrorsVariableWidthRectsBeforeUsingLogicalRTLCoordinates() throws {
    let physical = [CGRect(x: 0, y: 0, width: 80, height: 100), CGRect(x: 80, y: 0, width: 60, height: 100),
                    CGRect(x: 140, y: 0, width: 40, height: 100)]
    let logical = twHorizontalSnapFrames(physical, contentWidth: 180, rtl: true).sorted { $0.minX < $1.minX }
    #expect(logical.map(\.minX) == [0, 40, 100])
    #expect(logical.map(\.width) == [40, 60, 80])
    #expect(twHorizontalSnapFrames(physical, contentWidth: 180, rtl: false) == physical)
    #expect(try #require(twMeasuredSnapOffset(frames: logical, horizontal: true, proposed: 50, viewport: 100,
        alignment: .start, before: 12, after: 24)) == 28)
}

@Test func measuredSnapDoesNotPullAnUnmeasuredDestinationBackToVisibleItems() {
    let frames = [CGRect(x: 0, y: 0, width: 100, height: 40), CGRect(x: 0, y: 40, width: 100, height: 80)]
    #expect(twMeasuredSnapOffset(frames: frames, horizontal: false, proposed: 800, viewport: 100,
        alignment: .center, before: 0, after: 0) == nil)
    #expect(twMeasuredSnapOffset(frames: [], horizontal: false, proposed: 0, viewport: 100,
        alignment: .start, before: 0, after: 0) == nil)
}

@Test func snapTargetRegistryRemovesDisappearedItems() {
    let targets = TW.SnapTargets()
    let id = UUID()
    let rect = CGRect(x: 1, y: 2, width: 40, height: 80)
    targets.set(id, frame: rect)
    #expect(targets.frames() == [rect])
    targets.set(id, frame: nil)
    #expect(targets.frames().isEmpty)
}

@Test func oversizedSnapAreasKeepInteriorPositionsAndUseTheirNearestBoundary() throws {
    let frames = [CGRect(x: 0, y: -40, width: 100, height: 40), CGRect(x: 0, y: 0, width: 100, height: 280),
                  CGRect(x: 0, y: 280, width: 100, height: 40)]
    for alignment in TW.SnapAlign.allCases {
        for offset: CGFloat in [57, 131, 190] {
            #expect(try #require(twMeasuredSnapOffset(frames: frames, horizontal: false, proposed: offset, viewport: 100,
                alignment: alignment, before: 12, after: 24)) == offset)
        }
        for (proposed, expected): (CGFloat, CGFloat) in [(-18, -12), (210, 204)] {
            #expect(try #require(twMeasuredSnapOffset(frames: frames, horizontal: false, proposed: proposed, viewport: 100,
                alignment: alignment, before: 12, after: 24)) == expected)
        }
    }
}

@Test func oversizedSnapAreasDoNotSuppressNearbyNestedSnapPositions() throws {
    let frames = [CGRect(x: 0, y: 0, width: 100, height: 600)] + [50, 100, 150].map {
        CGRect(x: 0, y: $0, width: 100, height: 20)
    }
    #expect(try #require(twMeasuredSnapOffset(frames: frames, horizontal: false, proposed: 75, viewport: 100,
        alignment: .start, before: 0, after: 0)) == 50)
    #expect(try #require(twMeasuredSnapOffset(frames: frames, horizontal: false, proposed: 200, viewport: 100,
        alignment: .start, before: 0, after: 0)) == 200)
}

@Test func snapContentOriginIgnoresTeardownOfAnOlderLayout() {
    let targets = TW.SnapTargets()
    let item = UUID(), first = UUID(), second = UUID()
    let rect = CGRect(x: 1, y: 2, width: 40, height: 80)
    targets.set(item, frame: rect)
    targets.setContentOrigin(CGPoint(x: 7, y: 9), owner: first)
    targets.setContentOrigin(CGPoint(x: 11, y: 13), owner: second)
    targets.setContentOrigin(nil, owner: first)
    #expect(targets.frames() == [rect.offsetBy(dx: 11, dy: 13)])
    targets.setContentOrigin(nil, owner: second)
    #expect(targets.frames() == [rect])
}

#if os(macOS)
import AppKit
import Observation

@MainActor @Observable private final class NativeSnapState {
    @ObservationIgnored var itemViews: [Int: NSView] = [:]
    @ObservationIgnored var phases: [ScrollPhase] = []
    var position = ScrollPosition(idType: Int.self, y: 0)
    var explicitTargets = true
    var enabled = true
    var text = "Kept"
    var prefix: CGFloat = 240
    var variable = false
    var length: CGFloat = 80
    var padding = EdgeInsets()
    var margin = EdgeInsets()
    var marginIndex: Int?
    var horizontal = false
    var rtl = false
    var alignment: TW.SnapAlign = .start
    var strictness: TW.SnapStrictness = .proximity
    let targets = TW.SnapTargets()
}
private struct NativeSnapScene: View {
    @Bindable var state: NativeSnapState
    var body: some View {
        ScrollView(state.horizontal ? .horizontal : .vertical) {
            if state.horizontal {
                HStack(spacing: 0) {
                    ForEach(0..<20) { index in
                        Text("Item \(index)").frame(width: state.variable && index % 2 == 1 ? 100 : state.length, height: 80).id(index).snapTarget(in: state.explicitTargets ? state.targets : nil, margin: state.marginIndex == nil || state.marginIndex == index ? state.margin : EdgeInsets())
                    }
                }.snapTargetLayout(in: state.explicitTargets ? state.targets : nil)
            } else {
                VStack(spacing: 0) {
                    ForEach(0..<20) { index in
                        Text("Item \(index)").frame(width: 80, height: state.variable && index % 2 == 1 ? 100 : state.length).id(index).snapTarget(in: state.explicitTargets ? state.targets : nil, margin: state.marginIndex == nil || state.marginIndex == index ? state.margin : EdgeInsets())
                    }
                }.snapTargetLayout(in: state.explicitTargets ? state.targets : nil)
            }
        }.scrollPosition($state.position)
            .snap(state.alignment, enabled: state.enabled, padding: state.padding, targets: state.explicitTargets ? state.targets : nil, strictness: state.strictness)
            .frame(width: 100, height: 100)
            .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}
@MainActor private final class SnapRegistryRecords {
    var values: [TW.SnapTargets] = []
}
private struct NativeLazySnapScene: View {
    @Bindable var state: NativeSnapState
    private func item(_ index: Int) -> some View {
        let length: CGFloat = state.variable && index.isMultiple(of: 2) == false ? 100 : 80
        return Text("\(index)")
            .frame(width: state.horizontal ? length : 80, height: state.horizontal ? 80 : length)
            .background(NativeSnapItemProbe { state.itemViews[index] = $0 })
            .snapTarget(in: state.targets)
    }
    var body: some View {
        ScrollView(state.horizontal ? .horizontal : .vertical) {
            if state.horizontal {
                LazyHStack(spacing: 0) {
                    ForEach(0..<1000) { item($0) }
                }.snapTargetLayout(in: state.targets)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(0..<1000) { item($0) }
                }.snapTargetLayout(in: state.targets)
            }
        }
        .scrollPosition($state.position)
        .snap(state.alignment, targets: state.targets)
        .onScrollPhaseChange { _, phase in state.phases.append(phase) }
        .frame(width: 100, height: 100)
        .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}
private struct NativeSnapInputScene: View {
    @Bindable var state: NativeSnapState
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: state.prefix).snapTarget()
                TextField("Input", text: $state.text).textFieldStyle(.plain)
                    .frame(height: 80).snapTarget(margin: state.margin)
                Color.clear.frame(height: 400).snapTarget()
            }.snapTargetLayout()
        }
        .scrollPosition($state.position)
        .snap(strictness: state.strictness)
        .frame(width: 200, height: 100)
    }
}
private struct NativeSnapItemProbe: NSViewRepresentable {
    let record: (NSView) -> Void
    func makeNSView(context: Context) -> NSView {
        let view = NativeSnapItemView()
        view.alphaValue = 0
        record(view)
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) { record(nsView) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }
}
private final class NativeSnapItemView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
}
private struct SnapRegistryReader: View {
    @Environment(\.twSnapTargets) private var targets
    let report: @MainActor @Sendable (TW.SnapTargets) -> Void
    var body: some View {
        Color.clear.frame(width: 1, height: 1).onAppear { if let targets { report(targets) } }
    }
}

extension NativeControlTests {
    @Test func snapSettlingPreservesTheEditingFieldSelectionAndComposition() async throws {
        let state = NativeSnapState()
        let host = NSHostingView(rootView: NativeSnapInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        withAnimation(.linear(duration: 0.1)) { state.position.scrollTo(y: 245) }
        try await Task.sleep(for: .milliseconds(300))
        func findField(_ view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable { return field }
            return view.subviews.lazy.compactMap { findField($0) }.first
        }
        func findScroll(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScroll($0) }.first
        }
        let field = try #require(findField(host))
        let scroll = try #require(findScroll(host))
        #expect(abs(scroll.contentView.bounds.minY - 240) < 1)
        #expect(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        state.prefix = 260
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        #expect(abs(scroll.contentView.bounds.minY - 260) < 1)
        #expect(findField(host) === field)
        #expect(window.firstResponder === editor)
        #expect(editor.selectedRange() == NSRange(location: 1, length: 2))
        #expect(state.text == "Kept")
        state.prefix = 400
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        #expect(abs(scroll.contentView.bounds.minY - 400) < 1)
        #expect(findField(host) === field)
        #expect(window.firstResponder === editor)
        #expect(editor.selectedRange() == NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
            replacementRange: NSRange(location: 1, length: 2))
        try #require(editor.hasMarkedText())
        let marked = editor.markedRange(), selection = editor.selectedRange(), text = editor.string
        state.prefix = 240
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        #expect(abs(scroll.contentView.bounds.minY - 240) < 1)
        #expect(findField(host) === field)
        #expect(window.firstResponder === editor)
        #expect(editor.hasMarkedText())
        #expect(editor.markedRange() == marked)
        #expect(editor.selectedRange() == selection)
        #expect(editor.string == text)
        for margin in [TW.scrollMargin(top: 3), EdgeInsets()] {
            state.margin = margin
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(200))
            #expect(abs(scroll.contentView.bounds.minY - (240 - margin.top)) < 1)
            #expect(findField(host) === field)
            #expect(window.firstResponder === editor)
            #expect(editor.hasMarkedText())
            #expect(editor.markedRange() == marked)
            #expect(editor.selectedRange() == selection)
            #expect(editor.string == text)
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        #expect(state.text == expected)
    }

    @Test func nativeSnapMarginsChangeTheSnapAreaWithoutChangingLayout() async throws {
        for horizontal in [false, true] { for rtl in [false, true] {
            let state = NativeSnapState()
            state.horizontal = horizontal; state.rtl = rtl
            state.strictness = .mandatory
            state.marginIndex = 3
            state.margin = horizontal ? TW.scrollMargin(start: 3) : TW.scrollMargin(top: 3)
            let host = NSHostingView(rootView: NativeSnapScene(state: state))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(100))
            func findScroll(_ view: NSView) -> NSScrollView? {
                if let scroll = view as? NSScrollView { return scroll }
                return view.subviews.lazy.compactMap { findScroll($0) }.first
            }
            let scroll = try #require(findScroll(host)), document = try #require(scroll.documentView)
            let originalContentSize = document.bounds.size
            #expect(state.targets.frames().filter { (horizontal ? $0.width : $0.height) == 92 }.count == 1)
            for alignment in TW.SnapAlign.allCases {
                state.alignment = alignment
                if horizontal { state.position.scrollTo(x: 230) } else { state.position.scrollTo(y: 230) }
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(200))
                let bounds = scroll.contentView.bounds
                let offset = horizontal ? (rtl ? document.bounds.width - bounds.maxX : bounds.minX) : bounds.minY
                let fraction: CGFloat = switch alignment { case .start: 0; case .center: 0.5; case .end: 1 }
                #expect(abs(offset - (228 - 8 * fraction)) < 1,
                    "Scroll margin horizontal=\(horizontal) RTL=\(rtl) \(alignment): \(offset)")
                #expect(document.bounds.size == originalContentSize)
            }
            state.margin = EdgeInsets()
            state.alignment = .start
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(200))
            let bounds = scroll.contentView.bounds
            let offset = horizontal ? (rtl ? document.bounds.width - bounds.maxX : bounds.minX) : bounds.minY
            #expect(abs(offset - 240) < 1)
            #expect(document.bounds.size == originalContentSize)
        } }
    }

    @Test func snapSettlingUpdatesItsAnchorAndStopsWhenDisabled() async throws {
      for _ in 0..<5 {
        let state = NativeSnapState()
        state.strictness = .mandatory
        let host = NSHostingView(rootView: NativeSnapScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        withAnimation(.linear(duration: 0.1)) { state.position.scrollTo(y: 245) }
        try await Task.sleep(for: .milliseconds(300))
        func findScroll(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScroll($0) }.first
        }
        let scroll = try #require(findScroll(host))
        #expect(abs(scroll.contentView.bounds.minY - 240) < 1)
        state.position.scrollTo(y: 405)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        #expect(abs(scroll.contentView.bounds.minY - 400) < 1)
        state.alignment = .center
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        #expect(abs(scroll.contentView.bounds.minY - 390) < 1)
        withAnimation(.linear(duration: 0.1)) { state.position.scrollTo(y: 235) }
        try await Task.sleep(for: .milliseconds(300))
        #expect(abs(scroll.contentView.bounds.minY - 230) < 1)
        state.enabled = false
        state.length = 100
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        state.position.scrollTo(y: 245)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        #expect(abs(scroll.contentView.bounds.minY - 245) < 1)
      }
    }

    @Test func lazySnapUsesTheRequestedAnchorAtPreviouslyUnmeasuredDestinations() async throws {
        for variable in [false, true] { for horizontal in [false, true] { for rtl in [false, true] {
          for alignment in TW.SnapAlign.allCases {
           for repetition in 0..<(variable && horizontal && rtl && alignment == .start ? 10 : 1) {
            let state = NativeSnapState()
            state.alignment = alignment
            state.variable = variable; state.horizontal = horizontal; state.rtl = rtl
            let host = NSHostingView(rootView: NativeLazySnapScene(state: state))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(100))
            #expect(!state.targets.frames().isEmpty)
            #expect(state.targets.frames().count < 1000)
            let fraction: CGFloat = switch alignment { case .start: 0; case .center: 0.5; case .end: 1 }
            let expected = (variable ? 9000 : 8000) - 20 * fraction
            withAnimation(.linear(duration: 0.1)) {
                if horizontal { state.position.scrollTo(x: expected + 5) }
                else { state.position.scrollTo(y: expected + 5) }
            }
            try await Task.sleep(for: .milliseconds(400))
            host.layoutSubtreeIfNeeded()
            func findScroll(_ view: NSView) -> NSScrollView? {
                if let scroll = view as? NSScrollView { return scroll }
                return view.subviews.lazy.compactMap { findScroll($0) }.first
            }
            let scroll = try #require(findScroll(host))
            var previous: [CGRect] = []
            var stableSamples = 0
            for _ in 0..<20 {
                host.layoutSubtreeIfNeeded()
                let frames = state.targets.frames().sorted {
                    $0.minY == $1.minY ? $0.minX < $1.minX : $0.minY < $1.minY
                }
                let sample = [scroll.contentView.bounds, try #require(scroll.documentView).frame] + frames
                stableSamples = sample == previous ? stableSamples + 1 : 0
                previous = sample
                if stableSamples >= 3 { break }
                try await Task.sleep(for: .milliseconds(100))
            }
            #expect(stableSamples >= 3, "Lazy layout did not settle")
            #expect(state.phases.contains(.animating) && state.phases.last == .idle,
                "Expected an animated scroll followed by idle; phases: \(state.phases)")
            let bounds = scroll.contentView.bounds
            let actual = horizontal
                ? (rtl ? try #require(scroll.documentView).frame.width - bounds.maxX : bounds.minX) : bounds.minY
            let frames = state.targets.frames()
            let contentWidth = try #require(scroll.documentView).frame.width
            let anchors = frames.map { rect -> CGFloat in
                let start = horizontal ? (rtl ? contentWidth - rect.maxX : rect.minX) : rect.minY
                let size = horizontal ? rect.width : rect.height
                return start + (size - 100) * fraction
            }
            let distance = anchors.map { abs($0 - actual) }.min() ?? .infinity
            let document = try #require(scroll.documentView)
            let nativeFrames = state.itemViews.values.filter { $0.window === window }.map {
                $0.convert($0.bounds, to: document)
            }
            let nativeAnchors = nativeFrames.map { rect -> CGFloat in
                let start = horizontal ? (rtl ? contentWidth - rect.maxX : rect.minX)
                    : (document.isFlipped ? rect.minY : document.bounds.maxY - rect.maxY)
                let size = horizontal ? rect.width : rect.height
                return start + (size - 100) * fraction
            }
            let nativeDistance = nativeAnchors.map { abs($0 - actual) }.min() ?? .infinity
            #expect(nativeDistance < 1,
                "Native item distance \(nativeDistance), metadata distance \(distance), variable \(variable), horizontal \(horizontal), RTL \(rtl), \(alignment), repetition \(repetition)")
            #expect(actual > 1000)
            #expect(variable ? distance < 1 : abs(actual - expected) < 1,
                "Lazy variable \(variable), horizontal \(horizontal), RTL \(rtl), \(alignment), repetition \(repetition): offset \(actual), nearest measured anchor distance \(distance), uniform expected \(expected)")
           }
          }
        } } }
    }

    @Test func reusedSnapViewOwnsIndependentTargetsForEachNativeScrollView() async throws {
        let records = SnapRegistryRecords()
        let scroller = ScrollView {
            VStack(spacing: 0) {
                Text("One").frame(height: 80).snapTarget()
                Text("Two").frame(height: 80).snapTarget()
            }.snapTargetLayout().background(SnapRegistryReader { records.values.append($0) })
        }.frame(width: 100, height: 100).snap()
        let host = NSHostingView(rootView: HStack { scroller; scroller })
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 220, height: 100),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        #expect(records.values.count == 2)
        #expect(Set(records.values.map { ObjectIdentifier($0) }).count == 2)
        #expect(records.values.allSatisfy { $0.frames().count == 2 })
    }

    @Test func snapPaddingUsesLogicalEdgesAtEveryNativeAnchor() async throws {
        let state = NativeSnapState()
        state.length = 40
        state.padding = TW.scrollPadding(3, end: 6, bottom: 6)
        let host = NSHostingView(rootView: NativeSnapScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        func findScroll(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScroll($0) }.first
        }
        for explicitTargets in [true, false] { for horizontal in [false, true] { for rtl in [false, true] {
            for alignment in TW.SnapAlign.allCases { for strictness in TW.SnapStrictness.allCases {
                let fraction: CGFloat = switch alignment { case .start: 0; case .center: 0.5; case .end: 1 }
                let expected = 108 - 24 * fraction
                let first: CGFloat = alignment == .end ? 4 : 0
                let last: CGFloat = alignment == .center ? 696 : 700
                for (proposed, expected) in [(expected + 5, expected), (5, first), (695, last)] {
                    state.explicitTargets = explicitTargets; state.horizontal = horizontal; state.rtl = rtl
                    state.alignment = alignment; state.strictness = strictness
                    if horizontal { state.position.scrollTo(x: 0) } else { state.position.scrollTo(y: 0) }
                    host.layoutSubtreeIfNeeded()
                    try await Task.sleep(for: .milliseconds(50))
                    withAnimation(.linear(duration: 0.1)) {
                        if horizontal { state.position.scrollTo(x: proposed) }
                        else { state.position.scrollTo(y: proposed) }
                    }
                    try await Task.sleep(for: .milliseconds(250))
                    host.layoutSubtreeIfNeeded()
                    let scroll = try #require(findScroll(host))
                    let bounds = scroll.contentView.bounds
                    let actual = horizontal
                        ? (rtl ? try #require(scroll.documentView).frame.width - bounds.maxX : bounds.minX) : bounds.minY
                    #expect(abs(actual - expected) < 1,
                        "explicitTargets \(explicitTargets), horizontal \(horizontal), RTL \(rtl), \(alignment), \(strictness): \(actual) vs \(expected)")
                }
            } }
        } } }
    }

    @Test func proximityScrollStopsNearAnchorsAndKeepsDistantPositions() async throws {
        let state = NativeSnapState()
        let host = NSHostingView(rootView: NativeSnapScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        func findScroll(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScroll($0) }.first
        }
        let scroll = try #require(findScroll(host))
        for variable in [false, true] { for explicitTargets in [true, false] { for horizontal in [false, true] { for rtl in [false, true] { for alignment in TW.SnapAlign.allCases {
            let fraction: CGFloat = switch alignment { case .start: 0; case .center: 0.5; case .end: 1 }
            let anchor = variable ? 260 : 240 - 20 * fraction
            let nextGap = variable ? 100 - 20 * fraction : 80
            for strictness in TW.SnapStrictness.allCases { for distance in [CGFloat(10), 40] {
                state.variable = variable
                state.explicitTargets = explicitTargets
                state.horizontal = horizontal
                state.rtl = rtl
                state.alignment = alignment
                state.strictness = strictness
                if horizontal { state.position.scrollTo(x: 0) } else { state.position.scrollTo(y: 0) }
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(50))
                let natural = anchor + distance
                withAnimation(.linear(duration: 0.1)) {
                    if horizontal { state.position.scrollTo(x: natural) } else { state.position.scrollTo(y: natural) }
                }
                try await Task.sleep(for: .milliseconds(250))
                host.layoutSubtreeIfNeeded()
                let bounds = scroll.contentView.bounds
                let actual = horizontal
                    ? (rtl ? try #require(scroll.documentView).frame.width - bounds.maxX : bounds.minX) : bounds.minY
                if strictness == .proximity && distance == 40 {
                    #expect(abs(actual - natural) < 1, "variable \(variable), explicitTargets \(explicitTargets), \(alignment) proximity: \(actual) vs \(natural)")
                } else {
                    let error = distance == 10 ? abs(actual - anchor) : min(abs(actual - anchor), abs(actual - anchor - nextGap))
                    #expect(error < 1,
                        "variable \(variable), explicitTargets \(explicitTargets), horizontal \(horizontal), RTL \(rtl), \(alignment) \(strictness): \(actual) vs \(anchor)")
                }
            } }
        } } } } }
    }
}

@MainActor @Observable private final class MeasuredSnapState {
    var targets = TW.SnapTargets()
    var padding: CGFloat = 0
    var middle = true
    var visible = true
}
private struct MeasuredSnapScene: View {
    let state: MeasuredSnapState
    var body: some View {
        if state.visible {
            ScrollView {
                VStack(spacing: 0) {
                    Color.red.frame(height: 40).snapTarget(in: state.targets)
                    if state.middle { Color.green.frame(height: 80).snapTarget(in: state.targets) }
                    Color.blue.frame(height: 60).snapTarget(in: state.targets)
                }.snapTargetLayout(in: state.targets).padding(.vertical, state.padding)
            }.scrollTargetBehavior(TW.snap(.center, targets: state.targets)).frame(width: 100, height: 100)
        }
    }
}

extension NativeControlTests {
    @Test func snapTargetsKeepContentCoordinatesAndRemoveDisappearedItems() async throws {
        let state = MeasuredSnapState()
        let host = NSHostingView(rootView: MeasuredSnapScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        func settle() async throws {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            host.layoutSubtreeIfNeeded()
        }
        try await settle()
        let initial = state.targets.frames().sorted { $0.minY < $1.minY }
        #expect(initial.map(\.minY) == [0, 40, 120])
        #expect(initial.map(\.height) == [40, 80, 60])
        func scrollView(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { scrollView($0) }.first
        }
        let scroll = try #require(scrollView(host))
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 60))
        scroll.reflectScrolledClipView(scroll.contentView)
        try await settle()
        #expect(state.targets.frames().sorted { $0.minY < $1.minY } == initial)
        state.padding = 7
        try await settle()
        #expect(state.targets.frames().sorted { $0.minY < $1.minY } == initial.map { $0.offsetBy(dx: 0, dy: 7) })
        state.padding = 13
        try await settle()
        #expect(state.targets.frames().sorted { $0.minY < $1.minY } == initial.map { $0.offsetBy(dx: 0, dy: 13) })
        state.padding = 0
        try await settle()
        #expect(state.targets.frames().sorted { $0.minY < $1.minY } == initial)
        state.middle = false
        try await settle()
        let remaining = state.targets.frames().sorted { $0.minY < $1.minY }
        #expect(remaining.map(\.minY) == [0, 40])
        #expect(remaining.map(\.height) == [40, 60])
        let previousTargets = state.targets
        state.targets = TW.SnapTargets()
        try await settle()
        #expect(previousTargets.frames().isEmpty)
        #expect(state.targets.frames().sorted { $0.minY < $1.minY } == remaining)
        state.visible = false
        try await settle()
        #expect(state.targets.frames().isEmpty)
    }
}
#endif
