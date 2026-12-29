import SwiftUI

extension TW {
    public struct ThemeColor: Sendable {
        public var name: String
        public var fallback: Color
        private let alpha: Double
        public init(_ name: String, fallback: Color, opacityPercent: Double = 100) {
            precondition(
                opacityPercent.isFinite && (0...100).contains(opacityPercent),
                "Opacity must be between zero and one hundred")
            self.name = name
            self.fallback = fallback
            self.alpha = opacityPercent / 100
        }
        public func opacityPercent(_ value: Double) -> Self { Self(name, fallback: fallback, opacityPercent: value) }
        fileprivate func resolved(_ color: Color) -> Color { color.opacity(alpha) }
    }
    public struct ThemeBreakpoint: Sendable {
        public var name: String
        public var fallback: Double
        public init(_ name: String, fallback: Double) {
            precondition(fallback.isFinite && fallback >= 0, "Breakpoint must be finite and nonnegative")
            self.name = name
            self.fallback = fallback
        }
    }
    public struct ThemeContainer: Sendable {
        public var name: String
        public var fallback: Double
        public init(_ name: String, fallback: Double) {
            precondition(fallback.isFinite && fallback >= 0, "Container threshold must be finite and nonnegative")
            self.name = name
            self.fallback = fallback
        }
    }
    public struct Theme: Sendable {
        public var colors: [String: Color]
        public var breakpoints: [String: Double]
        public var containers: [String: Double]
        public var lengths: [String: Double]
        public init(
            colors: [String: Color] = [:], breakpoints: [String: Double] = [:], containers: [String: Double] = [:],
            lengths: [String: Double] = [:]
        ) {
            precondition(
                breakpoints.values.allSatisfy { $0.isFinite && $0 >= 0 }, "Breakpoints must be finite and nonnegative")
            precondition(
                containers.values.allSatisfy { $0.isFinite && $0 >= 0 },
                "Container thresholds must be finite and nonnegative")
            precondition(lengths.values.allSatisfy { $0.isFinite && $0 >= 0 }, "Lengths must be finite and nonnegative")
            self.colors = colors
            self.breakpoints = breakpoints
            self.containers = containers
            self.lengths = lengths
        }
        public func length(_ token: ThemeLength) -> Double { lengths[token.name] ?? token.fallback }
        public func container(_ token: ThemeContainer) -> Double { containers[token.name] ?? token.fallback }
        public func breakpoint(_ token: ThemeBreakpoint) -> Double { breakpoints[token.name] ?? token.fallback }
        public func color(_ token: ThemeColor) -> Color { token.resolved(colors[token.name] ?? token.fallback) }
    }
}
private struct TWThemeKey: EnvironmentKey { static let defaultValue = TW.Theme() }
extension EnvironmentValues {
    public var twTheme: TW.Theme {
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
        content.environment(
            \.twTheme, TW.Theme(colors: merged, breakpoints: points, containers: sizes, lengths: dimensions))
    }
}
extension TWThemeModifier: TWSizeThemeOverride {
    func applySizingTheme(_ options: TWSizeOptions) -> TWSizeOptions {
        options.applying(lengths: lengths, replace: replace)
    }
    func applySizingEnvironment(_ theme: TW.Theme) -> TW.Theme {
        TW.Theme(
            colors: theme.colors, breakpoints: theme.breakpoints, containers: theme.containers,
            lengths: replace ? lengths : theme.lengths.merging(lengths) { _, new in new })
    }
}
extension View {
    public func theme(
        colors: [String: Color] = [:], breakpoints: [String: Double] = [:], containers: [String: Double] = [:],
        lengths: [String: Double] = [:], replace: Bool = false
    ) -> some View {
        modifier(
            TWThemeModifier(
                colors: colors, replace: replace, breakpoints: breakpoints, containers: containers, lengths: lengths))
    }
    public func bg(_ token: TW.ThemeColor) -> some View { twElementBackground(.token(token)) }
    public func text(_ token: TW.ThemeColor) -> some View {
        TWTextColorDeclaration(content: self, paint: .token(token))
    }
}

extension View {
    public func border(_ token: TW.ThemeColor, width: CGFloat = 1, radius: TW.Radius, style: TW.LineStyle = .solid)
        -> some View
    {
        precondition(width.isFinite && width >= 0, "Border width must be finite and nonnegative")
        return twElementBorder(
            [.top, .right, .bottom, .left], paint: .token(token), width: width, style: style, radius: radius)
    }
    public func border(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        precondition(width.isFinite && width >= 0, "Border width must be finite and nonnegative")
        return twElementBorder([.top, .right, .bottom, .left], paint: .token(token), width: width, style: style)
    }
    public func borderEdges(
        _ edges: Set<TW.Edge>, _ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid
    ) -> some View {
        precondition(width.isFinite && width >= 0, "Border width must be finite and nonnegative")
        return twElementBorder(edges, paint: .token(token), width: width, style: style)
    }
    public func borderBS(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderT(token, width: width, style: style)
    }
    public func borderBE(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderB(token, width: width, style: style)
    }
    public func borderT(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.top], token, width: width, style: style)
    }
    public func borderB(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.bottom], token, width: width, style: style)
    }
    public func borderL(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.left], token, width: width, style: style)
    }
    public func borderR(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.right], token, width: width, style: style)
    }
    public func borderS(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.start], token, width: width, style: style)
    }
    public func borderE(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.end], token, width: width, style: style)
    }
    public func borderX(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.left, .right], token, width: width, style: style)
    }
    public func borderY(_ token: TW.ThemeColor, width: CGFloat = 1, style: TW.LineStyle = .solid) -> some View {
        borderEdges([.top, .bottom], token, width: width, style: style)
    }
    public func outline(_ token: TW.ThemeColor, width: CGFloat = 1, offset: CGFloat = 0, style: TW.LineStyle = .solid)
        -> some View
    {
        twElementOutline(.token(token), width: width, offset: offset, radius: nil, style: style)
    }
    public func outline(
        _ token: TW.ThemeColor, width: CGFloat = 1, offset: CGFloat = 0, radius: TW.Radius, style: TW.LineStyle = .solid
    ) -> some View {
        twElementOutline(.token(token), width: width, offset: offset, radius: radius, style: style)
    }
    public func ring(_ token: TW.ThemeColor, width: CGFloat = 1, inset: Bool = false) -> some View {
        twElementRing(.token(token), width: width, inset: inset, radius: nil)
    }
    public func ring(_ token: TW.ThemeColor, width: CGFloat = 1, inset: Bool = false, radius: TW.Radius) -> some View {
        twElementRing(.token(token), width: width, inset: inset, radius: radius)
    }
}

extension View {
    public func divideX(
        _ token: TW.ThemeColor, index: Int, count: Int, width: CGFloat = 1,
        reverse: Bool = false, style: TW.LineStyle = .solid
    ) -> some View {
        borderEdges(
            twDividerEdges(horizontal: true, index: index, count: count, reverse: reverse),
            token, width: width, style: style)
    }
    public func divideY(
        _ token: TW.ThemeColor, index: Int, count: Int, width: CGFloat = 1,
        reverse: Bool = false, style: TW.LineStyle = .solid
    ) -> some View {
        borderEdges(
            twDividerEdges(horizontal: false, index: index, count: count, reverse: reverse),
            token, width: width, style: style)
    }
}

extension TW.ThemeColor: ShapeStyle {
    public func resolve(in environment: EnvironmentValues) -> Color {
        environment.twTheme.color(self)
    }
}
