import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private final class ResizeFixtureState: ObservableObject {
    @Published var mode: TW.Resize = .both
    @Published var rtl = false
    @Published var authorWidth = 25.0
    @Published var text = "abcdef"
    var measured = CGSize.zero
}
private struct ResizeFixture: View {
    @ObservedObject var state: ResizeFixtureState
    let sizingAfter: Bool
    let nativeFrame: Bool
    let limited: Bool
    @FocusState private var focused: Bool
    var body: some View {
        Group {
            if nativeFrame {
                input.frame(width: 100, height: 80).resize(state.mode)
            } else if sizingAfter {
                input.resize(state.mode, minSize: minimum, maxSize: maximum).w(state.authorWidth).h(20)
            } else {
                input.w(state.authorWidth).h(20).resize(state.mode, minSize: minimum, maxSize: maximum)
            }
        }
        .background {
            GeometryReader { proxy in
                Color.clear.onAppear { state.measured = proxy.size }
                    .onChange(of: proxy.size) { _, size in state.measured = size }
            }.allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
        .allowsWindowActivationEvents(true)
    }
    private var minimum: CGSize { limited ? CGSize(width: 80, height: 40) : .zero }
    private var maximum: CGSize { limited ? CGSize(width: 160, height: 140) : CGSize(width: 500, height: 500) }
    private var input: some View { TextEditor(text: $state.text).focused($focused) }
}

private struct RepeatedResizeFixture: View {
    @ObservedObject var state: ResizeFixtureState
    let padding: CGFloat
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextEditor(text: $state.text).w(25).h(20).resize(.both)
            Color.clear.frame(width: 200, height: 80)
        }
        .w(50).h(40)
        .resize(.x, minSize: CGSize(width: 500, height: 500))
        .padding(padding)
        .w(50 + padding / 2).h(40 + padding / 2)
        .resize(state.mode)
        .background {
            GeometryReader { proxy in
                Color.clear.onAppear { state.measured = proxy.size }
                    .onChange(of: proxy.size) { _, size in state.measured = size }
            }.allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsWindowActivationEvents(true)
    }
}

@MainActor private final class ResizeBaselineState: ObservableObject {
    @Published var mode: TW.Resize = .none
    var sizes: [String: CGSize] = [:]
    var firstSizes: [String: CGSize] = [:]
    func record(_ name: String, _ size: CGSize) {
        sizes[name] = size
        if firstSizes[name] == nil { firstSizes[name] = size }
    }
}
private struct ResizeBaselineFixture: View {
    @ObservedObject var state: ResizeBaselineState
    private let minimum = CGSize(width: 500, height: 500)
    private let maximum = CGSize(width: 600, height: 600)
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            record(TextEditor(text: .constant("Limits")).w(25).h(20)
                .resize(.x, minSize: CGSize(width: 140, height: 120), maxSize: CGSize(width: 160, height: 140)), "limits")
            record(TextEditor(text: .constant("Native")).w(25).h(20).padding(10), "outsideNative")
            record(TextEditor(text: .constant("Native")).w(25).h(20).padding(10)
                .resize(state.mode, minSize: minimum, maxSize: maximum), "outsideResize")
            record(TextEditor(text: .constant("Native")).padding(10).w(25).h(20), "insideNative")
            record(TextEditor(text: .constant("Native")).padding(10).w(25).h(20)
                .resize(state.mode, minSize: minimum, maxSize: maximum), "insideResize")
            record(TextEditor(text: .constant("Native")).w(25).padding(10).h(20), "mixedNative")
            record(TextEditor(text: .constant("Native")).w(25).padding(10).h(20)
                .resize(state.mode, minSize: minimum, maxSize: maximum), "mixedResize")
            record(TextEditor(text: .constant("Native")).w(25).h(20).padding(10).w(25), "laterNative")
            record(TextEditor(text: .constant("Native")).w(25).h(20).padding(10)
                .resize(state.mode, minSize: minimum, maxSize: maximum).w(25), "laterResize")
            record(TextEditor(text: .constant("Native")).w(25).h(20).padding(10).frame(width: 90), "hardNative")
            record(TextEditor(text: .constant("Native")).w(25).h(20).padding(10).frame(width: 90)
                .resize(state.mode, minSize: minimum, maxSize: maximum), "hardResize")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsWindowActivationEvents(true)
    }
    private func record<Content: View>(_ content: Content, _ name: String) -> some View {
        content.background {
            GeometryReader { proxy in
                Color.clear.onAppear { state.record(name, proxy.size) }
                    .onChange(of: proxy.size) { _, size in state.record(name, size) }
            }.allowsHitTesting(false)
        }
    }
}

