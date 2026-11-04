import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import Combine

private struct NonePixels: Equatable {
    let width: Int
    let height: Int
    let bytes: [UInt8]
    func count(_ color: String, maxX: Int? = nil) -> Int {
        stride(from: 0, to: bytes.count, by: 4).filter { i in
            if let maxX, (i / 4) % width >= maxX { return false }
            let r = bytes[i], g = bytes[i+1], b = bytes[i+2]
            switch color {
            case "red": return r > 180 && g < 80 && b < 80
            case "blue": return b > 180 && g < 80 && r < 80
            case "magenta": return r > 180 && b > 180 && g < 80
            case "black": return r < 20 && g < 20 && b < 20
            default: return g > 180 && r < 80 && b < 80
            }
        }.count
    }
}
@MainActor private func nonePixels<V: View>(_ view: V) throws -> NonePixels {
    let image = try renderedImage(view.background(.white))
    let context = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.clear(CGRect(x: 0, y: 0, width: image.width, height: image.height))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let data = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
    return NonePixels(width: image.width, height: image.height,
        bytes: Array(UnsafeBufferPointer(start: data, count: image.width * image.height * 4)))
}
@MainActor private func nonePane<V: View>(_ view: V, width: CGFloat = 200) -> some View {
    view.font(.system(size: 32, weight: .black, design: .monospaced)).padding(24)
        .frame(width: width, height: 120, alignment: .topLeading)
}
private struct NoneCustomNativeRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
        context.fill(Path(CGRect(x: 0, y: 0, width: 8, height: 8)),
            with: .color(Color(.sRGB, red: 1, green: 0, blue: 1)))
    }
}

@MainActor @Test func textSpecificShadowNonePreservesNativeFittingFirstBaselineAndGlyphs() throws {
    for string in ["W    \nMMMM  ", "abc    ", "Native glyphs\nABCD مرحبا"] {
        for width: CGFloat? in [nil, 140] {
            for direction in [LayoutDirection.leftToRight, .rightToLeft] {
                for fontCase in 0..<3 {
                    var source = AttributedString(string)
                    source.foregroundColor = .black
                    if fontCase == 0 { source.font = .system(size: 32, weight: .black, design: .monospaced) }
                    let type: DynamicTypeSize = fontCase == 2 ? .accessibility3 : .large
                    let native = HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(source); Text("ref").font(.system(size: 20)).foregroundStyle(.black)
                    }.font(.body).environment(\.dynamicTypeSize, type).environment(\.layoutDirection, direction).frame(width: width)
                    let none = HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(source).textShadowNone(); Text("ref").font(.system(size: 20)).foregroundStyle(.black)
                    }.font(.body).environment(\.dynamicTypeSize, type).environment(\.layoutDirection, direction).frame(width: width)
                    let exact = try nonePixels(native) == nonePixels(none)
                    #expect(exact, "\(string), width=\(width as Any), \(direction), font=\(fontCase)")
                }
            }
        }
    }
}

@MainActor @Test func wholeTextShadowNoneKeepsForegroundDescendantAndCustomRenderers() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let parent = try nonePixels(nonePane(VStack { Text("MMMM").foregroundStyle(.black) }.textShadow(color: red, x: 12, y: 5)))
    let none = try nonePixels(nonePane(VStack { Text("MMMM").foregroundStyle(.black).textShadowNone() }.textShadow(color: red, x: 12, y: 5)))
    #expect(parent.count("red") > 100 && none.count("red") == 0 && none.count("black") > 100)
    let grandchild = try nonePixels(nonePane(VStack {
        VStack { Text("MMMM").foregroundStyle(.black).textShadow(color: blue, x: 12, y: 5) }.textShadowNone()
    }.textShadow(color: red, x: 12, y: 5)))
    #expect(grandchild.count("blue") > 100 && grandchild.count("red") == 0)
    let custom = Text("MMMM").foregroundStyle(Color(.sRGB, red: 0, green: 1, blue: 0))
    let expected = try nonePixels(nonePane(custom.textRenderer(NoneCustomNativeRenderer())))
    let actual = try nonePixels(nonePane(custom.textShadowNone().textRenderer(NoneCustomNativeRenderer())))
    let customExact = actual == expected
    #expect(customExact && actual.count("magenta") >= 64 && actual.count("green") > 100)
}

