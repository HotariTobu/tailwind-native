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
public extension View {
    func w(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(width: .theme(token))) }
    func h(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(height: .theme(token))) }
    func size(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(width: .theme(token), height: .theme(token))) }
    func minW(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(minWidth: .theme(token))) }
    func maxW(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(maxWidth: .theme(token))) }
    func minH(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(minHeight: .theme(token))) }
    func maxH(_ token: TW.ThemeLength) -> some View { TWPreferredSize(content: self, options: TWSizeOptions(maxHeight: .theme(token))) }
    func p(_ token: TW.ThemeLength) -> some View { TWPadding(content: self, edges: .logical(.all), length: .theme(token)) }
    func px(_ token: TW.ThemeLength) -> some View { TWPadding(content: self, edges: .logical(.horizontal), length: .theme(token)) }
    func py(_ token: TW.ThemeLength) -> some View { TWPadding(content: self, edges: .logical(.vertical), length: .theme(token)) }
    func pbs(_ token: TW.ThemeLength) -> some View { pt(token) }
    func pbe(_ token: TW.ThemeLength) -> some View { pb(token) }
    func pt(_ token: TW.ThemeLength) -> some View { TWPadding(content: self, edges: .logical(.top), length: .theme(token)) }
    func pb(_ token: TW.ThemeLength) -> some View { TWPadding(content: self, edges: .logical(.bottom), length: .theme(token)) }
    func ps(_ token: TW.ThemeLength) -> some View { TWPadding(content: self, edges: .logical(.leading), length: .theme(token)) }
    func pe(_ token: TW.ThemeLength) -> some View { TWPadding(content: self, edges: .logical(.trailing), length: .theme(token)) }
    func pl(_ token: TW.ThemeLength) -> some View { TWPadding(content: self, edges: .physical(left: true), length: .theme(token)) }
    func pr(_ token: TW.ThemeLength) -> some View { TWPadding(content: self, edges: .physical(left: false), length: .theme(token)) }
}
