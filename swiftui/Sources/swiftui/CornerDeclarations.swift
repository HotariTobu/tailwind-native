import SwiftUI

struct TWCornerDeclaration: Equatable {
    enum Target: Sendable { case all, t, b, l, r, s, e, tl, tr, bl, br, ss, se, es, ee }
    let target: Target
    let radius: TW.Radius
    let id = UUID()
    var direction: LayoutDirection? = nil
    var reportingScopes: Set<UUID> = []
    func indices(_ direction: LayoutDirection) -> [Int] {
        let start = direction == .leftToRight ? [0, 3] : [1, 2]
        let end = direction == .leftToRight ? [1, 2] : [0, 3]
        switch target {
        case .all: return [0,1,2,3]
        case .t: return [0,1]
        case .b: return [3,2]
        case .l: return [0,3]
        case .r: return [1,2]
        case .s: return start
        case .e: return end
        case .tl: return [0]
        case .tr: return [1]
        case .bl: return [3]
        case .br: return [2]
        case .ss: return [start[0]]
        case .se: return [end[0]]
        case .es: return [start[1]]
        case .ee: return [end[1]]
        }
    }
}
struct TWCornerDirectionPreference: PreferenceKey {
    static var defaultValue: [UUID: [UUID: LayoutDirection]] { [:] }
    static func reduce(value: inout [UUID: [UUID: LayoutDirection]], nextValue: () -> [UUID: [UUID: LayoutDirection]]) {
        for (scope, records) in nextValue() { value[scope, default: [:]].merge(records) { _, next in next } }
    }
}
func twReportedCornerDeclarations(_ declarations: [TWCornerDeclaration], scope: UUID,
    values: [UUID: [UUID: LayoutDirection]]) -> [TWCornerDeclaration] {
    declarations.map { original in
        var copy = original
        if let direction = values[scope]?[original.id] { copy.direction = direction }
        return copy
    }
}
func twMergingCornerDeclarations(_ earlier: [TWCornerDeclaration], _ later: [TWCornerDeclaration]) -> [TWCornerDeclaration] {
    let ids = Set(later.map(\.id))
    return earlier.filter { !ids.contains($0.id) } + later
}
func twResolvedCorners(_ declarations: [TWCornerDeclaration], direction: LayoutDirection) -> [TW.Radius] {
    var result = Array(repeating: TW.Radius.none, count: 4)
    for declaration in declarations { for index in declaration.indices(declaration.direction ?? direction) { result[index] = declaration.radius } }
    return result
}

protocol TWCornerDeclarationSource: View {
    var twCornerDeclarations: [TWCornerDeclaration] { get }
    var twHasCornerOwner: Bool { get }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self
}
protocol TWCornerConsumerModifier: ViewModifier {
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self
}
private protocol TWCornerRecordModifier: TWCornerConsumerModifier {
    var declaration: TWCornerDeclaration { get }
    var ownsHitShape: Bool { get }
}
extension ModifiedContent: TWCornerDeclarationSource where Content: View, Modifier: ViewModifier {
    var twCornerDeclarations: [TWCornerDeclaration] {
        var result = (content as? any TWCornerDeclarationSource)?.twCornerDeclarations ?? []
        if let environment = modifier as? _EnvironmentKeyWritingModifier<LayoutDirection>, environment.keyPath == \.layoutDirection {
            for index in result.indices where result[index].direction == nil { result[index].direction = environment.value }
        }
        if let own = modifier as? any TWCornerRecordModifier { result = twMergingCornerDeclarations(result, [own.declaration]) }
        return result
    }
    var twHasCornerOwner: Bool {
        (content as? any TWCornerDeclarationSource)?.twHasCornerOwner == true || (modifier as? any TWCornerRecordModifier)?.ownsHitShape == true
    }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self {
        var copy = self
        if let source = content as? any TWCornerDeclarationSource,
           let resolved = source.twApplyingCornerDeclarations(declarations) as? Content { copy.content = resolved }
        if let consumer = modifier as? any TWCornerConsumerModifier,
           let resolved = consumer.twApplyingCornerDeclarations(declarations) as? Modifier { copy.modifier = resolved }
        return copy
    }
}
extension TWPreferredSize: TWCornerDeclarationSource {
    var twCornerDeclarations: [TWCornerDeclaration] { (content as? any TWCornerDeclarationSource)?.twCornerDeclarations ?? [] }
    var twHasCornerOwner: Bool { (content as? any TWCornerDeclarationSource)?.twHasCornerOwner == true }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self {
        var copy = self
        if let source = content as? any TWCornerDeclarationSource,
           let resolved = source.twApplyingCornerDeclarations(declarations) as? Content { copy.content = resolved }
        return copy
    }
}

