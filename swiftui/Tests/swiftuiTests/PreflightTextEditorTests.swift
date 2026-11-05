import SwiftUI
import Testing
@testable import swiftui
#if os(macOS)
import AppKit

@MainActor private func preflightEditorDescendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(preflightEditorDescendants) }
@MainActor private func preflightEditorPixels<Content: View>(_ host: NSHostingView<Content>) throws -> [UInt32] {
    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: bitmap)
    var pixels: [UInt32] = []
    for y in 0..<bitmap.pixelsHigh {
        for x in 0..<bitmap.pixelsWide {
            let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
            let rgba = [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent].map { UInt32(($0 * 255).rounded()) }
            pixels.append(rgba[0] << 24 | rgba[1] << 16 | rgba[2] << 8 | rgba[3])
        }
    }
    return pixels
}

@MainActor private func preflightEditorLines(_ editor: NSTextView) throws -> [[String: String]] {
    let manager = try #require(editor.textLayoutManager)
    let range = try #require(manager.textContentManager?.documentRange)
    manager.invalidateLayout(for: range); manager.ensureLayout(for: range)
    var lines: [[String: String]] = []
    manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
        for line in fragment.textLineFragments {
            lines.append(["frame": NSStringFromRect(fragment.layoutFragmentFrame), "bounds": NSStringFromRect(line.typographicBounds),
                          "origin": NSStringFromPoint(line.glyphOrigin), "text": line.attributedString.string])
        }
        return true
    }
    return lines
}
@MainActor private final class PreflightEditorFixtureState: ObservableObject {
    @Published var text = "Kott\n入力\nA🫧B\none two three four five six seven eight nine"
    @Published var rich = AttributedString("rich")
    @Published var field = "field"
    @Published var changed = false
    @Published var leading = 1.4
    @Published var tick = 0
    @Published var explicitHeight: AttributedString.LineHeight?
    @Published var dark = false
}
@ViewBuilder @MainActor private func preflightEditorModifiers<Content: View>(_ content: Content, sizeFirst: Bool, changed: Bool,
                                                                    leadingMode: Bool, leading: Double) -> some View {
    let size: TW.TextSize = changed ? .xxl : .xl
    let color: Color = changed ? .blue : .red
    if leadingMode {
        content.text(size).text(color).leadingEm(leading)
    } else if sizeFirst { content.text(size).text(color) }
    else { content.text(color).text(size) }
}
private struct PreflightEditorFixtureScene: View {
    @ObservedObject var state: PreflightEditorFixtureState
    let sizeFirst: Bool
    let leadingMode: Bool
    var body: some View {
        preflightEditorModifiers(
            VStack {
                TextEditor(text: $state.text).padding(0).frame(height: 140)
                TextEditor(text: $state.rich).frame(height: 70)
                TextField("Field", text: $state.field)
                Text("Other \(state.tick)")
            }.preflight(),
            sizeFirst: sizeFirst, changed: state.changed, leadingMode: leadingMode, leading: state.leading)
            .frame(width: 260, height: 320)
    }
}
private struct PreflightEditorReferenceScene: View {
    let text: String
    let changed: Bool
    let sizeFirst: Bool
    let leadingMode: Bool
    let leading: Double
    var body: some View {
        preflightEditorModifiers(TextEditor(text: .constant(text)).textEditorStyle(.plain).preflight(),
            sizeFirst: sizeFirst, changed: changed, leadingMode: leadingMode, leading: leading)
            .frame(width: 260, height: 140)
    }
}
extension NativeControlTests {
    @Test func preflightEditorUtilitiesRetainCompositionAfterErasure() async throws {
        _ = NSApplication.shared
        for mode in 0..<3 {
            let state = PreflightEditorFixtureState()
            let host = NSHostingView(rootView: PreflightEditorFixtureScene(state: state, sizeFirst: mode != 1, leadingMode: mode == 2))
            host.frame = CGRect(x: 0, y: 0, width: 260, height: 320)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            func settle() async throws {
                for _ in 0..<6 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
            }
            try await settle()
            let editor = try #require(preflightEditorDescendants(host).compactMap { $0 as? NSTextView }.first { $0.string == state.text })
            let rich = try #require(preflightEditorDescendants(host).compactMap { $0 as? NSTextView }.first { $0.string == "rich" })
            let field = try #require(preflightEditorDescendants(host).compactMap { $0 as? NSTextField }.first { $0.stringValue == "field" })
            let storage = editor.textStorage
            try #require(window.makeFirstResponder(editor))
            editor.setSelectedRange(NSRange(location: 1, length: 2))
            editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: editor.selectedRange())
            try await settle(); try #require(editor.hasMarkedText())
            let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
            for phase in 0..<4 {
                if phase == 0 { state.changed = true }
                if phase == 1 { state.tick += 1 }
                if phase == 2 { state.leading = 1.1 }
                if phase == 3 { state.changed = false }
                try await settle()
                #expect(preflightEditorDescendants(host).contains { $0 === editor } && editor.textStorage === storage)
                #expect(editor.hasMarkedText() && editor.markedRange() == marked)
                #expect(editor.selectedRange() == selected && editor.string == text && window.firstResponder === editor)
                #expect(state.text == "Kott\n入力\nA🫧B\none two three four five six seven eight nine")
                #expect(editor.font?.pointSize == (state.changed ? 24 : 20))
                #expect(rich.font?.pointSize == (state.changed ? 24 : 20))
                #expect(field.font?.pointSize == (state.changed ? 24 : 20))
                let reference = NSHostingView(rootView: PreflightEditorReferenceScene(text: editor.string,
                    changed: state.changed, sizeFirst: mode != 1, leadingMode: mode == 2, leading: state.leading))
                reference.frame = CGRect(x: 0, y: 0, width: 260, height: 140)
                reference.layoutSubtreeIfNeeded()
                let native = try #require(preflightEditorDescendants(reference).compactMap { $0 as? NSTextView }.first)
                #expect(try preflightEditorLines(editor) == preflightEditorLines(native))
                #expect(editor.textColor == native.textColor)
            }
            editor.insertText("確", replacementRange: editor.markedRange()); try await settle()
            #expect(editor.string == "K確t\n入力\nA🫧B\none two three four five six seven eight nine")
            #expect(state.text == editor.string)
        }
    }
}
private struct PreflightForegroundScene: View {
    let bridge: Bool
    let order: Int
    let state: PreflightEditorFixtureState
    var body: some View {
        Group {
            if bridge { control }
            else { control.textEditorStyle(.plain) }
        }.preflight().text(TW.TextSize.xl).frame(width: 220, height: 100)
    }
    @ViewBuilder var control: some View {
        if order == 0 { TextEditor(text: .constant("x")).foregroundStyle(Color.green).text(Color.red) }
        else if order == 1 { TextEditor(text: .constant("x")).text(Color.red).foregroundStyle(Color.green) }
        else { TextEditor(text: .constant("x")).text(TW.TextSize.xl).foregroundStyle(Color.green).text(Color.red) }
    }
}
private struct PreflightFontContextScene: View {
    @ObservedObject var state: PreflightEditorFixtureState
    let reference: Bool
    let text: String
    let variant: Bool
    let large: Bool
    let locale: String
    let enabled: Bool
    var body: some View {
        Group {
            if reference {
                PreflightEditorReferenceScene(text: text, changed: state.changed, sizeFirst: true, leadingMode: false, leading: 1.4)
            } else { PreflightEditorFixtureScene(state: state, sizeFirst: true, leadingMode: false) }
        }.fontFeatures(variant ? ["tnum": 1] : [:])
            .font(.system(size: 18, weight: variant ? .bold : .regular, design: variant ? .serif : .default))
            .environment(\.dynamicTypeSize, large ? .accessibility3 : .large)
            .environment(\.locale, Locale(identifier: locale)).disabled(!enabled)
    }
}
extension NativeControlTests {
    @Test func preflightEditorMatchesNativeForegroundAndFontContext() async throws {
        _ = NSApplication.shared
        for order in 0..<3 {
            let state = PreflightEditorFixtureState()
            let nativeHost = NSHostingView(rootView: PreflightForegroundScene(bridge: false, order: order, state: state))
            nativeHost.frame = CGRect(x: 0, y: 0, width: 220, height: 100); nativeHost.layoutSubtreeIfNeeded()
            let native = try #require(preflightEditorDescendants(nativeHost).compactMap { $0 as? NSTextView }.first)
            let host = NSHostingView(rootView: PreflightForegroundScene(bridge: true, order: order, state: state))
            host.frame = nativeHost.frame
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            for _ in 0..<5 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
            let editor = try #require(preflightEditorDescendants(host).compactMap { $0 as? NSTextView }.first)
            #expect(editor.textColor == native.textColor)
        }
        let state = PreflightEditorFixtureState()
        var variant = false, large = false, locale = "en_US", enabled = true
        func scene(reference: Bool, text: String) -> PreflightFontContextScene {
            PreflightFontContextScene(state: state, reference: reference, text: text, variant: variant, large: large, locale: locale, enabled: enabled)
        }
        let host = NSHostingView(rootView: scene(reference: false, text: state.text))
        host.frame = CGRect(x: 0, y: 0, width: 260, height: 320)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        func settle() async throws {
            for _ in 0..<6 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
        }
        try await settle()
        let editor = try #require(preflightEditorDescendants(host).compactMap { $0 as? NSTextView }.first { $0.string == state.text })
        let storage = editor.textStorage
        try #require(window.makeFirstResponder(editor))
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: editor.selectedRange())
        try await settle(); try #require(editor.hasMarkedText())
        let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
        for phase in 0..<2 {
            if phase == 0 { state.changed = true; variant = true } else { large = true }
            host.rootView = scene(reference: false, text: state.text)
            try await settle()
            let reference = NSHostingView(rootView: scene(reference: true, text: editor.string))
            reference.frame = CGRect(x: 0, y: 0, width: 260, height: 140); reference.layoutSubtreeIfNeeded()
            let native = try #require(preflightEditorDescendants(reference).compactMap { $0 as? NSTextView }.first)
            #expect(editor.hasMarkedText() && editor.markedRange() == marked)
            #expect(editor.selectedRange() == selected && editor.string == text && window.firstResponder === editor)
            #expect(editor.textStorage === storage)
            #expect(editor.font == native.font)
            let accessible = try #require(editor.accessibilityAttributedString(for: NSRange(location: 0, length: 1)))
            let nativeAccessible = try #require(native.accessibilityAttributedString(for: NSRange(location: 0, length: 1)))
            #expect(NSDictionary(dictionary: accessible.attributes(at: 0, effectiveRange: nil)) == NSDictionary(dictionary: nativeAccessible.attributes(at: 0, effectiveRange: nil)))
            #expect(try preflightEditorLines(editor) == preflightEditorLines(native))
        }
        editor.insertText("確", replacementRange: editor.markedRange()); try await settle()
        #expect(state.text == editor.string)
        for phase in 0..<3 {
            if phase == 0 { locale = "ar_SA" }
            if phase == 1 { enabled = false }
            if phase == 2 { enabled = true }
            host.rootView = scene(reference: false, text: state.text); try await settle()
            let reference = NSHostingView(rootView: scene(reference: true, text: state.text))
            reference.frame = CGRect(x: 0, y: 0, width: 260, height: 140); reference.layoutSubtreeIfNeeded()
            let native = try #require(preflightEditorDescendants(reference).compactMap { $0 as? NSTextView }.first)
            #expect(preflightEditorDescendants(host).contains { $0 === editor })
            #expect(editor.font == native.font && editor.isEditable == native.isEditable && editor.isSelectable == native.isSelectable)
            #expect(editor.textColor == native.textColor)
            #expect(try preflightEditorLines(editor) == preflightEditorLines(native))
        }
        try #require(window.makeFirstResponder(editor))
        #expect(window.firstResponder === editor)
    }
}
private struct PreflightOptionalParagraphScene: View {
    @ObservedObject var state: PreflightEditorFixtureState
    let bridge: Bool
    var body: some View {
        Group {
            if bridge { TextEditor(text: $state.text).lineHeight(state.explicitHeight) }
            else { TextEditor(text: $state.text).lineHeight(state.explicitHeight).textEditorStyle(.plain) }
        }.preflight().font(.system(size: 20)).frame(width: 260, height: 200)
            .environment(\.colorScheme, state.dark ? .dark : .light)
            .background(state.dark ? Color.black : Color.white)
    }
}
extension NativeControlTests {
    @Test func preflightOptionalAndEmptyParagraphUpdatesPreserveCompositionAndExternalStyles() async throws {
        _ = NSApplication.shared
        for empty in [false, true] {
            let state = PreflightEditorFixtureState()
            if empty { state.text = "" }
            let host = NSHostingView(rootView: PreflightOptionalParagraphScene(state: state, bridge: true))
            host.frame = CGRect(x: 0, y: 0, width: 260, height: 200)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            func settle() async throws {
                for _ in 0..<6 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
            }
            try await settle()
            let editor = try #require(preflightEditorDescendants(host).compactMap { $0 as? NSTextView }.first)
            let storage = editor.textStorage
            try #require(window.makeFirstResponder(editor))
            if empty {
                state.explicitHeight = .exact(points: 32); try await settle()
                let nativeState = PreflightEditorFixtureState(); nativeState.text = ""; nativeState.explicitHeight = state.explicitHeight
                let reference = NSHostingView(rootView: PreflightOptionalParagraphScene(state: nativeState, bridge: false))
                reference.frame = host.frame; reference.layoutSubtreeIfNeeded()
                let native = try #require(preflightEditorDescendants(reference).compactMap { $0 as? NSTextView }.first)
                #expect((editor.typingAttributes[.paragraphStyle] as? NSParagraphStyle) == (native.typingAttributes[.paragraphStyle] as? NSParagraphStyle))
            }
            editor.setSelectedRange(NSRange(location: 0, length: 0))
            editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: editor.selectedRange())
            try await settle()
            let marked = editor.markedRange(), selection = editor.selectedRange(), text = editor.string
            for height: AttributedString.LineHeight? in [.exact(points: 32), nil, .exact(points: 28), nil] {
                state.explicitHeight = height; try await settle()
                let nativeState = PreflightEditorFixtureState(); nativeState.text = text; nativeState.explicitHeight = height
                let reference = NSHostingView(rootView: PreflightOptionalParagraphScene(state: nativeState, bridge: false))
                reference.frame = host.frame; reference.layoutSubtreeIfNeeded()
                let native = try #require(preflightEditorDescendants(reference).compactMap { $0 as? NSTextView }.first)
                #expect(editor.hasMarkedText() && editor.markedRange() == marked && editor.selectedRange() == selection)
                #expect(editor.string == text && editor.textStorage === storage && window.firstResponder === editor)
                #expect(try preflightEditorLines(editor) == preflightEditorLines(native))
            }
            let liveStorage = try #require(editor.textStorage)
            let currentParagraph = try #require(liveStorage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
            let externalPublic = currentParagraph.mutableCopy() as! NSMutableParagraphStyle
            externalPublic.firstLineHeadIndent = 11; externalPublic.headIndent = 7
            externalPublic.tabStops = [NSTextTab(textAlignment: .left, location: 73)]
            externalPublic.defaultTabInterval = 41
            liveStorage.addAttribute(.paragraphStyle, value: externalPublic, range: NSRange(location: 0, length: liveStorage.length))
            let defaultParagraph = externalPublic.mutableCopy() as! NSMutableParagraphStyle
            defaultParagraph.firstLineHeadIndent = 13
            editor.defaultParagraphStyle = defaultParagraph
            let typingParagraph = externalPublic.mutableCopy() as! NSMutableParagraphStyle
            typingParagraph.firstLineHeadIndent = 17
            var typing = editor.typingAttributes; typing[.paragraphStyle] = typingParagraph; editor.typingAttributes = typing
            try await settle()
            state.explicitHeight = .exact(points: 32); try await settle()
            let updated = try #require(liveStorage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
            #expect(updated.firstLineHeadIndent == 11 && updated.headIndent == 7)
            #expect(updated.tabStops == externalPublic.tabStops && updated.defaultTabInterval == 41)
            #expect(editor.defaultParagraphStyle?.firstLineHeadIndent == 13)
            #expect((editor.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.firstLineHeadIndent == 17)
            #expect(editor.hasMarkedText() && editor.markedRange() == marked && editor.selectedRange() == selection)
            let externalState = PreflightEditorFixtureState(); externalState.text = text; externalState.explicitHeight = .exact(points: 45)
            let externalHost = NSHostingView(rootView: PreflightOptionalParagraphScene(state: externalState, bridge: false))
            externalHost.frame = host.frame; externalHost.layoutSubtreeIfNeeded()
            let externalEditor = try #require(preflightEditorDescendants(externalHost).compactMap { $0 as? NSTextView }.first)
            let externalRule = try #require(externalEditor.textStorage?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
            liveStorage.addAttribute(.paragraphStyle, value: externalRule, range: NSRange(location: 0, length: liveStorage.length))
            try await settle()
            state.explicitHeight = .exact(points: 28); try await settle()
            #expect((liveStorage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle) == externalRule)
            #expect(editor.hasMarkedText())
            let externalFont = NSFont.monospacedSystemFont(ofSize: 27, weight: .medium)
            let externalColor = NSColor.systemPurple
            editor.font = externalFont; editor.textColor = externalColor
            liveStorage.addAttribute(.kern, value: 0.3, range: NSRange(location: 0, length: liveStorage.length))
            try await settle()
            #expect(editor.font == externalFont && editor.textColor == externalColor)
            #expect(editor.hasMarkedText() && editor.markedRange() == marked && editor.selectedRange() == selection)
            editor.insertText("確", replacementRange: editor.markedRange()); try await settle()
            editor.insertText("a", replacementRange: editor.selectedRange()); try await settle()
            #expect(state.text == editor.string)
            #expect(editor.textStorage === storage)
        }
    }
}
private struct PreflightExplicitStyle: TextEditorStyle {
    func makeBody(configuration: Configuration) -> some View {
        PlainTextEditorStyle().makeBody(configuration: configuration)
            .font(.system(size: 17, weight: .bold)).foregroundStyle(Color.orange)
    }
}
private struct PreflightResetComparison: ViewModifier {
    let bridge: Bool
    let state: PreflightEditorFixtureState
    func body(content: Content) -> some View {
        if bridge { content.textEditorStyle(TWPreflightTextEditorStyle()) }
        else { content.textEditorStyle(.plain) }
    }
}
private struct PreflightCustomStyleComparisonScene: View {
    let state: PreflightEditorFixtureState
    let bridge: Bool
    let order: Int
    var body: some View {
        Group {
            if order == 0 {
                TextEditor(text: .constant("MMMM x"))
                    .textEditorStyle(PreflightExplicitStyle())
                    .modifier(PreflightResetComparison(bridge: bridge, state: state))
            } else if order == 1 {
                TextEditor(text: .constant("MMMM x"))
                    .modifier(PreflightResetComparison(bridge: bridge, state: state))
                    .textEditorStyle(PreflightExplicitStyle())
            } else {
                TextEditor(text: .constant("MMMM x"))
                    .modifier(PreflightResetComparison(bridge: bridge, state: state))
            }
        }.preflight().font(.system(size: 24)).foregroundStyle(Color(.sRGB, red: 0.2, green: 0.3, blue: 0.4))
            .frame(width: 260, height: 100).background(Color.white)
    }
}
extension NativeControlTests {
    @Test func preflightEditorRetainsExplicitStylePrecedenceAndRenderedColor() async throws {
        _ = NSApplication.shared
        for order in 0..<3 {
            var referenceFont: NSFont?, referenceColor: NSColor?, referenceLines: [[String: String]]?, referencePixels: [UInt32]?, referenceInitialPixels: [UInt32]?
            for bridge in [false, true] {
                let state = PreflightEditorFixtureState()
                let host = NSHostingView(rootView: PreflightCustomStyleComparisonScene(state: state, bridge: bridge, order: order))
                host.frame = CGRect(x: 0, y: 0, width: 260, height: 100)
                let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host
                defer { window.close() }
                // Observe the first native paint before yielding to the scoped setter.
                host.layoutSubtreeIfNeeded()
                let initialPixels = try preflightEditorPixels(host)
                #expect(initialPixels.contains { pixel in
                    let red = (pixel >> 24) & 255, green = (pixel >> 16) & 255, blue = (pixel >> 8) & 255
                    return pixel & 255 != 0 && (red != green || green != blue)
                })
                if bridge { #expect(initialPixels == referenceInitialPixels) }
                else { referenceInitialPixels = initialPixels }
                for _ in 0..<5 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
                let editor = try #require(preflightEditorDescendants(host).compactMap { $0 as? NSTextView }.first)
                let pixels = try preflightEditorPixels(host)
                #expect(pixels.contains { pixel in
                    let red = (pixel >> 24) & 255, green = (pixel >> 16) & 255, blue = (pixel >> 8) & 255
                    return pixel & 255 != 0 && (red != green || green != blue)
                })
                if bridge {
                    #expect(editor.font == referenceFont && editor.textColor == referenceColor)
                    #expect(try preflightEditorLines(editor) == referenceLines)
                    #expect(pixels == referencePixels)
                } else {
                    referenceFont = editor.font; referenceColor = editor.textColor
                    referenceLines = try preflightEditorLines(editor); referencePixels = pixels
                }
            }
        }
    }
}
extension NativeControlTests {
    @Test func preflightPrimaryForegroundTracksAppearanceWithoutLosingComposition() async throws {
        _ = NSApplication.shared
        let state = PreflightEditorFixtureState(); state.text = "MMMM x"
        let host = NSHostingView(rootView: PreflightOptionalParagraphScene(state: state, bridge: true))
        host.frame = CGRect(x: 0, y: 0, width: 260, height: 200)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        func settle() async throws {
            for _ in 0..<6 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
        }
        try await settle()
        let editor = try #require(preflightEditorDescendants(host).compactMap { $0 as? NSTextView }.first)
        let storage = editor.textStorage
        for dark in [true, false, true] {
            try #require(window.makeFirstResponder(editor))
            let committed = state.text
            editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: 2, length: 1))
            try await settle()
            try #require(editor.hasMarkedText())
            let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
            state.dark = dark; try await settle()
            #expect(editor.hasMarkedText() && editor.markedRange() == marked && editor.selectedRange() == selected)
            #expect(editor.string == text && editor.textStorage === storage && window.firstResponder === editor)
            #expect(state.text == committed)
            let nativeState = PreflightEditorFixtureState(); nativeState.text = editor.string; nativeState.dark = dark
            let reference = NSHostingView(rootView: PreflightOptionalParagraphScene(state: nativeState, bridge: false))
            reference.frame = host.frame
            let referenceWindow = NSWindow(contentRect: reference.frame, styleMask: [.titled], backing: .buffered, defer: false)
            referenceWindow.isReleasedWhenClosed = false; referenceWindow.contentView = reference
            defer { referenceWindow.close() }
            reference.layoutSubtreeIfNeeded()
            let native = try #require(preflightEditorDescendants(reference).compactMap { $0 as? NSTextView }.first)
            #expect(editor.textColor == native.textColor)
            let accessible = try #require(editor.accessibilityAttributedString(for: NSRange(location: 0, length: 1)))
            let nativeAccessible = try #require(native.accessibilityAttributedString(for: NSRange(location: 0, length: 1)))
            #expect(NSDictionary(dictionary: accessible.attributes(at: 0, effectiveRange: nil)) == NSDictionary(dictionary: nativeAccessible.attributes(at: 0, effectiveRange: nil)))
            editor.insertText("確", replacementRange: editor.markedRange()); try await settle()
            #expect(state.text == editor.string)
            #expect(window.makeFirstResponder(nil))
            nativeState.text = editor.string; reference.layoutSubtreeIfNeeded()
            let actualPixels = try preflightEditorPixels(host), expectedPixels = try preflightEditorPixels(reference)
            #expect(Set(actualPixels).count > 2)
            #expect(actualPixels == expectedPixels)
        }
    }
}
#endif
