import SwiftUI

enum TWElementBorderSide: Int, CaseIterable { case top, right, bottom, left }

struct TWElementBorderDeclaration {
    let sides: Set<TWElementBorderSide>
    let color: Color
    let width: CGFloat
    let style: TW.LineStyle
    let radiusOverride: TW.Radius?
}

struct TWElementBorderEdge {
    var color = Color.clear
    var width: CGFloat = 0
    var style = TW.LineStyle.none
    var effectiveWidth: CGFloat { style == .none ? 0 : width }
}

struct TWElementOutline {
    let color: Color
    let width: CGFloat
    let offset: CGFloat
    let radius: TW.Radius
    let style: TW.LineStyle
}

struct TWElementRing {
    let color: Color
    let width: CGFloat
    let radiusOverride: TW.Radius?
}

/// Typed element declarations are reduced once for both geometry and paint.
/// Native caller modifiers never enter this ledger.
enum TWElementDecorationOperation {
    case background(Color)
    case backgroundPaint(Color, TWElementBackgroundGeometry)
    case backgroundImage(TWElementBackgroundPaint)
    case border(TWElementBorderDeclaration)
    case outline(TWElementOutline)
    case ring(TWElementRing, inset: Bool)
    case corner(TWCornerDeclaration)
    case overflowHidden(Bool)
    case outerShadow(TWElementBoxShadowParameters)
    case insetShadow(TWElementBoxShadowParameters)
}

struct TWElementDecorationState {
    var background: Color?
    var backgroundGeometry = TWElementBackgroundGeometry()
    var backgroundImage: TWElementBackgroundPaint?
    var borders = Array(repeating: TWElementBorderEdge(), count: 4)
    var corners = Array(repeating: TW.Radius.none, count: 4)
    var overflowHidden = false
    var outerShadow: TWElementBoxShadowParameters?
    var insetShadow: TWElementBoxShadowParameters?
    var outline: TWElementOutline?
    var outerRing: TWElementRing?
    var insetRing: TWElementRing?

    var effectiveBorderWidths: TWBoxInsets {
        TWBoxInsets(top: borders[0].effectiveWidth, right: borders[1].effectiveWidth,
            bottom: borders[2].effectiveWidth, left: borders[3].effectiveWidth)
    }
    mutating func apply(_ operation: TWElementDecorationOperation) {
        switch operation {
        case let .background(value): background = value
        case let .backgroundPaint(color, geometry): background = color; backgroundGeometry = geometry
        case let .backgroundImage(value): backgroundImage = value; backgroundGeometry = value.geometry
        case let .border(value):
            for side in value.sides {
                borders[side.rawValue] = TWElementBorderEdge(color: value.color, width: value.width, style: value.style)
            }
            if let radius = value.radiusOverride { corners = Array(repeating: radius, count: 4) }
        case let .outline(value): outline = value
        case let .ring(value, inset):
            if inset { insetRing = value } else { outerRing = value }
        case let .corner(value):
            for index in value.indices(value.direction ?? .leftToRight) { corners[index] = value.radius }
        case let .overflowHidden(value): overflowHidden = value
        case let .outerShadow(value): outerShadow = value
        case let .insetShadow(value): insetShadow = value
        }
    }
}

private enum TWElementAuthoredDecoration {
    case resolved(TWElementDecorationOperation)
    case background(TWCornerPaint)
    case clippedBackground(Color, TWElementBackgroundGeometry)
    case richBackground(TWElementBackgroundPaint)
    case border(Set<TW.Edge>, TWCornerPaint, CGFloat, TW.LineStyle, TW.Radius?)
    case outline(TWCornerPaint, CGFloat, CGFloat, TW.Radius, TW.LineStyle)
    case ring(TWCornerPaint, CGFloat, Bool, TW.Radius?)
    case corner(TWCornerDeclaration)

