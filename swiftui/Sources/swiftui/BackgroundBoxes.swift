import SwiftUI

public extension TW {
    enum BackgroundBox: Sendable { case border, padding, content }
}

func twBackgroundRect(size: CGSize, box: TW.BackgroundBox, border: EdgeInsets, padding: EdgeInsets,
                      direction: LayoutDirection) -> CGRect {
    let values = [border.top, border.leading, border.bottom, border.trailing,
                  padding.top, padding.leading, padding.bottom, padding.trailing]
    precondition(values.allSatisfy { $0.isFinite && $0 >= 0 }, "Background box insets must be finite and nonnegative")
    let b = box == .border ? EdgeInsets() : border
    let p = box == .content ? padding : EdgeInsets()
    let start = b.leading + p.leading, end = b.trailing + p.trailing
    let left = min(size.width, direction == .leftToRight ? start : end)
    let right = max(left, size.width - (direction == .leftToRight ? end : start))
    let top = min(size.height, b.top + p.top)
    let bottom = max(top, size.height - b.bottom - p.bottom)
    return CGRect(x: left, y: top, width: right - left, height: bottom - top)
}

public extension View {
    /// Clips only the background paint. Insets describe the native layout's border and padding.
    func bg(_ color: Color, clip: TW.BackgroundBox, border: EdgeInsets = EdgeInsets(),
            padding: EdgeInsets = EdgeInsets()) -> some View {
        background { TWBoxBackgroundColor(color: color, clip: clip, border: border, padding: padding) }
    }
}

private struct TWBoxBackgroundColor: View {
    @Environment(\.layoutDirection) private var direction
    let color: Color
    let clip: TW.BackgroundBox
    let border: EdgeInsets
    let padding: EdgeInsets
    var body: some View {
        Canvas { context, size in
            let rect = twBackgroundRect(size: size, box: clip, border: border, padding: padding, direction: direction)
            context.fill(Path(rect), with: .color(color))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
