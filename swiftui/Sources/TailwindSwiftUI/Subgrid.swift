import SwiftUI
import Synchronization

struct TWSubgridTracksConfiguration: Equatable, Sendable {
    var sizes: [CGFloat]? = nil
    var gap: CGFloat = 0
    var rtl = false
    var intrinsic = false
}

struct TWSubgridContribution: Sendable {
    var range: Range<Int>
    var minimum: CGFloat
    var maximum: CGFloat
    var minimumContribution: CGFloat? = nil
}

final class TWSubgridTracksContext: Sendable, Equatable {
    static func == (lhs: TWSubgridTracksContext, rhs: TWSubgridTracksContext) -> Bool { lhs === rhs }
    private let storage = Mutex(TWSubgridTracksConfiguration())
    private let query = Mutex<TWSubgridTracksConfiguration?>(nil)
    var isQuery: Bool { query.withLock { $0 != nil } }
    private let reported = Mutex<[TWSubgridContribution]>([])
    private let pendingIntrinsicReport = Mutex<Bool>(false)
    private let insets = Mutex<(start: CGFloat, end: CGFloat)>((0, 0))
    var contributions: [TWSubgridContribution] { reported.withLock { $0 } }
    var trackInsets: (start: CGFloat, end: CGFloat) { insets.withLock { $0 } }
    func setInsets(start: CGFloat, end: CGFloat) {
        insets.withLock { $0 = (max(0, start), max(0, end)) }
    }
    func consumePendingIntrinsicReport() -> Bool {
        pendingIntrinsicReport.withLock { pending in
            guard pending else { return false }
            pending = false
            return true
        }
    }
    func report(_ values: [TWSubgridContribution], gap: CGFloat, rtl: Bool = false) {
        let config = query.withLock { $0 } ?? storage.withLock { $0 }
        let count = config.sizes?.count ?? 0
        let edgeInsets = insets.withLock { $0 }
        let mapped = values.map { value -> TWSubgridContribution in
            var value = value
            let gapAdjustment =
                (gap - config.gap) / 2
                * CGFloat((value.range.lowerBound > 0 ? 1 : 0) + (value.range.upperBound < count ? 1 : 0))
            let edgeAdjustment =
                (value.range.lowerBound == 0 ? edgeInsets.start : 0)
                + (value.range.upperBound == count ? edgeInsets.end : 0)
            let adjustment = gapAdjustment + edgeAdjustment
            value.minimum += adjustment
            value.maximum += adjustment
            if let minimum = value.minimumContribution { value.minimumContribution = minimum + adjustment }
            if config.rtl != rtl {
                value.range = (count - value.range.upperBound)..<(count - value.range.lowerBound)
            }
            return value
        }
        reported.withLock { $0 = mapped }
    }
    var configuration: TWSubgridTracksConfiguration {
        query.withLock { $0 } ?? storage.withLock { $0 }
    }
    func clearQuery() {
        query.withLock { $0 = nil }
        pendingIntrinsicReport.withLock { $0 = false }
    }
    func configure(sizes: [CGFloat], gap: CGFloat, rtl: Bool, intrinsic: Bool = false, transient: Bool = false) {
        let value = TWSubgridTracksConfiguration(sizes: sizes, gap: gap, rtl: rtl, intrinsic: intrinsic)
        if intrinsic || transient {
            query.withLock { $0 = value }
            if intrinsic { pendingIntrinsicReport.withLock { $0 = true } }
            return
        }
        query.withLock { $0 = nil }
        pendingIntrinsicReport.withLock { $0 = false }
        storage.withLock { if $0 != value { $0 = value } }
    }
}

