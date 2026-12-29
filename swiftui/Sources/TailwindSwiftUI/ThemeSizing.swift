import SwiftUI

extension TW {
    /// A named length in native points, independent of the numeric spacing multiplier.
    public struct ThemeLength: Sendable {
        public var name: String
        public var fallback: Double
        public init(_ name: String, fallback: Double) {
            precondition(fallback.isFinite && fallback >= 0, "Length must be finite and nonnegative")
            self.name = name
            self.fallback = fallback
        }
    }
}
extension View {
    public func w(_ token: TW.ThemeLength) -> some View {
        TWPreferredSize(content: self, options: TWSizeOptions(width: .theme(token)))
    }
    public func h(_ token: TW.ThemeLength) -> some View {
        TWPreferredSize(content: self, options: TWSizeOptions(height: .theme(token)))
    }
    public func size(_ token: TW.ThemeLength) -> some View {
        TWPreferredSize(content: self, options: TWSizeOptions(width: .theme(token), height: .theme(token)))
    }
    public func minW(_ token: TW.ThemeLength) -> some View {
        TWPreferredSize(content: self, options: TWSizeOptions(minWidth: .theme(token)))
    }
    public func maxW(_ token: TW.ThemeLength) -> some View {
        TWPreferredSize(content: self, options: TWSizeOptions(maxWidth: .theme(token)))
    }
    public func minH(_ token: TW.ThemeLength) -> some View {
        TWPreferredSize(content: self, options: TWSizeOptions(minHeight: .theme(token)))
    }
    public func maxH(_ token: TW.ThemeLength) -> some View {
        TWPreferredSize(content: self, options: TWSizeOptions(maxHeight: .theme(token)))
    }
    public func p(_ token: TW.ThemeLength) -> some View {
        TWPadding(content: self, edges: .logical(.all), length: .theme(token))
    }
    public func px(_ token: TW.ThemeLength) -> some View {
        TWPadding(content: self, edges: .logical(.horizontal), length: .theme(token))
    }
    public func py(_ token: TW.ThemeLength) -> some View {
        TWPadding(content: self, edges: .logical(.vertical), length: .theme(token))
    }
    public func pbs(_ token: TW.ThemeLength) -> some View { pt(token) }
    public func pbe(_ token: TW.ThemeLength) -> some View { pb(token) }
    public func pt(_ token: TW.ThemeLength) -> some View {
        TWPadding(content: self, edges: .logical(.top), length: .theme(token))
    }
    public func pb(_ token: TW.ThemeLength) -> some View {
        TWPadding(content: self, edges: .logical(.bottom), length: .theme(token))
    }
    public func ps(_ token: TW.ThemeLength) -> some View {
        TWPadding(content: self, edges: .logical(.leading), length: .theme(token))
    }
    public func pe(_ token: TW.ThemeLength) -> some View {
        TWPadding(content: self, edges: .logical(.trailing), length: .theme(token))
    }
    public func pl(_ token: TW.ThemeLength) -> some View {
        TWPadding(content: self, edges: .physical(left: true), length: .theme(token))
    }
    public func pr(_ token: TW.ThemeLength) -> some View {
        TWPadding(content: self, edges: .physical(left: false), length: .theme(token))
    }
}
