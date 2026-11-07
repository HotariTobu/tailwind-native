#if os(macOS)
import SwiftUI
import AppKit
import Combine
import Testing
@testable import swiftui

@MainActor private final class OptionalZTrace {
    var stateObjects = 0
    var appearances = 0
    var identities: Set<UUID> = []
    var sourceID: AnyHashable?
    var model: OptionalZModel?
    var focused = false
    var nativeTraitValues: [Double] = []
    var nativeTraitTypeMismatch = false
    func source<ID: Hashable>(_ id: ID) {
        let value = AnyHashable(id)
        if let sourceID { precondition(sourceID == value) } else { sourceID = value }
    }
}
@MainActor private final class OptionalZModel: ObservableObject {
    @Published var text = "Original z input"
    init(_ trace: OptionalZTrace) { trace.stateObjects += 1 }
}
@MainActor private final class OptionalZPhase: ObservableObject { @Published var ownZ: Int? = nil }
private struct OptionalZOriginalInput: View {
    let trace: OptionalZTrace
    @StateObject private var model: OptionalZModel
    @State private var identity = UUID()
    @FocusState private var focused: Bool
    init(trace: OptionalZTrace) {
        self.trace = trace; _model = StateObject(wrappedValue: OptionalZModel(trace))
    }
    var body: some View {
        HStack(spacing: 0) {
            TextField("", text: $model.text).textFieldStyle(.plain).frame(width: 120).focused($focused)
            Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 80)
        }.frame(width: 200, height: 40).background(Color(.sRGB, red: 1, green: 0, blue: 0))
            .onAppear { trace.appearances += 1; trace.identities.insert(identity); trace.model = model }
            .onChange(of: focused, initial: true) { _, value in trace.focused = value }
    }
}
private enum OptionalZMode: String { case native, canonical, publicVariant }
private struct OptionalZOpaqueNative99: View {
    let trace: OptionalZTrace
    var body: some View { OptionalZOriginalInput(trace: trace).zIndex(99) }
}
private struct OptionalZScene: View {
    @ObservedObject var phase: OptionalZPhase
    let trace: OptionalZTrace
    let mode: OptionalZMode
    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .trailing) {
                if mode == .canonical {
                    TWElementDeclaration(content: OptionalZOpaqueNative99(trace: trace),
                        own: phase.ownZ.map { [.z($0)] } ?? [])
                } else if mode == .publicVariant {
                    OptionalZOpaqueNative99(trace: trace).p(0)
                        .variant(phase.ownZ != nil) { original, active in
                            original.z(active ? (phase.ownZ ?? 0) : 99)
                        }
                } else {
                    OptionalZOriginalInput(trace: trace).zIndex(Double(phase.ownZ ?? 99))
                }
                Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: 16, height: 16).zIndex(10).allowsHitTesting(false)
            }.frame(width: 200, height: 40)
            Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 20, height: 40)
                .allowsHitTesting(false).accessibilityHidden(true)
            Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: 20, height: 40)
                .allowsHitTesting(false).accessibilityHidden(true)
        }.frame(width: 240, height: 40)
    }
}
@MainActor private func assertOptionalZProjection(_ projection: OptionalZMode) async throws {
    @MainActor func fields(_ view: NSView) -> [NSTextField] {
        (view as? NSTextField).map { $0.isEditable ? [$0] : [] } ?? view.subviews.flatMap(fields)
    }
    for mode in [OptionalZMode.native, projection] {
        let phase = OptionalZPhase(), trace = OptionalZTrace()
        let host = NSHostingView(rootView: OptionalZScene(phase: phase, trace: trace, mode: mode))
        let window = NSWindow(contentRect: CGRect(x: 90, y: 90, width: 240, height: 40),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        defer { window.close() }
        @MainActor func settle() async throws {
            host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(80))
            host.layoutSubtreeIfNeeded(); window.update()
        }
        try await settle()
        for _ in 0..<20 {
            if NSApp.isActive && window.isKeyWindow { break }
            try await Task.sleep(for: .milliseconds(40))
        }
        print("OPTIONAL_Z_NATIVE_WINDOW", mode.rawValue, "active", NSApp.isActive, "key", window.isKeyWindow)
        try #require(NSApp.isActive && window.isKeyWindow)
        let found = fields(host)
        try #require(found.count == 1 && trace.stateObjects == 1 && trace.appearances == 1)
        let field = try #require(found.first), model = try #require(trace.model)
        try #require(window.makeFirstResponder(field)); try await settle()
        let editor = try #require(field.currentEditor() as? NSTextView), storage = try #require(editor.textStorage)
        let inputContext = try #require(editor.inputContext)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("日本語", selectedRange: NSRange(location: 1, length: 1), replacementRange: editor.selectedRange())
        try #require(editor.hasMarkedText() && trace.focused)
        let text = editor.string, selected = editor.selectedRange(), marked = editor.markedRange()
        let role = try #require(editor.accessibilityRole()), ax = editor.accessibilitySelectedTextRange()
        for ownZ: Int? in [nil, 2, 0, nil, 2, nil] {
            phase.ownZ = ownZ; try await settle()
            let active = ownZ != nil
            print("CANONICAL_Z_RECORD", mode.rawValue, ownZ as Any)
            let currentFields = fields(host)
            print("OPTIONAL_Z_IDENTITY", mode.rawValue, active,
                "states", trace.stateObjects, "appear", trace.appearances, "uuids", trace.identities.count,
                "sameModel", trace.model === model, "fields", currentFields.count,
                "sameField", currentFields.first === field)
            try #require(trace.stateObjects == 1 && trace.appearances == 1 && trace.identities.count == 1)
            try #require(trace.model === model && fields(host).count == 1 && fields(host).first === field)
            try #require(field.currentEditor() === editor && editor.textStorage === storage && window.firstResponder === editor)
            try #require(editor.inputContext === inputContext)
            try #require(trace.focused && editor.hasMarkedText() && editor.string == text)
            try #require(editor.selectedRange() == selected && editor.markedRange() == marked)
            try #require(editor.accessibilityRole() == role && editor.accessibilitySelectedTextRange() == ax)
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            @MainActor func raw(_ x: CGFloat) -> [Int] {
                var values = [Int](repeating: 0, count: bitmap.samplesPerPixel)
                values.withUnsafeMutableBufferPointer { buffer in
                    bitmap.getPixel(buffer.baseAddress!, atX: Int(x * CGFloat(bitmap.pixelsWide) / host.bounds.width), y: bitmap.pixelsHigh / 2)
                }
                return values
            }
            @MainActor func color(_ x: CGFloat) throws -> NSColor {
                try #require(bitmap.colorAt(x: Int(x * CGFloat(bitmap.pixelsWide) / host.bounds.width),
                    y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB))
            }
            @MainActor func rgba(_ value: NSColor) -> [CGFloat] {
                [value.redComponent, value.greenComponent, value.blueComponent, value.alphaComponent]
            }
            let red = try color(210), blue = try color(230), actual = try color(190)
            let literal = try #require((active ? NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
                : NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)).usingColorSpace(.sRGB))
            print("OPTIONAL_Z_CAPTURE", mode.rawValue, active, "space", bitmap.colorSpace,
                "bits", bitmap.bitsPerSample, "samples", bitmap.samplesPerPixel,
                "actualSRGB", rgba(actual), "literalSRGB", rgba(literal),
                "redSRGB", rgba(red), "blueSRGB", rgba(blue),
                "actualRaw", raw(190), "redRaw", raw(210), "blueRaw", raw(230))
            try #require(red.redComponent > 0.8 && red.blueComponent < 0.2 && red.alphaComponent > 0.99)
            try #require(blue.blueComponent > 0.8 && blue.redComponent < 0.2 && blue.alphaComponent > 0.99)
            try #require(raw(210) == raw(212) && raw(230) == raw(232) && raw(210) != raw(230))
            try #require(raw(190) == raw(active ? 230 : 210))
            print("OPTIONAL_Z_PHASE", mode.rawValue, active,
                "states", trace.stateObjects, "appear", trace.appearances, "rgba", rgba(actual))
        }
        window.close()
    }
}

extension NativeControlTests {
    @Test func canonicalOptionalZLayoutKeepsOriginalInputAndRestoresOpaqueNativeZ() async throws {
        try await withNativeApplication(testName: "canonicalOptionalZLayoutKeepsOriginalInputAndRestoresOpaqueNativeZ") {
            try await assertOptionalZProjection(.canonical)
        }
    }
    @Test func canonicalPublicVariantZLayoutKeepsOriginalInputAcrossNativeZAndAuto() async throws {
        try await withNativeApplication(testName: "canonicalPublicVariantZLayoutKeepsOriginalInputAcrossNativeZAndAuto") {
            try await assertOptionalZProjection(.publicVariant)
        }
    }
}
#endif
