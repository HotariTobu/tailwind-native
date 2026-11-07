import Testing
@testable import swiftui

struct BoxModelTests {
    @Test func percentagePaddingUsesInlineReferenceAndDefersIntrinsicContribution() {
        #expect(TWBoxPaddingLength.fraction(0.1).resolve(inlineReference: 200) == 20)
        #expect(TWBoxPaddingLength.fraction(0.1).resolve(inlineReference: nil) == 0)
        #expect(TWBoxPaddingLength.points(16).resolve(inlineReference: 200) == 16)
        #expect(TWBoxPaddingLength.points(16).resolve(inlineReference: 200, nativeScale: 2) == 32)
        #expect(TWBoxPaddingLength.fraction(0.1).resolve(inlineReference: 200, nativeScale: 2) == 20)
    }
    @Test func definiteBorderBoxIncludesPaddingAndBorder() {
        #expect(TWBoxAxis.resolve(declared: 100, intrinsicContent: 0, padding: 8, border: 4)
            == TWBoxAxis(content: 88, paddingBox: 96, borderBox: 100))
        #expect(TWBoxAxis.resolve(declared: 80, intrinsicContent: 0, padding: 32, border: 0)
            == TWBoxAxis(content: 48, paddingBox: 80, borderBox: 80))
    }
    @Test func contentBoxAndPaddingFloor() {
        #expect(TWBoxAxis.resolve(declared: 80, intrinsicContent: 0, padding: 32, border: 4, sizing: .content)
            == TWBoxAxis(content: 80, paddingBox: 112, borderBox: 116))
        #expect(TWBoxAxis.resolve(declared: 10, intrinsicContent: 0, padding: 32, border: 4)
            == TWBoxAxis(content: 0, paddingBox: 32, borderBox: 36))
    }
    @Test func boundsReferToSelectedBoxAndMinimumWins() {
        #expect(TWBoxAxis.resolve(declared: 100, minimum: 80, maximum: 60, intrinsicContent: 0, padding: 32, border: 4).borderBox == 80)
        #expect(TWBoxAxis.resolve(declared: 100, maximum: 60, intrinsicContent: 0, padding: 32, border: 4, sizing: .content).borderBox == 96)
    }
    @Test func intrinsicKeywordAlwaysIncludesInsets() {
        for mode in [TW.BoxSizing.border, .content] {
            #expect(TWBoxAxis.resolve(declared: nil, intrinsicContent: 20, padding: 32, border: 4,
                sizing: mode, intrinsicKeyword: true).borderBox == 56)
        }
    }
}
