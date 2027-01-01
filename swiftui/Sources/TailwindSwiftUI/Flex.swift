import SwiftUI
import Synchronization

extension TW {
    public enum FlexDirection: Sendable { case row, rowReverse, column, columnReverse }
    public enum FlexWrap: Sendable { case nowrap, wrap, wrapReverse }
    public enum Justify: Sendable { case start, end, center, between, around, evenly, stretch }
    public enum Align: Sendable, Equatable { case start, end, center, stretch, baseline }
    public enum AlignContent: Sendable { case start, end, center, stretch, between, around, evenly }
    public enum FlexBasis: Sendable, Equatable {
        case auto
        case spacing(Double)
        case fraction(Double)
    }
}

struct TWGrowKey: LayoutValueKey { static let defaultValue: Double? = nil }
struct TWShrinkKey: LayoutValueKey { static let defaultValue: Double? = nil }
struct TWBasisKey: LayoutValueKey { static let defaultValue: TW.FlexBasis? = nil }
struct TWOrderKey: LayoutValueKey { static let defaultValue: Int? = nil }
struct TWAlignKey: LayoutValueKey { static let defaultValue: TW.Align? = nil }
struct TWAlignSafeKey: LayoutValueKey { static let defaultValue: Bool? = nil }
struct TWMinWidthKey: LayoutValueKey { static let defaultValue: CGFloat? = nil }
struct TWMaxWidthKey: LayoutValueKey { static let defaultValue: CGFloat? = nil }
struct TWMinHeightKey: LayoutValueKey { static let defaultValue: CGFloat? = nil }
struct TWMaxHeightKey: LayoutValueKey { static let defaultValue: CGFloat? = nil }

extension View {
    public func grow(_ factor: Double = 1) -> some View {
        precondition(factor.isFinite && factor >= 0, "Flex grow must be finite and nonnegative")
        return TWElementDeclaration(
            content: TWLayoutSourceRoot(content: self).layoutValue(key: TWGrowKey.self, value: factor),
            own: [.layoutTrait(.grow(factor))])
    }
    public func shrink(_ factor: Double = 1) -> some View {
        precondition(factor.isFinite && factor >= 0, "Flex shrink must be finite and nonnegative")
        return TWElementDeclaration(
            content: TWLayoutSourceRoot(content: self).layoutValue(key: TWShrinkKey.self, value: factor),
            own: [.layoutTrait(.shrink(factor))])
    }
    public func basis(_ value: Double) -> some View { basis(TW.FlexBasis.spacing(value)) }
    public func basis(_ value: TW.FlexBasis) -> some View {
        switch value {
        case .auto: break
        case .spacing(let units): _ = TW.spacing(units)
        case .fraction(let fraction):
            precondition(fraction.isFinite && fraction >= 0, "Flex basis fraction must be finite and nonnegative")
        }
        return TWElementDeclaration(
            content: TWLayoutSourceRoot(content: self).layoutValue(key: TWBasisKey.self, value: value),
            own: [.layoutTrait(.basis(value))])
    }
    public func flex(_ grow: Double = 1, shrink: Double = 1, basis: TW.FlexBasis = .fraction(0)) -> some View {
        self.grow(grow).shrink(shrink).basis(basis)
    }
    public func flexAuto() -> some View { flex(1, shrink: 1, basis: .auto) }
    public func flexInitial() -> some View { flex(0, shrink: 1, basis: .auto) }
    public func flexNone() -> some View { flex(0, shrink: 0, basis: .auto) }
    public func order(_ value: Int) -> some View {
        TWElementDeclaration(
            content: TWLayoutSourceRoot(content: self).layoutValue(key: TWOrderKey.self, value: value),
            own: [.layoutTrait(.order(value))])
    }
    public func selfAlign(_ value: TW.Align, safe: Bool = false) -> some View {
        TWElementDeclaration(
            content: TWLayoutSourceRoot(content: self).layoutValue(key: TWAlignKey.self, value: value)
                .layoutValue(key: TWAlignSafeKey.self, value: safe),
            own: [.layoutTrait(.selfAlignment(value, safe: safe))])
    }
}

