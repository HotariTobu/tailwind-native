import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import ApplicationServices
import Combine

struct CornerAXSnapshot: Sendable {
    let status: Int32
    let count: Int
    let role: String?
    let value: String?
    let frame: CGRect
    let sameElement: Bool
}
actor CornerAXReader {
    private var original: AXUIElement?
    func snapshot(pid: Int32) -> CornerAXSnapshot {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 1)
        var rawWindows: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &rawWindows)
        var matches: [AXUIElement] = []
        func visit(_ element: AXUIElement, depth: Int) {
            guard depth < 20 else { return }
            var identifier: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXIdentifierAttribute as CFString, &identifier) == .success,
               identifier as? String == "rounded-overlay-field" { matches.append(element) }
            var children: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children) == .success {
                for child in children as? [AXUIElement] ?? [] { visit(child, depth: depth + 1) }
            }
        }
        if status == .success { for window in rawWindows as? [AXUIElement] ?? [] { visit(window, depth: 0) } }
        guard let element = matches.first else {
            return CornerAXSnapshot(status: status.rawValue, count: matches.count, role: nil, value: nil, frame: .zero, sameElement: false)
        }
        var role: CFTypeRef?, value: CFTypeRef?, position: CFTypeRef?, size: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value)
        AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position)
        AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size)
        var origin = CGPoint.zero, dimensions = CGSize.zero
        if let position, CFGetTypeID(position) == AXValueGetTypeID() { AXValueGetValue(position as! AXValue, .cgPoint, &origin) }
        if let size, CFGetTypeID(size) == AXValueGetTypeID() { AXValueGetValue(size as! AXValue, .cgSize, &dimensions) }
        let same = original.map { CFEqual($0, element) } ?? true
        if original == nil { original = element }
        return CornerAXSnapshot(status: status.rawValue, count: matches.count, role: role as? String,
            value: value as? String, frame: CGRect(origin: origin, size: dimensions), sameElement: same)
    }
}

@MainActor private final class CornerInputState: ObservableObject {
    @Published var radius = 0.0
    @Published var direction = LayoutDirection.leftToRight
    @Published var text = "Kept"
    var producers = 0
    var appearances = 0
}
@MainActor private final class CornerInputProducer: ObservableObject {
    init(state: CornerInputState) { state.producers += 1 }
}
@MainActor private struct CornerOverlayField: View {
    @ObservedObject var state: CornerInputState
    @StateObject private var producer: CornerInputProducer
    init(state: CornerInputState) {
        self.state = state
        _producer = StateObject(wrappedValue: CornerInputProducer(state: state))
    }
    var body: some View {
        let _ = producer
        TextField("Overlay", text: $state.text).textFieldStyle(.plain)
            .frame(width: 160, height: 28).accessibilityIdentifier("rounded-overlay-field")
            .environment(\.layoutDirection, .leftToRight)
            .onAppear { state.appearances += 1 }
    }
}
@MainActor private struct CornerInputScene: View {
    @ObservedObject var state: CornerInputState
    let utility: Bool
    var body: some View {
        Group {
            if utility {
                Color.black.frame(width: 80, height: 60).padding(4)
                    .overlay { CornerOverlayField(state: state) }.w(30).h(20).rounded(state.radius)
                    .transformEnvironment(\.layoutDirection) { $0 = state.direction }.bg(Color.clear)
            } else {
                Color.black.clipShape(RoundedRectangle(cornerRadius: state.radius, style: .circular))
                    .frame(width: 80, height: 60).padding(4)
                    .overlay { CornerOverlayField(state: state) }.w(30).h(20)
                    .transformEnvironment(\.layoutDirection) { $0 = state.direction }.background(Color.clear)
            }
        }.frame(width: 280, height: 140)
    }
}
private func roundedFields(_ view: NSView) -> [NSTextField] {
    if let field = view as? NSTextField, field.isEditable { return [field] }
    return view.subviews.flatMap(roundedFields)
}

@MainActor struct RoundedProjectionInputTests {
    @Test func cornerPaintProjectionKeepsOriginalOverlayFieldAndInputContext() async throws {
        try await withNativeApplication(testName: "cornerPaintProjectionKeepsOriginalOverlayFieldAndInputContext") {
            var nativeFrame: CGRect?
            var nativeAXFrame: CGRect?
            var nativeMarkedValue: String?
            for utility in [false, true] {
                let state = CornerInputState()
                let host = NSHostingView(rootView: CornerInputScene(state: state, utility: utility))
                let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 280, height: 140),
                    styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = host
                window.makeKeyAndOrderFront(nil)
                NSApplication.shared.activate()
                defer { window.close() }
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(30))
                let field = try #require(roundedFields(host).first)
                let ax = CornerAXReader()
                let pid = ProcessInfo.processInfo.processIdentifier
                let initialAX = await ax.snapshot(pid: pid)
                try #require(initialAX.status == 0 && initialAX.count == 1)
                try #require(initialAX.role == kAXTextFieldRole as String && initialAX.value == "Kept")
                try #require(initialAX.frame.width > 0 && initialAX.frame.height > 0)
                if let expected = nativeAXFrame { try #require(initialAX.frame == expected) } else { nativeAXFrame = initialAX.frame }
                let frame = field.convert(field.bounds, to: nil)
                if let expected = nativeFrame { try #require(frame == expected) } else { nativeFrame = frame }
                try #require(window.makeFirstResponder(field))
                let editor = try #require(field.currentEditor() as? NSTextView)
                let context = try #require(editor.inputContext)
                editor.setSelectedRange(NSRange(location: 1, length: 2))
                editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
                    replacementRange: NSRange(location: NSNotFound, length: 0))
                try #require(editor.string == "K仮t")
                let selected = editor.selectedRange()
                let marked = editor.markedRange()
                try await Task.sleep(for: .milliseconds(30))
                let markedAX = await ax.snapshot(pid: pid)
                try #require(markedAX.sameElement && markedAX.value != nil)
                if let expected = nativeMarkedValue { try #require(markedAX.value == expected) } else { nativeMarkedValue = markedAX.value }
                for radius in [0.0, 30.0, 8.0, 0.0, 20.0] {
                    state.radius = radius
                    state.direction = state.direction == .leftToRight ? .rightToLeft : .leftToRight
                    host.layoutSubtreeIfNeeded()
                    try await Task.sleep(for: .milliseconds(20))
                    host.layoutSubtreeIfNeeded()
                    try #require(roundedFields(host).first === field)
                    try #require(window.firstResponder === editor)
                    try #require(editor.inputContext === context)
                    try #require(editor.selectedRange() == selected && editor.markedRange() == marked)
                    try #require(editor.string == "K仮t" && editor.hasMarkedText())
                    try #require(state.producers == 1 && state.appearances == 1)
                    try #require(field.convert(field.bounds, to: nil) == frame)
                    let semantic = await ax.snapshot(pid: pid)
                    try #require(semantic.status == 0 && semantic.count == 1 && semantic.sameElement)
                    try #require(semantic.role == initialAX.role && semantic.value == markedAX.value && semantic.frame == initialAX.frame)
                    try #require(editor.accessibilitySelectedTextRange() == selected)
                }
                editor.insertText("確定", replacementRange: NSRange(location: NSNotFound, length: 0))
                try await Task.sleep(for: .milliseconds(20))
                try #require(state.text == "K確定t" && field.stringValue == state.text)
                let committedAX = await ax.snapshot(pid: pid)
                try #require(committedAX.sameElement && committedAX.value == state.text)
                try #require(roundedFields(host).first === field && state.producers == 1)
            }
        }
    }
}
#endif
