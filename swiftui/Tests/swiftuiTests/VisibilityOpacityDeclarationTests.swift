import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor private func declarationPixels<V: View>(_ view: V) throws -> (Int, Int, Data) {
    let image = try #require(ImageRenderer(content: view).cgImage)
    let bytes = try #require(image.dataProvider?.data)
    return (image.width, image.height, bytes as Data)
}
@MainActor private func requireSameDeclarationPixels<A: View, B: View>(_ actual: A, _ reference: B) throws {
    let a = try declarationPixels(actual), b = try declarationPixels(reference)
    #expect(a.0 == b.0 && a.1 == b.1)
    #expect(a.2 == b.2)
}
@MainActor @Test func invisibleLastFalseRestoresOriginalNativePixelsAndLayout() throws {
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).invisible(true).invisible(false),
                                     Color.red.frame(width: 20, height: 20))
}
@MainActor @Test func opacityPercentUsesTheLastUtilityDeclaration() throws {
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).opacityPercent(50).opacityPercent(100),
                                     Color.red.frame(width: 20, height: 20))
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).opacityPercent(50).opacityPercent(25),
                                     Color.red.frame(width: 20, height: 20).opacity(0.25))
}
@MainActor @Test func opacityDeclarationPreservesAuthoredNativeOpacityStacks() throws {
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).opacity(0.5).opacityPercent(50).opacityPercent(100),
                                     Color.red.frame(width: 20, height: 20).opacity(0.5))
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).opacityPercent(50).opacity(0.5).opacityPercent(100),
                                     Color.red.frame(width: 20, height: 20).opacity(0.5))
    // Native opacity remains a composition operation rather than a utility declaration.
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).opacity(0.5).opacity(0.5),
                                     Color.red.frame(width: 20, height: 20).opacity(0.25))
}
@MainActor @Test func declarationVariantsRestoreTheIndependentNativeAppearance() throws {
    for active in [false, true, false, true] {
        let opacity = Color.red.frame(width: 20, height: 20).opacityPercent(50)
            .variant(active) { view, matches in view.opacityPercent(matches ? 100 : 25) }
        try requireSameDeclarationPixels(opacity, Color.red.frame(width: 20, height: 20).opacity(active ? 1 : 0.25))
        let visibility = Color.red.frame(width: 20, height: 20).invisible(true)
            .variant(active) { view, matches in view.invisible(!matches) }
        try requireSameDeclarationPixels(visibility, Color.red.frame(width: 20, height: 20).opacity(active ? 1 : 0))
    }
}
@MainActor @Test func latestOpacityKeepsItsAuthoredNativeBackgroundScope() throws {
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).opacityPercent(50).background(.blue).opacityPercent(25),
                                     Color.red.frame(width: 20, height: 20).background(.blue).opacity(0.25))
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).opacityPercent(50).background(.blue).opacity(0.5).opacityPercent(100),
                                     Color.red.frame(width: 20, height: 20).background(.blue).opacity(0.5))
}
@MainActor @Test func visualDeclarationsRetainPreferredSizingAndLastValuesAcrossNativeCarriers() throws {
    try requireSameDeclarationPixels(Color.red.opacityPercent(50).w(20).h(20).opacityPercent(100),
                                     Color.red.w(20).h(20))
    try requireSameDeclarationPixels(Color.red.invisible(true).w(20).h(20).invisible(false),
                                     Color.red.w(20).h(20))
}
@MainActor @Test func visualDeclarationsPreserveNativeResizeCancellation() throws {
    try requireSameDeclarationPixels(Color.red.frame(width: 40, height: 40).resize(.both).opacityPercent(50).resize(.none),
                                     Color.red.frame(width: 40, height: 40).opacity(0.5))
    try requireSameDeclarationPixels(Color.red.frame(width: 40, height: 40).resize(.both).invisible(false).resize(.none),
                                     Color.red.frame(width: 40, height: 40))
}
@MainActor @Test func outerVisualDeclarationsOverrideUtilitiesProducedInsideEnvironmentVariants() throws {
    for dark in [false, true, false, true] {
        let scheme: ColorScheme = dark ? .dark : .light
        let view = Color.red.frame(width: 20, height: 20).opacityPercent(50)
            .dark { view, active in view.opacityPercent(active ? 25 : 50) }
            .opacityPercent(100).environment(\.colorScheme, scheme)
        let native = Color.red.frame(width: 20, height: 20).environment(\.colorScheme, scheme)
        try requireSameDeclarationPixels(view, native)
        let visibility = Color.red.frame(width: 20, height: 20).invisible(true)
            .dark { view, active in view.invisible(active) }
            .invisible(false).environment(\.colorScheme, scheme)
        try requireSameDeclarationPixels(visibility, native)
    }
    for direction in [LayoutDirection.leftToRight, .rightToLeft, .leftToRight] {
        let view = Color.red.frame(width: 20, height: 20).opacityPercent(50)
            .rtl { view, active in view.opacityPercent(active ? 25 : 50) }
            .opacityPercent(100).environment(\.layoutDirection, direction)
        try requireSameDeclarationPixels(view, Color.red.frame(width: 20, height: 20).environment(\.layoutDirection, direction))
    }
}
@MainActor @Test func nativeHiddenRemainsIndependentOfVisibilityDeclarations() throws {
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).invisible(true).hidden().invisible(false).background(.white),
                                     Color.red.frame(width: 20, height: 20).hidden().background(.white))
}
@MainActor @Test func lateVisualNeutralizationEvaluatesEachOriginalVariantTransformOnce() throws {
    var actualCalls = 0, nativeCalls = 0
    let actual = Color.red.frame(width: 20, height: 20).opacityPercent(50)
        .dark { view, active in
            actualCalls += 1
            return view.opacityPercent(active ? 25 : 50)
        }.opacityPercent(100).environment(\.colorScheme, .dark)
    let native = Color.red.frame(width: 20, height: 20)
        .dark { view, _ in nativeCalls += 1; return view }
        .environment(\.colorScheme, .dark)
    try requireSameDeclarationPixels(actual, native)
    #expect(nativeCalls > 0 && actualCalls == nativeCalls)
}
@MainActor @Test func visibilityAndOpacityKeepIndependentDeclarations() throws {
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).invisible(true).opacityPercent(100),
                                     Color.red.frame(width: 20, height: 20).opacity(0))
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).opacityPercent(0).invisible(false),
                                     Color.red.frame(width: 20, height: 20).opacity(0))
    try requireSameDeclarationPixels(Color.red.frame(width: 20, height: 20).invisible(true).opacityPercent(50).invisible(false).opacityPercent(100),
                                     Color.red.frame(width: 20, height: 20))
}
#endif
