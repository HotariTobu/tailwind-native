import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

private struct ElementBrowserCornerShape: Shape {
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func path(in rect: CGRect) -> Path {
        twElementDecorationContour(rect, corners: [TW.Radius(80), .none, .none, .none])
    }
}
@MainActor private final class ElementLeafTapCount { var value = 0 }

@MainActor private func elementLeafBitmap(_ host: NSView) throws -> Data {
    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: bitmap)
    let image = try #require(bitmap.cgImage)
    return try #require(image.dataProvider?.data) as Data
}

@MainActor struct ElementLeafCornerTests {
    @Test func nativePartialCornerProjectionHasTheSameInteriorAsTheBrowserCommonContour() throws {
        let records = [TWCornerDeclaration(target: .tl, radius: TW.Radius(80))]
        let native = TWCornerShape(records, direction: .leftToRight).path(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        let common = ElementBrowserCornerShape().path(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        let samples: [(CGPoint, Bool)] = [(CGPoint(x: 15, y: 30), false), (CGPoint(x: 30, y: 15), false),
            (CGPoint(x: 15, y: 45), true), (CGPoint(x: 40, y: 40), true), (CGPoint(x: 90, y: 10), true)]
        for (point, expected) in samples {
            #expect(common.contains(point) == expected)
            #expect(native.contains(point) == expected)
        }
        let pixels = try renderedImage(Color.black.frame(width: 100, height: 100))
        let image = Image(decorative: pixels, scale: 1)
        let actuals = [AnyView(Color.black.frame(width: 100, height: 100).roundedTL(80.0)),
            AnyView(image.roundedTL(80.0))]
        for actual in actuals {
            let raster = try renderedImage(actual.background(.white))
            for (point, expected) in samples {
                let color = try pixel(image: raster, x: Int(point.x), y: Int(point.y))
                #expect(color == (expected ? [0, 0, 0, 255] : [255, 255, 255, 255]))
            }
        }
    }

    @Test func primitiveAndNativeFieldContentShapeUsesActualEventsWithTheBrowserCornerBoundary() async throws {
        try await withNativeApplication(testName: "primitiveAndNativeFieldContentShapeUsesActualEventsWithTheBrowserCornerBoundary") {
            let pixels = try renderedImage(Color.black.frame(width: 100, height: 100))
            let primitives: [AnyView] = [AnyView(Color.black.frame(width: 100, height: 100)),
                AnyView(Image(decorative: pixels, scale: 1)),
                AnyView(TextField("Field", text: .constant("Original")).textFieldStyle(.roundedBorder)
                    .frame(width: 100, height: 100))]
            // The primitive is decorated before erasure; this parallel array keeps
            // the actual public native-source projection route under test.
            let projected: [AnyView] = [AnyView(Color.black.frame(width: 100, height: 100).roundedTL(80.0)),
                AnyView(Image(decorative: pixels, scale: 1).roundedTL(80.0)),
                AnyView(TextField("Field", text: .constant("Original")).textFieldStyle(.roundedBorder)
                    .frame(width: 100, height: 100).roundedTL(80.0))]
            let points: [(CGPoint, Bool)] = [(CGPoint(x: 15, y: 30), false), (CGPoint(x: 30, y: 15), false),
                (CGPoint(x: 15, y: 45), true), (CGPoint(x: 50, y: 50), true)]
            @MainActor func mount<Content: View>(_ content: Content) async throws -> (NSHostingView<Content>, NSWindow) {
                let host = NSHostingView(rootView: content)
                let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 140, height: 140),
                    styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = host
                NSApplication.shared.activate()
                window.makeKeyAndOrderFront(nil)
                var ready = false
                defer { if !ready { window.close() } }
                for _ in 0..<20 {
                    if window.isKeyWindow { break }
                    try await Task.sleep(for: .milliseconds(50))
                }
                try #require(window.isKeyWindow, "The event fixture needs a key window")
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(40))
                host.layoutSubtreeIfNeeded()
                try #require(host.bounds.size == CGSize(width: 140, height: 140))
                ready = true
                return (host, window)
            }
            var eventNumber = 0
            @MainActor func click(_ logical: CGPoint, in host: NSView, window: NSWindow) async throws {
                try #require(window.isKeyWindow)
                let x = logical.x + 20, y = logical.y + 20
                let local = CGPoint(x: x, y: host.isFlipped ? y : host.bounds.height - y)
                let point = host.convert(local, to: nil)
                let time = ProcessInfo.processInfo.systemUptime
                @MainActor func event(_ type: NSEvent.EventType, delay: TimeInterval) throws -> NSEvent {
                    eventNumber += 1
                    return try #require(NSEvent.mouseEvent(with: type, location: point,
                        modifierFlags: [], timestamp: time + delay, windowNumber: window.windowNumber, context: nil,
                        eventNumber: eventNumber, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
                }
                let down = try event(.leftMouseDown, delay: 0)
                let up = try event(.leftMouseUp, delay: 0.04)
                // A native mouse-down can enter a tracking loop on this
                // thread. Put the complete pair in AppKit's queue so that
                // loop can consume the up without another MainActor callback.
                let application = NSApplication.shared
                try #require(application.isRunning)
                application.postEvent(down, atStart: false)
                application.postEvent(up, atStart: false)
                try await Task.sleep(for: .milliseconds(90))
            }

            // Prove the same primitive and former failing point receive a real
            // click through this fixture before judging either corner shape.
            do {
                let taps = ElementLeafTapCount()
                let (host, window) = try await mount(primitives[0].onTapGesture { taps.value += 1 }
                    .padding(20).background(.white).allowsWindowActivationEvents(true))
                defer { window.close() }
                try await click(CGPoint(x: 15, y: 45), in: host, window: window)
                try #require(taps.value == 1, "Unclipped native color must receive the calibration click")
            }
            let (uncutHost, uncutWindow) = try await mount(primitives[2].padding(20).background(.white))
            let uncutFieldPaint: Data
            do {
                defer { uncutWindow.close() }
                uncutFieldPaint = try elementLeafBitmap(uncutHost)
            }
            for index in primitives.indices {
                var referenceFieldPaint: Data?
                for candidate in [false, true] {
                    let counter = ElementLeafTapCount()
                    let reference = AnyView(primitives[index].clipShape(ElementBrowserCornerShape())
                        .contentShape(.interaction, ElementBrowserCornerShape()))
                    let foreground = candidate ? projected[index] : reference
                    let (host, window) = try await mount(foreground.onTapGesture { counter.value += 1 }
                        .padding(20).background(.white).allowsWindowActivationEvents(true))
                    defer { window.close() }
                    if index == 2 {
                        let painted = try elementLeafBitmap(host)
                        if let expected = referenceFieldPaint { try #require(painted == expected) }
                        else {
                            try #require(painted != uncutFieldPaint,
                                "The independent native field paint must actually intersect the browser corner mask")
                            referenceFieldPaint = painted
                        }
                    }
                    var expectedCount = 0
                    for sample in points {
                        try await click(sample.0, in: host, window: window)
                        if sample.1 { expectedCount += 1 }
                        try #require(counter.value == expectedCount,
                            "primitive \(index), candidate \(candidate), sample \(sample.0)")
                    }
                }
            }
        }
    }
}
#endif
