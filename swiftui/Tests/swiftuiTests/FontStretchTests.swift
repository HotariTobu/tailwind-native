import SwiftUI
import CoreText
import Testing
@testable import swiftui

private func widthAdvance(_ font: CTFont, text: String = "HHHH") -> Double {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text,
        attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
    return CTLineGetTypographicBounds(line, nil, nil, nil)
}

private func widthVariations(_ font: CTFont) -> [NSNumber: NSNumber] {
    CTFontCopyVariation(font) as? [NSNumber: NSNumber] ?? [:]
}
private func widthFeatures(_ font: CTFont) -> [String: Int] {
    var result: [String: Int] = [:]
    for feature in CTFontCopyAttribute(font, kCTFontFeatureSettingsAttribute) as? [[String: Any]] ?? [] {
        if let tag = feature[kCTFontOpenTypeFeatureTag as String] as? String,
           let value = feature[kCTFontOpenTypeFeatureValue as String] as? NSNumber { result[tag] = value.intValue }
    }
    return result
}

private func widthLineCount(_ font: CTFont) -> Int {
    let text = NSAttributedString(string: "HHHH HHHH HHHH HHHH",
        attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
    let setter = CTFramesetterCreateWithAttributedString(text)
    let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0),
        CGPath(rect: CGRect(x: 0, y: 0, width: 120, height: 500), transform: nil), nil)
    return CFArrayGetCount(CTFrameGetLines(frame))
}

@MainActor private final class WidthResolution {
    var base: CTFont?
    var stretched: CTFont?
}

private struct WidthTextProbe: View {
    @Environment(\.fontResolutionContext) private var context
    let source: Font
    let percentage: Double
    let active: Bool
    let resolution: WidthResolution
    var body: some View {
        let base = source.resolve(in: context).ctFont
        let stretched = base.fontStretch(percentage, active)
        let modified = Font(stretched)
        resolution.base = base
        resolution.stretched = stretched
        return Text("HHHH HHHH HHHH HHHH").font(modified).foregroundStyle(.black).frame(width: 120)
    }
}