@MainActor private func resizeViews(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(resizeViews) }
@MainActor private var resizeEventNumber = 0
@MainActor private func resizeDrag(window: NSWindow, host: NSView, rect: CGRect, rtl: Bool, delta: CGSize, nativeTracking: Bool = false) async throws {
    let corner = CGPoint(x: rtl ? rect.minX + 4 : rect.maxX - 4, y: rect.maxY - 4)
    let start = host.convert(corner, to: nil)
    let windowNumber = window.windowNumber
    let time = ProcessInfo.processInfo.systemUptime
    func event(_ type: NSEvent.EventType, fraction: CGFloat) throws -> NSEvent {
        resizeEventNumber += 1
        return try #require(NSEvent.mouseEvent(with: type,
            location: CGPoint(x: start.x + delta.width * fraction, y: start.y - delta.height * fraction),
            modifierFlags: [], timestamp: time + Double(fraction) * 0.12, windowNumber: windowNumber,
            context: nil, eventNumber: resizeEventNumber, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
    }
    let down = try event(.leftMouseDown, fraction: 0)
    // Posting into this test application's queue services both ordinary gesture
    // recognition and AppKit's nested mouse-tracking loop without global events.
    for (delay, type, fraction) in [(0.03, NSEvent.EventType.leftMouseDragged, CGFloat(0.5)),
        (0.09, .leftMouseDragged, CGFloat(1)), (0.15, .leftMouseUp, CGFloat(1))] {
        let next = try event(type, fraction: fraction)
        if nativeTracking {
            NSApplication.shared.postEvent(next, atStart: false)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { NSApplication.shared.postEvent(next, atStart: false) }
        }
    }
    NSApplication.shared.sendEvent(down)
    try await Task.sleep(for: .milliseconds(230))
    host.layoutSubtreeIfNeeded()
}

