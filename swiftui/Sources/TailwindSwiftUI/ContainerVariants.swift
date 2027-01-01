import SwiftUI

private struct TWViewportSpaceKey: EnvironmentKey { static let defaultValue: UUID? = nil }
extension EnvironmentValues {
    var twViewportSpace: UUID? {
        get { self[TWViewportSpaceKey.self] }
        set { self[TWViewportSpaceKey.self] = newValue }
    }
}

private struct TWContainerEntry {
    var name: String?
    var width: Double?
    var height: Double?
    var supportsHeight: Bool
    var viewport: Bool
}
private struct TWContainerSizeKey: EnvironmentKey { static let defaultValue: [TWContainerEntry] = [] }
extension EnvironmentValues {
    fileprivate var twContainers: [TWContainerEntry] {
        get { self[TWContainerSizeKey.self] }
        set { self[TWContainerSizeKey.self] = newValue }
    }
}
extension EnvironmentValues {
    var twHasViewport: Bool { twContainers.contains { $0.viewport } }
    var twViewportSize: CGSize? {
        guard let entry = twContainers.last(where: { $0.viewport }),
            let width = entry.width, let height = entry.height
        else { return nil }
        return CGSize(width: width, height: height)
    }
}
/// Enforces CSS size containment (`inline-size` or `size`) so container-query
/// descendants cannot feed their own size back into the container and oscillate.
private struct TWContainerContainmentLayout: Layout {
    let containsHeight: Bool

    private func clamp(_ value: CGFloat, minimum: CGFloat?, maximum: CGFloat?) -> CGFloat {
        let low = max(0, minimum ?? 0)
        let high = max(low, maximum ?? .infinity)
        return min(high, max(low, value))
    }

    private func containedWidth(proposal: ProposedViewSize, traits: TWSizingTraits) -> CGFloat {
        let offered = proposal.width.flatMap { $0.isFinite ? max(0, $0) : nil }
        let base: CGFloat
        if let explicit = traits.width {
            base = explicit
        } else if let fraction = traits.widthFraction, let offered {
            base = max(0, offered * fraction)
        } else {
            base = offered ?? 0
        }
        return clamp(base, minimum: traits.minWidth, maximum: traits.maxWidth)
    }

