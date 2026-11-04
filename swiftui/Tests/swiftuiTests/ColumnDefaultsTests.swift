import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

private func columnRGBA(_ image: CGImage) throws -> [UInt8] {
    let context = try #require(CGContext(data: nil, width: image.width, height: image.height,
        bitsPerComponent: 8, bytesPerRow: image.width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let data = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
    return Array(UnsafeBufferPointer(start: data, count: context.bytesPerRow * image.height))
}

@MainActor @Test func columnNormalGapUsesTheActualInheritedNativeFont() throws {
    var previousGlyphs = 0
    for size: CGFloat in [20, 40] {
        let content = TW.columns(count: 2) {
            Text("M").foregroundStyle(Color(.sRGB, red: 0, green: 0, blue: 1))
                .frame(maxWidth: .infinity, alignment: .leading).frame(height: 80)
                .background(Color(.sRGB, red: 1, green: 0, blue: 0))
            Color(.sRGB, red: 0, green: 1, blue: 0).frame(height: 80)
        }.font(.system(size: size)).frame(width: 200)
        let image = try #require(ImageRenderer(content: content).cgImage)
        let data = try columnRGBA(image)
        let transparent = (0..<image.width).filter { data[(5 * image.width + $0) * 4 + 3] == 0 }
        #expect(transparent.count == Int(size))
        let glyphs = stride(from: 0, to: data.count, by: 4).filter {
            data[$0 + 2] > 180 && data[$0] < 80 && data[$0 + 1] < 80 && data[$0 + 3] > 180
        }.count
        #expect(glyphs > 0)
        if previousGlyphs > 0 { #expect(glyphs > previousGlyphs * 2) }
        previousGlyphs = glyphs
    }
}

private struct ColumnFontReference: View {
    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var context
    let explicitGap: CGFloat?
    let reference: Bool
    var body: some View {
        let gap = explicitGap ?? (font ?? .body).resolve(in: context).pointSize
        Group {
            if reference {
                TW.ColumnsLayout(count: 2, columnGap: gap) {
                    Color.red.frame(height: 20); Color.green.frame(height: 20)
                }
            } else {
                TW.columns(count: 2, columnGap: explicitGap) {
                    Color.red.frame(height: 20); Color.green.frame(height: 20)
                }
            }
        }.frame(width: 240)
    }
}

@MainActor @Test func columnNormalGapFollowsDynamicTypeAndExplicitGapOverridesIt() throws {
    for font in [Font.body, .largeTitle, .custom("TimesNewRomanPSMT", size: 24, relativeTo: .body)] {
        for size: DynamicTypeSize in [.large, .accessibility3] {
            for explicit: CGFloat? in [nil, 0, 7] {
                let actual = try #require(ImageRenderer(content: ColumnFontReference(explicitGap: explicit, reference: false)
                    .font(font).dynamicTypeSize(size)).cgImage)
                let expected = try #require(ImageRenderer(content: ColumnFontReference(explicitGap: explicit, reference: true)
                    .font(font).dynamicTypeSize(size)).cgImage)
                #expect(actual.width == expected.width && actual.height == expected.height)
                #expect(actual.dataProvider?.data == expected.dataProvider?.data)
            }
        }
    }
}

@MainActor @Test func columnFragmentUtilitiesComposeWithNativeEnvironmentVariants() throws {
    for dark in [false, true] {
        for rtl in [false, true] {
            let content = TW.columns(count: 2, columnGap: 10) {
                Color(.sRGB, red: 1, green: 0, blue: 0).frame(height: 20)
                Color(.sRGB, red: 0, green: 1, blue: 0).frame(height: 20)
                    .dark { view, active in view.breakBeforeColumn(active) }
                Color(.sRGB, red: 0, green: 0, blue: 1).frame(height: 20)
                    .rtl { view, active in view.columnSpanAll(active) }
            }.frame(width: 210).environment(\.colorScheme, dark ? .dark : .light)
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            let image = try #require(ImageRenderer(content: content).cgImage)
            let greenX = rtl ? 5 : (dark ? 115 : 5)
            let greenY = rtl || dark ? 5 : 25
            #expect(try pixel(image: image, x: greenX, y: greenY)[1] == 255)
            if rtl { #expect(try pixel(image: image, x: 105, y: 25)[2] == 255) }
        }
    }
}

@MainActor @Observable private final class ColumnDefaultInputState {
    var fontSize: CGFloat = 20
    var width: CGFloat = 310
    var dark = false
    var explicitGap = false
    var text = "Kept"
    var focused = false
}
private struct ColumnDefaultInputScene: View {
    let state: ColumnDefaultInputState
    @FocusState private var focused: Bool
    var body: some View {
        @Bindable var state = state
        TW.columns(count: 2, columnGap: state.explicitGap ? 7 : nil) {
            Color.red.frame(height: 20)
            TextField("Input", text: $state.text).textFieldStyle(.plain).font(.system(size: 16))
                .focused($focused).frame(height: 30)
                .dark { view, active in view.breakBeforeColumn(active) }
            Color.blue.frame(height: 20)
        }.frame(width: state.width).font(.system(size: state.fontSize))
            .environment(\.colorScheme, state.dark ? .dark : .light)
            .onChange(of: focused) { _, value in state.focused = value }
    }
}

extension NativeControlTests {
    @Test func columnNormalGapReflowKeepsNativeFocusStateAndMarkedText() async throws {
        _ = NSApplication.shared
        let state = ColumnDefaultInputState()
        let host = NSHostingView(rootView: ColumnDefaultInputScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 310, height: 120)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        @MainActor func field(_ view: NSView) -> NSTextField? {
            if let field = view as? NSTextField { return field }
            return view.subviews.lazy.compactMap { field($0) }.first
        }
        host.layoutSubtreeIfNeeded()
        let original = try #require(field(host))
        try #require(window.makeFirstResponder(original))
        try await Task.sleep(for: .milliseconds(30))
        let editor = try #require(original.currentEditor() as? NSTextView)
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
        let marked = editor.markedRange(), selection = editor.selectedRange(), text = editor.string
        for size: CGFloat in [40, 20, 30] { for dark in [true, false] { for explicit in [true, false] { for width: CGFloat in [240, 310] {
            state.fontSize = size; state.dark = dark; state.explicitGap = explicit; state.width = width
            try await Task.sleep(for: .milliseconds(30))
            host.layoutSubtreeIfNeeded()
            #expect(field(host) === original && original.currentEditor() === editor)
            #expect(window.firstResponder === editor && state.focused && editor.hasMarkedText())
            #expect(editor.markedRange() == marked && editor.selectedRange() == selection && editor.string == text)
        } } } }
        editor.unmarkText()
        editor.insertText("!", replacementRange: editor.selectedRange())
        _ = window.makeFirstResponder(nil)
        #expect(state.text.contains("!"))
    }
}
#endif
