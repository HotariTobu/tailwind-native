import SwiftUI

private struct TWFloatSideKey: LayoutValueKey { static let defaultValue = TW.FloatSide.none }
private struct TWFloatClearKey: LayoutValueKey { static let defaultValue = TW.ClearSide.none }

public extension View {
    func float(_ side: TW.FloatSide, active: Bool = true) -> some View {
        layoutValue(key: TWFloatSideKey.self, value: active ? side : .none)
    }
    func floatLeft(_ active: Bool = true) -> some View { layoutValue(key: TWFloatSideKey.self, value: active ? .left : .none) }
    func floatRight(_ active: Bool = true) -> some View { layoutValue(key: TWFloatSideKey.self, value: active ? .right : .none) }
    func floatStart(_ active: Bool = true) -> some View { layoutValue(key: TWFloatSideKey.self, value: active ? .start : .none) }
    func floatEnd(_ active: Bool = true) -> some View { layoutValue(key: TWFloatSideKey.self, value: active ? .end : .none) }
    func floatNone() -> some View { layoutValue(key: TWFloatSideKey.self, value: .none) }
    func clearLeft(_ active: Bool = true) -> some View { layoutValue(key: TWFloatClearKey.self, value: active ? .left : .none) }
    func clearRight(_ active: Bool = true) -> some View { layoutValue(key: TWFloatClearKey.self, value: active ? .right : .none) }
    func clearBoth(_ active: Bool = true) -> some View { layoutValue(key: TWFloatClearKey.self, value: active ? .both : .none) }
    func clearStart(_ active: Bool = true) -> some View { layoutValue(key: TWFloatClearKey.self, value: active ? .start : .none) }
    func clearEnd(_ active: Bool = true) -> some View { layoutValue(key: TWFloatClearKey.self, value: active ? .end : .none) }
    func clearNone() -> some View { layoutValue(key: TWFloatClearKey.self, value: .none) }
}

#if os(macOS)
import AppKit
import Observation
import Synchronization

private final class TWFloatGeometry: Observable, Sendable {
    struct Configuration: Equatable, Sendable {
        var width: CGFloat = 0
        var exclusions: [CGRect] = []
    }
    private let storage = Mutex(Configuration())
    private let observation = ObservationRegistrar()
    var configuration: Configuration {
        observation.access(self, keyPath: \.configuration)
        return storage.withLock { $0 }
    }
    func configure(_ value: Configuration) {
        guard storage.withLock({ $0 != value }) else { return }
        observation.withMutation(of: self, keyPath: \.configuration) { storage.withLock { $0 = value } }
    }
}

@MainActor private final class TWTypedFloatOwner: ObservableObject {
    let source = TWImmutableTextSource()
    let geometry = TWFloatGeometry()
}

@MainActor private struct TWFloatLayout: @preconcurrency Layout {
    let geometry: TWFloatGeometry
    let direction: LayoutDirection
    let source: NSAttributedString?
    private struct Plan { var size: CGSize; var frames: [CGRect]; var exclusions: [CGRect] }