    func resolve(theme: TW.Theme, direction: LayoutDirection, environment: EnvironmentValues) -> TWElementDecorationOperation {
        switch self {
        case let .resolved(operation):
            switch operation {
            case let .background(color): return .background(Color(color.resolve(in: environment)))
            case let .outerShadow(value): return .outerShadow(TWElementBoxShadowParameters(layers: value.layers,
                color: Color(value.color.resolve(in: environment)), radiusOverride: value.radiusOverride))
            case let .insetShadow(value): return .insetShadow(TWElementBoxShadowParameters(layers: value.layers,
                color: Color(value.color.resolve(in: environment)), radiusOverride: value.radiusOverride))
            default: return operation
            }
        case let .background(paint): return .background(Color(paint.resolve(theme).resolve(in: environment)))
        case let .clippedBackground(color, original):
            var geometry = original; geometry.direction = direction
            return .backgroundPaint(Color(color.resolve(in: environment)), geometry)
        case let .richBackground(paint): return .backgroundImage(paint.resolved(in: environment, direction: direction))
        case let .outline(paint, width, offset, radius, style):
            return .outline(TWElementOutline(color: Color(paint.resolve(theme).resolve(in: environment)),
                width: width, offset: offset, radius: radius, style: style))
        case let .ring(paint, width, inset, radius):
            return .ring(TWElementRing(color: Color(paint.resolve(theme).resolve(in: environment)),
                width: width, radiusOverride: radius), inset: inset)
        case let .corner(original):
            var declaration = original
            declaration.direction = direction
            return .corner(declaration)
        case let .border(edges, paint, width, style, radius):
            var sides: Set<TWElementBorderSide> = []
            for edge in edges {
                switch edge {
                case .top: sides.insert(.top)
                case .right: sides.insert(.right)
                case .bottom: sides.insert(.bottom)
                case .left: sides.insert(.left)
                case .start: sides.insert(direction == .leftToRight ? .left : .right)
                case .end: sides.insert(direction == .leftToRight ? .right : .left)
                }
            }
            return .border(TWElementBorderDeclaration(sides: sides, color: Color(paint.resolve(theme).resolve(in: environment)),
                width: width, style: style, radiusOverride: radius))
        }
    }
}

struct TWElementBackgroundScopePreference: PreferenceKey {
    static let defaultValue: [UUID: [TW.Radius]] = [:]
    static func reduce(value: inout [UUID: [TW.Radius]], nextValue: () -> [UUID: [TW.Radius]]) {
        value.merge(nextValue()) { _, next in next }
    }
}

private struct TWElementRelayedBackgroundShape: Shape {
    let corners: [TW.Radius]
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func path(in rect: CGRect) -> Path { twElementDecorationContour(rect, corners: corners) }
}

func twElementRecordsAcrossNativeGeometry(_ records: [TWResolvedElementRecord], sizeBoundary: Bool,
    padding: CGSize?, separatesPaint: Bool) -> [TWResolvedElementRecord] {
    // A native size wrapper owns its own background extent. Color writers
    // on that extent still reduce together. Rich paint uses its existing
    // canonical geometry, including its image and clip configuration.
    let hasRichBackground = records.contains {
        switch $0 {
        case .decoration(.backgroundPaint), .decoration(.backgroundImage): true
        default: false
        }
    }
    let lastBackground = separatesPaint && !hasRichBackground ? records.lastIndex {
        if case .backgroundConsumer = $0 { return true }
        return false
    } : nil
    return records.enumerated().compactMap { index, record in
        switch record {
        case var .sizingTransport(value):
            if sizeBoundary { value.crossesNativeSizeBoundary = true }
            else if let padding, !value.crossesNativeSizeBoundary {
                value.outerNativePadding.width += padding.width
                value.outerNativePadding.height += padding.height
            }
            return .sizingTransport(value)
        case .nativeFieldMaxContentWidth where sizeBoundary:
            return nil
        case let .backgroundConsumer(scope, _) where lastBackground != nil:
            return index == lastBackground ? .backgroundRelay(scope) : nil
        default:
            return record
        }
    }
}

