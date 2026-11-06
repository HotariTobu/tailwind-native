import SwiftUI

struct TWCornerDeclaration: Equatable {
    enum Target: Sendable { case all, t, b, l, r, s, e, tl, tr, bl, br, ss, se, es, ee }
    let target: Target
    let radius: TW.Radius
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
func twResolvedCorners(_ declarations: [TWCornerDeclaration], direction: LayoutDirection) -> [TW.Radius] {
    var result = Array(repeating: TW.Radius.none, count: 4)
    for declaration in declarations { for index in declaration.indices(direction) { result[index] = declaration.radius } }
    return result
}

protocol TWCornerDeclarationSource: View {
    var twCornerDeclarations: [TWCornerDeclaration] { get }
    var twHasCornerOwner: Bool { get }
    var twHasReplacedCornerOwner: Bool { get }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self
}
protocol TWCornerConsumerModifier: ViewModifier {
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self
}
private protocol TWCornerRecordModifier: TWCornerConsumerModifier {
    var declaration: TWCornerDeclaration { get }
    var ownsHitShape: Bool { get }
    var ownsReplacedClip: Bool { get }
}
protocol TWNativeReplacedCornerSource: View { var twReplacedCornerEligible: Bool { get } }
extension TWNativeReplacedCornerSource { var twReplacedCornerEligible: Bool { true } }
private protocol TWCornerAdditionalContentModifier {}
extension _OverlayModifier: TWCornerAdditionalContentModifier {}
extension _OverlayStyleModifier: TWCornerAdditionalContentModifier {}
extension _OverlayShapeModifier: TWCornerAdditionalContentModifier {}
extension _BackgroundModifier: TWCornerAdditionalContentModifier {}
extension _BackgroundStyleModifier: TWCornerAdditionalContentModifier {}
extension _BackgroundShapeModifier: TWCornerAdditionalContentModifier {}
extension Image: TWNativeReplacedCornerSource {}
#if os(macOS) || os(iOS) || os(visionOS)
extension TextField: TWNativeReplacedCornerSource {}
extension SecureField: TWNativeReplacedCornerSource {}
extension TextEditor: TWNativeReplacedCornerSource {}
#endif
extension ModifiedContent: TWNativeReplacedCornerSource where Content: TWNativeReplacedCornerSource, Modifier: ViewModifier {
    var twReplacedCornerEligible: Bool { content.twReplacedCornerEligible && !(modifier is any TWCornerAdditionalContentModifier) }
}

extension ModifiedContent: TWCornerDeclarationSource where Content: View, Modifier: ViewModifier {
    var twCornerDeclarations: [TWCornerDeclaration] {
        var result = (content as? any TWCornerDeclarationSource)?.twCornerDeclarations ?? []
        if let own = modifier as? any TWCornerRecordModifier { result.append(own.declaration) }
        return result
    }
    var twHasCornerOwner: Bool {
        (content as? any TWCornerDeclarationSource)?.twHasCornerOwner == true || (modifier as? any TWCornerRecordModifier)?.ownsHitShape == true
    }
    var twHasReplacedCornerOwner: Bool {
        (content as? any TWCornerDeclarationSource)?.twHasReplacedCornerOwner == true || (modifier as? any TWCornerRecordModifier)?.ownsReplacedClip == true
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
    var twHasReplacedCornerOwner: Bool { (content as? any TWCornerDeclarationSource)?.twHasReplacedCornerOwner == true }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self {
        var copy = self
        if let source = content as? any TWCornerDeclarationSource,
           let resolved = source.twApplyingCornerDeclarations(declarations) as? Content { copy.content = resolved }
        return copy
    }
}
extension TWPreferredSize: TWNativeReplacedCornerSource where Content: TWNativeReplacedCornerSource {
    var twReplacedCornerEligible: Bool { content.twReplacedCornerEligible }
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
        uniform = declarations.allSatisfy { $0.target == .all }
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

private struct TWRoundedDeclarationModifier: TWCornerRecordModifier {
    @Environment(\.layoutDirection) private var direction
    let declaration: TWCornerDeclaration
    var declarations: [TWCornerDeclaration]
    let ownsHitShape: Bool
    let ownsReplacedClip: Bool
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self { var copy = self; copy.declarations = declarations; return copy }
    @ViewBuilder func body(content: Content) -> some View {
        let shape = TWCornerShape(declarations, direction: direction)
        if ownsReplacedClip { content.clipShape(shape).contentShape(.interaction, shape) }
        else if ownsHitShape { content.contentShape(.interaction, shape) }
        else { content }
    }
}
extension View {
    func twRounded(_ target: TWCornerDeclaration.Target, _ radius: TW.Radius) -> some View {
        let source = self as? any TWCornerDeclarationSource
        let declaration = TWCornerDeclaration(target: target, radius: radius)
        let declarations = (source?.twCornerDeclarations ?? []) + [declaration]
        let original = source?.twApplyingCornerDeclarations(declarations) as? Self ?? self
        return original.modifier(TWRoundedDeclarationModifier(declaration: declaration, declarations: declarations,
            ownsHitShape: source?.twHasCornerOwner != true,
            ownsReplacedClip: (self as? any TWNativeReplacedCornerSource)?.twReplacedCornerEligible == true && source?.twHasReplacedCornerOwner != true))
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
    var declarations: [TWCornerDeclaration]
    init(paint: TWCornerPaint, declarations: [TWCornerDeclaration]) { self.paint = paint; self.declarations = declarations }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self { var copy = self; copy.declarations = declarations; return copy }
    func body(content: Content) -> some View { content.background { TWCornerShape(declarations, direction: direction).fill(paint.resolve(theme)).allowsHitTesting(false) } }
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
