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
            padding: EdgeInsets = EdgeInsets(), clipShape: some Shape = Rectangle()) -> some View {
        background { TWBoxBackgroundColor(color: color, clip: clip, border: border, padding: padding, clipShape: clipShape) }
    }
}

private struct TWBoxBackgroundColor<S: Shape>: View {
    @Environment(\.layoutDirection) private var direction
    let color: Color
    let clip: TW.BackgroundBox
    let border: EdgeInsets
    let padding: EdgeInsets
    let clipShape: S
    var body: some View {
        Canvas { context, size in
            let rect = twBackgroundRect(size: size, box: clip, border: border, padding: padding, direction: direction)
            context.fill(twBackgroundClipPath(clipShape, in: rect, direction: direction), with: .color(color))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

func twBackgroundClipPath<S: Shape>(_ shape: S, in rect: CGRect, direction: LayoutDirection) -> Path {
    let path = shape.path(in: rect)
    if direction == .rightToLeft && shape.layoutDirectionBehavior == .mirrors {
        return path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: rect.minX + rect.maxX, ty: 0))
    }
    return path
}

struct TWBackgroundTiles<Paint: View, Clip: Shape>: View {
    @Environment(\.layoutDirection) private var direction
    let origin: TW.BackgroundBox
    let clip: TW.BackgroundBox
    let border: EdgeInsets
    let padding: EdgeInsets
    let clipShape: Clip
    @ViewBuilder var paint: () -> Paint

    var body: some View {
        GeometryReader { geometry in
            let positioning = twBackgroundRect(size: geometry.size, box: origin, border: border, padding: padding, direction: direction)
            let painting = twBackgroundRect(size: geometry.size, box: clip, border: border, padding: padding, direction: direction)
            Canvas { context, _ in
                guard positioning.width > 0, positioning.height > 0,
                      let symbol = context.resolveSymbol(id: 0) else { return }
                context.clip(to: twBackgroundClipPath(clipShape, in: painting, direction: direction))
                let xs = twBackgroundTilePositions(length: positioning.width, tile: positioning.width, position: 0,
                    repetition: .repeat, painting: (painting.minX - positioning.minX)...(painting.maxX - positioning.minX))
                let ys = twBackgroundTilePositions(length: positioning.height, tile: positioning.height, position: 0,
                    repetition: .repeat, painting: (painting.minY - positioning.minY)...(painting.maxY - positioning.minY))
                for y in ys { for x in xs {
                    context.draw(symbol, at: CGPoint(x: positioning.minX + x, y: positioning.minY + y), anchor: .topLeading)
                } }
            } symbols: {
                paint().frame(width: positioning.width, height: positioning.height).tag(0)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
