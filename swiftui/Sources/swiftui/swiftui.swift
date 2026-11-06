import SwiftUI

private struct TWTextColorKey: EnvironmentKey {
    static var defaultValue: Color? { nil }
}

extension EnvironmentValues {
    var twTextColor: Color? {
        get { self[TWTextColorKey.self] }
        set { self[TWTextColorKey.self] = newValue }
    }
}

public extension View {
    func p(_ value: Double) -> some View { TWPadding(content: self, edges: .all, value: TW.spacing(value)) }
    func px(_ value: Double) -> some View { TWPadding(content: self, edges: .horizontal, value: TW.spacing(value)) }
    func py(_ value: Double) -> some View { TWPadding(content: self, edges: .vertical, value: TW.spacing(value)) }
    func pbs(_ value: Double) -> some View { pt(value) }
    func pbe(_ value: Double) -> some View { pb(value) }
    func pt(_ value: Double) -> some View { TWPadding(content: self, edges: .top, value: TW.spacing(value)) }
    func pb(_ value: Double) -> some View { TWPadding(content: self, edges: .bottom, value: TW.spacing(value)) }
    func ps(_ value: Double) -> some View { TWPadding(content: self, edges: .leading, value: TW.spacing(value)) }
    func pe(_ value: Double) -> some View { TWPadding(content: self, edges: .trailing, value: TW.spacing(value)) }
    func w(_ value: Double) -> some View { TWPreferredSize(content: self, width: TW.spacing(value)) }
    func h(_ value: Double) -> some View { TWPreferredSize(content: self, height: TW.spacing(value)) }
    func size(_ value: Double) -> some View { TWPreferredSize(content: self, width: TW.spacing(value), height: TW.spacing(value)) }
    func wFull() -> some View { wFraction(1) }
    func hFull() -> some View { hFraction(1) }
    func minW(_ value: Double) -> some View {
        TWPreferredSize(content: self, minWidth: TW.spacing(value))
    }
    func maxW(_ value: Double) -> some View {
        TWPreferredSize(content: self, maxWidth: TW.spacing(value))
    }
    func minH(_ value: Double) -> some View {
        TWPreferredSize(content: self, minHeight: TW.spacing(value))
    }
    func maxH(_ value: Double) -> some View {
        TWPreferredSize(content: self, maxHeight: TW.spacing(value))
    }
    func bg(_ color: Color) -> some View { modifier(TWCornerBackgroundModifier(paint: .color(color), declarations: twOwnCornerDeclarations)) }
    func text(_ color: Color) -> some View {
        foregroundStyle(color).environment(\.twTextColor, color)
    }
    func text(_ size: TW.TextSize) -> some View { modifier(TWTextSizeModifier(size)) }
    func font(_ weight: TW.Weight) -> some View { fontWeight(weight.native) }
    func rounded(_ radius: TW.Radius = .sm) -> some View {
        twRounded(.all, radius)
    }
    func rounded(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return rounded(TW.Radius(points))
    }
    func border(_ color: Color, width: CGFloat = 1, radius: TW.Radius,
                style: TW.LineStyle = .solid) -> some View {
        precondition(width.isFinite && width >= 0, "Border width must be finite and nonnegative")
        return outline(color, width: width, offset: -width, radius: radius, style: style)
    }
    func opacityPercent(_ value: Double) -> some View {
        precondition(value.isFinite, "Opacity must be finite")
        return TWOpacityDeclaration(content: self, value: min(100, max(0, value)) / 100)
    }
    func border(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        precondition(width.isFinite && width >= 0, "Border width must be finite and nonnegative")
        return modifier(TWCornerBorderModifier(paint: .color(color), width: width, style: style, declarations: twOwnCornerDeclarations))
    }
    func overflowHidden() -> some View { modifier(TWCornerOverflowModifier(declarations: twOwnCornerDeclarations)) }
    func rotate(_ degrees: Double, origin: UnitPoint = .center) -> some View {
        modifier(TWDirectionalTransform(effect: TWPhysicalAffine(degrees: TW.finite(degrees).truncatingRemainder(dividingBy: 360), origin: origin)))
    }
    func scale(_ percent: Double, origin: UnitPoint = .center) -> some View {
        modifier(TWDirectionalTransform(effect: TWPhysicalAffine(x: TW.finite(percent) / 100, y: TW.finite(percent) / 100, origin: origin)))
    }
    func scaleX(_ percent: Double, origin: UnitPoint = .center) -> some View {
        modifier(TWDirectionalTransform(effect: TWPhysicalAffine(x: TW.finite(percent) / 100, origin: origin)))
    }
    func scaleY(_ percent: Double, origin: UnitPoint = .center) -> some View {
        modifier(TWDirectionalTransform(effect: TWPhysicalAffine(y: TW.finite(percent) / 100, origin: origin)))
    }
    func translateX(_ value: Double) -> some View { modifier(TWPhysicalOffset(x: TW.signedSpacing(value))) }
    func translateY(_ value: Double) -> some View { offset(y: TW.signedSpacing(value)) }
    func aspect(_ ratio: CGFloat) -> some View {
        precondition(ratio.isFinite && ratio > 0, "Aspect ratio must be finite and positive")
        return aspectRatio(ratio, contentMode: .fit)
    }
    /// Removes framework control decoration. Does not remove accessibility or interaction.
    /// For lists, apply this to the List and to each row and Section to reset
    /// their supported native traits.
    func preflight() -> some View {
        modifier(TWPreflightModifier())
    }
    /// Vary modifier values using the supplied condition. The transform always
    /// runs and returns one concrete view type, preserving native state and focus.
    func variant<Content: View>(_ condition: Bool, transform: (Self, Bool) -> Content) -> Content {
        transform(self, condition)
    }
}

/// Explicit zero-gap containers avoid platform-dependent default stack spacing.