/// Its original installed native environment resolves the declaration before
/// forwarding to the shared scope. A color background relayed back from a
/// native size boundary is painted at the original consumer's extent.
private struct TWElementDecorationDeclaration<Content: View>: View, TWElementDeclarationSource {
    @Environment(\.layoutDirection) private var direction
    @Environment(\.twTheme) private var theme
    @Environment(\.self) private var environment
    @State private var backgroundScope = UUID()
    var content: Content
    let operation: TWElementAuthoredDecoration
    var later: [TWResolvedElementRecord] = []
    init(content: Content, operation: TWElementAuthoredDecoration) {
        self.content = content; self.operation = operation
    }
    var twHasElementScope: Bool { true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self; copy.later += records; return copy
    }
    @ViewBuilder var body: some View {
        let resolved = operation.resolve(theme: theme, direction: direction, environment: environment)
        if case .background = operation, case let .background(color) = resolved {
            let scope = backgroundScope
            foreground([.backgroundConsumer(scope, color)] + later)
                .backgroundPreferenceValue(TWElementBackgroundScopePreference.self) { scopes in
                    if let corners = scopes[scope] {
                        TWElementRelayedBackgroundShape(corners: corners).fill(color).allowsHitTesting(false)
                    }
                }
                .transformPreference(TWElementBackgroundScopePreference.self) { $0.removeValue(forKey: scope) }
        } else {
            foreground([.decoration(resolved)] + later)
        }
    }
    @ViewBuilder private func foreground(_ records: [TWResolvedElementRecord]) -> some View {
        if (content as? any TWElementDeclarationSource)?.twHasElementScope == true {
            twElementAppending(content, records)
        } else {
            TWElementScope(content: content, records: records)
        }
    }
}

extension View {
    func twElementDecoration(_ operation: TWElementDecorationOperation) -> some View {
        TWElementDecorationDeclaration(content: self, operation: .resolved(operation))
    }
    func twElementBackground(_ paint: TWCornerPaint) -> some View {
        TWElementDecorationDeclaration(content: self, operation: .background(paint))
    }
    func twElementClippedBackground(_ color: Color, geometry: TWElementBackgroundGeometry) -> some View {
        TWElementDecorationDeclaration(content: self, operation: .clippedBackground(color, geometry))
    }
    func twElementRichBackground(_ paint: TWElementBackgroundPaint) -> some View {
        TWElementDecorationDeclaration(content: self, operation: .richBackground(paint))
    }
    func twElementCorner(_ target: TWCornerDeclaration.Target, _ radius: TW.Radius) -> some View {
        TWElementDecorationDeclaration(content: self, operation: .corner(TWCornerDeclaration(target: target, radius: radius)))
    }
    func twElementBorder(_ edges: Set<TW.Edge>, paint: TWCornerPaint, width: CGFloat,
        style: TW.LineStyle, radius: TW.Radius? = nil) -> some View {
        TWElementDecorationDeclaration(content: self, operation: .border(edges, paint, width, style, radius))
    }
    func twElementOutline(_ paint: TWCornerPaint, width: CGFloat, offset: CGFloat,
                          radius: TW.Radius, style: TW.LineStyle) -> some View {
        precondition(width.isFinite && width >= 0 && offset.isFinite, "Invalid outline width or offset")
        return TWElementDecorationDeclaration(content: self, operation: .outline(paint, width, offset, radius, style))
    }
    func twElementRing(_ paint: TWCornerPaint, width: CGFloat, inset: Bool, radius: TW.Radius?) -> some View {
        precondition(width.isFinite && width >= 0, "Ring width must be finite and nonnegative")
        return TWElementDecorationDeclaration(content: self, operation: .ring(paint, width, inset, radius))
    }
}

extension TWElementDecorationDeclaration: TWPaddingSource where Content: TWPaddingSource {
    var twHasPadding: Bool { content.twHasPadding }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self; copy.content = content.twAppendingPadding(values); return copy
    }
}
extension TWElementDecorationDeclaration: TWOpacityDeclarationSource where Content: TWOpacityDeclarationSource {
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self; copy.content = content.twNeutralizingOpacityDeclaration(); return copy
    }
}
extension TWElementDecorationDeclaration: TWVisibilityDeclarationSource where Content: TWVisibilityDeclarationSource {
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self; copy.content = content.twNeutralizingVisibilityDeclaration(); return copy
    }
}
extension TWElementDecorationDeclaration: TWTextColorDeclarationSource where Content: TWTextColorDeclarationSource {
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self; copy.content = content.twNeutralizingTextColorDeclaration(); return copy
    }
}
