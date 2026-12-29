import SwiftUI

extension TW {
    public enum BackgroundBox: Sendable { case border, padding, content }
}

func twBackgroundRect(
    size: CGSize, box: TW.BackgroundBox, border: EdgeInsets, padding: EdgeInsets,
    direction: LayoutDirection
) -> CGRect {
    let values = [
        border.top, border.leading, border.bottom, border.trailing,
        padding.top, padding.leading, padding.bottom, padding.trailing,
    ]
    precondition(values.allSatisfy { $0.isFinite && $0 >= 0 }, "Background box insets must be finite and nonnegative")
    let b = box == .border ? EdgeInsets() : border
    let p = box == .content ? padding : EdgeInsets()
    let start = b.leading + p.leading
    let end = b.trailing + p.trailing
    let left = min(size.width, direction == .leftToRight ? start : end)
    let right = max(left, size.width - (direction == .leftToRight ? end : start))
    let top = min(size.height, b.top + p.top)
    let bottom = max(top, size.height - b.bottom - p.bottom)
    return CGRect(x: left, y: top, width: right - left, height: bottom - top)
}

extension View {
    /// Clips only background paint; nil insets read the canonical element boxes.
    public func bg(
        _ color: Color, clip: TW.BackgroundBox, border: EdgeInsets? = nil,
        padding: EdgeInsets? = nil, clipShape: some Shape = Rectangle()
    ) -> some View {
        twElementClippedBackground(
            color,
            geometry: twElementBackgroundConfiguration(
                clip: clip,
                border: border, padding: padding, shape: clipShape))
    }
}

func twBackgroundClipPath<S: Shape>(_ shape: S, in rect: CGRect, direction: LayoutDirection) -> Path {
    let path = shape.path(in: rect)
    if direction == .rightToLeft && shape.layoutDirectionBehavior == .mirrors {
        return path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: rect.minX + rect.maxX, ty: 0))
    }
    return path
}
