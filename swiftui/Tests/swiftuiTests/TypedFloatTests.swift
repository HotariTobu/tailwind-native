import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private func floatDescendants(_ view: NSView) -> [NSView] {
    [view] + view.subviews.flatMap(floatDescendants)
}

@MainActor private final class TypedFloatState: ObservableObject {
    @Published var width: CGFloat = 80
    @Published var clear = true
    @Published var floated = true
    @Published var direction = LayoutDirection.leftToRight
    @Published var side = TW.FloatSide.start
    @Published var pointSize: CGFloat = 20
    @Published var field = "Float"
    @Published var body = String(repeating: "Native 漢字 original paragraph source. ", count: 12)
    var clicks = 0
    var urls: [URL] = []
    var boxes: [Int: CGRect] = [:]
    weak var leadingMarker: NSView?
    weak var trailingMarker: NSView?
}

private final class TypedFloatMarkerView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
private struct TypedFloatMarker: NSViewRepresentable {
    let state: TypedFloatState
    let leading: Bool
    func makeNSView(context: Context) -> NSView {
        let view = TypedFloatMarkerView()
        view.setAccessibilityElement(false)
        if leading { state.leadingMarker = view } else { state.trailingMarker = view }
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}

@MainActor private final class TypedFloatNativeLinkPositive: NSObject, NSTextViewDelegate {
    var urls: [URL] = []
    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        guard let url = link as? URL else { return false }
        urls.append(url)
        return true
    }
}

private struct TypedFloatScene: View {
    @ObservedObject var state: TypedFloatState
    var body: some View {
        let url = URL(string: "https://example.com/original")!
        var rich = AttributedString(state.body)
        rich[rich.startIndex..<rich.index(rich.startIndex, offsetByCharacters: min(6, rich.characters.count))].link = url
        return TW.float(Text(rich).font(.system(size: state.pointSize)), selectable: true) {
            Button("Original action") { state.clicks += 1 }
                .frame(width: state.width, height: 65)
                .background(TypedFloatMarker(state: state, leading: true))
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("typed-float")) }) { state.boxes[0] = $0 }
                .float(state.side, active: state.floated)
            TextField("Original input", text: $state.field).textFieldStyle(.plain)
                .frame(width: 70, height: 24)
                .background(TypedFloatMarker(state: state, leading: false))
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("typed-float")) }) { state.boxes[1] = $0 }
                .floatRight().clearBoth(state.clear)
        }
        .coordinateSpace(name: "typed-float")
        .environment(\.layoutDirection, state.direction)
        .environment(\.openURL, OpenURLAction { url in state.urls.append(url); return .handled })
    }
}

