import SwiftUI

public extension TW {
    struct ThemeColor: Sendable {
        public var name: String
        public var fallback: Color
        private let alpha: Double
        public init(_ name: String, fallback: Color, opacityPercent: Double = 100) {
            precondition(opacityPercent.isFinite && (0...100).contains(opacityPercent), "Opacity must be between zero and one hundred")
            self.name = name; self.fallback = fallback; self.alpha = opacityPercent / 100
        }
        public func opacityPercent(_ value: Double) -> Self { Self(name, fallback: fallback, opacityPercent: value) }
        fileprivate func resolved(_ color: Color) -> Color { color.opacity(alpha) }
    }
    struct ThemeBreakpoint: Sendable {
        public var name: String
        public var fallback: Double
        public init(_ name: String, fallback: Double) {
            precondition(fallback.isFinite && fallback >= 0, "Breakpoint must be finite and nonnegative")
            self.name = name; self.fallback = fallback
        }
    }
    struct ThemeContainer: Sendable {
        public var name: String
        public var fallback: Double
        public init(_ name: String, fallback: Double) {
            precondition(fallback.isFinite && fallback >= 0, "Container threshold must be finite and nonnegative")
            self.name = name; self.fallback = fallback
        }
    }
    struct Theme: Sendable {
        public var colors: [String: Color]
        public var breakpoints: [String: Double]
        public var containers: [String: Double]
        public var lengths: [String: Double]
        public init(colors: [String: Color] = [:], breakpoints: [String: Double] = [:], containers: [String: Double] = [:], lengths: [String: Double] = [:]) {
            precondition(breakpoints.values.allSatisfy { $0.isFinite && $0 >= 0 }, "Breakpoints must be finite and nonnegative")
            precondition(containers.values.allSatisfy { $0.isFinite && $0 >= 0 }, "Container thresholds must be finite and nonnegative")
            precondition(lengths.values.allSatisfy { $0.isFinite && $0 >= 0 }, "Lengths must be finite and nonnegative")
            self.colors = colors; self.breakpoints = breakpoints; self.containers = containers; self.lengths = lengths
        }
        public func length(_ token: ThemeLength) -> Double { lengths[token.name] ?? token.fallback }
        public func container(_ token: ThemeContainer) -> Double { containers[token.name] ?? token.fallback }
        public func breakpoint(_ token: ThemeBreakpoint) -> Double { breakpoints[token.name] ?? token.fallback }
        public func color(_ token: ThemeColor) -> Color { token.resolved(colors[token.name] ?? token.fallback) }
    }
}
private struct TWThemeKey: EnvironmentKey { static let defaultValue = TW.Theme() }
public extension EnvironmentValues {
    var twTheme: TW.Theme {
        get { self[TWThemeKey.self] }
        set { self[TWThemeKey.self] = newValue }
    }
}
private struct TWThemeModifier: ViewModifier {
    @Environment(\.twTheme) private var inherited
    let colors: [String: Color]
    let replace: Bool
    let breakpoints: [String: Double]
    let containers: [String: Double]
    let lengths: [String: Double]
    func body(content: Content) -> some View {
        let merged = replace ? colors : inherited.colors.merging(colors) { _, new in new }
        let points = replace ? breakpoints : inherited.breakpoints.merging(breakpoints) { _, new in new }
        let sizes = replace ? containers : inherited.containers.merging(containers) { _, new in new }
        let dimensions = replace ? lengths : inherited.lengths.merging(lengths) { _, new in new }
        content.environment(\.twTheme, TW.Theme(colors: merged, breakpoints: points, containers: sizes, lengths: dimensions))
    }
}
extension TWThemeModifier: TWSizeThemeOverride {
    func applySizingTheme(_ options: TWSizeOptions) -> TWSizeOptions {
        options.applying(lengths: lengths, replace: replace)
    }
    func applySizingEnvironment(_ theme: TW.Theme) -> TW.Theme {
        TW.Theme(colors: theme.colors, breakpoints: theme.breakpoints, containers: theme.containers,
            lengths: replace ? lengths : theme.lengths.merging(lengths) { _, new in new })
    }
}
private struct TWThemedColor: ViewModifier {
    @Environment(\.twTheme) private var theme
    let token: TW.ThemeColor
    let foreground: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if foreground { content.text(theme.color(token)) }
        else { content.background(theme.color(token)) }
    }
}
public extension View {
    func theme(colors: [String: Color] = [:], breakpoints: [String: Double] = [:], containers: [String: Double] = [:], lengths: [String: Double] = [:], replace: Bool = false) -> some View {
        modifier(TWThemeModifier(colors: colors, replace: replace, breakpoints: breakpoints, containers: containers, lengths: lengths))
    }
    func bg(_ token: TW.ThemeColor) -> some View { twElementBackground(.token(token)) }
    func text(_ token: TW.ThemeColor) -> some View { modifier(TWThemedColor(token: token, foreground: true)) }
}


