import SwiftUI
import Testing
import Observation
@testable import swiftui
#if os(macOS)
import AppKit
import ApplicationServices
@MainActor @Observable private final class TransformChainControlModel {
    var enabled = false
    var reversed = false
    var affine = false
    var text = "Field 1"
    var clicks = 0
    var identities: [UUID] = []
    var buttonCenter = CGPoint.zero
}
private struct TransformChainOriginalControl: View {
    let model: TransformChainControlModel
    @State private var identity = UUID()
    var body: some View {
        @Bindable var binding = model
        VStack(spacing: 4) {
            TextField("Native field", text: $binding.text).textFieldStyle(.plain).accessibilityIdentifier("transform-input")
            Button("Native button") { model.clicks += 1 }.buttonStyle(.plain)
                .onGeometryChange(for: CGPoint.self, of: { value in
                    let frame = value.frame(in: .named("transform-source")); return CGPoint(x: frame.midX, y: frame.midY)
                }) { model.buttonCenter = $0 }
        }.coordinateSpace(name: "transform-source")
            .onAppear { model.identities.append(identity) }
    }
}
private struct TransformChainControlScene: View {
    let model: TransformChainControlModel
    var body: some View {
        let source = TransformChainOriginalControl(model: model).frame(width: 80, height: 60, alignment: .topLeading)
        let depth = model.enabled ? (model.affine ? 50.0 : 10.0) : 0
        let x = model.enabled && !model.affine ? 30.0 : 0, y = model.enabled && !model.affine ? 45.0 : 0
        let transformed = model.reversed
            ? source.rotate3D(x: x, y: y, origin: .topLeading).translateZ(depth, perspective: 300, origin: .topLeading)
            : source.translateZ(depth, origin: .topLeading).rotate3D(x: x, y: y, perspective: 300, origin: .topLeading)
        ZStack(alignment: .topLeading) { Color.white; transformed.offset(x: 80, y: 80) }.frame(width: 320, height: 240)
    }
}
@MainActor private func transformChainFields(_ view: NSView) -> [NSTextField] {
    (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(transformChainFields)
}
@MainActor private func transformChainAXFields(_ object: Any, depth: Int = 0) -> [ObjectIdentifier] {
    guard depth < 20, let element = object as? any NSAccessibilityProtocol, !element.isAccessibilityHidden() else { return [] }
    var result: [ObjectIdentifier] = []
    if element.accessibilityRole() == .textField && element.accessibilityIdentifier() == "transform-input" { result.append(ObjectIdentifier(element)) }
    for child in NSAccessibility.unignoredChildren(from: element.accessibilityChildren() ?? []) { result += transformChainAXFields(child, depth: depth + 1) }
    return result
}
// An independent scalar point oracle, applied in authored order. The CSS raster
// fixture separately validates the full painted plane and both operation orders.
private func transformChainButtonPoint(_ point: CGPoint, reversed: Bool) -> CGPoint {
    let x = point.x, y = point.y
    let depth: Double = reversed ? 0 : 40
    let rx = cos(.pi / 4) * x + sin(.pi / 4) * depth
    let rz = -sin(.pi / 4) * x + cos(.pi / 4) * depth
    let ry = cos(.pi / 6) * y - sin(.pi / 6) * rz
    let z = sin(.pi / 6) * y + cos(.pi / 6) * rz + (reversed ? 40 : 0)
    return CGPoint(x: 80 + rx / (1 - z / 300), y: 80 + ry / (1 - z / 300))
}
extension NativeControlTests {
    @Test func orderedDepthTransformsKeepOriginalNativeInputAccessibilityAndPhysicalHits() async throws {
        try await withNativeApplication(testName: "orderedDepthTransformsKeepOriginalNativeInputAccessibilityAndPhysicalHits") {
            let model = TransformChainControlModel()
            let host = NSHostingView(rootView: TransformChainControlScene(model: model))
            let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 320, height: 240), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            NSApplication.shared.activate(); window.makeKeyAndOrderFront(nil)
            @MainActor func settle() async throws {
                try await Task.sleep(for: .milliseconds(40)); host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(20)); host.layoutSubtreeIfNeeded()
            }
            try await settle()
            for _ in 0..<20 { if window.isKeyWindow { break }; try await Task.sleep(for: .milliseconds(50)) }
            try #require(NSApplication.shared.isRunning && window.isKeyWindow)
            let pid = ProcessInfo.processInfo.processIdentifier
            let status = await Task.detached {
                let app = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(app, 1)
                var value: CFTypeRef?; return AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value).rawValue
            }.value
            try #require(status == AXError.success.rawValue || status == AXError.notImplemented.rawValue)
            let ax = transformChainAXFields(window); try #require(ax.count == 1)
            try #require(model.buttonCenter != .zero)
            try await click(CGPoint(x: 80 + model.buttonCenter.x, y: 80 + model.buttonCenter.y))
            let field = try #require(transformChainFields(host).first { $0.placeholderString == "Native field" })
            let identity = try #require(model.identities.first)
            try #require(window.makeFirstResponder(field))
            let editor = try #require(field.currentEditor() as? NSTextView)
            editor.setSelectedRange(NSRange(location: 1, length: 2))
            editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
            let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
            try #require(marked.location != NSNotFound && marked.length > 0)
            for (enabled, reversed, affine) in [(true,false,false),(true,true,false),(false,true,false),(true,false,false),(true,true,false),
                (true,false,true),(false,false,true),(true,true,true),(true,false,false)] {
                model.enabled = enabled; model.reversed = reversed; model.affine = affine; try await settle()
                try #require(transformChainFields(host).first { $0.placeholderString == "Native field" } === field)
                try #require(field.currentEditor() === editor && window.firstResponder === editor)
                try #require(editor.markedRange() == marked && editor.selectedRange() == selected && editor.string == text)
                try #require(model.identities.allSatisfy { $0 == identity })
                try #require(transformChainAXFields(window) == ax)
            }
            editor.insertText("XX", replacementRange: NSRange(location: NSNotFound, length: 0)); try await settle()
            try #require(model.text == "FXXld 1")
            _ = window.makeFirstResponder(nil)
            @MainActor func click(_ physical: CGPoint) async throws {
                let point = host.convert(physical, to: nil)
                let before = model.clicks, time = ProcessInfo.processInfo.systemUptime
                let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [], timestamp: time,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                let up = try #require(NSEvent.mouseEvent(with: .leftMouseUp, location: point, modifierFlags: [], timestamp: time + 0.1,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 0))
                window.sendEvent(down); try await Task.sleep(for: .milliseconds(20)); window.sendEvent(up); try await settle()
                try #require(model.clicks == before + 1)
            }
            for reversed in [false,true,false] {
                model.enabled = true; model.reversed = reversed; model.affine = false; try await settle()
                try #require(model.buttonCenter != .zero)
                try await click(transformChainButtonPoint(model.buttonCenter, reversed: reversed))
            }
            for enabled in [false,true,false,true] {
                model.enabled = enabled; model.reversed = false; model.affine = true; try await settle()
                let scale = enabled ? 3.0 : 1
                try await click(CGPoint(x: 80 + scale * model.buttonCenter.x, y: 80 + scale * model.buttonCenter.y))
            }
        }
    }
}
#endif