struct TypedFloatTests {
    @Test @MainActor func emptyTypedParagraphKeepsTheOriginalFirstFloatOnItsPhysicalSide() throws {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let state = TypedFloatState()
            let host = NSHostingView(rootView: TW.float(Text(""), selectable: true) {
                Color.clear.frame(width: 70, height: 24)
                    .background(TypedFloatMarker(state: state, leading: false)).floatRight()
            }.environment(\.layoutDirection, direction))
            host.sizingOptions = []
            host.frame = CGRect(x: 0, y: 0, width: 240, height: 100)
            host.layoutSubtreeIfNeeded()
            let marker = try #require(state.trailingMarker)
            let frame = marker.convert(marker.bounds, to: host)
            try #require(abs(frame.minX - 170) < 0.01 && abs(frame.width - 70) < 0.01)
        }
    }

    @Test @MainActor func modernLineReferenceReflowsAndRestoresAtTheSameSourceAndWidth() throws {
        let font = NSFont.systemFont(ofSize: 24)
        let rule = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: .multiple(factor: 1.5)))
        let source = NSAttributedString(string: String(repeating: "A😀日本語 alpha beta gamma ", count: 5),
            attributes: [.font: font, .paragraphStyle: rule, .twNativeModernLineHeight: true])
        let linkedSource = NSTextStorage(attributedString: source)
        let linked = NSLayoutManager(), geometry = TWNativeParagraphLineGeometry()
        linkedSource.addLayoutManager(linked)
        linked.typesetter = TWNativeParagraphTypesetter(geometry: geometry)
        linked.delegate = geometry
        let column = NSTextContainer(size: CGSize(width: 240, height: 2000))
        column.lineFragmentPadding = 0
        linked.addTextContainer(column)
        var initialCharacters: [NSRange] = []
        for (step, rects) in [[], [CGRect(x: 0, y: 0, width: 80, height: 160)], []].enumerated() {
            column.exclusionPaths = rects.map { NSBezierPath(rect: $0) }
            geometry.prepare(source: source, storage: linkedSource, width: column.size.width, padding: 0,
                exclusionPaths: [column.exclusionPaths])
            linked.invalidateLayout(forCharacterRange: NSRange(location: 0, length: source.length), actualCharacterRange: nil)
            let content = NSTextContentStorage(), modern = NSTextLayoutManager()
            content.addTextLayoutManager(modern)
            let box = NSTextContainer(size: column.size)
            box.lineFragmentPadding = 0
            box.exclusionPaths = rects.map { NSBezierPath(rect: $0) }
            modern.textContainer = box
            content.textStorage?.setAttributedString(source)
            modern.ensureLayout(for: content.documentRange)
            var expected: [Int: (NSRange, CGFloat, CGFloat)] = [:]
            modern.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
                let start = content.offset(from: content.documentRange.location, to: fragment.textElement!.elementRange!.location)
                for line in fragment.textLineFragments where line.characterRange.length > 0 {
                    let range = NSRange(location: start + line.characterRange.location, length: line.characterRange.length)
                    expected[range.location] = (range, line.typographicBounds.height, line.glyphOrigin.y)
                }
                return true
            }
            linked.ensureLayout(for: column)
            var actual: [NSRange] = []
            linked.enumerateLineFragments(forGlyphRange: linked.glyphRange(for: column)) { rect, _, _, glyphs, _ in
                let range = linked.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
                actual.append(range)
                guard let reference = expected[range.location] else { Issue.record("Missing independent native line"); return }
                #expect(range == reference.0)
                #expect(abs(rect.height - reference.1) < 0.001)
                #expect(abs(linked.location(forGlyphAt: glyphs.location).y - reference.2) < 0.001)
            }
            #expect(geometry.unmatchedLines.isEmpty)
            if step == 0 { initialCharacters = actual }
            if step == 1 { #expect(actual != initialCharacters) }
            if step == 2 { #expect(actual == initialCharacters) }
            let plan = twNativeParagraphPlan(source, proposal: .init(width: 240, height: nil), count: 1,
                preferredWidth: nil, gap: 0, fill: .auto, exclusionRects: rects)
            #expect(abs(plan.size.height - modern.usageBoundsForTextContainer.maxY) < 0.001)
        }
    }

    @Test @MainActor func nativePlanMeasuresTheSameWholeSourceWithPhysicalExclusions() throws {
        let source = NSAttributedString(string: String(repeating: "Native 漢字 mixed metrics. ", count: 8), attributes: [
            .font: NSFont.systemFont(ofSize: 20), .foregroundColor: NSColor.red,
        ])
        let exclusions = [CGRect(x: 0, y: 0, width: 80, height: 65), CGRect(x: 170, y: 65, width: 70, height: 24)]
        let plan = twNativeParagraphPlan(source, proposal: .init(width: 240, height: nil),
            count: 1, preferredWidth: nil, gap: 0, fill: .auto, exclusionRects: exclusions)
        let view = TWNativeParagraphColumnsView(frame: CGRect(origin: .zero, size: plan.size))
        view.floatExclusionRects = exclusions
        view.committedPlan = plan
        view.update(source: source, font: NSFont.systemFont(ofSize: 20))
        view.layoutSubtreeIfNeeded()
        let editor = try #require(view.textViews.first)
        let container = try #require(editor.textContainer)
        let referenceStorage = NSTextStorage(attributedString: source)
        let referenceManager = NSLayoutManager()
        referenceStorage.addLayoutManager(referenceManager)
        let referenceContainer = NSTextContainer(size: container.size)
        referenceContainer.lineFragmentPadding = 0
        referenceContainer.exclusionPaths = exclusions.map { NSBezierPath(rect: $0) }
        referenceManager.addTextContainer(referenceContainer)
        let referenceEditor = NSTextView(frame: editor.frame, textContainer: referenceContainer)
        referenceEditor.isEditable = false; referenceEditor.isSelectable = true
        referenceEditor.textContainerInset = .zero
        referenceManager.ensureLayout(for: referenceContainer)
        // Native NSTextView resolves font fallback in its own mutable storage; the immutable
        // caller source remains unchanged. Compare with the same independent native control.
        try #require(view.storage.string == source.string)
        try #require(view.storage.isEqual(to: referenceStorage))
        try #require((source.attribute(.font, at: 7, effectiveRange: nil) as? NSFont) == NSFont.systemFont(ofSize: 20))
        try #require(view.manager.textContainers.count == 1 && view.textViews.count == 1)
        var lineRects: [CGRect] = []
        view.manager.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: view.manager.numberOfGlyphs)) {
            _, used, _, _, _ in lineRects.append(used)
        }
        try #require(lineRects.count > 4)
        try #require(lineRects[0].minX >= 80)
        try #require(lineRects[3].minX < 80)
        try #require(lineRects.allSatisfy { line in !exclusions.contains { $0.intersects(line.insetBy(dx: 0.1, dy: 0.1)) } })
        let actual = view.manager.usedRect(for: container)
        try #require(abs(actual.maxY - plan.size.height) < 0.01)
        try #require(abs(container.size.width - 240) < 0.01)
        try #require(editor.isSelectable && !editor.isEditable)
    }
}

