import SwiftUI
import Testing
import Observation
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor @Observable private final class ViewportSizingState {
    var width: CGFloat = 200
    var height: CGFloat = 120
    var measured = CGSize.zero
    var values: [String: CGSize] = [:]
}
private struct ViewportSizingScene: View {
    let state: ViewportSizingState
    var body: some View {
        Color.red.wViewport(0.5).hViewport(0.25).minW(20).maxW(40)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { state.measured = $0 }
            .frame(width: state.width, height: state.height).queryViewport()
    }
}
private struct ViewportOverflowScene: View {
    let state: ViewportSizingState
    var body: some View {
        Color.red.wViewport(0.5).hViewport(0.5)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { state.measured = $0 }
            .frame(width: 12, height: 12)
            .frame(width: state.width, height: state.height).queryViewport()
    }
}
private struct ViewportLayoutScene: View {
    let state: ViewportSizingState
    private func item(_ name: String) -> some View {
        Color.red.wViewport(0.5).hViewport(0.5)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { state.values[name] = $0 }
    }
    var body: some View {
        VStack(spacing: 0) {
            TWFlex(items: .start) { item("noShrink").flexNone() }.frame(width: 48, height: 48)
            TWFlex(items: .start) { item("shrink") }.frame(width: 48, height: 48)
            TWFlex(items: .start) {
                HStack(spacing: 0) {
                    Color.red.onGeometryChange(for: CGSize.self, of: { $0.size }) { state.values["nativeStackChild"] = $0 }
                        .wViewport(0.5).hViewport(0.5)
                }
            }.frame(width: 48, height: 48)
            TWFlex(items: .start) {
                Color.red.onGeometryChange(for: CGSize.self, of: { $0.size }) { state.values["shrinkInside"] = $0 }
                    .wViewport(0.5).hViewport(0.5)
            }.frame(width: 48, height: 48)
            TWGridLayout(columns: [.points(12)], rows: [.points(12)]) {
                item("grid")
            }.frame(width: 48, height: 48)
        }.frame(width: state.width, height: state.height).queryViewport()
    }
}
private struct ViewportBoundsScene: View {
    let state: ViewportSizingState
    private func track<V: View>(_ view: V, _ name: String) -> some View {
        view.onGeometryChange(for: CGSize.self, of: { $0.size }) { state.values[name] = $0 }
    }
    var body: some View {
        VStack(spacing: 0) {
            track(Color.red.w(20).minWViewport(0.5).maxWViewport(0.75).h(2), "widthLow")
            track(Color.red.minWViewport(0.5).maxWViewport(0.75).w(60).h(2), "widthHigh")
            track(Color.red.w(20).maxWViewport(0.5).minWViewport(0.75).h(2), "widthConflict")
            track(Color.red.h(10).minHViewport(0.5).maxHViewport(0.75).w(2), "heightLow")
            track(Color.red.minHViewport(0.5).maxHViewport(0.75).h(40).w(2), "heightHigh")
            track(Color.red.h(10).maxHViewport(0.5).minHViewport(0.75).w(2), "heightConflict")
            track(Color.red.w(1).minWScreen().h(2), "widthScreenMin")
            track(Color.red.w(200).maxWScreen().h(2), "widthScreenMax")
            track(Color.red.h(1).minHScreen().w(2), "heightScreenMin")
            track(Color.red.h(200).maxHScreen().w(2), "heightScreenMax")
        }.frame(width: state.width, height: state.height).queryViewport()
    }
}
private struct WindowViewportScene: View {
    let state: ViewportSizingState
    var body: some View {
        VStack(spacing: 0) {
            Color.red.wViewport(0.5).hViewport(0.25)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { state.values["size"] = $0 }
            Color.blue.w(1000).h(1000).maxWViewport(0.5).maxHViewport(0.25)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { state.values["bounds"] = $0 }
        }.frame(width: 12, height: 12).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
private func windowViewportReaders(in view: NSView) -> [TWViewportWindowView] {
    (view as? TWViewportWindowView).map { [$0] } ?? view.subviews.flatMap { windowViewportReaders(in: $0) }
}
extension NativeControlTests {
    @Test func windowViewportObservationDoesNotRetainClosedWindows() async {
        weak var retainedWindow: NSWindow?
        weak var retainedReader: TWViewportWindowView?
        autoreleasepool {
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 80),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let reader = TWViewportWindowView(frame: .zero)
            window.contentView = reader
            retainedWindow = window; retainedReader = reader
            window.close()
        }
        for _ in 0..<30 {
            if retainedWindow == nil && retainedReader == nil { break }
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(retainedWindow == nil)
        #expect(retainedReader == nil)
    }
    @Test func unmarkedViewportFollowsItsNativeWindowAndReattachment() async throws {
        let state = ViewportSizingState()
        let host = NSHostingView(rootView: WindowViewportScene(state: state))
        let first = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 120),
                             styleMask: [.titled], backing: .buffered, defer: false)
        let second = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 160),
                              styleMask: [.titled], backing: .buffered, defer: false)
        first.isReleasedWhenClosed = false; second.isReleasedWhenClosed = false
        first.contentView = host
        defer { first.close(); second.close() }
        func verify(_ window: NSWindow, size: CGSize) async throws {
            window.setContentSize(size)
            #expect(window.contentView?.bounds.size == size)
            let expected = size.applying(CGAffineTransform(scaleX: 0.5, y: 0.25))
            for _ in 0..<40 {
                host.layoutSubtreeIfNeeded()
                if state.values["size"] == expected && state.values["bounds"] == expected { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(state.values["size"] == expected)
            #expect(state.values["bounds"] == expected)
        }
        for size in [CGSize(width: 200, height: 120), CGSize(width: 400, height: 240), CGSize(width: 100, height: 80)] {
            try await verify(first, size: size)
        }
        let readers = windowViewportReaders(in: host)
        #expect(!readers.isEmpty)
        for reader in readers {
            #expect(reader.hitTest(.zero) == nil)
            #expect(!reader.isAccessibilityElement())
        }
        first.contentView = nil
        second.contentView = host
        try await verify(second, size: CGSize(width: 300, height: 160))
        first.setContentSize(CGSize(width: 500, height: 400))
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.values["size"] == CGSize(width: 150, height: 40))
        #expect(state.values["bounds"] == CGSize(width: 150, height: 40))
    }
    @Test func viewportBoundsClampBothAxesAndUpdateAfterResize() async throws {
        let state = ViewportSizingState()
        let host = NSHostingView(rootView: ViewportBoundsScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 500, height: 400),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        for (width, height) in [(200.0, 120.0), (400.0, 240.0), (100.0, 80.0)] {
            state.width = width; state.height = height
            func clamp(_ value: Double, _ total: Double) -> Double { min(total * 0.75, max(total * 0.5, value)) }
            let expected: [String: CGSize] = [
                "widthLow": CGSize(width: clamp(80, width), height: 8),
                "widthHigh": CGSize(width: clamp(240, width), height: 8),
                "widthConflict": CGSize(width: width * 0.75, height: 8),
                "heightLow": CGSize(width: 8, height: clamp(40, height)),
                "heightHigh": CGSize(width: 8, height: clamp(160, height)),
                "heightConflict": CGSize(width: 8, height: height * 0.75),
                "widthScreenMin": CGSize(width: width, height: 8), "widthScreenMax": CGSize(width: width, height: 8),
                "heightScreenMin": CGSize(width: 8, height: height), "heightScreenMax": CGSize(width: 8, height: height)]
            for _ in 0..<30 {
                host.layoutSubtreeIfNeeded()
                if state.values == expected { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(state.values == expected)
        }
    }
    @Test func viewportDimensionsKeepTheirReferenceInFlexAndGrid() async throws {
        let state = ViewportSizingState()
        let host = NSHostingView(rootView: ViewportLayoutScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 200),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        let expected: [String: CGSize] = ["noShrink": CGSize(width: 100, height: 60),
            "shrink": CGSize(width: 48, height: 60), "shrinkInside": CGSize(width: 48, height: 60),
            "grid": CGSize(width: 100, height: 60), "nativeStackChild": CGSize(width: 100, height: 60)]
        for _ in 0..<30 {
            host.layoutSubtreeIfNeeded()
            if state.values == expected { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(state.values["noShrink"] == expected["noShrink"])
        #expect(state.values["grid"] == expected["grid"])
        #expect(state.values["shrinkInside"] == expected["shrinkInside"])
        #expect(state.values["nativeStackChild"] == expected["nativeStackChild"])
        #expect(state.values["shrink"] == expected["shrink"])
    }
    @Test func viewportDimensionsRetainTheirNativeObserverOutsideSizingAfterResize() async throws {
        let state = ViewportSizingState()
        let host = NSHostingView(rootView: ViewportLayoutScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 500, height: 400),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        for (width, height) in [(200.0, 120.0), (400.0, 240.0), (100.0, 80.0), (80.0, 64.0)] {
            state.width = width; state.height = height
            let preferred = CGSize(width: width * 0.5, height: height * 0.5)
            let allocated = CGSize(width: min(48, preferred.width), height: preferred.height)
            let expected = ["noShrink": preferred, "shrink": allocated, "shrinkInside": allocated,
                "grid": preferred, "nativeStackChild": preferred]
            for _ in 0..<40 {
                host.layoutSubtreeIfNeeded()
                if state.values == expected { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(state.values == expected)
        }
    }

    @Test func viewportDimensionsCanOverflowANarrowParent() async throws {
        let state = ViewportSizingState()
        let host = NSHostingView(rootView: ViewportOverflowScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 200),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        let expected = CGSize(width: 100, height: 60)
        for _ in 0..<30 {
            host.layoutSubtreeIfNeeded()
            if state.measured == expected { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(state.measured == expected)
    }
    @Test func viewportSizingUsesRootBoundsAndUpdatesAfterResize() async throws {
        let state = ViewportSizingState()
        let host = NSHostingView(rootView: ViewportSizingScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 500, height: 400),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        for (width, height) in [(200.0, 120.0), (400.0, 240.0), (100.0, 80.0)] {
            state.width = width; state.height = height
            let expected = CGSize(width: min(160, max(80, width * 0.5)), height: height * 0.25)
            for _ in 0..<30 {
                host.layoutSubtreeIfNeeded()
                if state.measured == expected { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(state.measured == expected)
        }
    }
}
#endif
