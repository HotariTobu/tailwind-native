import SwiftUI

extension TW.Radius {
    func resolved(in size: CGSize) -> CGFloat {
        min(CGFloat(rawValue), max(0, min(size.width, size.height) / 2))
    }
}

/// A full radius is half the shorter edge, including views larger than 19,998 points.
struct TWUniformRoundedShape: InsettableShape {
    private var points: CGFloat
    private var fraction: CGFloat
    var insetAmount: CGFloat = 0

    init(radius: TW.Radius, insetAmount: CGFloat = 0) {
        points = radius == .full ? 0 : CGFloat(radius.rawValue)
        fraction = radius == .full ? 0.5 : 0
        self.insetAmount = insetAmount
    }

    var twCornerComponents: (points: CGFloat, fraction: CGFloat) { (points, fraction) }

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get { AnimatablePair(AnimatablePair(points, fraction), insetAmount) }
        set {
            points = newValue.first.first
            fraction = newValue.first.second
            insetAmount = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let value = max(0, points + min(rect.width, rect.height) * fraction)
        return RoundedRectangle(cornerRadius: value, style: .circular).inset(by: insetAmount).path(in: rect)
    }
    func inset(by amount: CGFloat) -> some InsettableShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

extension Shape {
    public func fill<S: ShapeStyle>(_ style: S, evenOdd: Bool) -> some View {
        fill(style, style: FillStyle(eoFill: evenOdd))
    }

    /// Stroke widths use drawing points, independent of the spacing scale.
    public func stroke<S: ShapeStyle>(_ style: S, width: CGFloat) -> some View {
        precondition(width.isFinite && width >= 0, "Stroke width must be finite and nonnegative")
        return stroke(style, style: StrokeStyle(lineWidth: width, miterLimit: 4))
            .opacity(width == 0 ? 0 : 1)
    }
}
