import SwiftUI
import Testing
#if os(macOS)
import AppKit
private final class Counts: @unchecked Sendable {
    private let lock = NSLock(); private var sizeCount = 0; private var drawCount = 0; private var bodyCount = 0
    func size() { lock.lock(); sizeCount += 1; lock.unlock() }
    func draw() { lock.lock(); drawCount += 1; lock.unlock() }
    func body() { lock.lock(); bodyCount += 1; lock.unlock() }
    func values() -> [Int] { lock.lock(); defer { lock.unlock() }; return [sizeCount, drawCount, bodyCount] }
}
private struct CountingRenderer: TextRenderer {
    let counts: Counts
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize { counts.size(); return text.sizeThatFits(proposal) }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) { counts.draw(); for line in layout { context.draw(line) } }
}
private struct Fraction: Layout {
    let value: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let p = ProposedViewSize(width: proposal.width.map { $0 * value }, height: proposal.height)
        let native = subviews[0].sizeThatFits(p)
        return CGSize(width: p.width ?? native.width, height: native.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: proposal.height)) }
}
private struct BudgetBox: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { CGSize(width: proposal.width ?? 0, height: proposal.height ?? 24) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}
@MainActor private protocol PureNativeModifierValue { var padding: Bool { get }; func proxy(fixed: CGFloat?) -> AnyView? }
extension ModifiedContent: PureNativeModifierValue where Content: View, Modifier: ViewModifier {
    fileprivate var padding: Bool { Modifier.self == _PaddingLayout.self }
    fileprivate func proxy(fixed: CGFloat?) -> AnyView? {
        guard Modifier.self == _FrameLayout.self || Modifier.self == _FlexFrameLayout.self || Modifier.self == _PaddingLayout.self else { return nil }
        if let fixed { return AnyView(Color.clear.frame(width: fixed, height: 24).modifier(modifier)) }
        return AnyView(BudgetBox { Color.clear }.modifier(modifier))
    }
}
private struct Package { let view: AnyView; let modifier: any PureNativeModifierValue
    @MainActor init<V: View>(_ view: V) { self.view = AnyView(view); modifier = view as! any PureNativeModifierValue }
}
@MainActor private func package<V: View>(_ source: V, name: String) -> Package {
    switch name {
    case "min100": Package(source.frame(minWidth: 100))
    case "fixed100": Package(source.frame(width: 100))
    case "min100max100": Package(source.frame(minWidth: 100, maxWidth: 100))
    case "max100": Package(source.frame(maxWidth: 100))
    case "min100fill": Package(source.frame(minWidth: 100, maxWidth: .infinity))
    case "padding10": Package(source.padding(.horizontal, 10))
    case "padding100": Package(source.padding(.horizontal, 100))
    default: Package(source.frame(width: 10))
    }
}
private final class Capture: @unchecked Sendable { var width: CGFloat = -1; var vector: [String] = [] }
private struct Inspector: Layout {
    let raw: CGFloat; let padding: Bool; let capture: Capture
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let inset = padding ? subviews[1].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width : 0
        capture.width = subviews[1].sizeThatFits(ProposedViewSize(width: raw + inset, height: nil)).width
        return subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { subviews[0].place(at: bounds.origin, proposal: proposal) }
}
private struct Intrinsic: Layout {
    let capture: Capture
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { capture.width = subviews[0].sizeThatFits(.unspecified).width; return subviews[0].sizeThatFits(proposal) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { subviews[0].place(at: bounds.origin, proposal: proposal) }
}
private struct NativeVector: Layout {
    let capture: Capture
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        capture.vector = [CGFloat(0), 1, 20, 80].map { width in let s = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil)); return "\(width):\(s.width),\(s.height)" }
        let s = subviews[0].sizeThatFits(.unspecified); capture.vector.append("nil:\(s.width),\(s.height)")
        return subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { subviews[0].place(at: bounds.origin, proposal: proposal) }
}
private struct UnknownModifier: ViewModifier { let counts: Counts; func body(content: Content) -> some View { let _ = counts.body(); return content } }
@MainActor @Test func nativeFrameValueProjectionMatchesImmutableIntrinsicProxyWithoutCloningTheSource() throws {
        let unknownCounts = Counts()
        let unknown = Text("original").modifier(UnknownModifier(counts: unknownCounts))
        #expect((unknown as any PureNativeModifierValue).proxy(fixed: 495) == nil)
        #expect(unknownCounts.values() == [0,0,0])
        for value in ["Alpha beta", String(repeating: "W", count: 40)] {
            let wordValue = value == "Alpha beta" ? "Alpha" : value
            let raw = CGFloat(ImageRenderer(content: Text(wordValue).font(.system(size: 20, design: .monospaced))).cgImage!.width)
            for fraction: CGFloat in [0, 0.5, 1] { for name in ["min100", "fixed100", "min100max100", "max100", "min100fill", "padding10", "padding100", "fixed10"] {
                let originalCounts = Counts(), inspectedCounts = Counts()
                let original = package(Fraction(value: fraction) { Text(value).font(.system(size: 20, design: .monospaced)).textRenderer(CountingRenderer(counts: originalCounts)) }, name: name)
                let inspected = package(Fraction(value: fraction) { Text(value).font(.system(size: 20, design: .monospaced)).textRenderer(CountingRenderer(counts: inspectedCounts)) }, name: name)
                let fixedProxy = inspected.modifier.proxy(fixed: raw)!, budgetProxy = inspected.modifier.proxy(fixed: nil)!
                let intrinsicCapture = Capture()
                precondition(ImageRenderer(content: Intrinsic(capture: intrinsicCapture) { fixedProxy }).cgImage != nil)
                let intrinsic = intrinsicCapture.width
                let baseline = Capture(), projected = Capture()
                let plainImage = ImageRenderer(content: NativeVector(capture: baseline) { original.view }.frame(width: 80, height: 80)).cgImage!
                let actualImage = ImageRenderer(content: NativeVector(capture: projected) { Inspector(raw: raw, padding: inspected.modifier.padding, capture: projected) { inspected.view; budgetProxy } }.frame(width: 80, height: 80)).cgImage!
                #expect(projected.width == intrinsic, "\(name), source minimum \(raw), fraction \(fraction)")
                #expect(baseline.vector == projected.vector)
                #expect((plainImage.dataProvider!.data! as Data) == (actualImage.dataProvider!.data! as Data))
                #expect(originalCounts.values() == inspectedCounts.values())
                #expect(originalCounts.values()[0] > 0 && originalCounts.values()[1] > 0)

            }}
        }
}
#endif
