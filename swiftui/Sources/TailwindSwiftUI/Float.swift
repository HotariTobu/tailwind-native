import SwiftUI

private struct TWFloatSideKey: LayoutValueKey { static let defaultValue = TW.FloatSide.none }
private struct TWFloatClearKey: LayoutValueKey { static let defaultValue = TW.ClearSide.none }

extension View {
    public func float(_ side: TW.FloatSide, active: Bool = true) -> some View {
        layoutValue(key: TWFloatSideKey.self, value: active ? side : .none)
    }
    public func floatLeft(_ active: Bool = true) -> some View {
        layoutValue(key: TWFloatSideKey.self, value: active ? .left : .none)
    }
    public func floatRight(_ active: Bool = true) -> some View {
        layoutValue(key: TWFloatSideKey.self, value: active ? .right : .none)
    }
    public func floatStart(_ active: Bool = true) -> some View {
        layoutValue(key: TWFloatSideKey.self, value: active ? .start : .none)
    }
    public func floatEnd(_ active: Bool = true) -> some View {
        layoutValue(key: TWFloatSideKey.self, value: active ? .end : .none)
    }
    public func floatNone() -> some View { layoutValue(key: TWFloatSideKey.self, value: .none) }
    public func clearLeft(_ active: Bool = true) -> some View {
        layoutValue(key: TWFloatClearKey.self, value: active ? .left : .none)
    }
    public func clearRight(_ active: Bool = true) -> some View {
        layoutValue(key: TWFloatClearKey.self, value: active ? .right : .none)
    }
    public func clearBoth(_ active: Bool = true) -> some View {
        layoutValue(key: TWFloatClearKey.self, value: active ? .both : .none)
    }
    public func clearStart(_ active: Bool = true) -> some View {
        layoutValue(key: TWFloatClearKey.self, value: active ? .start : .none)
    }
    public func clearEnd(_ active: Bool = true) -> some View {
        layoutValue(key: TWFloatClearKey.self, value: active ? .end : .none)
    }
    public func clearNone() -> some View { layoutValue(key: TWFloatClearKey.self, value: .none) }
}

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    #if os(macOS)
        import AppKit
    #else
        import UIKit
    #endif
    import Synchronization

    @MainActor
    private final class TWFloatGeometry {
        struct Configuration: Equatable, Sendable {
            var width: CGFloat = 0
            var exclusions: [CGRect] = []
            var columnPlan: TWNativeParagraphPlan? = nil
        }
        private(set) var configuration = Configuration()
        private var onConfigure: ((Configuration) -> Void)?
        private var configureOwner: ObjectIdentifier?
        func setOnConfigure(owner: AnyObject, _ handler: @escaping (Configuration) -> Void) {
            configureOwner = ObjectIdentifier(owner)
            onConfigure = handler
        }
        func clearOnConfigure(owner: AnyObject) {
            guard configureOwner == ObjectIdentifier(owner) else { return }
            configureOwner = nil
            onConfigure = nil
        }
        func configure(_ value: Configuration) {
            guard configuration != value else { return }
            configuration = value
            onConfigure?(value)
        }
    }

    @MainActor private final class TWFloatColumnPlanCache {
        private struct Key {
            let source: NSAttributedString
            let width: CGFloat
            let height: CGFloat?
            let columns: TWFloatColumnsConfiguration
            let direction: LayoutDirection
            let children: [TWFloatColumnChild]
            func matches(_ other: Key) -> Bool {
                width == other.width && height == other.height && columns == other.columns
                    && direction == other.direction && children == other.children
                    && (source === other.source || source.isEqual(to: other.source))
            }
        }
        private var entries: [(key: Key, plan: TWNativeParagraphPlan)] = []
        func plan(
            source: NSAttributedString, width: CGFloat, height: CGFloat?,
            columns: TWFloatColumnsConfiguration, direction: LayoutDirection,
            children: [TWFloatColumnChild], make: () -> TWNativeParagraphPlan
        ) -> TWNativeParagraphPlan {
            let normalizedHeight = columns.fill == .auto ? height.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } : nil
            let key = Key(
                source: source, width: width, height: normalizedHeight,
                columns: columns, direction: direction, children: children)
            if let hit = entries.first(where: { $0.key.matches(key) }) { return hit.plan }
            let computed = make()
            if entries.count >= 8 { entries.removeFirst() }
            entries.append((key, computed))
            return computed
        }
    }

    @MainActor private final class TWNativeFloatOwner: ObservableObject {
        let geometry = TWFloatGeometry()
        let defaults = TWNativeParagraphDefaults()
        let columnPlanCache = TWFloatColumnPlanCache()
        #if !os(macOS)
            let measurer = TWUIKitFloatMeasurer()
        #endif
    }

    private struct TWFloatColumnsConfiguration: Equatable {
        let count: Int?
        let preferredWidth: CGFloat?
        let gap: CGFloat
        let fill: TW.ColumnFill
        let displayScale: CGFloat
    }

    private struct TWFloatColumnsOptions {
        let count: Int?
        let preferredWidth: CGFloat?
        let gap: CGFloat?
        let fill: TW.ColumnFill
    }

    #if os(macOS)
        @MainActor private final class TWTypedFloatOwner: ObservableObject {
            let source = TWImmutableTextSource()
            let geometry = TWFloatGeometry()
        }
    #endif

    @MainActor private struct TWFloatLayout: @preconcurrency Layout {
        let geometry: TWFloatGeometry
        let direction: LayoutDirection
        let source: NSAttributedString?
        var columns: TWFloatColumnsConfiguration? = nil
        var columnPlanCache: TWFloatColumnPlanCache? = nil
        #if !os(macOS)
            let measurer: TWUIKitFloatMeasurer
        #endif
        fileprivate struct Plan {
            var size: CGSize
            var frames: [CGRect]
            var exclusions: [CGRect]
            var columnPlan: TWNativeParagraphPlan? = nil
            var columnChildProposal: ProposedViewSize? = nil
        }

        private func paragraphSize(_ source: NSAttributedString, width: CGFloat?, exclusions: [CGRect] = []) -> CGSize {
            #if os(macOS)
                return twNativeParagraphPlan(
                    source, proposal: .init(width: width, height: nil), count: 1,
                    preferredWidth: nil, gap: 0, fill: .auto, exclusionRects: exclusions
                ).size
            #else
                return measurer.size(source: source, width: width, exclusionRects: exclusions)
            #endif
        }

        private func plan(_ proposal: ProposedViewSize, subviews: Subviews) -> Plan {
            guard let body = subviews.first else { return .init(size: .zero, frames: [], exclusions: []) }
            if let columns, let source {
                let count = columns.count ?? 1
                let width = max(
                    0,
                    proposal.width.flatMap { $0.isFinite ? $0 : nil }
                        ?? ((columns.preferredWidth ?? paragraphSize(source, width: nil).width) * CGFloat(count)
                            + columns.gap * CGFloat(count - 1)))
                let geometry = twColumnGeometry(
                    width: width, count: columns.count,
                    preferredWidth: columns.preferredWidth, gap: columns.gap)
                let childProposal = ProposedViewSize(width: geometry.width, height: nil)
                let children = subviews.dropFirst().map { child in
                    TWFloatColumnChild(
                        size: child.sizeThatFits(childProposal), side: child[TWFloatSideKey.self],
                        clear: child[TWFloatClearKey.self])
                }
                let makePlan = {
                    twNativeParagraphPlan(
                        source, proposal: .init(width: width, height: proposal.height),
                        count: columns.count, preferredWidth: columns.preferredWidth, gap: columns.gap,
                        fill: columns.fill,
                        floatChildren: children, direction: direction)
                }
                let paragraph =
                    columnPlanCache?.plan(
                        source: source, width: width, height: proposal.height,
                        columns: columns, direction: direction, children: children, make: makePlan) ?? makePlan()
                let rtl = direction == .rightToLeft
                let physical = paragraph.physicalBounds(
                    gap: columns.gap, rightToLeft: rtl, displayScale: columns.displayScale)
                let frames = paragraph.floatPlacements.map { placement in
                    let x = paragraph.columnX(placement.column, gap: columns.gap, rightToLeft: rtl)
                    return placement.frame.offsetBy(dx: x, dy: 0)
                }
                return .init(
                    size: paragraph.size, frames: [physical] + frames, exclusions: [],
                    columnPlan: paragraph, columnChildProposal: childProposal)
            }
            let ideal =
                source.map {
                    paragraphSize($0, width: nil).width
                } ?? body.sizeThatFits(.unspecified).width
            let width = max(
                0,
                proposal.width.flatMap { $0.isFinite ? $0 : nil }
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
                    let clearsLeft =
                        clear == .left || clear == .both || clear == .start && direction == .leftToRight
                        || clear == .end && direction == .rightToLeft
                    let clearsRight =
                        clear == .right || clear == .both || clear == .start && direction == .rightToLeft
                        || clear == .end && direction == .leftToRight
                    for (region, frame) in zip(regions, floatFrames) {
                        let left =
                            region.side == .left || region.side == .start && direction == .leftToRight
                            || region.side == .end && direction == .rightToLeft
                        if left ? clearsLeft : clearsRight { paragraphY = max(paragraphY, frame.maxY) }
                    }
                    let x = direction == .rightToLeft ? width - size.width : 0
                    frames.append(CGRect(x: x, y: paragraphY, width: size.width, height: size.height))
                    paragraphY += size.height
                } else {
                    regions.append(.init(side: side, size: size, y: paragraphY, clear: clear))
                    let frame = twNativeFloatFrames(regions, width: width, direction: direction).last!!
                    floatFrames.append(frame)
                    frames.append(frame)
                }
            }
            let exclusions = zip(regions, floatFrames).compactMap { region, frame -> CGRect? in
                let left =
                    region.side == .left || region.side == .start && direction == .leftToRight
                    || region.side == .end && direction == .rightToLeft
                let band = CGRect(
                    x: left ? 0 : frame.minX, y: frame.minY - paragraphY,
                    width: left ? frame.maxX : width - frame.minX, height: frame.height)
                let clipped = band.intersection(CGRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude))
                return clipped.isEmpty ? nil : clipped
            }
            let bodySize =
                source.map {
                    paragraphSize($0, width: width, exclusions: exclusions)
                } ?? body.sizeThatFits(ProposedViewSize(width: width, height: nil))
            frames[0] = CGRect(x: 0, y: paragraphY, width: width, height: bodySize.height)
            return .init(
                size: CGSize(width: width, height: frames.map(\.maxY).max() ?? 0), frames: frames,
                exclusions: exclusions)
        }
        fileprivate struct ProposalKey: Hashable {
            let width: CGFloat?
            let height: CGFloat?
            init(_ proposal: ProposedViewSize) {
                self.width = proposal.width.flatMap { $0.isNaN ? nil : $0 }
                self.height = proposal.height.flatMap { $0.isNaN ? nil : $0 }
            }
        }
        final class Cache {
            fileprivate var plans: [ProposalKey: Plan] = [:]
        }
        func makeCache(subviews: Subviews) -> Cache { Cache() }
        func updateCache(_ cache: inout Cache, subviews: Subviews) {
            cache.plans.removeAll(keepingCapacity: true)
        }
        private func cachedPlan(_ proposal: ProposedViewSize, subviews: Subviews, cache: Cache) -> Plan {
            let key = ProposalKey(proposal)
            if let existing = cache.plans[key] { return existing }
            if cache.plans.count >= 16 { cache.plans.removeAll(keepingCapacity: true) }
            let computed = plan(proposal, subviews: subviews)
            cache.plans[key] = computed
            return computed
        }
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
            cachedPlan(proposal, subviews: subviews, cache: cache).size
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
            let result = cachedPlan(
                ProposedViewSize(width: bounds.width, height: proposal.height), subviews: subviews, cache: cache)
            geometry.configure(.init(width: bounds.width, exclusions: result.exclusions, columnPlan: result.columnPlan))
            for (index, pair) in zip(subviews, result.frames).enumerated() {
                let (child, frame) = pair
                // Layout placement mirrors semantic horizontal positions in RTL. The solver and
                // native text paths use physical container coordinates.
                let x = direction == .rightToLeft ? bounds.maxX - frame.maxX : bounds.minX + frame.minX
                let childProposal =
                    index == 0
                    ? ProposedViewSize(frame.size)
                    : result.columnChildProposal ?? ProposedViewSize(frame.size)
                child.place(
                    at: CGPoint(x: x, y: bounds.minY + frame.minY),
                    anchor: .topLeading, proposal: childProposal)
            }
        }
    }

    #if os(macOS)
        private struct TWFloatParagraph: NSViewRepresentable {
            let source: NSAttributedString
            let font: NSFont
            let foreground: NSColor
            let geometry: TWFloatGeometry
            let selectable: Bool
            let direction: LayoutDirection
            let displayScale: CGFloat
            let openURL: OpenURLAction
            var columns: TWFloatColumnsConfiguration? = nil
            final class Coordinator: NSObject, NSTextViewDelegate {
                var openURL: OpenURLAction
                weak var geometry: TWFloatGeometry?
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
                context.coordinator.geometry = geometry
                view.textDelegate = context.coordinator
                view.count = columns == nil ? 1 : columns?.count
                view.preferredWidth = columns?.preferredWidth
                view.gap = columns?.gap ?? 0
                view.fill = columns?.fill ?? .auto
                view.rightToLeft = direction == .rightToLeft
                view.displayScale = displayScale
                view.selectable = selectable
                let apply: @MainActor (TWFloatGeometry.Configuration) -> Void = {
                    [weak view, columns, source, font, foreground] configuration in
                    guard let view else { return }
                    if columns != nil {
                        view.floatExclusionRects = nil
                        view.committedPlan =
                            configuration.columnPlan
                            ?? .init(
                                size: .zero, columnWidth: 0,
                                geometryCount: 0, columnHeights: [], usedRects: [])
                    } else {
                        view.floatExclusionRects = configuration.exclusions
                        view.committedPlan = twNativeParagraphPlan(
                            source, proposal: .init(width: configuration.width, height: nil),
                            count: 1, preferredWidth: nil, gap: 0, fill: .auto,
                            exclusionRects: configuration.exclusions)
                    }
                    view.update(source: source, font: font, foreground: foreground)
                }
                geometry.setOnConfigure(owner: context.coordinator, apply)
                apply(geometry.configuration)
            }
            static func dismantleNSView(_ nsView: TWNativeParagraphColumnsView, coordinator: Coordinator) {
                coordinator.geometry?.clearOnConfigure(owner: coordinator)
                coordinator.geometry = nil
                nsView.textDelegate = nil
            }
            func sizeThatFits(_ proposal: ProposedViewSize, nsView: TWNativeParagraphColumnsView, context: Context)
                -> CGSize?
            {
                if columns != nil { return CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0) }
                let exclusions = geometry.configuration.exclusions
                let plan = twNativeParagraphPlan(
                    source, proposal: .init(width: proposal.width, height: nil),
                    count: 1, preferredWidth: nil, gap: 0, fill: .auto, exclusionRects: exclusions)
                return plan.size
            }
        }
    #else
        private struct TWFloatParagraph: UIViewRepresentable {
            let source: NSAttributedString
            let geometry: TWFloatGeometry
            let measurer: TWUIKitFloatMeasurer
            let selectable: Bool
            let openURL: OpenURLAction
            func makeCoordinator() -> TWUIKitFloatParagraphState { TWUIKitFloatParagraphState() }
            func makeUIView(context: Context) -> UITextView { context.coordinator.view }
            func updateUIView(_ view: UITextView, context: Context) {
                context.coordinator.openURL = { openURL($0) }
                let coordinator = context.coordinator
                coordinator.onDismantle = { [weak geometry, weak coordinator] in
                    guard let coordinator else { return }
                    geometry?.clearOnConfigure(owner: coordinator)
                }
                let apply: @MainActor (TWFloatGeometry.Configuration) -> Void = {
                    [weak coordinator, source, selectable] configuration in
                    coordinator?.update(
                        source: source, width: configuration.width,
                        exclusionRects: configuration.exclusions, selectable: selectable)
                }
                geometry.setOnConfigure(owner: coordinator, apply)
                apply(geometry.configuration)
            }
            static func dismantleUIView(_ uiView: UITextView, coordinator: TWUIKitFloatParagraphState) {
                coordinator.onDismantle?()
                coordinator.onDismantle = nil
            }
            func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
                measurer.size(source: source, width: proposal.width, exclusionRects: geometry.configuration.exclusions)
            }
        }

        private struct TWUIKitFloatColumnsParagraph: UIViewRepresentable {
            let source: NSAttributedString
            let geometry: TWFloatGeometry
            let columns: TWFloatColumnsConfiguration
            let direction: LayoutDirection
            let selectable: Bool
            let openURL: OpenURLAction

            final class Coordinator {
                weak var geometry: TWFloatGeometry?
            }

            func makeCoordinator() -> Coordinator { Coordinator() }
            func makeUIView(context: Context) -> TWNativeParagraphUIKitView { .init(frame: .zero) }
            func updateUIView(_ view: TWNativeParagraphUIKitView, context: Context) {
                context.coordinator.geometry = geometry
                view.openURL = { openURL($0) }
                view.setSelectable(selectable)
                let apply: @MainActor (TWFloatGeometry.Configuration) -> Void = {
                    [weak view, source, columns, direction] configuration in
                    guard let view else { return }
                    let plan =
                        configuration.columnPlan
                        ?? .init(
                            size: .zero, columnWidth: 0,
                            geometryCount: 0, columnHeights: [], usedRects: [])
                    view.update(
                        source: source, plan: plan, gap: columns.gap,
                        rightToLeft: direction == .rightToLeft, displayScale: columns.displayScale)
                }
                geometry.setOnConfigure(owner: context.coordinator, apply)
                apply(geometry.configuration)
            }
            static func dismantleUIView(_ uiView: TWNativeParagraphUIKitView, coordinator: Coordinator) {
                coordinator.geometry?.clearOnConfigure(owner: coordinator)
                coordinator.geometry = nil
            }
            func sizeThatFits(_ proposal: ProposedViewSize, uiView: TWNativeParagraphUIKitView, context: Context)
                -> CGSize?
            {
                CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
            }
        }
    #endif

    #if os(macOS)
        private struct TWTypedFloatContent<Content: View>: View {
            let text: Text
            let selectable: Bool
            let content: Content
            @Environment(\.self) private var environment
            @Environment(\.font) private var font
            @Environment(\.twParagraphFormatting) private var formatting
            @Environment(\.fontResolutionContext) private var fontContext
            @Environment(\.layoutDirection) private var direction
            @Environment(\.displayScale) private var displayScale
            @Environment(\.openURL) private var openURL
            @StateObject private var owner = TWTypedFloatOwner()

            var body: some View {
                let source = owner.source.attributedString(for: text, environment: environment)
                    .map { twFormatParagraphs($0, formatting) }
                let nativeFont = (font ?? .body).resolve(in: fontContext).ctFont as NSFont
                TWFloatLayout(geometry: owner.geometry, direction: direction, source: source) {
                    if let source {
                        TWFloatParagraph(
                            source: source, font: nativeFont, foreground: .labelColor,
                            geometry: owner.geometry, selectable: selectable, direction: direction,
                            displayScale: displayScale, openURL: openURL)
                    } else {
                        text
                    }
                    content
                }
            }
        }
    #endif

    private struct TWNativeFloatContent<Content: View>: View {
        let source: NSAttributedString
        let selectable: Bool
        let content: Content
        var columnOptions: TWFloatColumnsOptions? = nil
        @Environment(\.self) private var environment
        @Environment(\.font) private var font
        @Environment(\.twParagraphFormatting) private var formatting
        @Environment(\.fontResolutionContext) private var fontContext
        @Environment(\.layoutDirection) private var direction
        @Environment(\.displayScale) private var displayScale
        @Environment(\.openURL) private var openURL
        @Environment(\.twTextColor) private var textColor
        @Environment(\.lineHeight) private var lineHeight
        @Environment(\.twLineHeightSpec) private var lineHeightSpec
        @Environment(\.multilineTextAlignment) private var alignment
        @StateObject private var owner = TWNativeFloatOwner()

        var body: some View {
            let resolved = (font ?? .body).resolve(in: fontContext)
            let nativeFont = resolved.ctFont as TWNativeParagraphFont
            #if os(macOS)
                let foreground = NSColor(cgColor: (textColor ?? Color.primary).resolve(in: environment).cgColor)!
            #else
                let foreground = UIColor(cgColor: (textColor ?? Color.primary).resolve(in: environment).cgColor)
            #endif
            let paragraph = owner.defaults.resolve(
                font: nativeFont, height: lineHeight, alignment: alignment, direction: direction,
                fallbackHeight: lineHeightSpec)
            let attributed = twFormatParagraphs(
                twNativeParagraphSource(
                    source, font: nativeFont, foreground: foreground,
                    paragraph: paragraph, modernLineHeight: lineHeight != nil), formatting)
            let columns = columnOptions.map {
                TWFloatColumnsConfiguration(
                    count: $0.count,
                    preferredWidth: $0.preferredWidth, gap: $0.gap ?? resolved.pointSize, fill: $0.fill,
                    displayScale: displayScale)
            }
            #if os(macOS)
                TWFloatLayout(
                    geometry: owner.geometry, direction: direction, source: attributed,
                    columns: columns, columnPlanCache: owner.columnPlanCache
                ) {
                    TWFloatParagraph(
                        source: attributed, font: nativeFont, foreground: foreground,
                        geometry: owner.geometry, selectable: selectable, direction: direction,
                        displayScale: displayScale, openURL: openURL, columns: columns)
                    content
                }
            #else
                TWFloatLayout(
                    geometry: owner.geometry, direction: direction, source: attributed,
                    columns: columns, columnPlanCache: owner.columnPlanCache, measurer: owner.measurer
                ) {
                    if let columns {
                        TWUIKitFloatColumnsParagraph(
                            source: attributed, geometry: owner.geometry,
                            columns: columns, direction: direction, selectable: selectable, openURL: openURL)
                    } else {
                        TWFloatParagraph(
                            source: attributed, geometry: owner.geometry, measurer: owner.measurer,
                            selectable: selectable, openURL: openURL)
                    }
                    content
                }
            #endif
        }
    }

    extension TW {
        /// Flow an explicit native attributed paragraph around the original child views.
        /// Inherited defaults fill only absent source attributes. Selection belongs to this paragraph.
        @MainActor public static func float<Content: View>(
            _ source: NSAttributedString, selectable: Bool = true,
            @ViewBuilder content: () -> Content
        ) -> some View {
            TWNativeFloatContent(
                source: NSAttributedString(attributedString: source), selectable: selectable, content: content())
        }

        /// Flow an attributed paragraph and its original floating children through
        /// native columns. Clear applies to preceding floats in the same column;
        /// the paragraph keeps one source and one native selection across columns.
        @MainActor public static func float<Content: View>(
            _ source: NSAttributedString, count: Int?,
            columnWidth: CGFloat? = nil, columnGap: CGFloat? = nil, fill: ColumnFill = .balance,
            selectable: Bool = true, fragmentation: ParagraphFragmentation = .init(),
            fragmentationRanges: [ParagraphFragmentationRange] = [], @ViewBuilder content: () -> Content
        ) -> some View {
            precondition(count == nil || count! > 0, "Column count must be positive")
            precondition(
                columnWidth == nil || (columnWidth!.isFinite && columnWidth! >= 0),
                "Column width must be finite and nonnegative")
            precondition(
                columnGap == nil || (columnGap!.isFinite && columnGap! >= 0),
                "Column gap must be finite and nonnegative")
            let styled = twParagraphFragmentationSource(source, policy: fragmentation, ranges: fragmentationRanges)
            return TWNativeFloatContent(
                source: NSAttributedString(attributedString: styled), selectable: selectable,
                content: content(),
                columnOptions: .init(count: count, preferredWidth: columnWidth, gap: columnGap, fill: fill))
        }

        #if os(macOS)
            /// Create a contained float formatting context for original child views and an immutable
            /// Text paragraph. Children precede the paragraph in flow; floatNone restores a child block.
            /// Selection is owned explicitly by this native paragraph, rather than inferred from a
            /// measurement mirror. Unsupported immutable sources retain the original Text view.
            @MainActor public static func float<Content: View>(
                _ text: Text, selectable: Bool = true,
                @ViewBuilder content: () -> Content
            ) -> some View {
                TWTypedFloatContent(text: text, selectable: selectable, content: content())
            }
        #else
            /// Fallback stacking layout on platforms without AppKit immutable Text float extraction.
            @MainActor public static func float<Content: View>(
                _ text: Text, selectable: Bool = true,
                @ViewBuilder content: () -> Content
            ) -> some View {
                VStack(alignment: .leading, spacing: 0) {
                    content()
                    text
                }
            }
        #endif
    }