final class TWFlexAllocationContext: Sendable, Equatable {
    static func == (lhs: TWFlexAllocationContext, rhs: TWFlexAllocationContext) -> Bool { lhs === rhs }
    private let stored = Mutex<Bool>(false)
    var expandsHeightToProposal: Bool { stored.withLock { $0 } }
    func setExpandsHeightToProposal(_ value: Bool) { stored.withLock { $0 = value } }
}

struct TWFlexAllocationKey: LayoutValueKey {
    static let defaultValue: TWFlexAllocationContext? = nil
}
private struct TWFlexAllocationContainerKey: ContainerValueKey {
    static let defaultValue: TWFlexAllocationContext? = nil
}
extension ContainerValues {
    var twFlexAllocation: TWFlexAllocationContext? {
        get { self[TWFlexAllocationContainerKey.self] }
        set { self[TWFlexAllocationContainerKey.self] = newValue }
    }
}

/// Native children retain their identity and source order; order changes only placement.
public struct TWFlex<Content: View>: View {
    @Environment(\.twTheme) private var theme
    @Environment(\.displayScale) private var displayScale
    @State private var allocation = TWFlexAllocationContext()
    private var themedGapX: TW.ThemeLength? = nil
    private var themedGapY: TW.ThemeLength? = nil
    private let direction: TW.FlexDirection
    private let wrap: TW.FlexWrap
    private let gapX: CGFloat
    private let gapY: CGFloat
    private let justify: TW.Justify
    private let justifySafe: Bool
    private let alignSafe: Bool
    private let itemsSafe: Bool
    private let items: TW.Align
    private let contentAlignment: TW.AlignContent
    private let content: Content

    public init(
        direction: TW.FlexDirection = .row, wrap: TW.FlexWrap = .nowrap,
        gap: Double = 0, gapX: Double? = nil, gapY: Double? = nil,
        justify: TW.Justify = .start, items: TW.Align = .stretch,
        contentAlignment: TW.AlignContent = .stretch, justifySafe: Bool = false, alignSafe: Bool = false,
        itemsSafe: Bool = false,
        @TWLayoutContentBuilder content: () -> Content
    ) {
        self.direction = direction
        self.wrap = wrap
        self.gapX = TW.spacing(gapX ?? gap)
        self.gapY = TW.spacing(gapY ?? gap)
        self.justify = justify
        self.justifySafe = justifySafe
        self.alignSafe = alignSafe
        self.itemsSafe = itemsSafe
        self.items = items
        self.contentAlignment = contentAlignment
        self.content = content()
    }

    public func gap(_ token: TW.ThemeLength) -> Self {
        var copy = self
        copy.themedGapX = token
        copy.themedGapY = token
        return copy
    }
    public func gapX(_ token: TW.ThemeLength) -> Self {
        var copy = self
        copy.themedGapX = token
        return copy
    }
    public func gapY(_ token: TW.ThemeLength) -> Self {
        var copy = self
        copy.themedGapY = token
        return copy
    }

    public var body: some View {
        TWFlexLayout(
            direction: direction, wrap: wrap, gapX: themedGapX.map { CGFloat(theme.length($0)) } ?? gapX,
            gapY: themedGapY.map { CGFloat(theme.length($0)) } ?? gapY,
            justify: justify, items: items, contentAlignment: contentAlignment, justifySafe: justifySafe,
            alignSafe: alignSafe, itemsSafe: itemsSafe, displayScale: displayScale, allocation: allocation
        ) {
            TWLayoutSizingContent(content: content)
        }
        .layoutValue(key: TWFlexAllocationKey.self, value: allocation)
        .containerValue(\.twFlexAllocation, allocation)
    }
}

// Pure allocation is kept separate from native measurement so freeze/redistribution is testable.
struct TWFlexItem {
    var basis: CGFloat
    var grow: Double = 0
    var shrink: Double = 1
    var minimum: CGFloat = 0
    var maximum: CGFloat = .infinity
}

