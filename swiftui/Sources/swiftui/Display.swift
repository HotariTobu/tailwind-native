import SwiftUI

private struct TWDisplayContainerKey: ContainerValueKey { static let defaultValue: Bool? = nil }
struct TWDisplayLayoutKey: LayoutValueKey { static let defaultValue: Bool? = nil }
extension ContainerValues {
    var twDisplayNone: Bool? {
        get { self[TWDisplayContainerKey.self] }
        set { self[TWDisplayContainerKey.self] = newValue }
    }
}

extension View {
    func twPublishingDisplay(_ hidden: Bool?) -> some View {
        layoutValue(key: TWDisplayLayoutKey.self, value: hidden)
            .containerValue(\.twDisplayNone, hidden)
    }
}

func twOwnDisplayNone(_ child: LayoutSubview) -> Bool? {
    child[TWDisplayLayoutKey.self] ?? child.containerValues.twDisplayNone
}
private func twDisplayedSubviewIndices(_ subviews: LayoutSubviews) -> [Int] {
    // Explicit-source adapters carry their native child's parent data through a
    // layout boundary. Resolve only those adapters before deciding visibility;
    // unrelated subgrid transient measurements must retain their native order.
    for child in subviews where child[TWTextIntrinsicContextKey.self] != nil {
        _ = child.sizeThatFits(.unspecified)
    }
    return subviews.indices.filter { TWSizingTraits(subviews[$0]).displayNone != true }
}
func twDisplayedSubviews(_ subviews: LayoutSubviews) -> LayoutSubviews {
    subviews[twDisplayedSubviewIndices(subviews)]
}

/// Retains the child graph while a display-aware parent excludes it from layout.
public struct TWDisplayModifier: ViewModifier {
    fileprivate let hidden: Bool
    public func body(content: Content) -> some View {
        content.invisible(hidden)
            .twPublishingDisplay(hidden)
    }
}

public extension View {
    /// Use with a native Layout.displayAware(), TWFlex or TWGridLayout to remove all layout space.
    /// The content remains in the graph; hiding ends native focus and excludes accessibility.
    func displayNone(_ hidden: Bool = true) -> ModifiedContent<Self, TWDisplayModifier> {
        modifier(TWDisplayModifier(hidden: hidden))
    }
}
public extension ModifiedContent where Content: View, Modifier == TWDisplayModifier {
    func displayNone(_ hidden: Bool = true) -> ModifiedContent<Content, TWDisplayModifier> {
        content.modifier(TWDisplayModifier(hidden: hidden))
    }
}

public extension Layout {
    /// Uses the native layout algorithm with only displayed children, including native gap/baseline calculations.
    func displayAware() -> TWDisplayLayout<Self> { TWDisplayLayout(base: self) }
    func displayAware<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        TWDisplayLayout(base: self)(content)
    }
}

public struct TWDisplayLayout<Base: Layout>: Layout {
    fileprivate var base: Base
    public struct Cache {
        fileprivate var indices: [Int]
        fileprivate var base: Base.Cache
    }
    public static var layoutProperties: LayoutProperties { Base.layoutProperties }
    public var animatableData: Base.AnimatableData {
        get { base.animatableData }
        set { base.animatableData = newValue }
    }
    public func makeCache(subviews: Subviews) -> Cache {
        let indices = displayedIndices(subviews)
        return Cache(indices: indices, base: base.makeCache(subviews: subviews[indices]))
    }
    public func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache.indices = displayedIndices(subviews)
        base.updateCache(&cache.base, subviews: subviews[cache.indices])
    }
    private func displayedIndices(_ subviews: Subviews) -> [Int] {
        twDisplayedSubviewIndices(subviews)
    }
    private func visible(_ subviews: Subviews, cache: inout Cache) -> Subviews {
        let indices = displayedIndices(subviews)
        if indices != cache.indices {
            cache.indices = indices
            cache.base = base.makeCache(subviews: subviews[indices])
        }
        return subviews[indices]
    }
    public func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing {
        let children = visible(subviews, cache: &cache)
        return base.spacing(subviews: children, cache: &cache.base)
    }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let children = visible(subviews, cache: &cache)
        return base.sizeThatFits(proposal: proposal, subviews: children, cache: &cache.base)
    }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let children = visible(subviews, cache: &cache)
        base.placeSubviews(in: bounds, proposal: proposal, subviews: children, cache: &cache.base)
    }
    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                                  subviews: Subviews, cache: inout Cache) -> CGFloat? {
        let children = visible(subviews, cache: &cache)
        return base.explicitAlignment(of: guide, in: bounds, proposal: proposal, subviews: children, cache: &cache.base)
    }
    public func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                                  subviews: Subviews, cache: inout Cache) -> CGFloat? {
        let children = visible(subviews, cache: &cache)
        return base.explicitAlignment(of: guide, in: bounds, proposal: proposal, subviews: children, cache: &cache.base)
    }
}
