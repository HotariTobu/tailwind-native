import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import ApplicationServices
import Combine

private struct ElementCarrierReferenceShape: Shape {
    let radius: Double
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func path(in rect: CGRect) -> Path {
        twElementDecorationContour(rect, corners: [TW.Radius(radius), .none, .none, .none])
    }
}
@MainActor private final class ElementCarrierInputState: ObservableObject {
    @Published var radius = 0.0
    @Published var text = "Kept"
    var producers = 0
    var appearances = 0
}
@MainActor private final class ElementCarrierProducer: ObservableObject {
    init(state: ElementCarrierInputState) { state.producers += 1 }
}
@MainActor private struct ElementCarrierSourceModifier: ViewModifier {
    let state: ElementCarrierInputState
    @StateObject private var producer: ElementCarrierProducer
    init(state: ElementCarrierInputState) {
        self.state = state
        _producer = StateObject(wrappedValue: ElementCarrierProducer(state: state))
    }
    func body(content: Content) -> some View {
        let _ = producer
        content.onAppear { state.appearances += 1 }
    }
}
@MainActor private struct ElementCarrierInputScene: View {
    @ObservedObject var state: ElementCarrierInputState
    let kind: Int
    let candidate: Bool
    @ViewBuilder private func decorated<V: View>(_ source: V) -> some View {
        if candidate { source.roundedTL(state.radius) }
        else { source.clipShape(ElementCarrierReferenceShape(radius: state.radius)) }
    }
    var body: some View {
        let field = TextField("Original", text: $state.text).textFieldStyle(.plain)
            .frame(width: 160, height: 100).accessibilityIdentifier("rounded-overlay-field")
            .modifier(ElementCarrierSourceModifier(state: state))
        Group {
            switch kind {
            case 0: decorated(field.grow())
            case 1: decorated(field.gridItem())
            case 2: decorated(field.fieldSizing(.fixed))
            default: decorated(field.caret(.red))
            }
        }.padding(20).background(.white)
    }
}
private func elementCarrierFields(_ view: NSView) -> [NSTextField] {
    if let field = view as? NSTextField, field.isEditable, field.placeholderString == "Original" { return [field] }
    return view.subviews.flatMap(elementCarrierFields)
}

@MainActor struct ElementKnownCarrierCornerTests {
    @Test func knownCarrierProjectionKeepsNativeLeafPaintWithoutInspectingAnyBody() async throws {
        try await withNativeApplication(testName: "knownCarrierProjectionKeepsNativeLeafPaintWithoutInspectingAnyBody") {
            let shape = ElementCarrierReferenceShape(radius: 80)
            let base = Color.black.frame(width: 100, height: 100)
            let native = Color.black.clipShape(shape).frame(width: 100, height: 100)
            let candidates = [AnyView(base.grow().roundedTL(80.0)), AnyView(base.gridItem().roundedTL(80.0)),
                AnyView(base.fieldSizing(.fixed).roundedTL(80.0)), AnyView(base.caret(.red).roundedTL(80.0))]
            let references = [AnyView(native.grow()), AnyView(native.gridItem()),
                AnyView(native.fieldSizing(.fixed)), AnyView(native.caret(.red))]
            for index in candidates.indices {
                var expected: CGImage?
                for candidate in [false, true] {
                    let view = candidate ? candidates[index] : references[index]
                    let host = NSHostingView(rootView: view.padding(20).background(.white))
                    let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 140, height: 140),
                        styleMask: [.titled], backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
                    defer { window.close() }
                    host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(30)); host.layoutSubtreeIfNeeded()
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let raster = try #require(bitmap.cgImage)
                    if let reference = expected {
                        try #require(raster.width == reference.width && raster.height == reference.height)
                        for x in [35, 60, 110] { for y in [35, 50, 65, 110] {
                            let px = Int(CGFloat(x) * CGFloat(raster.width) / host.bounds.width)
                            let py = Int(CGFloat(y) * CGFloat(raster.height) / host.bounds.height)
                            let actualColor = try pixel(image: raster, x: px, y: py)
                            let nativeColor = try pixel(image: reference, x: px, y: py)
                            try #require(actualColor == nativeColor)
                        } }
                    } else {
                        let centerX = Int(70 * CGFloat(raster.width) / host.bounds.width)
                        let centerY = Int(70 * CGFloat(raster.height) / host.bounds.height)
                        let center = try pixel(image: raster, x: centerX, y: centerY)
                        try #require(center == [0, 0, 0, 255],
                            "Independent native carrier \(index) must actually paint its foreground")
                        expected = raster
                    }
                }
            }
        }
    }

    @Test func knownCarrierRebindingRetainsOriginalInputStateCompositionAndNativeAccessibility() async throws {
        try await withNativeApplication(testName: "knownCarrierRebindingRetainsOriginalInputStateCompositionAndNativeAccessibility") {
            for kind in 0..<4 {
                var nativeFrame: CGRect?, nativeAXFrame: CGRect?, nativeMarkedValue: String?
                for candidate in [false, true] {
                    let state = ElementCarrierInputState()
                    let host = NSHostingView(rootView: ElementCarrierInputScene(state: state, kind: kind, candidate: candidate))
                    let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 200, height: 140),
                        styleMask: [.titled], backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
                    defer { window.close() }
                    host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(30)); host.layoutSubtreeIfNeeded()
                    let field = try #require(elementCarrierFields(host).first)
                    let frame = field.convert(field.bounds, to: nil)
                    if let expected = nativeFrame { try #require(frame == expected) } else { nativeFrame = frame }
                    let ax = CornerAXReader(), pid = ProcessInfo.processInfo.processIdentifier
                    let initial = await ax.snapshot(pid: pid)
                    try #require(initial.status == 0 && initial.count == 1 && initial.role == kAXTextFieldRole as String && initial.value == "Kept")
                    if let expected = nativeAXFrame { try #require(initial.frame == expected) } else { nativeAXFrame = initial.frame }
                    try #require(window.makeFirstResponder(field))
                    let editor = try #require(field.currentEditor() as? NSTextView), context = try #require(editor.inputContext)
                    editor.setSelectedRange(NSRange(location: 1, length: 2))
                    editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
                    try #require(editor.string == "K仮t")
                    let selection = editor.selectedRange(), marked = editor.markedRange()
                    let markedAX = await ax.snapshot(pid: pid)
                    try #require(markedAX.sameElement && markedAX.value != nil)
                    if let expected = nativeMarkedValue { try #require(markedAX.value == expected) } else { nativeMarkedValue = markedAX.value }
                    for radius in [0.0, 80, 8, 0, 60] {
                        state.radius = radius
                        host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)); host.layoutSubtreeIfNeeded()
                        try #require(elementCarrierFields(host).first === field && window.firstResponder === editor && editor.inputContext === context)
                        try #require(editor.string == "K仮t" && editor.selectedRange() == selection && editor.markedRange() == marked)
                        try #require(state.producers == 1 && state.appearances == 1 && field.convert(field.bounds, to: nil) == frame)
                        let semantic = await ax.snapshot(pid: pid)
                        try #require(semantic.sameElement && semantic.role == initial.role && semantic.value == markedAX.value && semantic.frame == initial.frame)
                    }
                    editor.insertText("確定", replacementRange: NSRange(location: NSNotFound, length: 0))
                    try await Task.sleep(for: .milliseconds(20))
                    try #require(state.text == "K確定t" && field.stringValue == state.text)
                    let committed = await ax.snapshot(pid: pid)
                    try #require(committed.sameElement && committed.value == state.text && state.producers == 1)
                }
            }
        }
    }
}
#endif
