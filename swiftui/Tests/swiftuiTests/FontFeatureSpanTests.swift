import SwiftUI
import CoreText
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

private struct AttributedFeatureScene: View {
    @Environment(\.self) private var environment
    let mode: Int
    let native: Bool
    var digits = "1188"
    var includeSuffix = true
    var body: some View {
        var first = AttributedString(digits)
        let font = Font.system(.body, design: .serif).bold().italic()
        first.swiftUI.font = font
        first.swiftUI.foregroundColor = .blue
        first.swiftUI.tracking = 0.2
        if native {
            if mode == 1 { first.swiftUI.font = font.monospacedDigit() }
        } else {
            switch mode {
            case 1: first = first.tabularNums(in: environment)
            case 2: first = first.proportionalNums(in: environment)
            case 3: first = first.tabularNums(in: environment).proportionalNums(in: environment).normalNums(in: environment)
            case 4, 5:
                first = first.variant(mode == 5) { value, active in
                    active ? value.proportionalNums(in: environment) : value
                }
            default: break
            }
        }
        if includeSuffix {
            var last = AttributedString(" 1188")
            last.swiftUI.font = .system(size: 19, design: .monospaced)
            last.swiftUI.foregroundColor = .red
            last.swiftUI.underlineStyle = .single
            first += last
        }
        return Text(first)
    }
}

@MainActor @Test func attributedNumericFeaturesShapeNativeRunsAndPreserveTheirOtherAttributes() throws {
    func image(mode: Int, native: Bool, rtl: Bool, type: DynamicTypeSize, digits: String = "1188", suffix: Bool = true) throws -> CGImage {
        try #require(ImageRenderer(content: AttributedFeatureScene(mode: mode, native: native, digits: digits, includeSuffix: suffix)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            .dynamicTypeSize(type)).cgImage)
    }
    func bytes(_ image: CGImage) throws -> [UInt8] { Array(try #require(image.dataProvider?.data) as Data) }
    for rtl in [false, true] {
        for type in [DynamicTypeSize.large, .accessibility3] {
            for mode in 0...5 {
                let actual = try image(mode: mode, native: false, rtl: rtl, type: type)
                let expected = try image(mode: mode, native: true, rtl: rtl, type: type)
                #expect(actual.width == expected.width && actual.height == expected.height)
                #expect(try bytes(actual) == bytes(expected))
            }
            let one = try image(mode: 1, native: false, rtl: rtl, type: type, digits: "1111", suffix: false)
            let eight = try image(mode: 1, native: false, rtl: rtl, type: type, digits: "8888", suffix: false)
            #expect(one.width == eight.width)
            let proportionalOne = try image(mode: 2, native: false, rtl: rtl, type: type, digits: "1111", suffix: false)
            let proportionalEight = try image(mode: 2, native: false, rtl: rtl, type: type, digits: "8888", suffix: false)
            #expect(proportionalOne.width != proportionalEight.width)
        }
    }
}

@MainActor @Test func attributedFeaturesKeepNativeFontsCharactersAndColorsWhileResolvingInheritedFonts() throws {
    var environment = EnvironmentValues()
    environment.font = .system(size: 29, weight: .semibold, design: .serif)
    let native = try #require(NSFont(name: "Georgia-BoldItalic", size: 23))
    var explicit = AttributedString("Native")
    explicit.appKit.font = native
    explicit.swiftUI.foregroundColor = .red
    explicit.swiftUI.strikethroughStyle = .single
    let original = explicit
    #expect(explicit.fontFeatures([:], in: environment) == original)
    let output = explicit.tabularNums(in: environment)
    #expect(explicit == original)
    #expect(output.characters.elementsEqual(explicit.characters))
    #expect(output.swiftUI.foregroundColor == .red)
    #expect(output.swiftUI.strikethroughStyle == .single)
    let resolved = try #require(output.swiftUI.font).resolve(in: environment.fontResolutionContext)
    #expect(resolved.pointSize == 23)
    #expect(resolved.isBold && resolved.isItalic)
    #expect(CTFontCopyPostScriptName(resolved.ctFont) as String == native.fontName)
    var mixed = explicit
    var other = AttributedString(" Other")
    other.swiftUI.font = .system(size: 31, design: .monospaced)
    other.swiftUI.foregroundColor = .blue
    mixed += other
    let mixedOutput = mixed.tabularNums(in: environment)
    #expect(mixedOutput.characters.elementsEqual(mixed.characters))
    #expect(mixedOutput.runs.count == mixed.runs.count)
    for (before, after) in zip(mixed.runs, mixedOutput.runs) {
        #expect(before.range == after.range)
        #expect(before.swiftUI.foregroundColor == after.swiftUI.foregroundColor)
        #expect(before.swiftUI.strikethroughStyle == after.swiftUI.strikethroughStyle)
    }
    let resolvedRuns = mixedOutput.runs.compactMap { $0.swiftUI.font?.resolve(in: environment.fontResolutionContext) }
    #expect(resolvedRuns.map(\.pointSize) == [23, 31])
    #expect(resolvedRuns[0].isItalic && resolvedRuns[0].isBold)
    #expect(resolvedRuns[1].isMonospaced)
    let inherited = AttributedString("Inherited").tabularNums(in: environment)
    let inheritedFont = try #require(inherited.swiftUI.font).resolve(in: environment.fontResolutionContext)
    #expect(inheritedFont.pointSize == 29)
    let expectedFont = try #require(environment.font).resolve(in: environment.fontResolutionContext)
    let weight = try #require((CTFontCopyTraits(inheritedFont.ctFont) as NSDictionary)[kCTFontWeightTrait] as? Double)
    let expectedWeight = try #require((CTFontCopyTraits(expectedFont.ctFont) as NSDictionary)[kCTFontWeightTrait] as? Double)
    #expect(abs(weight - expectedWeight) < 0.000001)
}
#endif