struct TWSubgridColumnsKey: LayoutValueKey {
    static var defaultValue: TWSubgridTracksContext? { nil }
}
struct TWSubgridRowsKey: LayoutValueKey {
    static var defaultValue: TWSubgridTracksContext? { nil }
}
private struct TWSubgridColumnsContainerKey: ContainerValueKey {
    static let defaultValue: TWSubgridTracksContext? = nil
}
private struct TWSubgridRowsContainerKey: ContainerValueKey {
    static let defaultValue: TWSubgridTracksContext? = nil
}
extension ContainerValues {
    var twSubgridColumns: TWSubgridTracksContext? {
        get { self[TWSubgridColumnsContainerKey.self] }
        set { self[TWSubgridColumnsContainerKey.self] = newValue }
    }
    var twSubgridRows: TWSubgridTracksContext? {
        get { self[TWSubgridRowsContainerKey.self] }
        set { self[TWSubgridRowsContainerKey.self] = newValue }
    }
}
private struct TWSubgridRowsEnvironmentKey: EnvironmentKey {
    static var defaultValue: TWSubgridTracksContext? { nil }
}
private struct TWSubgridColumnsEnvironmentKey: EnvironmentKey {
    static var defaultValue: TWSubgridTracksContext? { nil }
}
extension EnvironmentValues {
    var twSubgridRows: TWSubgridTracksContext? {
        get { self[TWSubgridRowsEnvironmentKey.self] }
        set { self[TWSubgridRowsEnvironmentKey.self] = newValue }
    }
    var twSubgridColumns: TWSubgridTracksContext? {
        get { self[TWSubgridColumnsEnvironmentKey.self] }
        set { self[TWSubgridColumnsEnvironmentKey.self] = newValue }
    }
}

private struct TWSubgridModifier: ViewModifier {
    @State private var context = TWSubgridTracksContext()
    let enabled: Bool
    var rows = false
    @ViewBuilder func body(content: Content) -> some View {
        if rows {
            content.environment(\.twSubgridRows, enabled ? context : nil)
                .layoutValue(key: TWSubgridRowsKey.self, value: enabled ? context : nil)
                .containerValue(\.twSubgridRows, enabled ? context : nil)
        } else {
            content.environment(\.twSubgridColumns, enabled ? context : nil)
                .layoutValue(key: TWSubgridColumnsKey.self, value: enabled ? context : nil)
                .containerValue(\.twSubgridColumns, enabled ? context : nil)
        }
    }
}

extension View {
    /// Shares the resolved rows and gutters of the parent grid area.
    public func subgridRows(_ enabled: Bool = true) -> some View {
        TWElementDeclaration(
            content: modifier(TWSubgridModifier(enabled: enabled, rows: true)),
            own: [.layoutTrait(.subgridRows(enabled))])
    }

    /// Shares the resolved columns and gutters of the parent grid area.
    public func subgridColumns(_ enabled: Bool = true) -> some View {
        TWElementDeclaration(
            content: modifier(TWSubgridModifier(enabled: enabled)),
            own: [.layoutTrait(.subgridColumns(enabled))])
    }
}

func twSubgridTrackRange(start: Int, span: Int, count: Int) -> (start: Int, span: Int) {
    precondition(count > 0 && span > 0)
    if start >= count { return (count - 1, 1) }
    let sum = start.addingReportingOverflow(span)
    let end = sum.overflow ? Int.max : sum.partialValue
    if end <= 0 { return (0, 1) }
    let first = max(0, start)
    return (first, min(count, end) - first)
}

func twSubgridTrackSizes(
    _ sizes: [CGFloat], parentGap: CGFloat, gap: CGFloat,
    startInset: CGFloat = 0, endInset: CGFloat = 0
) -> [CGFloat] {
    guard !sizes.isEmpty else { return sizes }
    let half = sizes.count > 1 ? (parentGap - gap) / 2 : 0
    return sizes.indices.map { index in
        let gapAdjust = half * CGFloat((index > 0 ? 1 : 0) + (index + 1 < sizes.count ? 1 : 0))
        let edgeAdjust = (index == 0 ? startInset : 0) + (index + 1 == sizes.count ? endInset : 0)
        return max(0, sizes[index] + gapAdjust - edgeAdjust)
    }
}
