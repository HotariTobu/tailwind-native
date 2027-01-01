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

extension View {
    public func p(_ value: Double) -> some View { TWPadding(content: self, edges: .all, value: TW.spacing(value)) }
    public func px(_ value: Double) -> some View {
        TWPadding(content: self, edges: .horizontal, value: TW.spacing(value))
    }
    public func py(_ value: Double) -> some View {
        TWPadding(content: self, edges: .vertical, value: TW.spacing(value))
    }
    public func pbs(_ value: Double) -> some View { pt(value) }
    public func pbe(_ value: Double) -> some View { pb(value) }
    public func pt(_ value: Double) -> some View { TWPadding(content: self, edges: .top, value: TW.spacing(value)) }
    public func pb(_ value: Double) -> some View { TWPadding(content: self, edges: .bottom, value: TW.spacing(value)) }
    public func ps(_ value: Double) -> some View { TWPadding(content: self, edges: .leading, value: TW.spacing(value)) }
    public func pe(_ value: Double) -> some View {
        TWPadding(content: self, edges: .trailing, value: TW.spacing(value))
    }
    public func w(_ value: Double) -> some View { TWPreferredSize(content: self, width: TW.spacing(value)) }
    public func h(_ value: Double) -> some View { TWPreferredSize(content: self, height: TW.spacing(value)) }
    public func size(_ value: Double) -> some View {
        TWPreferredSize(content: self, width: TW.spacing(value), height: TW.spacing(value))
    }
    public func wFull() -> some View { wFraction(1) }
    public func hFull() -> some View { hFraction(1) }
    public func minW(_ value: Double) -> some View {
        TWPreferredSize(content: self, minWidth: TW.spacing(value))
    }
    public func maxW(_ value: Double) -> some View {
        TWPreferredSize(content: self, maxWidth: TW.spacing(value))
    }
    public func minH(_ value: Double) -> some View {
        TWPreferredSize(content: self, minHeight: TW.spacing(value))
    }
    public func maxH(_ value: Double) -> some View {
        TWPreferredSize(content: self, maxHeight: TW.spacing(value))
    }
    public func bg(_ color: Color) -> some View { twElementBackground(.color(color)) }
    public func text(_ color: Color) -> some View {
        TWTextColorDeclaration(content: self, paint: .color(color))
    }
    public func text(_ size: TW.TextSize) -> some View { modifier(TWTextSizeModifier(size)) }
    public func font(_ weight: TW.Weight) -> some View { fontWeight(weight.native) }
    public func rounded(_ radius: TW.Radius = .sm) -> some View {
        twRounded(.all, radius)
    }
    public func rounded(_ points: Double) -> some View {
        precondition(points.isFinite && points >= 0, "Corner radius must be finite and nonnegative")
        return rounded(TW.Radius(points))
    }
    public func border(
        _ color: Color, width: CGFloat = 1, radius: TW.Radius,
        style: TW.LineStyle = .solid
    ) -> some View {
        precondition(width.isFinite && width >= 0, "Border width must be finite and nonnegative")
        return twElementBorder(
            [.top, .right, .bottom, .left], paint: .color(color), width: width, style: style, radius: radius)
    }
    public func opacityPercent(_ value: Double) -> some View {
        precondition(value.isFinite, "Opacity must be finite")
        return TWOpacityDeclaration(content: self, value: min(100, max(0, value)) / 100)
    }
    public func border(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        precondition(width.isFinite && width >= 0, "Border width must be finite and nonnegative")
        return twElementBorder([.top, .right, .bottom, .left], paint: .color(color), width: width, style: style)
    }
    public func overflowHidden() -> some View { twElementDecoration(.overflowHidden(true)) }
    public func rotate(_ degrees: Double, origin: UnitPoint = .center) -> some View {
        modifier(
            TWDirectionalTransform(
                effect: TWPhysicalAffine(
                    degrees: TW.finite(degrees).truncatingRemainder(dividingBy: 360), origin: origin)))
    }
    public func scale(_ percent: Double, origin: UnitPoint = .center) -> some View {
        modifier(
            TWDirectionalTransform(
                effect: TWPhysicalAffine(x: TW.finite(percent) / 100, y: TW.finite(percent) / 100, origin: origin)))
    }
    public func scaleX(_ percent: Double, origin: UnitPoint = .center) -> some View {
        modifier(TWDirectionalTransform(effect: TWPhysicalAffine(x: TW.finite(percent) / 100, origin: origin)))
    }
    public func scaleY(_ percent: Double, origin: UnitPoint = .center) -> some View {
        modifier(TWDirectionalTransform(effect: TWPhysicalAffine(y: TW.finite(percent) / 100, origin: origin)))
    }
    public func translateX(_ value: Double) -> some View { modifier(TWPhysicalOffset(x: TW.signedSpacing(value))) }
    public func translateY(_ value: Double) -> some View { offset(y: TW.signedSpacing(value)) }
    public func aspect(_ ratio: CGFloat) -> some View {
        precondition(ratio.isFinite && ratio > 0, "Aspect ratio must be finite and positive")
        return TWElementDeclaration(content: self, own: [.aspectRatio(ratio)])
    }
    /// Removes framework control decoration. Does not remove accessibility or interaction.
    /// For lists, apply this to the List and to each row and Section to reset
    /// their supported native traits.
    public func preflight() -> some View {
        modifier(TWPreflightModifier())
    }
    /// Vary modifier values using the supplied condition. The transform always
    /// runs and returns one concrete view type, preserving native state and focus.
    public func variant<Content: View>(_ condition: Bool, @ViewBuilder transform: (Self, Bool) -> Content) -> some View
    {
        transform(self, condition)
    }
}

/// Explicit zero-gap containers avoid platform-dependent default stack spacing.
