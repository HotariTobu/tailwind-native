import SwiftUI

public extension TW {
    enum Edge: Hashable, Sendable { case top, bottom, left, right, start, end }
    enum LineStyle: Sendable { case solid, dashed, dotted, double, none }
}

public extension View {
    func borderEdges(_ edges: Set<TW.Edge>, _ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        precondition(width.isFinite && width >= 0, "Border width must be finite and nonnegative")
        return modifier(TWEdgeBorder(edges: edges, color: color, width: width, style: style))
    }
    func borderBS(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderT(color, width: width, style: style)
    }
    func borderBE(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderB(color, width: width, style: style)
    }
    func borderT(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.top], color, width: width, style: style)
    }
    func borderB(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.bottom], color, width: width, style: style)
    }
    func borderL(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.left], color, width: width, style: style)
    }
    func borderR(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.right], color, width: width, style: style)
    }
    func borderS(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.start], color, width: width, style: style)
    }
    func borderE(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.end], color, width: width, style: style)
    }
    func borderX(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.left, .right], color, width: width, style: style)
    }
    func borderY(_ color: Color, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.top, .bottom], color, width: width, style: style)
    }

    func outline(_ color: Color, width: CGFloat = 1, offset: CGFloat = 0,
                 radius: TW.Radius = .none, style: TW.LineStyle = .solid) -> some View {
        precondition(width.isFinite && width >= 0 && offset.isFinite, "Invalid outline width or offset")
        return overlay {
            TWOutlineShape(radius: radius, width: width, offset: offset, style: style)
                .fill(color).allowsHitTesting(false)
        }
    }

    func ring(_ color: Color, width: CGFloat = 1, inset: Bool = false,
              radius: TW.Radius = .none) -> some View {
        precondition(width.isFinite && width >= 0, "Ring width must be finite and nonnegative")
        return overlay {
            TWOutlineShape(radius: radius, width: width, offset: inset ? -width : 0, clampOffset: false)
                .fill(color).allowsHitTesting(false)
        }
    }
}

private struct TWOutlineShape: Shape {
    let radius: TW.Radius
    var width: CGFloat
    var offset: CGFloat
    var style: TW.LineStyle = .solid
    var clampOffset = true

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(width, offset) }
        set { width = newValue.first; offset = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        guard width > 0 else { return Path() }
        let corner = radius.resolved(in: rect.size)
        func contour(_ inset: CGFloat) -> Path {
            let x = (clampOffset ? max(offset, -rect.width / 2) : offset) + width - inset
            let y = (clampOffset ? max(offset, -rect.height / 2) : offset) + width - inset
            let expanded = rect.insetBy(dx: -x, dy: -y)
            guard expanded.width > 0, expanded.height > 0 else { return Path() }
            return RoundedRectangle(cornerSize: CGSize(width: corner == 0 ? 0 : max(0, corner + x),
                height: corner == 0 ? 0 : max(0, corner + y)), style: .circular).path(in: expanded)
        }
        switch style {
        case .none: return Path()
        case .solid: return contour(0).subtracting(contour(width))
        case .double:
            return contour(0).subtracting(contour(width / 3))
                .union(contour(width * 2 / 3).subtracting(contour(width)))
        case .dashed, .dotted:
            return contour(width / 2).strokedPath(StrokeStyle(lineWidth: width,
                lineCap: style == .dotted ? .round : .butt,
                dash: style == .dashed ? [width * 3, width * 3] : [0, width * 2]))
        }
    }
}

private struct TWEdgeBorder: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    let edges: Set<TW.Edge>
    let color: Color
    let width: CGFloat
    let style: TW.LineStyle
    func body(content: Content) -> some View {
        content.overlay {
            GeometryReader { proxy in
                let w = min(width, proxy.size.width), h = min(width, proxy.size.height)
                let left = edges.contains(.left) || edges.contains(direction == .leftToRight ? .start : .end)
                let right = edges.contains(.right) || edges.contains(direction == .leftToRight ? .end : .start)
                let bands = [
                    (edges.contains(.top), CGRect(x: 0, y: 0, width: proxy.size.width, height: h), true),
                    (edges.contains(.bottom), CGRect(x: 0, y: proxy.size.height - h, width: proxy.size.width, height: h), true),
                    (left, CGRect(x: 0, y: 0, width: w, height: proxy.size.height), false),
                    (right, CGRect(x: proxy.size.width - w, y: 0, width: w, height: proxy.size.height), false)
                ]
                bands.filter { $0.0 }.reduce(Path()) { path, band in
                    path.union(twBorderBand(band.1, horizontal: band.2, style: style))
                }.fill(color).environment(\.layoutDirection, .leftToRight)
                    .clipped()
            }.allowsHitTesting(false)
        }
    }
}

private func twBorderBand(_ band: CGRect, horizontal: Bool, style: TW.LineStyle) -> Path {
    let thickness = horizontal ? band.height : band.width
    guard thickness > 0, band.width > 0, band.height > 0, style != .none else { return Path() }
    switch style {
    case .none: return Path()
    case .solid: return Path(band)
    case .double:
        var path = Path()
        if horizontal {
            path.addRect(CGRect(x: band.minX, y: band.minY, width: band.width, height: thickness / 3))
            path.addRect(CGRect(x: band.minX, y: band.maxY - thickness / 3, width: band.width, height: thickness / 3))
        } else {
            path.addRect(CGRect(x: band.minX, y: band.minY, width: thickness / 3, height: band.height))
            path.addRect(CGRect(x: band.maxX - thickness / 3, y: band.minY, width: thickness / 3, height: band.height))
        }
        return path
    case .dashed, .dotted:
        let line = CGMutablePath()
        line.move(to: horizontal ? CGPoint(x: band.minX, y: band.midY) : CGPoint(x: band.midX, y: band.minY))
        line.addLine(to: horizontal ? CGPoint(x: band.maxX, y: band.midY) : CGPoint(x: band.midX, y: band.maxY))
        return Path(line.copy(dashingWithPhase: 0,
                              lengths: style == .dashed ? [3 * thickness, 3 * thickness] : [0, 2 * thickness])
            .copy(strokingWithWidth: thickness, lineCap: style == .dotted ? .round : .butt,
                  lineJoin: .miter, miterLimit: 10))
    }
}

func twDividerEdges(horizontal: Bool, index: Int, count: Int, reverse: Bool) -> Set<TW.Edge> {
    guard !TW.matchesChild(.last, index: index, count: count) else { return [] }
    return [horizontal ? (reverse ? .start : .end) : (reverse ? .top : .bottom)]
}

public extension View {
    /// Apply to each collection child using its source index; the last child has no divider.
    func divideX(_ color: Color, index: Int, count: Int, width: CGFloat = 1,
                 reverse: Bool = false, style: TW.LineStyle = .solid) -> some View {
        borderEdges(twDividerEdges(horizontal: true, index: index, count: count, reverse: reverse),
                    color, width: width, style: style)
    }
    func divideY(_ color: Color, index: Int, count: Int, width: CGFloat = 1,
                 reverse: Bool = false, style: TW.LineStyle = .solid) -> some View {
        borderEdges(twDividerEdges(horizontal: false, index: index, count: count, reverse: reverse),
                    color, width: width, style: style)
    }
}