extension NativeControlTests {
    @Test func typedFloatKeepsOriginalInputWholeSourceLinksAndNativeSelection() async throws {
        try await withNativeApplication(testName: "typedFloatKeepsOriginalInputWholeSourceLinksAndNativeSelection") {
            let state = TypedFloatState()
            let controller = NSHostingController(rootView: TypedFloatScene(state: state))
            controller.sizingOptions = []
            let host = controller.view
            host.frame = CGRect(x: 0, y: 0, width: 240, height: 1000)
            let container = NSView(frame: CGRect(x: 0, y: 0, width: 500, height: 1000))
            container.addSubview(host)
            let positiveURL = URL(string: "https://example.com/native-positive")!
            let positiveStorage = NSTextStorage(attributedString: NSAttributedString(string: "Native positive link",
                attributes: [.font: NSFont.systemFont(ofSize: 20), .link: positiveURL]))
            let positiveManager = NSLayoutManager()
            positiveStorage.addLayoutManager(positiveManager)
            let positiveBox = NSTextContainer(size: CGSize(width: 220, height: 100))
            positiveBox.lineFragmentPadding = 0
            positiveBox.widthTracksTextView = false; positiveBox.heightTracksTextView = false
            positiveManager.addTextContainer(positiveBox)
            let positive = NSTextView(frame: CGRect(x: 260, y: 20, width: 220, height: 100), textContainer: positiveBox)
            positive.isEditable = false; positive.isSelectable = true
            positive.isHorizontallyResizable = false; positive.isVerticallyResizable = false
            positive.textContainerInset = .zero
            let positiveDelegate = TypedFloatNativeLinkPositive()
            positive.delegate = positiveDelegate
            container.addSubview(positive)
            let window = NSWindow(contentRect: container.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = container
            window.makeKeyAndOrderFront(nil)
            NSApplication.shared.activate(ignoringOtherApps: true)
            defer { window.close() }
            @MainActor func settle() async throws {
                for _ in 0..<12 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
            }
            var linkEvent = 10
            @MainActor func clickOriginalLink(_ view: NSTextView, manager: NSLayoutManager, box: NSTextContainer) async throws {
                manager.ensureLayout(for: box)
                let glyphs = manager.glyphRange(forCharacterRange: NSRange(location: 0, length: 1), actualCharacterRange: nil)
                let bounds = manager.boundingRect(forGlyphRange: glyphs, in: box)
                try #require(!bounds.isEmpty)
                let local = NSPoint(x: view.textContainerOrigin.x + bounds.midX, y: view.textContainerOrigin.y + bounds.midY)
                let point = view.convert(local, to: nil)
                let hit = container.hitTest(container.superview?.convert(point, from: nil) ?? point)
                try #require(hit.map { $0 === view || $0.isDescendant(of: view) } == true,
                    "The original native link view must receive actual hit testing")
                func event(_ type: NSEvent.EventType) throws -> NSEvent {
                    linkEvent += 1
                    return try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil, eventNumber: linkEvent, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
                }
                NSApplication.shared.sendEvent(try event(.mouseMoved))
                let down = try event(.leftMouseDown), up = try event(.leftMouseUp)
                NSApplication.shared.postEvent(up, atStart: true)
                NSApplication.shared.sendEvent(down)
                try await settle()
            }
            try await settle()
            try #require(window.isKeyWindow && NSApplication.shared.isActive)
            let native = try #require(floatDescendants(host).compactMap { $0 as? TWNativeParagraphColumnsView }.first)
            let body = try #require(native.textViews.first)
            let storage = native.storage
            let manager = native.manager
            let field = try #require(floatDescendants(host).compactMap { $0 as? NSTextField }.first { $0.stringValue == "Float" })
            try #require(body.string == state.body && body.isSelectable && !body.isEditable)
            try #require(body.accessibilityRole() == .textArea)
            try #require(body.accessibilityValue() == state.body)
            let link = try #require(storage.attribute(.link, at: 0, effectiveRange: nil) as? URL)
            try #require(link == URL(string: "https://example.com/original"))
            body.setSelectedRange(NSRange(location: 7, length: 8))
            let selected = body.selectedRange()
            try #require(window.makeFirstResponder(body))
            var cases: [(CGFloat, Bool, LayoutDirection, CGFloat, TW.FloatSide)] = []
            for direction in [LayoutDirection.leftToRight, .rightToLeft] {
                for side in [TW.FloatSide.left, .right, .start, .end] {
                    cases.append((direction == .leftToRight ? 90 : 70, true, direction,
                        direction == .leftToRight ? 20 : 24, side))
                }
            }
            cases.append((80, false, .leftToRight, 20, .start))
            for (width, clear, direction, pointSize, side) in cases {
                state.width = width; state.clear = clear; state.direction = direction; state.pointSize = pointSize; state.side = side
                try await settle()
                try #require(native.storage === storage && native.manager === manager && native.textViews.first === body)
                try #require(body.string == state.body && body.selectedRange() == selected && window.firstResponder === body)
                let resolvedFont = try #require(storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
                try #require(abs(resolvedFont.pointSize - pointSize) < 0.01)
                try #require(floatDescendants(host).contains { $0 === field })
                let first = manager.lineFragmentUsedRect(forGlyphAt: 0, effectiveRange: nil)
                let leadingBox = try #require(state.boxes[0]), trailingBox = try #require(state.boxes[1])
                let left = side == .left || side == .start && direction == .leftToRight || side == .end && direction == .rightToLeft
                let leadingNative = try #require(state.leadingMarker)
                let trailingNative = try #require(state.trailingMarker)
                let bodyWindow = body.convert(body.bounds, to: nil)
                let nativeLeading = leadingNative.convert(leadingNative.bounds, to: nil)
                let nativeTrailing = trailingNative.convert(trailingNative.bounds, to: nil)
                let nativeInput = field.convert(field.bounds, to: nil)
                // CSS 2.2 §9.5: floats leave normal flow; clear:both moves below earlier floats.
                try #require(abs(leadingBox.minX - (left ? 0 : 240 - width)) < 0.01)
                try #require(abs(trailingBox.minX - 170) < 0.01)
                try #require(abs(trailingBox.minY - (clear ? leadingBox.maxY : 0)) < 0.01)
                try #require(abs(nativeLeading.minX - bodyWindow.minX - leadingBox.minX) < 0.01)
                try #require(abs(nativeTrailing.minX - bodyWindow.minX - 170) < 0.01)
                try #require(abs(nativeInput.midX - nativeTrailing.midX) < 0.01)
                if left { try #require(first.minX >= width - 0.5) }
                else { try #require(first.maxX <= 240 - width + 0.5) }
                let used = manager.usedRect(for: try #require(body.textContainer))
                let plan = try #require(native.committedPlan)
                try #require(abs(used.maxY - plan.size.height) < 0.01)
                let installed = try #require(body.textContainer).exclusionPaths.map(\.bounds)
                for probeWidth in [CGFloat(0), 120, 480] {
                    _ = controller.sizeThatFits(in: CGSize(width: probeWidth, height: 1000))
                    try #require(try #require(native.committedPlan).size.width == 240,
                        "Measurement proposals must not commit display geometry")
                    try #require(try #require(body.textContainer).exclusionPaths.map(\.bounds) == installed)
                }
            }
            let point = field.convert(NSPoint(x: field.bounds.midX, y: field.bounds.midY), to: nil)
            let hit = host.hitTest(host.superview?.convert(point, from: nil) ?? point)
            try #require(hit.map { $0 === field || $0.isDescendant(of: field) } == true)
            let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            let up = try #require(NSEvent.mouseEvent(with: .leftMouseUp, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 2, clickCount: 1, pressure: 0))
            NSApplication.shared.postEvent(up, atStart: true)
            NSApplication.shared.sendEvent(down)
            try await settle()
            let editor = try #require(field.currentEditor() as? NSTextView)
            editor.setMarkedText("浮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 0, length: 0))
            let marked = editor.markedRange()
            state.clear = true; state.width = 100
            try await settle()
            try #require(field.currentEditor() === editor && editor.markedRange() == marked && window.firstResponder === editor)
            try #require(native.textViews.first === body && native.storage === storage && body.selectedRange() == selected)
            editor.insertText("確", replacementRange: marked)
            try await settle()
            try #require(state.field.contains("確"))
            try #require(state.urls.isEmpty)
            state.body = "Hi"; try await settle()
            try #require(native.textViews.first === body && floatDescendants(host).contains { $0 === field })
            let floatBottom = try #require(state.boxes.values.map(\.maxY).max())
            let short = controller.sizeThatFits(in: CGSize(width: 240, height: 1000))
            try #require(abs(short.height - floatBottom) < 0.01, "Container height must include actual floats even for short text")
            for active in [false, true] {
                state.floated = active; try await settle()
                try #require(native.textViews.first === body && native.storage === storage)
                try #require(floatDescendants(host).contains { $0 === field })
                let first = manager.lineFragmentUsedRect(forGlyphAt: 0, effectiveRange: nil)
                try #require(active ? first.minX >= state.width - 0.5 : first.minX < 0.5)
            }
            try await clickOriginalLink(positive, manager: positiveManager, box: positiveBox)
            try #require(positiveDelegate.urls == [positiveURL], "The independent ordinary native URL click must work first")
            try await clickOriginalLink(body, manager: manager, box: try #require(body.textContainer))
            try #require(state.urls == [link], "The original native paragraph must route the real link event to openURL")
        }
    }
}
#endif