#else
    extension TW {
        /// Fallback stacking layout on platforms without native text-exclusion float flow.
        @MainActor public static func float<Content: View>(
            _ source: NSAttributedString, selectable: Bool = true,
            @ViewBuilder content: () -> Content
        ) -> some View {
            VStack(alignment: .leading, spacing: 0) {
                content()
                Text(AttributedString(source))
            }
        }

        /// Fallback stacking layout on platforms without native multi-column float flow.
        @MainActor public static func float<Content: View>(
            _ source: NSAttributedString, count: Int?,
            columnWidth: CGFloat? = nil, columnGap: CGFloat? = nil, fill: ColumnFill = .balance,
            selectable: Bool = true, fragmentation: ParagraphFragmentation = .init(),
            fragmentationRanges: [ParagraphFragmentationRange] = [], @ViewBuilder content: () -> Content
        ) -> some View {
            precondition(count == nil || count! > 0, "Column count must be positive")
            precondition(
                columnWidth == nil || (columnWidth!.isFinite && columnWidth! >= 0),
                "Column width must be finite and nonnegative")
            precondition(
                columnGap == nil || (columnGap!.isFinite && columnGap! >= 0),
                "Column gap must be finite and nonnegative")
            return VStack(alignment: .leading, spacing: 0) {
                content()
                Text(AttributedString(source))
            }
        }

        /// Fallback stacking layout on platforms without native text-exclusion float flow.
        @MainActor public static func float<Content: View>(
            _ text: Text, selectable: Bool = true,
            @ViewBuilder content: () -> Content
        ) -> some View {
            VStack(alignment: .leading, spacing: 0) {
                content()
                text
            }
        }
    }
#endif
