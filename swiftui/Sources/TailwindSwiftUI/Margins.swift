import SwiftUI

enum TWMarginEdges: Sendable {
    case all, horizontal, vertical, top, bottom, start, end, left, right
}

enum TWMarginLength: Sendable {
    case points(CGFloat)
    case theme(TW.ThemeLength, negative: Bool)

    func resolved(_ theme: TW.Theme) -> CGFloat {
        switch self {
        case .points(let value): return value
        case .theme(let token, let negative): return CGFloat(theme.length(token)) * (negative ? -1 : 1)
        }
    }
}

struct TWMarginEntry: Sendable {
    let edges: TWMarginEdges
    let length: TWMarginLength
}

protocol TWMarginSource: View {
    var twMarginEntries: [TWMarginEntry] { get }
    func twNeutralizingMargin() -> Self
}

struct TWMarginView<Content: View>: View, TWMarginSource, TWElementDeclarationSource, TWStaticElementDeclarationSource {
    @Environment(\.layoutDirection) private var direction
    @Environment(\.twTheme) private var theme
    @Environment(\.twInheritedElementRecords) private var inherited
    let content: Content
    let ownEntry: TWMarginEntry
    var active = true
    var laterRecords: [TWResolvedElementRecord] = []

    static var twStaticallyHasElementScope: Bool { true }
    var twHasElementScope: Bool { true }

    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.laterRecords += records
        return copy
    }

    var twMarginEntries: [TWMarginEntry] {
        let inherited = (content as? any TWMarginSource)?.twMarginEntries ?? []
        return inherited + [ownEntry]
    }

    func twNeutralizingMargin() -> Self {
        var copy = self
        copy.active = false
        return copy
    }

    private var resolvedInsets: EdgeInsets {
        var top: CGFloat = 0
        var bottom: CGFloat = 0
        var leading: CGFloat = 0
        var trailing: CGFloat = 0
        let rtl = direction == .rightToLeft
        for entry in twMarginEntries {
            let value = entry.length.resolved(theme)
            switch entry.edges {
            case .all:
                top = value
                bottom = value
                leading = value
                trailing = value
            case .horizontal:
                leading = value
                trailing = value
            case .vertical:
                top = value
                bottom = value
            case .top:
                top = value
            case .bottom:
                bottom = value
            case .start:
                leading = value
            case .end:
                trailing = value
            case .left:
                if rtl { trailing = value } else { leading = value }
            case .right:
                if rtl { leading = value } else { trailing = value }
            }
        }
        return EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing)
    }

    private static func partitionRecords(_ records: [TWResolvedElementRecord]) -> (
        inner: [TWResolvedElementRecord], ownZ: Int?
    ) {
        var inner: [TWResolvedElementRecord] = []
        var ownZ: Int? = nil
        for record in records {
            if case .z(let value) = record {
                ownZ = value
            } else {
                inner.append(record)
            }
        }
        return (inner, ownZ)
    }

    @ViewBuilder private func forwardedInner(_ inner: Content, records: [TWResolvedElementRecord]) -> some View {
        if records.isEmpty {
            inner
        } else {
            twElementForward(content: inner, records: records)
        }
    }

    @ViewBuilder var body: some View {
        let inner = (content as? any TWMarginSource)?.twNeutralizingMargin() as? Content ?? content
        let allRecords = laterRecords + inherited
        if !active {
            forwardedInner(inner, records: allRecords)
        } else {
            let (innerRecords, ownZ) = Self.partitionRecords(allRecords)
            let padded = forwardedInner(inner, records: innerRecords).padding(resolvedInsets)
            if let ownZ {
                padded.zIndex(Double(ownZ))
                    .containerValue(\.twZIndex, Double(ownZ))
            } else {
                padded
            }
        }
    }
}

extension View {
    public func m(_ value: Double) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .all, length: .points(TW.signedSpacing(value))))
    }
    public func mx(_ value: Double) -> some View {
        TWMarginView(
            content: self, ownEntry: TWMarginEntry(edges: .horizontal, length: .points(TW.signedSpacing(value))))
    }
    public func my(_ value: Double) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .vertical, length: .points(TW.signedSpacing(value))))
    }
    public func mbs(_ value: Double) -> some View { mt(value) }
    public func mbe(_ value: Double) -> some View { mb(value) }
    public func mt(_ value: Double) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .top, length: .points(TW.signedSpacing(value))))
    }
    public func mb(_ value: Double) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .bottom, length: .points(TW.signedSpacing(value))))
    }
    public func ms(_ value: Double) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .start, length: .points(TW.signedSpacing(value))))
    }
    public func me(_ value: Double) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .end, length: .points(TW.signedSpacing(value))))
    }
    public func ml(_ value: Double) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .left, length: .points(TW.signedSpacing(value))))
    }
    public func mr(_ value: Double) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .right, length: .points(TW.signedSpacing(value))))
    }
}

extension View {
    /// Signed spacing between collection children; source indices are unchanged by reverse layout.
    public func spaceX(_ value: Double, index: Int, count: Int, reverse: Bool = false) -> some View {
        let points = TW.signedSpacing(value)
        let amount = TW.matchesChild(.last, index: index, count: count) ? 0 : points
        return padding(
            EdgeInsets(
                top: 0, leading: reverse ? amount : 0,
                bottom: 0, trailing: reverse ? 0 : amount))
    }
    public func spaceY(_ value: Double, index: Int, count: Int, reverse: Bool = false) -> some View {
        let points = TW.signedSpacing(value)
        let amount = TW.matchesChild(.last, index: index, count: count) ? 0 : points
        return padding(
            EdgeInsets(
                top: reverse ? amount : 0, leading: 0,
                bottom: reverse ? 0 : amount, trailing: 0))
    }
}

struct TWAutoMarginsKey: LayoutValueKey {
    static var defaultValue: Set<TW.Edge>? { nil }
}

extension View {
    /// Auto margins resolved by Tailwind Native's Flex and Grid layouts.
    public func autoMargins(_ edges: Set<TW.Edge>) -> some View {
        TWElementDeclaration(
            content: layoutValue(key: TWAutoMarginsKey.self, value: edges),
            own: [.layoutTrait(.autoMargins(edges))])
    }
}
