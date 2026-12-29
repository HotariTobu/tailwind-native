import SwiftUI

extension View {
    public func m(_ token: TW.ThemeLength, negative: Bool = false) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .all, length: .theme(token, negative: negative)))
    }
    public func mx(_ token: TW.ThemeLength, negative: Bool = false) -> some View {
        TWMarginView(
            content: self, ownEntry: TWMarginEntry(edges: .horizontal, length: .theme(token, negative: negative)))
    }
    public func my(_ token: TW.ThemeLength, negative: Bool = false) -> some View {
        TWMarginView(
            content: self, ownEntry: TWMarginEntry(edges: .vertical, length: .theme(token, negative: negative)))
    }
    public func mbs(_ token: TW.ThemeLength, negative: Bool = false) -> some View { mt(token, negative: negative) }
    public func mbe(_ token: TW.ThemeLength, negative: Bool = false) -> some View { mb(token, negative: negative) }
    public func mt(_ token: TW.ThemeLength, negative: Bool = false) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .top, length: .theme(token, negative: negative)))
    }
    public func mb(_ token: TW.ThemeLength, negative: Bool = false) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .bottom, length: .theme(token, negative: negative)))
    }
    public func ms(_ token: TW.ThemeLength, negative: Bool = false) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .start, length: .theme(token, negative: negative)))
    }
    public func me(_ token: TW.ThemeLength, negative: Bool = false) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .end, length: .theme(token, negative: negative)))
    }
    public func ml(_ token: TW.ThemeLength, negative: Bool = false) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .left, length: .theme(token, negative: negative)))
    }
    public func mr(_ token: TW.ThemeLength, negative: Bool = false) -> some View {
        TWMarginView(content: self, ownEntry: TWMarginEntry(edges: .right, length: .theme(token, negative: negative)))
    }
}

private struct TWThemedSpace: ViewModifier {
    @Environment(\.twTheme) private var theme
    let token: TW.ThemeLength
    let negative: Bool
    let horizontal: Bool
    let index, count: Int
    let reverse: Bool
    @ViewBuilder func body(content: Content) -> some View {
        let units = theme.length(token) / Double(TW.spacing(1)) * (negative ? -1 : 1)
        if horizontal {
            content.spaceX(units, index: index, count: count, reverse: reverse)
        } else {
            content.spaceY(units, index: index, count: count, reverse: reverse)
        }
    }
}
extension View {
    public func spaceX(_ token: TW.ThemeLength, index: Int, count: Int, reverse: Bool = false, negative: Bool = false)
        -> some View
    {
        modifier(
            TWThemedSpace(
                token: token, negative: negative, horizontal: true, index: index, count: count, reverse: reverse))
    }
    public func spaceY(_ token: TW.ThemeLength, index: Int, count: Int, reverse: Bool = false, negative: Bool = false)
        -> some View
    {
        modifier(
            TWThemedSpace(
                token: token, negative: negative, horizontal: false, index: index, count: count, reverse: reverse))
    }
}