@MainActor @Test func wholeTextShadowNonePreservesJoinedScriptsAndRichInlineContent() throws {
    for (a, b) in [("f", "fi ffi"), ("مر", "حبا"), ("क्", "षत्र"), ("👩", "\u{200d}💻")] {
        let left = Text(a).foregroundStyle(.black)
        let right = Text(b).foregroundStyle(.black)
        let full = Text("\(left)\(right)")
        for design in [Font.Design.default, .serif] {
            let native = try nonePixels(full.font(.system(size: 32, design: design)))
            let marked = try nonePixels(full.textShadowNone().font(.system(size: 32, design: design)))
            let exact = native == marked
            #expect(exact, "\(a)+\(b), design=\(design)")
        }
    }
    let rich = Text("\(Text("Bold").font(.system(size: 26, weight: .bold)).foregroundStyle(.red)) \(Text("italic").italic().foregroundStyle(.blue)) \(Image(systemName: "star.fill"))")
    let native = try nonePixels(nonePane(rich))
    let marked = try nonePixels(nonePane(rich.textShadowNone()))
    let richExact = native == marked
    #expect(richExact)
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let shadowed = try nonePixels(nonePane(VStack { rich }.textShadow(color: red, x: 12, y: 5)))
    let none = try nonePixels(nonePane(VStack { rich.textShadowNone() }.textShadow(color: red, x: 12, y: 5)))
    let nativeForeground = try nonePixels(nonePane(VStack { rich }.textShadow(color: .clear, x: 12, y: 5)))
    let foregroundExact = none == nativeForeground
    let shadowActuallyPainted = shadowed != nativeForeground
    #expect(foregroundExact && shadowActuallyPainted)
}
private struct NoneLayoutKey: LayoutValueKey { static let defaultValue = 0 }
private final class NoneLayoutRecords: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Int] = []
    func record(_ value: Int) { lock.lock(); values.append(value); lock.unlock() }
    func read() -> [Int] { lock.lock(); defer { lock.unlock() }; return values }
}
private struct NoneLayoutReporter: Layout {
    let records: NoneLayoutRecords
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        records.record(child[NoneLayoutKey.self])
        return child.sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
}
@MainActor private final class NoneNativeState: ObservableObject {
    @Published var mode = 0
    var identities: [UUID] = []
    var focused = false
    var text = "Kept"
    let layoutRecords = NoneLayoutRecords()
    var layers: [TW.TextShadow] {
        switch mode {
        case 1: [TW.TextShadow(color: .red, blur: 3, x: 8, y: 4)]
        case 2: [TW.TextShadow(color: .clear)]
        case 3: [TW.TextShadow(color: .red, x: 10), TW.TextShadow(color: .blue, x: -8)]
        default: []
        }
    }
}
private struct NoneNativeInput: View {
    @ObservedObject var state: NoneNativeState
    @State private var localText = "Kept"
    @State private var identity = UUID()
    @FocusState private var focused: Bool
    var body: some View {
        let _ = state.identities.append(identity)
        TextField("Input", text: $localText).textFieldStyle(.plain).focused($focused)
            .onChange(of: focused) { _, value in state.focused = value }
            .onChange(of: localText) { _, value in state.text = value }
    }
}
private struct NoneNativeScene: View {
    @ObservedObject var state: NoneNativeState
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NoneLayoutReporter(records: state.layoutRecords) {
                Text("Standalone none").textShadowNone().textSelection(.enabled)
                    .layoutValue(key: NoneLayoutKey.self, value: 73)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("Inherited none").textShadowNone().textSelection(.enabled)
                NoneNativeInput(state: state).frame(width: 220)
            }.textShadow(state.layers)
        }.font(.system(size: 24)).padding(16)
    }
}
@MainActor private func noneNativeFields(_ view: NSView) -> [NSTextField] {
    if let field = view as? NSTextField { return [field] }
    return view.subviews.flatMap(noneNativeFields)
}
extension NativeControlTests {
    @Test func wholeTextShadowNonePreservesNativeControlsFocusSelectionAndComposition() async throws {
        try await withNativeApplication(testName: "wholeTextShadowNonePreservesNativeControlsFocusSelectionAndComposition") {
            let state = NoneNativeState()
            let host = NSHostingView(rootView: NoneNativeScene(state: state))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 420, height: 200),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(40))
            let fields = noneNativeFields(host)
            try #require(fields.count == 3)
            let input = try #require(fields.first { $0.isEditable && $0.stringValue == "Kept" })
            let standalone = try #require(fields.first { $0.stringValue == "Standalone none" })
            let inherited = try #require(fields.first { $0.stringValue == "Inherited none" })
            let identity = try #require(state.identities.first)
            try #require(window.makeFirstResponder(input))
            let editor = try #require(input.currentEditor() as? NSTextView)
            try await Task.sleep(for: .milliseconds(30))
            try #require(window.firstResponder === editor && state.focused,
                "Ordinary native input focus positive must work before shadow changes")
            editor.setSelectedRange(NSRange(location: 1, length: 2))
            editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
            try #require(editor.hasMarkedText())
            let text = editor.string, marked = editor.markedRange(), selection = editor.selectedRange()
            for mode in [1, 2, 3, 0, 1, 0] {
                state.mode = mode
                try await Task.sleep(for: .milliseconds(30))
                host.layoutSubtreeIfNeeded()
                let current = noneNativeFields(host)
                try #require(current.count == 3 && current.contains { $0 === input } && current.contains { $0 === standalone } && current.contains { $0 === inherited })
                try #require(input.currentEditor() === editor && window.firstResponder === editor && state.focused)
                try #require(editor.hasMarkedText() && editor.markedRange() == marked && editor.selectedRange() == selection && editor.string == text)
                try #require(state.identities.allSatisfy { $0 == identity })
            }
            editor.unmarkText()
            editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
            editor.insertText("!", replacementRange: NSRange(location: NSNotFound, length: 0))
            try await Task.sleep(for: .milliseconds(30))
            try #require(state.text == editor.string && state.text.hasSuffix("!"))
            for label in [standalone, inherited] {
                label.selectText(nil)
                let selector = try #require(label.currentEditor() as? NSTextView)
                selector.setSelectedRange(NSRange(location: 1, length: 4))
                let selected = selector.selectedRange(), value = selector.string
                for mode in [3, 2, 0] {
                    state.mode = mode
                    try await Task.sleep(for: .milliseconds(30))
                    host.layoutSubtreeIfNeeded()
                    try #require(noneNativeFields(host).contains { $0 === label })
                    try #require(label.currentEditor() === selector && selector.selectedRange() == selected && selector.string == value)
                }
            }
            let layoutValues = state.layoutRecords.read()
            try #require(!layoutValues.isEmpty && layoutValues.allSatisfy { $0 == 73 })
        }
    }
}
#endif