    private func plan(_ proposal: ProposedViewSize, subviews: Subviews) -> Plan {
        guard let body = subviews.first else { return .init(size: .zero, frames: [], exclusions: []) }
        let ideal = source.map {
            twNativeParagraphPlan($0, proposal: .unspecified, count: 1, preferredWidth: nil, gap: 0, fill: .auto).size.width
        } ?? body.sizeThatFits(.unspecified).width
        let width = max(0, proposal.width.flatMap { $0.isFinite ? $0 : nil }
            ?? ideal)
        var regions: [TW.FloatRegion] = []
        var floatFrames: [CGRect] = []
        var frames = [CGRect.zero]
        var paragraphY: CGFloat = 0
        for child in subviews.dropFirst() {
            let size = child.sizeThatFits(ProposedViewSize(width: width, height: nil))
            let side = child[TWFloatSideKey.self]
            let clear = child[TWFloatClearKey.self]
            if side == .none {
                let clearsLeft = clear == .left || clear == .both ||
                    clear == .start && direction == .leftToRight || clear == .end && direction == .rightToLeft
                let clearsRight = clear == .right || clear == .both ||
                    clear == .start && direction == .rightToLeft || clear == .end && direction == .leftToRight
                for (region, frame) in zip(regions, floatFrames) {
                    let left = region.side == .left || region.side == .start && direction == .leftToRight ||
                        region.side == .end && direction == .rightToLeft
                    if left ? clearsLeft : clearsRight { paragraphY = max(paragraphY, frame.maxY) }
                }
                frames.append(CGRect(x: 0, y: paragraphY, width: size.width, height: size.height))
                paragraphY += size.height
            } else {
                regions.append(.init(side: side, size: size, y: paragraphY, clear: clear))
                let frame = twNativeFloatFrames(regions, width: width, direction: direction).last!!
                floatFrames.append(frame)
                frames.append(frame)
            }
        }
        let exclusions = zip(regions, floatFrames).compactMap { region, frame -> CGRect? in
            let left = region.side == .left || region.side == .start && direction == .leftToRight ||
                region.side == .end && direction == .rightToLeft
            let band = CGRect(x: left ? 0 : frame.minX, y: frame.minY - paragraphY,
                width: left ? frame.maxX : width - frame.minX, height: frame.height)
            let clipped = band.intersection(CGRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude))
            return clipped.isEmpty ? nil : clipped
        }
        let bodySize = source.map {
            twNativeParagraphPlan($0, proposal: .init(width: width, height: nil), count: 1,
                preferredWidth: nil, gap: 0, fill: .auto, exclusionRects: exclusions).size
        } ?? body.sizeThatFits(ProposedViewSize(width: width, height: nil))
        frames[0] = CGRect(x: 0, y: paragraphY, width: width, height: bodySize.height)
        return .init(size: CGSize(width: width, height: frames.map(\.maxY).max() ?? 0), frames: frames, exclusions: exclusions)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        plan(proposal, subviews: subviews).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = plan(ProposedViewSize(width: bounds.width, height: nil), subviews: subviews)
        geometry.configure(.init(width: bounds.width, exclusions: result.exclusions))
        for (child, frame) in zip(subviews, result.frames) {
            // Layout placement mirrors semantic horizontal positions in RTL. The solver and
            // native text paths use physical container coordinates.
            let x = direction == .rightToLeft ? bounds.maxX - frame.maxX : bounds.minX + frame.minX
            child.place(at: CGPoint(x: x, y: bounds.minY + frame.minY),
                anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}

private struct TWFloatParagraph: NSViewRepresentable {
    let source: NSAttributedString
    let font: NSFont
    let foreground: NSColor
    let geometry: TWFloatGeometry
    let selectable: Bool
    let direction: LayoutDirection
    let displayScale: CGFloat
    let openURL: OpenURLAction
    final class Coordinator: NSObject, NSTextViewDelegate {
        var openURL: OpenURLAction
        init(_ openURL: OpenURLAction) { self.openURL = openURL }
        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            guard let url = link as? URL ?? (link as? String).flatMap(URL.init(string:)) else { return false }
            openURL(url)
            return true
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(openURL) }
    func makeNSView(context: Context) -> TWNativeParagraphColumnsView { .init(frame: .zero) }
    func updateNSView(_ view: TWNativeParagraphColumnsView, context: Context) {
        context.coordinator.openURL = openURL
        view.textDelegate = context.coordinator
        view.count = 1; view.gap = 0; view.fill = .auto
        view.rightToLeft = direction == .rightToLeft
        view.displayScale = displayScale
        view.selectable = selectable
        let configuration = geometry.configuration
        view.floatExclusionRects = configuration.exclusions
        view.committedPlan = twNativeParagraphPlan(source, proposal: .init(width: configuration.width, height: nil),
            count: 1, preferredWidth: nil, gap: 0, fill: .auto, exclusionRects: configuration.exclusions)
        view.update(source: source, font: font, foreground: foreground)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: TWNativeParagraphColumnsView, context: Context) -> CGSize? {
        let exclusions = geometry.configuration.exclusions
        let plan = twNativeParagraphPlan(source, proposal: .init(width: proposal.width, height: nil),
            count: 1, preferredWidth: nil, gap: 0, fill: .auto, exclusionRects: exclusions)
        return plan.size
    }
}

private struct TWTypedFloatContent<Content: View>: View {
    let text: Text
    let selectable: Bool
    let content: Content
    @Environment(\.self) private var environment
    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var fontContext
    @Environment(\.layoutDirection) private var direction
    @Environment(\.displayScale) private var displayScale
    @Environment(\.openURL) private var openURL
    @StateObject private var owner = TWTypedFloatOwner()

    var body: some View {
        let source = owner.source.attributedString(for: text, environment: environment)
        let nativeFont = (font ?? .body).resolve(in: fontContext).ctFont as NSFont
        TWFloatLayout(geometry: owner.geometry, direction: direction, source: source) {
            if let source {
                TWFloatParagraph(source: source, font: nativeFont, foreground: .labelColor,
                    geometry: owner.geometry, selectable: selectable, direction: direction,
                    displayScale: displayScale, openURL: openURL)
            } else {
                text
            }
            content
        }
    }
}

public extension TW {
    /// Create a contained float formatting context for original child views and an immutable
    /// Text paragraph. Children precede the paragraph in flow; floatNone restores a child block.
    /// Selection is owned explicitly by this native paragraph, rather than inferred from a
    /// measurement mirror. Unsupported immutable sources retain the original Text view.
    @MainActor static func float<Content: View>(_ text: Text, selectable: Bool = true,
        @ViewBuilder content: () -> Content) -> some View {
        TWTypedFloatContent(text: text, selectable: selectable, content: content())
    }
}
#endif