extension NativeControlTests {
    @Test func nativeResizeUntouchedAxesMatchTheFirstNativeLayoutAndBoundsOnlyLimitDragging() async throws {
        try await withNativeApplication(testName: "nativeResizeUntouchedAxesMatchTheFirstNativeLayoutAndBoundsOnlyLimitDragging") {
            let state = ResizeBaselineState()
            let host = NSHostingView(rootView: ResizeBaselineFixture(state: state))
            let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 340, height: 900),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(80))
            for mode: TW.Resize in [.none, .both] {
                state.mode = mode
                try await Task.sleep(for: .milliseconds(60)); host.layoutSubtreeIfNeeded()
                for prefix in ["outside", "inside", "mixed", "later", "hard"] {
                    let native = try #require(state.sizes[prefix + "Native"])
                    let resized = try #require(state.sizes[prefix + "Resize"])
                    try #require(native == resized, "\(prefix) unresized \(mode): native=\(native) resized=\(resized)")
                    try #require(state.firstSizes[prefix + "Native"] == state.firstSizes[prefix + "Resize"], "\(prefix) first layout")
                }
            }
            try #require(state.sizes["limits"] == CGSize(width: 100, height: 80))
            let editor = try #require(resizeViews(host).compactMap { $0 as? NSTextView }.first { $0.string == "Limits" })
            let scroll = try #require(editor.enclosingScrollView)
            try await resizeDrag(window: window, host: host, rect: scroll.convert(scroll.bounds, to: host),
                rtl: false, delta: CGSize(width: 10, height: 10))
            try #require(abs(scroll.bounds.width - 140) < 1 && abs(scroll.bounds.height - 80) < 1)
        }
    }

    @Test func nativeResizeLastDeclarationOverridesOnlyItsOwnElementAndRetainsUserSize() async throws {
        try await withNativeApplication(testName: "nativeResizeLastDeclarationOverridesOnlyItsOwnElementAndRetainsUserSize") {
            for padding: CGFloat in [0, 10] {
                let state = ResizeFixtureState(); state.mode = .none
                let host = NSHostingView(rootView: RepeatedResizeFixture(state: state, padding: padding))
                let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 340, height: 300),
                    styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
                defer { window.close() }
                host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(80))
                let editor = try #require(resizeViews(host).compactMap { $0 as? NSTextView }.first)
                let scroll = try #require(editor.enclosingScrollView)
                try #require(abs(state.measured.width - (200 + padding * 2)) < 1 && abs(state.measured.height - (160 + padding * 2)) < 1)
                try await resizeDrag(window: window, host: host, rect: CGRect(origin: .zero, size: state.measured),
                    rtl: false, delta: CGSize(width: 30, height: 20))
                try #require(abs(state.measured.width - (200 + padding * 2)) < 1 && abs(state.measured.height - (160 + padding * 2)) < 1)
                try await resizeDrag(window: window, host: host, rect: scroll.convert(scroll.bounds, to: host),
                    rtl: false, delta: CGSize(width: 20, height: 10))
                try #require(abs(scroll.bounds.width - 120) < 1 && abs(scroll.bounds.height - 90) < 1)
                state.mode = .both
                try await Task.sleep(for: .milliseconds(60))
                try await resizeDrag(window: window, host: host, rect: CGRect(origin: .zero, size: state.measured),
                    rtl: false, delta: CGSize(width: 20, height: 30))
                try #require(abs(state.measured.width - (220 + padding * 2)) < 1 && abs(state.measured.height - (190 + padding * 2)) < 1)
                try #require(abs(scroll.bounds.width - 120) < 1 && abs(scroll.bounds.height - 90) < 1)
                state.mode = .none
                try await Task.sleep(for: .milliseconds(60))
                try await resizeDrag(window: window, host: host, rect: CGRect(origin: .zero, size: state.measured),
                    rtl: false, delta: CGSize(width: 30, height: 20))
                try #require(abs(state.measured.width - (220 + padding * 2)) < 1 && abs(state.measured.height - (190 + padding * 2)) < 1)
                try #require(resizeViews(host).contains { $0 === editor })
            }
        }
    }

    @Test func nativeResizeTracksAxesRTLBoundsAndNoneWithoutCallerSizeState() async throws {
        try await withNativeApplication(testName: "nativeResizeTracksAxesRTLBoundsAndNoneWithoutCallerSizeState") {
            for sizingAfter in [false, true] {
                let state = ResizeFixtureState()
                let host = NSHostingView(rootView: ResizeFixture(state: state, sizingAfter: sizingAfter, nativeFrame: false, limited: true))
                let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 320, height: 220),
                    styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
                defer { window.close() }
                host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(80))
                let editor = try #require(resizeViews(host).compactMap { $0 as? NSTextView }.first)
                let scroll = try #require(editor.enclosingScrollView)
                try #require(abs(scroll.bounds.width - 100) < 1 && abs(scroll.bounds.height - 80) < 1)
                @MainActor func drag(_ delta: CGSize) async throws {
                    try await resizeDrag(window: window, host: host, rect: scroll.convert(scroll.bounds, to: host), rtl: state.rtl, delta: delta, nativeTracking: state.mode == .none)
                    try #require(resizeViews(host).contains { $0 === editor })
                }
                try await drag(CGSize(width: 40, height: 30))
                try #require(abs(scroll.bounds.width - 140) < 1 && abs(scroll.bounds.height - 110) < 1)
                state.authorWidth = 50
                try await Task.sleep(for: .milliseconds(50)); host.layoutSubtreeIfNeeded()
                try #require(abs(scroll.bounds.width - 140) < 1, "User width must retain priority over later author sizing")
                state.mode = .x
                try await Task.sleep(for: .milliseconds(40))
                try await drag(CGSize(width: -500, height: 500))
                try #require(abs(scroll.bounds.width - 80) < 1 && abs(scroll.bounds.height - 110) < 1)
                state.mode = .y
                try await Task.sleep(for: .milliseconds(40))
                try await drag(CGSize(width: 500, height: 500))
                try #require(abs(scroll.bounds.width - 80) < 1 && abs(scroll.bounds.height - 140) < 1)
                state.mode = .none
                try await Task.sleep(for: .milliseconds(40))
                try await drag(CGSize(width: 30, height: 30))
                try #require(abs(scroll.bounds.width - 80) < 1 && abs(scroll.bounds.height - 140) < 1)
                state.mode = .inline; state.rtl = true
                try await Task.sleep(for: .milliseconds(60)); host.layoutSubtreeIfNeeded()
                try await drag(CGSize(width: -30, height: 40))
                try #require(abs(scroll.bounds.width - 110) < 1 && abs(scroll.bounds.height - 140) < 1)
                state.mode = .block
                try await Task.sleep(for: .milliseconds(40))
                try await drag(CGSize(width: 500, height: -70))
                try #require(abs(scroll.bounds.width - 110) < 1 && abs(scroll.bounds.height - 70) < 1)
            }
        }
    }

    @Test func nativeResizePreservesFocusSelectionAndCJKComposition() async throws {
        try await withNativeApplication(testName: "nativeResizePreservesFocusSelectionAndCJKComposition") {
            let state = ResizeFixtureState()
            let host = NSHostingView(rootView: ResizeFixture(state: state, sizingAfter: false, nativeFrame: false, limited: true))
            let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 320, height: 220),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(80))
            let editor = try #require(resizeViews(host).compactMap { $0 as? NSTextView }.first)
            let scroll = try #require(editor.enclosingScrollView)
            try #require(window.makeFirstResponder(editor))
            editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: 1, length: 2))
            try #require(editor.hasMarkedText())
            let text = editor.string, selection = editor.selectedRange(), marked = editor.markedRange()
            try await resizeDrag(window: window, host: host, rect: scroll.convert(scroll.bounds, to: host), rtl: false,
                delta: CGSize(width: 30, height: 20))
            try #require(abs(scroll.bounds.width - 130) < 1 && abs(scroll.bounds.height - 100) < 1)
            try #require(resizeViews(host).contains { $0 === editor })
            try #require(window.firstResponder === editor)
            try #require(editor.string == text && editor.selectedRange() == selection)
            try #require(editor.hasMarkedText() && editor.markedRange() == marked)
            try #require(editor.accessibilityRole() == .textArea)
            editor.unmarkText(); editor.insertText("X", replacementRange: NSRange(location: 1, length: 2))
            try #require(editor.string == "aXdef")
        }
    }

    @Test func nativeResizeHonorsNativeFrameBoundariesAndDoesNotTreatProposalsAsMaxima() async throws {
        try await withNativeApplication(testName: "nativeResizeHonorsNativeFrameBoundariesAndDoesNotTreatProposalsAsMaxima") {
            for nativeFrame in [false, true] {
                let state = ResizeFixtureState(); state.mode = .x
                let host = NSHostingView(rootView: ResizeFixture(state: state, sizingAfter: false, nativeFrame: nativeFrame, limited: false))
                let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 180, height: 150),
                    styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
                defer { window.close() }
                host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(80))
                let editor = try #require(resizeViews(host).compactMap { $0 as? NSTextView }.first)
                let scroll = try #require(editor.enclosingScrollView)
                try await resizeDrag(window: window, host: host, rect: scroll.convert(scroll.bounds, to: host), rtl: false,
                    delta: CGSize(width: 140, height: 0))
                try #require(abs(state.measured.width - 240) < 1)
                try #require(abs(scroll.bounds.width - (nativeFrame ? 100 : 240)) < 1)
                try #require(resizeViews(host).contains { $0 === editor })
            }
        }
    }
}
@MainActor struct ResizeSizingMetadataTests {
    @Test func nativeInsetsPreserveThemeViewportAndFractionResolution() throws {
        let token = Text("Native").w(TW.ThemeLength("card", fallback: 100)).hViewport(0.5).padding(10)
        let source = try #require(token as? any TWSizingSource)
        let options = source.twSizeOptions.offsetting(source.twNativeSizingInsets)
        let resolved = options.resolved(TW.Theme(lengths: ["card": 140]), viewport: CGSize(width: 400, height: 300))
        #expect(resolved.width == 160 && resolved.height == 170)
        #expect(options.usesViewport)
        let replaced = options.applying(lengths: ["card": 180], replace: true)
        #expect(replaced.usesViewport)
        #expect(replaced.resolved(TW.Theme(), viewport: CGSize(width: 400, height: 300)).width == 200)
        let fraction = Text("Native").wFraction(0.5).hFraction(0.25).padding(10)
        let fractional = try #require(fraction as? any TWSizingSource)
        let values = fractional.twSizeOptions.offsetting(fractional.twNativeSizingInsets).resolved(TW.Theme())
        #expect(values.widthFraction == 0.5 && values.heightFraction == 0.25)
        #expect(values.widthInset == -20 && values.heightInset == -20)
        let inner = values.insetting(width: 20, height: 20)
        #expect(inner.widthInset == 0 && inner.heightInset == 0)
        let maximum = Text("Native").wMax().padding(10)
        let intrinsic = try #require(maximum as? any TWSizingSource)
        #expect(intrinsic.twSizeOptions.offsetting(intrinsic.twNativeSizingInsets).resolved(TW.Theme()).widthMaxContent)
    }
    @Test func resizeKeepsRawNegotiationAndNativeSizingBoundaries() throws {
        let resized = Text("Native").w(25).h(20).padding(10).resize(.none)
        let source = try #require(resized as? any TWSizingSource)
        #expect(source.twSizeOptions.resolved(TW.Theme()).width == 100)
        #expect(source.twSizeOptions.resolved(TW.Theme()).height == 80)
        let native = source.twSizeOptions.offsetting(source.twNativeSizingInsets).resolved(TW.Theme())
        #expect(native.width == 120 && native.height == 100)
        let later = resized.w(25)
        let outer = try #require(later as? any TWSizingSource)
        #expect(outer.twSizeOptions.resolved(TW.Theme()).width == 100)
        #expect(outer.twSizeOptions.resolved(TW.Theme()).height == 80)
        #expect(outer.twNativeSizingInsets.width == 0 && outer.twNativeSizingInsets.height == 0)
        let boundary = Text("Native").w(25).h(20).padding(10).frame(width: 90).resize(.none)
        let fixed = try #require(boundary as? any TWSizingSource)
        #expect(fixed.twSizeOptions.width == nil && fixed.twSizeOptions.height == nil)
        #expect(fixed.twNativeSizingInsets.width == 0 && fixed.twNativeSizingInsets.height == 0)
    }
}
#endif