func twFlexLengths(_ items: [TWFlexItem], available: CGFloat, gap: CGFloat) -> [CGFloat] {
    guard !items.isEmpty else { return [] }
    let bases = items.map { max(0, $0.basis) }
    var sizes = zip(items, bases).map { min($0.0.maximum, max($0.0.minimum, $0.1)) }
    let gaps = gap * CGFloat(items.count - 1)
    // The hypothetical (min/max constrained) sizes select the flex factor.
    // Freeze inflexible items before calculating the initial free space.
    let growing = sizes.reduce(0, +) + gaps < available
    var active = items.indices.filter {
        (growing ? items[$0].grow : items[$0].shrink) > 0
            && (growing ? bases[$0] <= sizes[$0] : bases[$0] >= sizes[$0])
    }
    let initialFree =
        available
        - items.indices.reduce(CGFloat.zero) {
            $0 + (active.contains($1) ? bases[$1] : sizes[$1])
        } - gaps
    // Freeze constrained items and redistribute their unused share to the remaining items.
    while !active.isEmpty {
        let frozen = items.indices.filter { !active.contains($0) }.reduce(CGFloat.zero) { $0 + sizes[$1] }
        var free =
            available - frozen - active.reduce(CGFloat.zero) { $0 + bases[$1] }
            - gap * CGFloat(items.count - 1)
        let factors = active.reduce(0.0) { $0 + (growing ? items[$1].grow : items[$1].shrink) }
        if factors < 1 && abs(initialFree * factors) < abs(free) { free = initialFree * factors }
        let total = active.reduce(0.0) { $0 + (growing ? items[$1].grow : items[$1].shrink * bases[$1]) }
        guard total > 0 else { break }
        var violations: [Int: CGFloat] = [:]
        for index in active {
            let weight = growing ? items[index].grow : items[index].shrink * bases[index]
            let target = bases[index] + free * weight / total
            sizes[index] = min(items[index].maximum, max(items[index].minimum, target))
            violations[index] = sizes[index] - target
        }
        let violation = violations.values.reduce(0, +)
        if abs(violation) < 0.000_001 { break }
        let frozenNow = active.filter { violation > 0 ? violations[$0]! > 0 : violations[$0]! < 0 }
        if frozenNow.isEmpty { break }
        active.removeAll { frozenNow.contains($0) }
    }
    return sizes
}

func twFlexDistribution(_ mode: TW.Justify, free: CGFloat, count: Int) -> (start: CGFloat, gap: CGFloat) {
    switch mode {
    case .start, .stretch: return (0, 0)
    case .end: return (free, 0)
    case .center: return (free / 2, 0)
    case .between: return (0, count > 1 ? max(0, free) / CGFloat(count - 1) : 0)
    case .around:
        let space = max(0, free) / CGFloat(max(1, count))
        return (space / 2, space)
    case .evenly:
        let space = max(0, free) / CGFloat(count + 1)
        return (space, space)
    }
}

func twFlexAbsoluteOffset(
    parent: CGSize, child: CGSize, direction: TW.FlexDirection, wrap: TW.FlexWrap,
    justify: TW.Justify, alignment: TW.Align, justifySafe: Bool = false, alignmentSafe: Bool = false
) -> CGPoint {
    let horizontal = direction == .row || direction == .rowReverse
    let reverse = direction == .rowReverse || direction == .columnReverse
    let mainFree = horizontal ? parent.width - child.width : parent.height - child.height
    let crossFree = horizontal ? parent.height - child.height : parent.width - child.width
    let mode: TW.Justify = justifySafe && mainFree < 0 ? .start : justify
    let safe = mainFree < 0 && (mode == .between || mode == .around || mode == .evenly)
    var main = twFlexDistribution(mode, free: mainFree, count: 1).start
    if reverse && !safe { main = mainFree - main }
    let cross: CGFloat
    let crossAlignment: TW.Align =
        alignmentSafe && crossFree < 0 && (alignment == .center || alignment == .end) ? .start : alignment
    switch crossAlignment {
    case .center: cross = crossFree / 2
    case .start: cross = wrap == .wrapReverse ? crossFree : 0
    case .end: cross = wrap == .wrapReverse ? 0 : crossFree
    case .stretch, .baseline: cross = 0
    }
    return horizontal ? CGPoint(x: main, y: cross) : CGPoint(x: cross, y: main)
}

