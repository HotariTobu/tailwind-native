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

private struct ElementLeafBitmap {
    let size: CGSize
    let raw: Data
    let rgba: [UInt8]

    func pixel(x: Int, y: Int) -> ArraySlice<UInt8> {
        let index = (y * Int(size.width) + x) * 4
        return rgba[index..<(index + 4)]
    }
}

@MainActor private func elementLeafBitmap(_ host: NSView) throws -> ElementLeafBitmap {
    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: bitmap)
    let image = try #require(bitmap.cgImage)
    let raw = try #require(image.dataProvider?.data) as Data
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try #require(CGContext(data: nil, width: image.width, height: image.height,
        bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let size = CGSize(width: image.width, height: image.height)
    let bounds = CGRect(origin: .zero, size: size)
    context.clear(bounds)
    context.draw(image, in: bounds)
    let data = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
    return withExtendedLifetime(context) {
        ElementLeafBitmap(size: size, raw: raw,
            rgba: Array(UnsafeBufferPointer(start: data, count: context.bytesPerRow * image.height)))
    }
}

@MainActor private func elementLeafPaintDifference(_ observed: ElementLeafBitmap, _ reference: ElementLeafBitmap,
    uncut: ElementLeafBitmap, name: String, hostSize: CGSize, browser: Path) throws -> String {
    try #require(observed.size == reference.size && observed.size == uncut.size)
    let width = Int(observed.size.width), height = Int(observed.size.height)
    let scaleX = observed.size.width / hostSize.width, scaleY = observed.size.height / hostSize.height
    var bounds = CGRect.null
    var first = "none"
    var differences = 0, insideDifferences = 0, referenceClipped = 0, observedClipped = 0
    for y in 0..<height {
        for x in 0..<width {
            let actual = observed.pixel(x: x, y: y)
            let expected = reference.pixel(x: x, y: y)
            let original = uncut.pixel(x: x, y: y)
            let logical = CGPoint(x: (CGFloat(x) + 0.5) / scaleX - 20, y: (CGFloat(y) + 0.5) / scaleY - 20)
            if !browser.contains(logical) {
                if original != expected { referenceClipped += 1 }
                if original != actual { observedClipped += 1 }
            }
            guard actual != expected else { continue }
            if differences == 0 {
                first = "\(x),\(y) logical=\(logical) actual=\(Array(actual)) ref=\(Array(expected)) uncut=\(Array(original))"
            }
            differences += 1
            if browser.contains(logical) { insideDifferences += 1 }
            bounds = bounds.union(CGRect(x: x, y: y, width: 1, height: 1))
        }
    }
    return "\(name): size=\(observed.size) scale=\(scaleX),\(scaleY) rawEqual=\(observed.raw == reference.raw)"
        + " RGBA diff=\(differences) inside=\(insideDifferences) bounds=\(bounds) first=\(first)"
        + " outsideChanges reference=\(referenceClipped) observed=\(observedClipped)"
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

    @Test func framedNativeControlCornerLeavesNativeOverlayPaintUnclipped() throws {
        let field = TextField("Field", text: .constant("Original")).textFieldStyle(.roundedBorder)
        let marker = Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: 8, height: 8)
        let framed = field.frame(width: 100, height: 100)
        let reference = framed.clipShape(ElementBrowserCornerShape())
            .overlay(alignment: .topLeading) { marker }
        let actuals = [
            AnyView(framed.overlay(alignment: .topLeading) { marker }.roundedTL(80.0)),
            AnyView(field.overlay(alignment: .topLeading) { marker }
                .frame(width: 100, height: 100, alignment: .topLeading).roundedTL(80.0)),
        ]
        let expected = try pixel(reference, x: 3, y: 3)
        #expect(expected == [0, 0, 255, 255])
        for actual in actuals {
            let raster = try renderedImage(actual)
            #expect(raster.width == 100 && raster.height == 100)
            #expect(try pixel(image: raster, x: 3, y: 3) == expected)
        }
    }

    @Test func primitiveAndNativeFieldContentShapeUsesActualEventsWithTheBrowserCornerBoundary() async throws {
        try await withNativeApplication(testName: "primitiveAndNativeFieldContentShapeUsesActualEventsWithTheBrowserCornerBoundary") {
            let pixels = try renderedImage(Color.black.frame(width: 100, height: 100))
            let primitives = [AnyView(Color.black.frame(width: 100, height: 100)),
                AnyView(Image(decorative: pixels, scale: 1))]
            // Apply the utility before erasing the original native source.
            let projected = [AnyView(Color.black.frame(width: 100, height: 100).roundedTL(80.0)),
                AnyView(Image(decorative: pixels, scale: 1).roundedTL(80.0))]
            let originalField = TextField("Field", text: .constant("Original")).textFieldStyle(.roundedBorder)
                .frame(width: 100, height: 100)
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
            for index in primitives.indices {
                for candidate in [false, true] {
                    let counter = ElementLeafTapCount()
                    let reference = AnyView(primitives[index].clipShape(ElementBrowserCornerShape())
                        .contentShape(.interaction, ElementBrowserCornerShape()))
                    let foreground = candidate ? projected[index] : reference
                    let (host, window) = try await mount(foreground.onTapGesture { counter.value += 1 }
                        .padding(20).background(.white).allowsWindowActivationEvents(true))
                    defer { window.close() }
                    var expectedCount = 0
                    for sample in points {
                        try await click(sample.0, in: host, window: window)
                        if sample.1 { expectedCount += 1 }
                        try #require(counter.value == expectedCount,
                            "primitive \(index), candidate \(candidate), sample \(sample.0)")
                    }
                }
            }

            @MainActor func findField(in view: NSView) -> [NSTextField] {
                if let field = view as? NSTextField, field.isEditable { return [field] }
                return view.subviews.flatMap { findField(in: $0) }
            }
            @MainActor func field(in host: NSView) throws -> NSTextField {
                let fields = findField(in: host)
                try #require(fields.count == 1)
                let field = try #require(fields.first)
                try #require(field.isEnabled && field.stringValue == "Original")
                return field
            }
            @MainActor func logicalFrame(of field: NSTextField, in host: NSView) -> CGRect {
                let rect = field.convert(field.bounds, to: host)
                let top = host.isFlipped ? rect.minY : host.bounds.height - rect.maxY
                return CGRect(x: rect.minX - 20, y: top - 20, width: rect.width, height: rect.height)
            }
            @MainActor func checkFieldClick(_ point: CGPoint, expected: Bool, host: NSView,
                window: NSWindow, original: NSTextField, label: String) async throws {
                try #require(window.makeFirstResponder(nil))
                try #require(original.currentEditor() == nil)
                try await click(point, in: host, window: window)
                let currentField = try field(in: host)
                try #require(currentField === original)
                let editor = original.currentEditor() as? NSTextView
                if expected {
                    let editor = try #require(editor, "\(label) \(point) did not start native editing")
                    try #require(window.firstResponder === editor && editor.string == "Original")
                } else {
                    try #require(editor == nil, "\(label) \(point) unexpectedly started native editing")
                }
                try #require(window.makeFirstResponder(nil))
                try #require(original.currentEditor() == nil)
            }

            let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
            let browser = ElementBrowserCornerShape().path(in: bounds)
            let uncutFieldPaint: ElementLeafBitmap
            let fieldFrame: CGRect
            let outside: CGPoint
            let inside: CGPoint
            do {
                let (host, window) = try await mount(originalField.padding(20).background(.white)
                    .allowsWindowActivationEvents(true))
                defer { window.close() }
                let original = try field(in: host)
                try #require(window.makeFirstResponder(nil))
                try #require(original.currentEditor() == nil)
                uncutFieldPaint = try elementLeafBitmap(host)
                fieldFrame = logicalFrame(of: original, in: host)
                // A TextField's native editable bounds are shorter than its
                // 100-point SwiftUI frame. Probe both sides of the curve
                // within the actual AppKit field, away from its own border.
                let usable = fieldFrame.intersection(bounds).insetBy(dx: 3, dy: 3)
                try #require(!usable.isEmpty && usable.width >= 2 && usable.height >= 2,
                    "Native editable frame: \(fieldFrame)")
                let xRange = Int(ceil(usable.minX))...Int(floor(usable.maxX))
                let yRange = Int(ceil(usable.minY))...Int(floor(usable.maxY))
                let rows = yRange.map { y in xRange.map { CGPoint(x: $0, y: y) } }
                let row = try #require(rows.first { row in
                    row.contains { !browser.contains($0) } && row.contains { browser.contains($0) }
                }, "The curve must cross the editable frame \(fieldFrame)")
                outside = try #require(row.first { !browser.contains($0) })
                inside = try #require(row.first {
                    $0.x >= outside.x + 12 && browser.contains(CGPoint(x: $0.x - 3, y: $0.y))
                })
                for point in [outside, inside] {
                    try await checkFieldClick(point, expected: true, host: host, window: window,
                        original: original, label: "Unclipped field \(fieldFrame)")
                }
            }
            let reference = originalField.clipShape(ElementBrowserCornerShape())
                .contentShape(.interaction, ElementBrowserCornerShape())
            let candidates = [AnyView(reference), AnyView(originalField.roundedTL(80.0))]
            let intrinsicPaint: ElementLeafBitmap
            do {
                let intrinsic = TextField("Field", text: .constant("Original")).textFieldStyle(.roundedBorder)
                    .clipShape(ElementBrowserCornerShape()).frame(width: 100, height: 100)
                let (host, window) = try await mount(intrinsic.padding(20).background(.white)
                    .allowsWindowActivationEvents(true))
                defer { window.close() }
                let original = try field(in: host)
                try #require(window.makeFirstResponder(nil))
                try #require(original.currentEditor() == nil)
                try #require(logicalFrame(of: original, in: host) == fieldFrame)
                intrinsicPaint = try elementLeafBitmap(host)
            }
            var referencePaint: ElementLeafBitmap?
            for (index, candidate) in candidates.enumerated() {
                let (host, window) = try await mount(candidate.padding(20).background(.white)
                    .allowsWindowActivationEvents(true))
                defer { window.close() }
                let original = try field(in: host)
                try #require(window.makeFirstResponder(nil))
                try #require(original.currentEditor() == nil)
                let painted = try elementLeafBitmap(host)
                let frame = logicalFrame(of: original, in: host)
                let frameMatches = frame == fieldFrame
                #expect(frameMatches, "Native editable frame changed: \(frame) vs \(fieldFrame)")
                var paintMatches = true
                if let expected = referencePaint {
                    paintMatches = painted.raw == expected.raw
                    for (label, comparator) in [("browser", expected), ("intrinsic", intrinsicPaint),
                        ("uncut", uncutFieldPaint)] {
                        let difference = try elementLeafPaintDifference(painted, comparator, uncut: uncutFieldPaint,
                            name: "utility vs \(label)", hostSize: host.bounds.size, browser: browser)
                        FileHandle.standardError.write(Data(("CORNER_FIELD_PAINT " + difference + "\n").utf8))
                    }
                    #expect(paintMatches, "Product and native browser corner paint differ")
                } else {
                    try #require(painted.raw != uncutFieldPaint.raw,
                        "The independent native field paint must actually intersect the browser corner mask")
                    referencePaint = painted
                }
                var hitsMatch = true
                for (point, expected) in [(inside, true), (outside, false)] {
                    do {
                        try await checkFieldClick(point, expected: expected, host: host, window: window,
                            original: original, label: "Rounded field \(index) \(frame)")
                        FileHandle.standardError.write(Data(
                            "CORNER_FIELD_HIT index=\(index) point=\(point) expected=\(expected) pass=true\n".utf8))
                    } catch {
                        hitsMatch = false
                        FileHandle.standardError.write(Data(
                            "CORNER_FIELD_HIT index=\(index) point=\(point) expected=\(expected) pass=false error=\(error)\n".utf8))
                    }
                }
                // The fixture child must return a nonzero exit even for a
                // nonthrowing paint issue or a caught click issue.
                try #require(frameMatches && paintMatches && hitsMatch)
            }
        }
    }
}
#endif
