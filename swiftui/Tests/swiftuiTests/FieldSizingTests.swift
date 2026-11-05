import SwiftUI
import Testing
import Synchronization
@testable import swiftui

#if os(macOS)
private final class FieldSizingMeasurement: Sendable {
    let value = Mutex<CGSize?>(nil)
}
private struct FieldSizingMeasureLayout: Layout {
    let proposed: ProposedViewSize
    let report: FieldSizingMeasurement
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let value = subviews[0].sizeThatFits(proposed)
        report.value.withLock { $0 = value }
        return value
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}
@MainActor private func measureField<Content: View>(_ content: Content, _ proposal: ProposedViewSize) throws -> CGSize {
    let report = FieldSizingMeasurement()
    let renderer = ImageRenderer(content: FieldSizingMeasureLayout(proposed: proposal, report: report) { content })
    _ = try #require(renderer.cgImage)
    return try #require(report.value.withLock { $0 })
}
@MainActor private func plainField(_ text: String) -> some View {
    TextField("A long placeholder", text: .constant(text)).textFieldStyle(.plain)
        .font(.system(size: 16, design: .monospaced))
}
@MainActor @Test func fieldSizingContentUsesNativeValuePlaceholderAndFinalHeight() throws {
    for value in ["", "i", "漢字", "Alpha beta"] {
        let nativeIdeal = try measureField(plainField(value), .unspecified)
        let nativeConstrained = try measureField(plainField(value), ProposedViewSize(width: 250, height: 30))
        let content = try measureField(plainField(value).fieldSizingContent(), ProposedViewSize(width: 250, height: 30))
        #expect(abs(content.width - nativeIdeal.width) < 0.001)
        #expect(content.height == nativeConstrained.height)
        #expect(nativeConstrained.width == 250)
    }
}
@MainActor @Test func fieldSizingFixedInactiveAndLastUtilityRestoreNativePreference() throws {
    let proposal = ProposedViewSize(width: 250, height: 30)
    let native = try measureField(plainField("i"), proposal)
    #expect(try measureField(plainField("i").fieldSizingFixed(), proposal) == native)
    #expect(try measureField(plainField("i").fieldSizingContent(false), proposal) == native)
    #expect(try measureField(plainField("i").fieldSizingContent().fieldSizingFixed(), proposal) == native)
}
@MainActor @Test func fieldSizingPreservesDeclaredWidthAndBoundsInBothOrders() throws {
    let proposal = ProposedViewSize(width: 250, height: 30)
    #expect(try measureField(plainField("i").w(17.5).fieldSizingContent(), proposal).width == 70)
    #expect(try measureField(plainField("i").fieldSizingContent().w(17.5), proposal).width == 70)
    #expect(try measureField(plainField("i").minW(10).fieldSizingContent(), proposal).width == 40)
    #expect(try measureField(plainField("i").fieldSizingContent().minW(10), proposal).width == 40)
    #expect(try measureField(plainField("i").maxW(1.25).fieldSizingContent(), proposal).width == 5)
    #expect(try measureField(plainField("i").fieldSizingContent().maxW(1.25), proposal).width == 5)
}
@MainActor @Test func fieldSizingSingleLineOverflowRequiresAnExplicitMaximum() throws {
    let value = String(repeating: "W", count: 40)
    let ideal = try measureField(plainField(value), .unspecified)
    let content = try measureField(plainField(value).fieldSizingContent(), ProposedViewSize(width: 100, height: 30))
    #expect(content.width == ideal.width)
    #expect(try measureField(plainField(value).fieldSizingContent().maxW(20), ProposedViewSize(width: 100, height: 30)).width == 80)
}
@MainActor @Test func inactiveFieldUtilityKeepsEarlierContentPreference() throws {
    let proposal = ProposedViewSize(width: 250, height: 30)
    let expected = try measureField(plainField("i").fieldSizingContent(), proposal)
    let actual = try measureField(plainField("i").fieldSizingContent().fieldSizingFixed(false), proposal)
    #expect(actual == expected)
}
@MainActor @Test func fieldSizingKeepsAuthoredNativeSizingPositionsOnFirstPass() throws {
    let proposal = ProposedViewSize(width: 400, height: 300)
    let original = plainField("漢字").w(25).h(20).padding(10)
    let native = try measureField(original, proposal)
    #expect(native == CGSize(width: 120, height: 100))
    let fixed = try measureField(original.fieldSizingFixed(), proposal)
    let inactive = try measureField(original.fieldSizingContent(false), proposal)
    let content = try measureField(original.fieldSizingContent(), proposal)
    print("FIELD_AUTHORED_NATIVE original=\(native) fixed=\(fixed) inactive=\(inactive) content=\(content)")
    #expect(fixed == native)
    #expect(inactive == native)
    #expect(content == native)
    let laterNative = try measureField(original.w(50).h(30), proposal)
    #expect(try measureField(original.fieldSizingFixed().w(50).h(30), proposal) == laterNative)
    #expect(try measureField(original.fieldSizingContent(false).w(50).h(30), proposal) == laterNative)
    #expect(try measureField(original.fieldSizingContent().w(50).h(30), proposal) == laterNative)
}
#endif
