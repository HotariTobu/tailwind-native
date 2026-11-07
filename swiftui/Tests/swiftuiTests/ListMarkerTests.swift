import SwiftUI
import Testing
import Observation
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor @Test func insideMarkerWrapsWithTheOriginalStyledNativeText() throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let body = direction == .leftToRight ? "Alpha beta gamma delta" : "אבג דהו זחט יכל מנס"
        let content = Text(verbatim: body).foregroundColor(.blue)
        let actual: Text = content.listInside(TW.listDecimal(12).foregroundColor(.red))
        var nativeMarker = AttributedString("12.\u{00A0}")
        nativeMarker.foregroundColor = .red
        var nativeBody = AttributedString(body)
        nativeBody.foregroundColor = .blue
        var nativeParagraph = AttributedString("\u{2068}")
        nativeParagraph.append(nativeMarker)
        nativeParagraph.append(AttributedString("\u{2069}"))
        nativeParagraph.append(nativeBody)
        let reference = Text(nativeParagraph)
        func image(_ text: Text, width: CGFloat) throws -> CGImage {
            try renderedImage(text.font(.system(size: 18)).frame(width: width, alignment: .leading)
                .environment(\.layoutDirection, direction))
        }
        let result = try image(actual, width: 94)
        let expected = try image(reference, width: 94)
        let singleLine = try image(reference, width: 400)
        #expect(expected.height > singleLine.height)
        let resultPixels = try #require(result.dataProvider?.data) as Data
        let referencePixels = try #require(expected.dataProvider?.data) as Data
        #expect(result.width == expected.width && result.height == expected.height)
        #expect(resultPixels == referencePixels)
    }
}

@MainActor private func listTestMarker(_ mode: Int) -> Text {
    switch mode {
    case 1: TW.listCircle()
    case 2: TW.listSquare()
    case 3: TW.listNone()
    case 4: TW.listDecimal(12)
    case 5: TW.listDecimal(-123456789)
    default: TW.listDisc()
    }
}

@MainActor @Test func outsideMarkersKeepBodyPixelsSizeAndFirstBaselineAcrossStylesAndRTL() throws {
    for rtl in [false, true] {
        for size in [20.0, 32.0] {
            var referenceBlue: [Int] = []
            var referenceSize = CGSize.zero
            for mode in [3, 0, 1, 2, 4, 5, 3] {
                var bodyFrame = CGRect.null, markerFrame = CGRect.null
                var bodyBaseline: CGFloat = 0, markerBaseline: CGFloat = 0
                let view = Text("Alpha\nbeta").foregroundStyle(.blue)
                    .alignmentGuide(.firstTextBaseline) { bodyBaseline = $0[.firstTextBaseline]; return bodyBaseline }
                    .frame(width: 100, alignment: .leading)
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { bodyFrame = $0 }
                    .listOutside {
                        listTestMarker(mode).foregroundStyle(.red)
                            .alignmentGuide(.firstTextBaseline) { markerBaseline = $0[.firstTextBaseline]; return markerBaseline }
                            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { markerFrame = $0 }
                    }
                    .font(.system(size: size)).lineHeight(.exact(points: size * 1.5))
                    .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                    .padding(.horizontal, 250).padding(.vertical, 80)
                let image = try #require(ImageRenderer(content: view).cgImage)
                let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
                let context = try #require(CGContext(data: nil, width: image.width, height: image.height,
                    bitsPerComponent: 8, bytesPerRow: image.width * 4, space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                let pixels = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
                var blue: [Int] = [], red: [Int] = []
                for y in 0..<image.height {
                    for x in 0..<image.width {
                        let index = y * context.bytesPerRow + x * 4
                        if pixels[index + 3] > 0 && pixels[index + 2] > 200 && pixels[index] < 30 { blue.append(y * image.width + x) }
                        if pixels[index + 3] > 0 && pixels[index] > 200 && pixels[index + 2] < 128 { red.append(y * image.width + x) }
                    }
                }
                #expect(!blue.isEmpty)
                if referenceBlue.isEmpty {
                    referenceBlue = blue
                    referenceSize = CGSize(width: image.width, height: image.height)
                } else {
                    #expect(blue == referenceBlue)
                    #expect(CGSize(width: image.width, height: image.height) == referenceSize)
                }
                if mode == 3 { #expect(red.isEmpty) }
                else {
                    #expect(!red.isEmpty)
                    #expect(abs(bodyFrame.minY + bodyBaseline - markerFrame.minY - markerBaseline) < 0.01)
                    if rtl { #expect(markerFrame.minX >= bodyFrame.maxX - 0.01) }
                    else { #expect(markerFrame.maxX <= bodyFrame.minX + 0.01) }
                }
            }
        }
    }
}

@MainActor @Observable private final class ListInputState {
    var mode = 0
    var rtl = false
    var text = "Kept"
}
private struct ListInputScene: View {
    @Bindable var state: ListInputState
    var body: some View {
        TextField("Input", text: $state.text).textFieldStyle(.plain)
            .listOutside { listTestMarker(state.mode) }
            .font(.system(size: 24))
            .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
            .frame(width: 160).padding(.horizontal, 140).frame(height: 100)
    }
}
@MainActor private func listInputField(_ view: NSView) -> NSTextField? {
    if let field = view as? NSTextField, field.isEditable { return field }
    return view.subviews.lazy.compactMap(listInputField).first
}
extension NativeControlTests {
    @Test func outsideMarkerChangesKeepNativeInputIdentityFocusSelectionAndComposition() async throws {
        _ = NSApplication.shared
        let state = ListInputState()
        let host = NSHostingView(rootView: ListInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 440, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let field = try #require(listInputField(host))
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        let role = field.accessibilityRole()
        let frame = field.convert(field.bounds, to: host)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
        let selection = editor.selectedRange(), marked = editor.markedRange(), text = editor.string
        try #require(editor.hasMarkedText())
        for rtl in [false, true] {
            for mode in [0, 1, 2, 3, 4, 5, 0] {
                state.rtl = rtl; state.mode = mode
                try await Task.sleep(for: .milliseconds(30))
                host.layoutSubtreeIfNeeded()
                #expect(listInputField(host) === field)
                #expect(field.currentEditor() === editor)
                #expect(window.firstResponder === editor)
                #expect(field.convert(field.bounds, to: host) == frame)
                #expect(editor.selectedRange() == selection)
                #expect(editor.markedRange() == marked)
                #expect(editor.string == text)
                #expect(field.accessibilityRole() == role)
            }
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.text == expected)
        #expect(window.firstResponder === editor)
    }
}
#endif