struct TWCornerShape: InsettableShape {
    typealias Pair = TWRoundedShape.AnimatableData
    typealias Four = AnimatablePair<AnimatablePair<Pair, Pair>, AnimatablePair<Pair, Pair>>
    var corners: [TWRoundedShape]
    let uniform: Bool
    var insetAmount: CGFloat = 0
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    init(_ declarations: [TWCornerDeclaration], direction: LayoutDirection) {
        corners = twResolvedCorners(declarations, direction: direction).map { TWRoundedShape(radius: $0) }
        uniform = declarations.last.map { $0.target == .all } ?? true
    }
    var animatableData: Four {
        get { Four(AnimatablePair(corners[0].animatableData, corners[1].animatableData), AnimatablePair(corners[2].animatableData, corners[3].animatableData)) }
        set { corners[0].animatableData = newValue.first.first; corners[1].animatableData = newValue.first.second
            corners[2].animatableData = newValue.second.first; corners[3].animatableData = newValue.second.second }
    }
    func path(in rect: CGRect) -> Path {
        if uniform { return corners[0].inset(by: insetAmount).path(in: rect) }
        let components = corners.map(\.twCornerComponents)
        let full = components.map { $0.fraction * 2 }.max() ?? 0
        let radii = components.map { component in
            TW.Radius(Double(max(0, component.points * (1 - full) + max(rect.width, rect.height) * component.fraction * 2)))
        }
        return TW.roundedShape(topLeft: radii[0], topRight: radii[1], bottomRight: radii[2], bottomLeft: radii[3])
            .inset(by: insetAmount).path(in: rect)
    }
    func inset(by amount: CGFloat) -> Self { var copy = self; copy.insetAmount += amount; return copy }
}

struct TWRoundedDeclarationModifier: TWCornerRecordModifier {
    @Environment(\.layoutDirection) private var direction
    let declaration: TWCornerDeclaration
    var declarations: [TWCornerDeclaration]
    let ownsHitShape: Bool
    init(declaration: TWCornerDeclaration, declarations: [TWCornerDeclaration], ownsHitShape: Bool) {
        self.declaration = declaration; self.declarations = declarations
        self.ownsHitShape = ownsHitShape
    }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self { var copy = self; copy.declarations = declarations; return copy }
    @ViewBuilder func body(content: Content) -> some View {
        let shape = TWCornerShape(declarations, direction: direction)
        if ownsHitShape { content.contentShape(.interaction, shape) }
        else { content }
    }
}
extension View {
    func twRounded(_ target: TWCornerDeclaration.Target, _ radius: TW.Radius) -> some View {
        let source = self as? any TWCornerDeclarationSource
        let declaration = TWCornerDeclaration(target: target, radius: radius)
        let declarations = (source?.twCornerDeclarations ?? []) + [declaration]
        let original = source?.twApplyingCornerDeclarations(declarations) as? Self ?? self
        return TWCornerProjection(content: original, declaration: declaration, declarations: declarations,
            ownsHitShape: source?.twHasCornerOwner != true && !(self is any TWNativeCornerProjectionSource))
    }
    var twOwnCornerDeclarations: [TWCornerDeclaration] { (self as? any TWCornerDeclarationSource)?.twCornerDeclarations ?? [] }
}