private enum TWThemedBorderOperation {
    case edges(Set<TW.Edge>)
    case outline(offset: CGFloat, radius: TW.Radius)
}
private struct TWThemedBorder: ViewModifier {
    @Environment(\.twTheme) private var theme
    let token: TW.ThemeColor
    let width: CGFloat
    let style: TW.LineStyle
    let operation: TWThemedBorderOperation
    @ViewBuilder func body(content: Content) -> some View {
        let color = theme.color(token)
        switch operation {
        case let .edges(edges): content.borderEdges(edges, color, width: width, style: style)
        case let .outline(offset, radius): content.outline(color, width: width, offset: offset, radius: radius, style: style)
        }
    }
}
public extension View {
    func border(_ token: TW.ThemeColor, width: CGFloat = 1, radius: TW.Radius, style: TW.LineStyle = .solid) -> some View {
        precondition(width.isFinite && width >= 0, "Border width must be finite and nonnegative")
        return twElementBorder([.top, .right, .bottom, .left], paint: .token(token), width: width, style: style, radius: radius)
    }
    func border(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        precondition(width.isFinite && width >= 0, "Border width must be finite and nonnegative")
        return twElementBorder([.top, .right, .bottom, .left], paint: .token(token), width: width, style: style)
    }
    func borderEdges(_ edges: Set<TW.Edge>, _ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        precondition(width.isFinite && width >= 0, "Border width must be finite and nonnegative")
        return twElementBorder(edges, paint: .token(token), width: width, style: style)
    }
    func borderBS(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderT(token, width: width, style: style)
    }
    func borderBE(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderB(token, width: width, style: style)
    }
    func borderT(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.top], token, width: width, style: style)
    }
    func borderB(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.bottom], token, width: width, style: style)
    }
    func borderL(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.left], token, width: width, style: style)
    }
    func borderR(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.right], token, width: width, style: style)
    }
    func borderS(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.start], token, width: width, style: style)
    }
    func borderE(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.end], token, width: width, style: style)
    }
    func borderX(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.left, .right], token, width: width, style: style)
    }
    func borderY(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.top, .bottom], token, width: width, style: style)
    }
    func outline(_ token: TW.ThemeColor, width: CGFloat = 1, offset: CGFloat = 0, radius: TW.Radius = .none, style: TW.LineStyle = .solid) -> some View {
        modifier(TWThemedBorder(token: token, width: width, style: style, operation: .outline(offset: offset, radius: radius)))
    }
    func ring(_ token: TW.ThemeColor, width: CGFloat = 1, inset: Bool = false, radius: TW.Radius = .none) -> some View {
        outline(token, width: width, offset: inset ? -width : 0, radius: radius)
    }
}

public extension View {
    func divideX(_ token: TW.ThemeColor, index: Int, count: Int, width: CGFloat = 1,
                 reverse: Bool = false, style: TW.LineStyle = .solid) -> some View {
        borderEdges(twDividerEdges(horizontal: true, index: index, count: count, reverse: reverse),
                    token, width: width, style: style)
    }
    func divideY(_ token: TW.ThemeColor, index: Int, count: Int, width: CGFloat = 1,
                 reverse: Bool = false, style: TW.LineStyle = .solid) -> some View {
        borderEdges(twDividerEdges(horizontal: false, index: index, count: count, reverse: reverse),
                    token, width: width, style: style)
    }
}

extension TW.ThemeColor: ShapeStyle {
    public func resolve(in environment: EnvironmentValues) -> Color {
        environment.twTheme.color(self)
    }
}