struct TWFlexAutoMargins {
    var before: Bool
    var after: Bool
    var crossBefore: Bool
    var crossAfter: Bool
    var crossCount: Int { (crossBefore ? 1 : 0) + (crossAfter ? 1 : 0) }
    var mainCount: Int { (before ? 1 : 0) + (after ? 1 : 0) }
}

func twFlexAutoMargins(
    _ edges: Set<TW.Edge>, horizontal: Bool, reverse: Bool,
    wrapReverse: Bool, rtl: Bool
) -> TWFlexAutoMargins {
    let leading = edges.contains(.start) || edges.contains(rtl ? .right : .left)
    let trailing = edges.contains(.end) || edges.contains(rtl ? .left : .right)
    let top = edges.contains(.top)
    let bottom = edges.contains(.bottom)
    let before = horizontal ? leading : top
    let after = horizontal ? trailing : bottom
    let crossBefore = horizontal ? top : leading
    let crossAfter = horizontal ? bottom : trailing
    return TWFlexAutoMargins(
        before: reverse ? after : before, after: reverse ? before : after,
        crossBefore: wrapReverse ? crossAfter : crossBefore, crossAfter: wrapReverse ? crossBefore : crossAfter)
}

struct TWFlexLayout: Layout {
    let direction: TW.FlexDirection
    let wrap: TW.FlexWrap
    let gapX, gapY: CGFloat
    let justify: TW.Justify
    let items: TW.Align
    let contentAlignment: TW.AlignContent
    var justifySafe = false
    var alignSafe = false
    var itemsSafe = false
    var displayScale: CGFloat = 1
    var allocation: TWFlexAllocationContext? = nil

    private var horizontal: Bool { direction == .row || direction == .rowReverse }
    private var reverse: Bool { direction == .rowReverse || direction == .columnReverse }
    private var mainGap: CGFloat { horizontal ? gapX : gapY }
    private var crossGap: CGFloat { horizontal ? gapY : gapX }
    private func main(_ size: CGSize) -> CGFloat { horizontal ? size.width : size.height }
    private func cross(_ size: CGSize) -> CGFloat { horizontal ? size.height : size.width }
    private func size(_ main: CGFloat, _ cross: CGFloat) -> CGSize {
        horizontal ? CGSize(width: main, height: cross) : CGSize(width: cross, height: main)
    }
    private func proposal(_ main: CGFloat?, _ cross: CGFloat?) -> ProposedViewSize {
        horizontal ? ProposedViewSize(width: main, height: cross) : ProposedViewSize(width: cross, height: main)
    }
    private struct Item {
        var index: Int
        var length: CGFloat
        var intrinsicMain: CGFloat
        var cross: CGFloat
        var baseline: CGFloat
        var alignment: TW.Align
        var autoMargins: TWFlexAutoMargins
        var proposal: ProposedViewSize
        var constrainedCross: CGFloat? = nil
    }
    private struct Line {
        var items: [Item]
        var cross: CGFloat
        var baseline: CGFloat
    }
    private struct Plan {
        var lines: [Line]
        var main: CGFloat
        var cross: CGFloat
    }