@MainActor struct FontStretchTests {
    @Test func variableWidthsChangeNativeAdvancesAndWrappingWithoutChangingOtherAxesOrFeatures() throws {
        let system = try #require(CTFontCreateUIFontForLanguage(.system, 24, nil))
        let optical = CTFontDescriptorCreateCopyWithVariation(CTFontCopyFontDescriptor(system),
            NSNumber(value: 0x6F70737A), 12)
        let weighted = CTFontDescriptorCreateCopyWithVariation(optical, NSNumber(value: 0x77676874), 700)
        let base = CTFontCreateWithFontDescriptor(weighted, 24, nil)
        let source = twFontWithFeatures(base, ["tnum": 1, "liga": 0])
        let original = widthVariations(source)
        let features = widthFeatures(source)
        var advances: [Double] = []
        for percentage in FontStretch.allCases.map(\.rawValue) {
            let result = source.fontStretch(percentage)
            let axes = widthVariations(result)
            #expect((axes[NSNumber(value: 0x77647468)]?.doubleValue ?? 100) == min(150, percentage))
            for (key, value) in original where key.uint32Value != 0x77647468 { #expect(axes[key] == value) }
            #expect(CTFontGetSize(result) == CTFontGetSize(source))
            #expect(CTFontGetMatrix(result) == CTFontGetMatrix(source))
            #expect(widthFeatures(result) == features)
            advances.append(widthAdvance(result))
        }
        for pair in zip(advances.prefix(8), advances.dropFirst().prefix(7)) { #expect(pair.0 < pair.1) }
        #expect(abs(advances[7] - advances[8]) < 0.001, "Unavailable wider axis values use the closest real design")
        #expect(widthLineCount(source.fontStretch(50)) < widthLineCount(source.fontStretch(100)))
        let custom = source.fontStretch(82.25)
        #expect(widthVariations(custom)[NSNumber(value: 0x77647468)]?.doubleValue == 82.25)
        #expect(widthAdvance(source.fontStretch(75)) < widthAdvance(custom))
        #expect(widthAdvance(custom) < widthAdvance(source.fontStretch(87.5)))
        var matrix = CGAffineTransform(a: 1, b: 0.1, c: 0.2, d: 1, tx: 2, ty: 3)
        let transformedSource = CTFontCreateCopyWithAttributes(source, 0, &matrix, nil)
        #expect(CTFontGetMatrix(transformedSource.fontStretch(75)) == CTFontGetMatrix(transformedSource))
        #expect(source.fontStretch(75, false) === source)
    }

    @Test func legacyAATWidthsUseProportionsAndStaticFamiliesSelectRealFacesWithoutSyntheticScaling() throws {
        let legacy = CTFontCreateWithName("Skia" as CFString, 24, nil)
        let legacyWidth = legacy.fontStretch(75)
        #expect(abs(try #require(widthVariations(legacyWidth)[NSNumber(value: 0x77647468)]).doubleValue - 0.75) < 0.001)
        #expect(widthAdvance(legacyWidth) < widthAdvance(legacy.fontStretch(.normal)))
        let bold = twFontWithFeatures(CTFontCreateWithName("HelveticaNeue-Bold" as CFString, 24, nil), ["liga": 0])
        let condensed = bold.fontStretch(.condensed)
        #expect(CTFontCopyFamilyName(condensed) == CTFontCopyFamilyName(bold))
        #expect(CTFontCopyPostScriptName(condensed) as String == "HelveticaNeue-CondensedBold")
        #expect(CTFontGetSymbolicTraits(condensed).contains(.traitBold))
        #expect(CTFontGetSize(condensed) == 24 && CTFontGetMatrix(condensed) == CTFontGetMatrix(bold))
        #expect(widthAdvance(condensed) < widthAdvance(bold))
        var matrix = CGAffineTransform(a: 1, b: 0.1, c: 0.2, d: 1, tx: 2, ty: 3)
        let transformed = CTFontCreateCopyWithAttributes(bold, 0, &matrix, nil)
        #expect(CTFontGetMatrix(transformed.fontStretch(75)) == CTFontGetMatrix(transformed))
        #expect(widthFeatures(condensed) == widthFeatures(bold))
        let fixed = CTFontCreateWithName("Courier" as CFString, 24, nil)
        for percentage in FontStretch.allCases.map(\.rawValue) {
            let selected = fixed.fontStretch(percentage)
            #expect(selected === fixed)
            #expect(widthAdvance(selected) == widthAdvance(fixed))
        }
    }

    @Test func standardSwiftUITextUsesTheCallersFontContextAndNativeLineWrapping() throws {
        var heights: [Int] = []
        for percentage in [50.0, 100] {
            let resolution = WidthResolution()
            let renderer = ImageRenderer(content: WidthTextProbe(source: .system(size: 24, weight: .bold).monospacedDigit(),
                percentage: percentage, active: true, resolution: resolution))
            let image = try #require(renderer.cgImage)
            heights.append(image.height)
            let base = try #require(resolution.base), changed = try #require(resolution.stretched)
            #expect(CTFontGetSize(base) == CTFontGetSize(changed))
            #expect(CTFontGetSymbolicTraits(changed).contains(.traitBold))
            #expect(widthAdvance(changed) <= widthAdvance(base))
        }
        #expect(heights[0] < heights[1])
        let base = try #require(CTFontCreateUIFontForLanguage(.system, 24, nil))
        let boldFirst = try #require(CTFontCreateCopyWithSymbolicTraits(base, 0, nil, .traitBold, .traitBold))
        for font in [boldFirst.fontStretch(75)] {
            #expect(widthVariations(font)[NSNumber(value: 0x77647468)]?.doubleValue == 75)
            #expect(CTFontGetSymbolicTraits(font).contains(.traitBold))
        }
        let italic = try #require(CTFontCreateCopyWithSymbolicTraits(base, 0, nil, .traitItalic, .traitItalic))
        let closestItalic = italic.fontStretch(75)
        #expect(CTFontGetSymbolicTraits(closestItalic).contains(.traitItalic))
        #expect(CTFontCopyFamilyName(closestItalic) == CTFontCopyFamilyName(italic))
        for size in [DynamicTypeSize.large, .accessibility3] {
            let resolution = WidthResolution()
            let renderer = ImageRenderer(content: WidthTextProbe(source: .body, percentage: 75, active: true,
                resolution: resolution).environment(\.dynamicTypeSize, size))
            _ = try #require(renderer.cgImage)
            let base = try #require(resolution.base), changed = try #require(resolution.stretched)
            #expect(CTFontGetSize(base) == CTFontGetSize(changed), "Preserve the native font-context scaling")
        }
    }
}

#if os(macOS)
import AppKit

@MainActor private final class WidthInputState: ObservableObject {
    @Published var percentage = 75.0
    @Published var active = true
    @Published var text = "Kept"
}
private struct WidthInputScene: View {
    @ObservedObject var state: WidthInputState
    @Environment(\.fontResolutionContext) private var context
    var body: some View {
        TextField("Input", text: $state.text)
            .font(Font(Font.system(size: 24, weight: .bold).resolve(in: context).ctFont.fontStretch(state.percentage, state.active)))
            .textFieldStyle(.plain).frame(width: 220, height: 60)
    }
}

extension NativeControlTests {
    @Test func fontWidthKeepsTheStandardSwiftUIFieldEditorFocusSelectionAndNativeComposition() async throws {
        _ = NSApplication.shared
        let state = WidthInputState()
        let host = NSHostingView(rootView: WidthInputScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 240, height: 80)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        func settle() async throws {
            for _ in 0..<3 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
        }
        @MainActor func fields(_ view: NSView) -> [NSTextField] {
            ((view as? NSTextField).map { [$0] } ?? []) + view.subviews.flatMap(fields)
        }
        try await settle()
        let field = try #require(fields(host).first { $0.isEditable })
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: editor.selectedRange())
        try #require(editor.hasMarkedText())
        let marked = editor.markedRange(), selection = editor.selectedRange(), sourceText = editor.string
        let selectedAttributes = NSDictionary(dictionary: editor.selectedTextAttributes)
        for (percentage, active) in [(50.0, true), (150, true), (75, false), (75, true)] {
            state.percentage = percentage; state.active = active
            try await settle()
            #expect(fields(host).contains { $0 === field })
            #expect(field.currentEditor() === editor && window.firstResponder === editor)
            #expect(editor.string == sourceText && editor.selectedRange() == selection)
            #expect(editor.hasMarkedText() && editor.markedRange() == marked)
            #expect(NSDictionary(dictionary: editor.selectedTextAttributes) == selectedAttributes)
            let font = try #require(field.font)
            #expect(font.pointSize == 24)
            let width = widthVariations(font as CTFont)[NSNumber(value: 0x77647468)]?.doubleValue ?? 100
            #expect(width == (active ? percentage : 100))
        }
        editor.insertText("確", replacementRange: editor.markedRange())
        try await settle()
        #expect(editor.string == "K確t")
    }
}
#endif