enum TWCornerPaint { case color(Color), token(TW.ThemeColor)
    func resolve(_ theme: TW.Theme) -> Color { switch self { case let .color(color): color; case let .token(token): theme.color(token) } }
}
struct TWCornerBackgroundModifier: TWCornerConsumerModifier {
    @Environment(\.layoutDirection) private var direction
    @Environment(\.twTheme) private var theme
    let paint: TWCornerPaint
    let scope = UUID()
    var declarations: [TWCornerDeclaration]
    init(paint: TWCornerPaint, declarations: [TWCornerDeclaration]) { self.paint = paint; self.declarations = declarations }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self { var copy = self; copy.declarations = declarations; return copy }
    func body(content: Content) -> some View {
        content.backgroundPreferenceValue(TWCornerDirectionPreference.self) { values in
            TWCornerShape(twReportedCornerDeclarations(declarations, scope: scope, values: values), direction: direction)
                .fill(paint.resolve(theme)).allowsHitTesting(false)
        }.transformPreference(TWCornerDirectionPreference.self) { $0.removeValue(forKey: scope) }
    }
}
extension View {
    func twCornerBackground(_ paint: TWCornerPaint) -> some View {
        let modifier = TWCornerBackgroundModifier(paint: paint, declarations: twOwnCornerDeclarations)
        let records = twOwnCornerDeclarations.map { original in
            var copy = original; copy.reportingScopes.insert(modifier.scope); return copy
        }
        let source = (self as? any TWCornerDeclarationSource)?.twApplyingCornerDeclarations(records) as? Self ?? self
        return source.modifier(modifier)
    }
}
struct TWCornerOverflowModifier: TWCornerConsumerModifier {
    @Environment(\.layoutDirection) private var direction
    var declarations: [TWCornerDeclaration]
    init(declarations: [TWCornerDeclaration]) { self.declarations = declarations }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self { var copy = self; copy.declarations = declarations; return copy }
    func body(content: Content) -> some View { content.clipShape(TWCornerShape(declarations, direction: direction)) }
}
struct TWCornerBorderModifier: TWCornerConsumerModifier {
    @Environment(\.layoutDirection) private var direction
    @Environment(\.twTheme) private var theme
    let paint: TWCornerPaint
    let width: CGFloat
    let style: TW.LineStyle
    var declarations: [TWCornerDeclaration]
    init(paint: TWCornerPaint, width: CGFloat, style: TW.LineStyle, declarations: [TWCornerDeclaration]) {
        self.paint = paint; self.width = width; self.style = style; self.declarations = declarations
    }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self { var copy = self; copy.declarations = declarations; return copy }
    func body(content: Content) -> some View {
        content.overlay { TWCornerBorderShape(corners: TWCornerShape(declarations, direction: direction), width: width, style: style)
            .fill(paint.resolve(theme)).allowsHitTesting(false) }
    }
}
private struct TWCornerBorderShape: Shape {
    var corners: TWCornerShape
    var width: CGFloat
    let style: TW.LineStyle
    var animatableData: AnimatablePair<TWCornerShape.Four, CGFloat> {
        get { AnimatablePair(corners.animatableData, width) }
        set { corners.animatableData = newValue.first; width = newValue.second }
    }
    func path(in rect: CGRect) -> Path {
        guard width > 0 else { return Path() }
        func contour(_ inset: CGFloat) -> Path { corners.inset(by: inset).path(in: rect) }
        switch style {
        case .none: return Path()
        case .solid: return contour(0).subtracting(contour(width))
        case .double: return contour(0).subtracting(contour(width / 3)).union(contour(width * 2 / 3).subtracting(contour(width)))
        case .dashed, .dotted: return contour(width / 2).strokedPath(StrokeStyle(lineWidth: width,
            lineCap: style == .dotted ? .round : .butt, dash: style == .dashed ? [width * 3, width * 3] : [0, width * 2]))
        }
    }
}

public extension View {
    func roundedT(_ radius: TW.Radius = .sm) -> some View { twRounded(.t, radius) }
    func roundedT(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedT(TW.Radius(points))
    }
    func roundedB(_ radius: TW.Radius = .sm) -> some View { twRounded(.b, radius) }
    func roundedB(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedB(TW.Radius(points))
    }
    func roundedL(_ radius: TW.Radius = .sm) -> some View { twRounded(.l, radius) }
    func roundedL(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedL(TW.Radius(points))
    }
    func roundedR(_ radius: TW.Radius = .sm) -> some View { twRounded(.r, radius) }
    func roundedR(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedR(TW.Radius(points))
    }
    func roundedS(_ radius: TW.Radius = .sm) -> some View { twRounded(.s, radius) }
    func roundedS(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedS(TW.Radius(points))
    }
    func roundedE(_ radius: TW.Radius = .sm) -> some View { twRounded(.e, radius) }
    func roundedE(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedE(TW.Radius(points))
    }
    func roundedTL(_ radius: TW.Radius = .sm) -> some View { twRounded(.tl, radius) }
    func roundedTL(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedTL(TW.Radius(points))
    }
    func roundedTR(_ radius: TW.Radius = .sm) -> some View { twRounded(.tr, radius) }
    func roundedTR(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedTR(TW.Radius(points))
    }
    func roundedBL(_ radius: TW.Radius = .sm) -> some View { twRounded(.bl, radius) }
    func roundedBL(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedBL(TW.Radius(points))
    }
    func roundedBR(_ radius: TW.Radius = .sm) -> some View { twRounded(.br, radius) }
    func roundedBR(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedBR(TW.Radius(points))
    }
    func roundedSS(_ radius: TW.Radius = .sm) -> some View { twRounded(.ss, radius) }
    func roundedSS(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedSS(TW.Radius(points))
    }
    func roundedSE(_ radius: TW.Radius = .sm) -> some View { twRounded(.se, radius) }
    func roundedSE(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedSE(TW.Radius(points))
    }
    func roundedES(_ radius: TW.Radius = .sm) -> some View { twRounded(.es, radius) }
    func roundedES(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedES(TW.Radius(points))
    }
    func roundedEE(_ radius: TW.Radius = .sm) -> some View { twRounded(.ee, radius) }
    func roundedEE(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return roundedEE(TW.Radius(points))
    }
}