    private func plan(
        _ proposed: ProposedViewSize, subviews: Subviews, reference: ProposedViewSize? = nil,
        expandsHeight: Bool = false
    ) -> Plan {
        let effectiveProposed = ProposedViewSize(
            width: proposed.width,
            height: expandsHeight ? proposed.height : nil
        )
        let proposedMain = horizontal ? effectiveProposed.width : effectiveProposed.height
        let proposedCross = horizontal ? effectiveProposed.height : effectiveProposed.width
        let limit = proposedMain.flatMap { $0.isFinite ? max(0, $0) : nil }
        let crossLimit = proposedCross.flatMap { $0.isFinite ? max(0, $0) : nil }
        let containing = reference ?? effectiveProposed
        let referenceWidth = containing.width.flatMap { $0.isFinite ? max(0, $0) : nil }
        let referenceHeight = expandsHeight ? containing.height.flatMap { $0.isFinite ? max(0, $0) : nil } : nil
        let referenceMain = horizontal ? referenceWidth : referenceHeight
        for child in subviews {
            #if DEBUG
                if ProcessInfo.processInfo.environment["TW_ELEMENT_DIAGNOSTIC"] == "1" {
                    print(
                        "ELEMENT_FLEX_COLD_DIAGNOSTIC", "proposal", proposed,
                        "fraction", TWSizingTraits(child).widthFraction as Any,
                        "context", child.twFractionContext.map(ObjectIdentifier.init) as Any)
                }
            #endif
            let positioned = TWSizingTraits(child).absolutePosition != nil
            let axes: Axis.Set = positioned ? [] : (horizontal ? .horizontal : .vertical)
            // A finite line or item proposal made during placement need not
            // be the containing block's percentage reference.
            var configuration = TWSizingConfiguration(
                axes: axes, width: referenceWidth, height: referenceHeight,
                allowsProposalFractionReference: false, preservesIntrinsicTextBlockSize: !horizontal)
            let contexts = child.twSizingContexts
            for context in contexts { context.configure(configuration) }
            child.twFlexAllocation?.setExpandsHeightToProposal(false)
            if child.twFractionContext != nil {
                _ = child.sizeThatFits(proposal(nil, crossLimit))
                if positioned != (TWSizingTraits(child).absolutePosition != nil) {
                    configuration.axes = positioned ? (horizontal ? .horizontal : .vertical) : []
                    for context in contexts { context.configure(configuration) }
                    _ = child.sizeThatFits(.unspecified)
                }
            }
        }
        let traits = subviews.map { TWSizingTraits($0) }
        for trait in traits {
            trait.gridCell?.stretchContext?.configure([], width: nil, height: nil)
        }
        #if DEBUG
            if ProcessInfo.processInfo.environment["TW_ELEMENT_DIAGNOSTIC"] == "1" {
                print(
                    "ELEMENT_FLEX_WARM_DIAGNOSTIC", "reference", referenceWidth as Any,
                    "fractions", traits.map(\.widthFraction),
                    "contexts", subviews.map { $0.twFractionContext.map(ObjectIdentifier.init) })
            }
        #endif
        let margins = traits.map {
            twFlexAutoMargins(
                $0.autoMargins ?? [], horizontal: horizontal, reverse: reverse,
                wrapReverse: wrap == .wrapReverse, rtl: subviews.layoutDirection == .rightToLeft)
        }
        let indices = subviews.indices.filter { traits[$0].absolutePosition == nil }.sorted {
            let left = traits[$0].order ?? 0
            let right = traits[$1].order ?? 0
            return left == right ? $0 < $1 : left < right
        }
        let bases: [Int: CGFloat] = Dictionary(
            uniqueKeysWithValues: indices.map { index in
                let value: CGFloat
                switch traits[index].basis ?? .auto {
                case .auto:
                    if let fraction = horizontal ? traits[index].widthFraction : traits[index].heightFraction,
                        let referenceMain
                    {
                        value = referenceMain * fraction
                    } else {
                        value = main(subviews[index].sizeThatFits(proposal(nil, crossLimit)))
                    }
                case .spacing(let units): value = TW.spacing(units)
                case .fraction(let fraction):
                    value =
                        referenceMain.map { $0 * fraction }
                        ?? main(subviews[index].sizeThatFits(proposal(nil, crossLimit)))
                }
                return (index, value.isFinite ? max(0, value) : 0)
            })
        let sourceMinima: [Int: CGFloat] =
            horizontal
            ? Dictionary(
                uniqueKeysWithValues: indices.compactMap { index in
                    let child = subviews[index]
                    let declared = TWSizingTraits(child)
                    guard declared.minWidth == nil, !declared.overflowHidden else { return nil }
                    let content: CGFloat? =
                        twTextIntrinsicContentMinimum(child)
                        ?? twTextIntrinsicMinimum(child, includeAutomatic: true)
                        ?? ((declared.width != nil || declared.widthFraction != nil)
                            ? nil
                            : (declared.intrinsicMinimum
                                ?? {
                                    let floor = main(child.sizeThatFits(proposal(0, crossLimit)))
                                    return floor.isFinite && floor > 0 ? floor : nil
                                }()))
                    guard let content else { return nil }
                    let specified =
                        declared.width
                        ?? declared.widthFraction.flatMap { fraction in referenceWidth.map { $0 * fraction } }
                    return (index, min(content, min(specified ?? .infinity, declared.maxWidth ?? .infinity)))
                }) : [:]
        func limits(_ index: Int) -> (minimum: CGFloat, maximum: CGFloat) {
            let minimum = (horizontal ? traits[index].minWidth : traits[index].minHeight) ?? sourceMinima[index] ?? 0
            let maximum = (horizontal ? traits[index].maxWidth : traits[index].maxHeight) ?? .infinity
            return (minimum, max(minimum, maximum))
        }
        let hypothetical = Dictionary(
            uniqueKeysWithValues: indices.map {
                let constraint = limits($0)
                return ($0, min(constraint.maximum, max(constraint.minimum, bases[$0]!)))
            })
        var groups: [[Int]] = []
        var used: CGFloat = 0
        for index in indices {
            if groups.isEmpty { groups.append([]) }
            if wrap != .nowrap, let limit, !groups[groups.count - 1].isEmpty,
                used + mainGap + hypothetical[index]! > limit
            {
                groups.append([])
                used = 0
            }
            if !groups[groups.count - 1].isEmpty { used += mainGap }
            groups[groups.count - 1].append(index)
            used += hypothetical[index]!
        }
        let naturalMain =
            groups.map { group in
                group.reduce(CGFloat.zero) { $0 + hypothetical[$1]! } + mainGap * CGFloat(max(0, group.count - 1))
            }.max() ?? 0
        let mainSize = limit ?? naturalMain
        var lines = groups.map { group -> Line in
            let lengths = twFlexLengths(
                group.map {
                    let constraint = limits($0)
                    return TWFlexItem(
                        basis: bases[$0]!, grow: traits[$0].grow ?? 0,
                        shrink: traits[$0].shrink ?? 1, minimum: constraint.minimum,
                        maximum: constraint.maximum)
                }, available: mainSize, gap: mainGap)
            var line = Line(items: [], cross: 0, baseline: 0)
            var descent: CGFloat = 0
            for (offset, index) in group.enumerated() {
                if !horizontal {
                    subviews[index].twFlexAllocation?.setExpandsHeightToProposal(true)
                }
                let hasExplicitCross =
                    horizontal
                    ? (traits[index].hasHeight || traits[index].heightFraction != nil)
                    : (traits[index].hasWidth || traits[index].widthFraction != nil)
                var p = proposal(lengths[offset], hasExplicitCross ? crossLimit : nil)
                var dimensions = subviews[index].dimensions(in: p)
                var c = cross(CGSize(width: dimensions.width, height: dimensions.height))
                var constrainedCross: CGFloat? = nil
                if !horizontal, !hasExplicitCross, let crossLimit, c > crossLimit {
                    p = proposal(lengths[offset], crossLimit)
                    dimensions = subviews[index].dimensions(in: p)
                    c = cross(CGSize(width: dimensions.width, height: dimensions.height))
                    constrainedCross = crossLimit
                }
                let baseline = horizontal ? dimensions[.firstTextBaseline] : c
                let intrinsicMain: CGFloat =
                    (traits[index].basis ?? .auto) == .auto
                        && (horizontal ? traits[index].widthFraction : traits[index].heightFraction) == nil
                        && lengths[offset] >= bases[index]!
                    ? bases[index]! : 0
                line.items.append(
                    Item(
                        index: index, length: lengths[offset], intrinsicMain: intrinsicMain, cross: c,
                        baseline: baseline, alignment: traits[index].alignment ?? items, autoMargins: margins[index],
                        proposal: p, constrainedCross: constrainedCross))
                line.cross = max(line.cross, c)
                if (traits[index].alignment ?? items) == .baseline && margins[index].crossCount == 0 {
                    line.baseline = max(line.baseline, baseline)
                    descent = max(descent, c - baseline)
                }
            }
            line.cross = max(line.cross, line.baseline + descent)
            return line
        }
        let naturalCross = lines.reduce(CGFloat.zero) { $0 + $1.cross } + crossGap * CGFloat(max(0, lines.count - 1))
        let crossSize = crossLimit ?? naturalCross
        if wrap == .nowrap, !lines.isEmpty {
            lines[0].cross = crossSize
        } else if contentAlignment == .stretch, !lines.isEmpty, crossSize > naturalCross {
            for i in lines.indices { lines[i].cross += (crossSize - naturalCross) / CGFloat(lines.count) }
        }
        return Plan(lines: lines, main: mainSize, cross: crossSize)
    }