    private func containedHeight(
        proposal: ProposedViewSize, child: LayoutSubview, traits: TWSizingTraits,
        metadata: TWElementSizingMetadata?
    ) -> CGFloat {
        let offered = proposal.height.flatMap { $0.isFinite ? max(0, $0) : nil }
        let base: CGFloat
        if let explicit = metadata?.value.height {
            base = explicit
        } else if let fraction = traits.heightFraction, let offered {
            base = max(0, offered * fraction)
        } else if traits.hasHeight {
            base = child.sizeThatFits(ProposedViewSize(width: 0, height: offered)).height
        } else {
            base = offered ?? 0
        }
        return clamp(base, minimum: traits.minHeight, maximum: traits.maxHeight)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else {
            return CGSize(
                width: proposal.width.flatMap { $0.isFinite ? max(0, $0) : nil } ?? 0,
                height: containsHeight ? (proposal.height.flatMap { $0.isFinite ? max(0, $0) : nil } ?? 0) : 0
            )
        }
        let metadata = child[TWElementSizingMetadataKey.self]
        var traits = metadata?.applying(to: TWSizingTraits(child)) ?? TWSizingTraits(child)
        // Warm cold TWElementScope/TWPreferredSize traits when a type-erased sizing
        // modifier sits inside the container's own element scope.
        if traits.width == nil && child[TWFractionContextKey.self] != nil {
            _ = child.sizeThatFits(ProposedViewSize(width: 0, height: nil))
            traits = metadata?.applying(to: TWSizingTraits(child)) ?? TWSizingTraits(child)
        }
        let width = containedWidth(proposal: proposal, traits: traits)
        if containsHeight {
            return CGSize(
                width: width,
                height: containedHeight(proposal: proposal, child: child, traits: traits, metadata: metadata)
            )
        }
        let childSize = child.sizeThatFits(ProposedViewSize(width: width, height: proposal.height))
        return CGSize(width: width, height: childSize.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        child.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}

private struct TWQueryContainer<Content: View>: View {
    @Environment(\.twContainers) private var inherited
    @Environment(\.twViewportSpace) private var inheritedViewport
    @State private var viewportSpace = UUID()
    @State private var measured: CGSize? = nil
    let content: Content
    let name: String?
    let size: Bool
    var viewport = false
    @ViewBuilder private var contained: some View {
        if viewport {
            content
        } else {
            TWContainerContainmentLayout(containsHeight: size) { content }
        }
    }
    var body: some View {
        contained
            .coordinateSpace(name: viewportSpace)
            .environment(\.twViewportSpace, viewport ? viewportSpace : inheritedViewport)
            .environment(
                \.twContainers,
                inherited + [
                    TWContainerEntry(
                        name: name, width: measured.map { Double($0.width) },
                        height: measured.map { Double($0.height) }, supportsHeight: size, viewport: viewport)
                ]
            )
            .onGeometryChange(for: CGSize.self, of: { $0.size }, action: { measured = $0 })
    }
}
private struct TWContainerVariant<Base: View, Content: View>: View, TWVariantDeclarationSource {
    @Environment(\.twContainers) private var containers
    @State private var windowSize: CGSize?
    let name: String?
    var viewport = false
    let base: Base
    let minimum: Double?
    let maximum: Double?
    let orientation: TW.Orientation?
    let minimumHeight: Double?
    let maximumHeight: Double?
    var twVariantDeclarations = TWVariantDeclarations()
    let transform: (Base, Bool) -> Content
    var body: some View {
        let needsHeight = minimumHeight != nil || maximumHeight != nil || orientation != nil
        let selected = containers.last(where: {
            $0.viewport == viewport && (name == nil || $0.name == name) && (!needsHeight || $0.supportsHeight)
        })
        // An explicit viewport owns the query even before its first measurement.
        let usesWindow = viewport && selected == nil
        let width = usesWindow ? windowSize.map { Double($0.width) } : selected?.width
        let height = usesWindow ? windowSize.map { Double($0.height) } : selected?.height
        let widthMatches = width.map { TW.matchesWidth($0, min: minimum, max: maximum) } ?? false
        let heightMatches =
            !needsHeight || (height.map { TW.matchesWidth($0, min: minimumHeight, max: maximumHeight) } ?? false)
        let orientationMatches =
            orientation.map { value in
                guard let width, let height else { return false }
                return value.matches(width: width, height: height)
            } ?? true
        return TWVariantContent(
            content: transform(base, widthMatches && heightMatches && orientationMatches),
            declarations: twVariantDeclarations
        )
        .background {
            #if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
                if usesWindow {
                    TWWindowViewportReader { size in
                        if windowSize != size { windowSize = size }
                    }.accessibilityHidden(true)
                }
            #endif
        }
    }
}
extension View {
    /// Measures this native view and makes its width available to descendants.
    public func queryContainer(name: String? = nil, size: Bool = false) -> some View {
        TWQueryContainer(content: self, name: name, size: size)
    }
    public func atContainer<Content: View>(
        _ minimum: TW.Container, until maximum: TW.Container? = nil, name: String? = nil,
        @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        atContainer(minimum.themeReference, until: maximum?.themeReference, name: name, transform)
    }
    public func atContainer<Content: View>(
        minWidth: Double? = nil, maxWidth: Double? = nil, minHeight: Double? = nil, maxHeight: Double? = nil,
        orientation: TW.Orientation? = nil, name: String? = nil,
        @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        TWContainerVariant(
            name: name, base: self, minimum: minWidth, maximum: maxWidth, orientation: orientation,
            minimumHeight: minHeight, maximumHeight: maxHeight, transform: transform)
    }
}

extension View {
    /// Mark the native root whose measured bounds define responsive viewport queries.
    public func queryViewport() -> some View { TWQueryContainer(content: self, name: nil, size: true, viewport: true) }
    public func at<Content: View>(
        minWidth: Double? = nil, maxWidth: Double? = nil, minHeight: Double? = nil, maxHeight: Double? = nil,
        orientation: TW.Orientation? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        TWContainerVariant(
            name: nil, viewport: true, base: self, minimum: minWidth, maximum: maxWidth,
            orientation: orientation, minimumHeight: minHeight, maximumHeight: maxHeight, transform: transform)
    }
    public func portrait<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        at(orientation: .portrait, transform)
    }
    public func landscape<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        at(orientation: .landscape, transform)
    }
}
