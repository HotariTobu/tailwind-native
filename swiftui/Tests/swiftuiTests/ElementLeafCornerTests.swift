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
            let uncutHost = NSHostingView(rootView: primitives[2].padding(20).background(.white))
            let uncutWindow = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 140, height: 140),
                styleMask: [.titled], backing: .buffered, defer: false)
            uncutWindow.isReleasedWhenClosed = false
            uncutWindow.contentView = uncutHost
            uncutWindow.makeKeyAndOrderFront(nil)
            uncutHost.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            let uncutFieldPaint = try elementLeafBitmap(uncutHost)
            uncutWindow.close()
            for index in primitives.indices {
                var referenceFieldPaint: Data?
                for candidate in [false, true] {
                    let counter = ElementLeafTapCount()
                    let reference = AnyView(primitives[index].clipShape(ElementBrowserCornerShape())
                        .contentShape(.interaction, ElementBrowserCornerShape()))
                    let foreground = candidate ? projected[index] : reference
                    let host = NSHostingView(rootView: foreground.onTapGesture { counter.value += 1 }
                        .padding(20).background(.white))
                    let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 140, height: 140),
                        styleMask: [.titled], backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false
                    window.contentView = host
                    window.makeKeyAndOrderFront(nil)
                    defer { window.close() }
                    host.layoutSubtreeIfNeeded()
                    try await Task.sleep(for: .milliseconds(30))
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
                    for (offset, sample) in points.enumerated() {
                        let logical = CGPoint(x: sample.0.x + 20, y: sample.0.y + 20)
                        let local = CGPoint(x: logical.x, y: host.isFlipped ? logical.y : host.bounds.height - logical.y)
                        let point = host.convert(local, to: nil)
                        let time = ProcessInfo.processInfo.systemUptime + Double(offset) * (NSEvent.doubleClickInterval + 0.1)
                        let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point,
                            modifierFlags: [], timestamp: time, windowNumber: window.windowNumber, context: nil,
                            eventNumber: 1, clickCount: 1, pressure: 1))
                        let up = try #require(NSEvent.mouseEvent(with: .leftMouseUp, location: point,
                            modifierFlags: [], timestamp: time + 0.01, windowNumber: window.windowNumber, context: nil,
                            eventNumber: 2, clickCount: 1, pressure: 0))
                        NSApplication.shared.postEvent(up, atStart: true)
                        NSApplication.shared.sendEvent(down)
                        while let pending = NSApplication.shared.nextEvent(matching: .leftMouseUp, until: .distantPast,
                            inMode: .default, dequeue: true) { window.sendEvent(pending) }
                        try await Task.sleep(for: .milliseconds(20))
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
