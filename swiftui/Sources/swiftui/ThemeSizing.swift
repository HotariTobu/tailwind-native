import SwiftUI

public extension TW {
    /// A named length in native points, independent of the numeric spacing multiplier.
    struct ThemeLength: Sendable {
        public var name: String
        public var fallback: Double
        public init(_ name: String, fallback: Double) {
            precondition(fallback.isFinite && fallback >= 0, "Length must be finite and nonnegative")
            self.name = name; self.fallback = fallback
        }
    }
}
private enum TWLengthOperation {
    case padding(Edge.Set), physicalPadding(left: Bool)
}
private struct TWThemedLength<Content: View>: View {
    let content: Content
    @Environment(\.twTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    let token: TW.ThemeLength
    let operation: TWLengthOperation
    @ViewBuilder var body: some View {
        let value = CGFloat(theme.length(token))
        switch operation {
        case let .padding(edges): content.padding(edges, value)
        case let .physicalPadding(left): content.padding(left == (direction == .leftToRight) ? .leading : .trailing, value)
        }
    }
}
extension TWThemedLength: TWNativeSpacerSource where Content: TWNativeSpacerSource {}
extension TWThemedLength: TWSizingSource where Content: TWSizingSource {
    var twSizeOptions: TWSizeOptions { content.twSizeOptions }
    func twSizedContent(_ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme) -> AnyView {
        let value = CGFloat(theme.length(token))
        let width: CGFloat
        let height: CGFloat
        switch operation {
        case let .padding(edges):
            width = CGFloat((edges.contains(.leading) ? 1 : 0) + (edges.contains(.trailing) ? 1 : 0)) * value
            height = CGFloat((edges.contains(.top) ? 1 : 0) + (edges.contains(.bottom) ? 1 : 0)) * value
        case .physicalPadding: width = value; height = 0
        }
        return AnyView(TWThemedLength<AnyView>(content: content.twSizedContent(options.insetting(width: width, height: height),
            metadata: metadata, context: context, theme: theme), token: token, operation: operation))
    }
}
public extension View {
    func w(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(width: .theme(token))) }
    func h(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(height: .theme(token))) }
    func size(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(width: .theme(token), height: .theme(token))) }
    func minW(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(minWidth: .theme(token))) }
    func maxW(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(maxWidth: .theme(token))) }
    func minH(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(minHeight: .theme(token))) }
    func maxH(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(maxHeight: .theme(token))) }
    func p(_ token: TW.ThemeLength) -> some View { TWThemedLength(content: self, token: token, operation: .padding(.all)) }
    func px(_ token: TW.ThemeLength) -> some View { TWThemedLength(content: self, token: token, operation: .padding(.horizontal)) }
    func py(_ token: TW.ThemeLength) -> some View { TWThemedLength(content: self, token: token, operation: .padding(.vertical)) }
    func pbs(_ token: TW.ThemeLength) -> some View { pt(token) }
    func pbe(_ token: TW.ThemeLength) -> some View { pb(token) }
    func pt(_ token: TW.ThemeLength) -> some View { TWThemedLength(content: self, token: token, operation: .padding(.top)) }
    func pb(_ token: TW.ThemeLength) -> some View { TWThemedLength(content: self, token: token, operation: .padding(.bottom)) }
    func ps(_ token: TW.ThemeLength) -> some View { TWThemedLength(content: self, token: token, operation: .padding(.leading)) }
    func pe(_ token: TW.ThemeLength) -> some View { TWThemedLength(content: self, token: token, operation: .padding(.trailing)) }
    func pl(_ token: TW.ThemeLength) -> some View { TWThemedLength(content: self, token: token, operation: .physicalPadding(left: true)) }
    func pr(_ token: TW.ThemeLength) -> some View { TWThemedLength(content: self, token: token, operation: .physicalPadding(left: false)) }
}
