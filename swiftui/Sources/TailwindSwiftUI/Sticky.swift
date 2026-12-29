import SwiftUI

private struct TWScrollViewportKey: EnvironmentKey { static let defaultValue: UUID? = nil }
private struct TWPositionContainerKey: EnvironmentKey { static let defaultValue: UUID? = nil }
extension EnvironmentValues {
    fileprivate var twScrollViewport: UUID? {
        get { self[TWScrollViewportKey.self] }
        set { self[TWScrollViewportKey.self] = newValue }
    }
    fileprivate var twPositionContainer: UUID? {
        get { self[TWPositionContainerKey.self] }
        set { self[TWPositionContainerKey.self] = newValue }
    }
}
private struct TWPositionRegion: ViewModifier {
    @State private var name = UUID()
    var viewport: Bool
    func body(content: Content) -> some View {
        if viewport {
            content.coordinateSpace(name: name).environment(\.twScrollViewport, name)
        } else {
            content.coordinateSpace(name: name).environment(\.twPositionContainer, name)
        }
    }
}

extension View {
    /// Marks the viewport of a native ScrollView for positioned descendants.
    public func scrollViewport() -> some View { modifier(TWPositionRegion(viewport: true)) }
    /// Marks the parent bounds that constrain sticky descendants.
    public func positionContainer() -> some View { modifier(TWPositionRegion(viewport: false)) }
    /// Insets use signed spacing units; an unspecified axis keeps its normal position.
    public func sticky(
        top: Double? = nil, right: Double? = nil, bottom: Double? = nil, left: Double? = nil,
        start: Double? = nil, end: Double? = nil, enabled: Bool = true
    ) -> some View {
        modifier(
            TWSticky(
                position: enabled
                    ? TWAbsolutePosition(
                        top: top.map(TW.signedSpacing),
                        right: right.map(TW.signedSpacing), bottom: bottom.map(TW.signedSpacing),
                        left: left.map(TW.signedSpacing),
                        start: start.map(TW.signedSpacing), end: end.map(TW.signedSpacing)) : nil))
    }
}

private struct TWSticky: ViewModifier {
    @Environment(\.twScrollViewport) private var viewport
    @Environment(\.twPositionContainer) private var container
    @Environment(\.layoutDirection) private var direction
    let position: TWAbsolutePosition?
    func body(content: Content) -> some View {
        let viewport = viewport
        let container = container
        let rtl = direction == .rightToLeft
        let position = position
        return content.visualEffect { effect, geometry in
            let viewBounds = viewport.flatMap { geometry.bounds(of: .named($0)) }
            let parentBounds = container.flatMap { geometry.bounds(of: .named($0)) }
            let delta =
                position.flatMap { position in
                    viewBounds.map {
                        twStickyOffset(
                            size: geometry.size, viewport: $0, container: parentBounds, position: position, rtl: rtl)
                    }
                } ?? .zero
            return effect.offset(x: rtl ? -delta.x : delta.x, y: delta.y)
        }
    }
}

func twStickyAxis(
    size: CGFloat, viewportStart: CGFloat, viewportEnd: CGFloat, containerStart: CGFloat?, containerEnd: CGFloat?,
    before: CGFloat?, after: CGFloat?, reversed: Bool = false
) -> CGFloat {
    guard before != nil || after != nil else { return 0 }
    var low = viewportStart + (before ?? 0)
    var high = viewportEnd - (after ?? 0) - size
    if high < low {
        if reversed { low = high } else { high = low }
    }
    var offset: CGFloat = 0
    if before != nil { offset = max(offset, low) }
    if after != nil { offset = min(offset, high) }
    if offset > 0, let containerEnd { offset = min(offset, max(0, containerEnd - size)) }
    if offset < 0, let containerStart { offset = max(offset, min(0, containerStart)) }
    return offset
}

func twStickyOffset(size: CGSize, viewport: CGRect, container: CGRect?, position: TWAbsolutePosition, rtl: Bool)
    -> CGPoint
{
    let edges = position.horizontal(rtl: rtl)
    return CGPoint(
        x: twStickyAxis(
            size: size.width, viewportStart: viewport.minX, viewportEnd: viewport.maxX,
            containerStart: container?.minX, containerEnd: container?.maxX,
            before: edges.left, after: edges.right, reversed: rtl),
        y: twStickyAxis(
            size: size.height, viewportStart: viewport.minY, viewportEnd: viewport.maxY,
            containerStart: container?.minY, containerEnd: container?.maxY,
            before: position.top, after: position.bottom))
}