    struct Cache {
        struct SizeKey: Hashable {
            let proposal: TWProposalKey
            let rtl: Bool
            let expandsHeight: Bool
        }
        var sizes: [SizeKey: CGSize] = [:]
        var sawVerticalFlexibilityProbe = false
    }
    func makeCache(subviews: Subviews) -> Cache { Cache() }
    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache.sizes.removeAll(keepingCapacity: true)
    }

    private func shouldExpandHeight(for proposal: ProposedViewSize, cache: Cache) -> Bool {
        if allocation?.expandsHeightToProposal == true { return true }
        guard !cache.sawVerticalFlexibilityProbe else { return false }
        return proposal.height.map { $0.isFinite && $0 > 0 } == true
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews allSubviews: Subviews, cache: inout Cache) -> CGSize {
        if let height = proposal.height, height == 0 || height == .infinity {
            cache.sawVerticalFlexibilityProbe = true
        }
        let expandsHeight = shouldExpandHeight(for: proposal, cache: cache)
        let key = Cache.SizeKey(
            proposal: TWProposalKey(proposal),
            rtl: allSubviews.layoutDirection == .rightToLeft,
            expandsHeight: expandsHeight
        )
        if let cached = cache.sizes[key] { return cached }
        let subviews = twDisplayedSubviews(allSubviews)
        let result = plan(proposal, subviews: subviews, expandsHeight: expandsHeight)
        let measured = size(result.main, result.cross)
        cache.sizes[key] = measured
        return measured
    }
    func placeSubviews(
        in bounds: CGRect, proposal proposed: ProposedViewSize, subviews allSubviews: Subviews, cache: inout Cache
    ) {
        let subviews = twDisplayedSubviews(allSubviews)
        // A measured native bound does not make an unspecified axis definite.
        // Explicit intrinsic sizing utilities supply their resolved proposal.
        let reference = ProposedViewSize(
            width: proposed.width.flatMap { $0.isFinite ? bounds.width : nil },
            height: proposed.height.flatMap { $0.isFinite ? bounds.height : nil })
        let expandsHeight = shouldExpandHeight(for: proposed, cache: cache)
        let result = plan(
            ProposedViewSize(bounds.size), subviews: subviews, reference: reference, expandsHeight: expandsHeight)
        let crossMode: TW.Justify
        switch contentAlignment {
        case .start, .stretch: crossMode = .start
        case .end: crossMode = .end
        case .center: crossMode = .center
        case .between: crossMode = .between
        case .around: crossMode = .around
        case .evenly: crossMode = .evenly
        }
        let crossUsed =
            result.lines.reduce(CGFloat.zero) { $0 + $1.cross } + crossGap * CGFloat(max(0, result.lines.count - 1))
        let crossFree = result.cross - crossUsed
        let crossDistribution = twFlexDistribution(
            crossMode, free: alignSafe ? max(0, crossFree) : crossFree, count: result.lines.count)
        var linePosition = wrap == .nowrap ? 0 : crossDistribution.start
        for line in result.lines {
            let free =
                result.main - line.items.reduce(CGFloat.zero) { $0 + $1.length } - mainGap
                * CGFloat(max(0, line.items.count - 1))
            let autoCount = line.items.reduce(0) { $0 + $1.autoMargins.mainCount }
            let autoShare = free > 0 && autoCount > 0 ? free / CGFloat(autoCount) : 0
            let distribution = twFlexDistribution(
                justify, free: autoShare > 0 ? 0 : (justifySafe ? max(0, free) : free), count: line.items.count)
            var position = distribution.start
            for item in line.items {
                let child = subviews[item.index]
                let itemTraits = TWSizingTraits(child)
                let alignmentSafe = itemTraits.alignmentSafe ?? itemsSafe
                let align: TW.Align =
                    alignmentSafe && line.cross < item.cross && (item.alignment == .center || item.alignment == .end)
                    ? .start : item.alignment
                let c: CGFloat
                let margins = item.autoMargins
                let stretch = align == .stretch && margins.crossCount == 0
                let hasExplicitCross =
                    horizontal
                    ? (itemTraits.hasHeight || itemTraits.heightFraction != nil)
                    : (itemTraits.hasWidth || itemTraits.widthFraction != nil)
                let stretchCross = stretch && !hasExplicitCross
                if margins.crossCount > 0 {
                    let remaining = line.cross - item.cross
                    c =
                        remaining > 0
                        ? (margins.crossBefore ? remaining / CGFloat(margins.crossCount) : 0)
                        : (wrap == .wrapReverse ? remaining : 0)
                } else {
                    switch align {
                    case .start, .stretch: c = 0
                    case .end: c = line.cross - item.cross
                    case .center: c = (line.cross - item.cross) / 2
                    case .baseline: c = line.baseline - item.baseline
                    }
                }
                if margins.before { position += autoShare }
                let stretchedCross: CGFloat?
                if stretchCross {
                    let minCross = (horizontal ? itemTraits.minHeight : itemTraits.minWidth) ?? 0
                    let maxCross = (horizontal ? itemTraits.maxHeight : itemTraits.maxWidth) ?? .infinity
                    let targetCross = min(max(minCross, maxCross), max(minCross, line.cross))
                    let stretchConfig = TWSizingConfiguration(
                        axes: [.horizontal, .vertical],
                        width: reference.width,
                        height: reference.height,
                        allowsProposalFractionReference: false,
                        preservesIntrinsicTextBlockSize: !horizontal
                    )
                    for context in child.twSizingContexts {
                        context.configure(stretchConfig)
                    }
                    stretchedCross = targetCross
                } else {
                    stretchedCross = stretch ? line.cross : nil
                }
                child.twFlexAllocation?.setExpandsHeightToProposal(!horizontal || stretchCross)
                let childCross =
                    stretch
                    ? cross(child.sizeThatFits(proposal(item.length, stretchedCross))) : item.cross
                let scale = max(1, displayScale)
                let m = reverse ? result.main - position - item.length : position
                let snappedStart = (m * scale).rounded() / scale
                let snappedEnd = ((m + item.length) * scale).rounded() / scale
                let snappedMain = max(0, snappedEnd - snappedStart)
                let placedMain = max(item.intrinsicMain, snappedMain)
                let n = wrap == .wrapReverse ? result.cross - linePosition - c - childCross : linePosition + c
                let x = horizontal ? snappedStart : n
                let y = horizontal ? n : snappedStart
                let placedCross = stretchedCross ?? (hasExplicitCross ? item.cross : item.constrainedCross)
                child.place(
                    at: CGPoint(x: bounds.minX + x, y: bounds.minY + y),
                    anchor: .topLeading, proposal: proposal(placedMain, placedCross))
                position += item.length + mainGap + distribution.gap + (margins.after ? autoShare : 0)
            }
            linePosition += line.cross + crossGap + crossDistribution.gap
        }
        for child in subviews {
            if let position = TWSizingTraits(child).absolutePosition {
                twPlaceAbsolute(
                    child, position: position, bounds: bounds, rtl: subviews.layoutDirection == .rightToLeft,
                    staticOffset: { used in
                        twFlexAbsoluteOffset(
                            parent: bounds.size, child: used, direction: direction, wrap: wrap,
                            justify: justify, alignment: TWSizingTraits(child).alignment ?? items,
                            justifySafe: justifySafe, alignmentSafe: TWSizingTraits(child).alignmentSafe ?? itemsSafe)
                    })
            }
        }
    }
}
