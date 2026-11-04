import SwiftUI

private enum TWThemeMarginEdge { case all, horizontal, vertical, top, bottom, start, end, left, right }
private struct TWThemedMargin: ViewModifier {
    @Environment(\.twTheme) private var theme
    let token: TW.ThemeLength
    let negative: Bool
    let edge: TWThemeMarginEdge
    @ViewBuilder func body(content: Content) -> some View {
        let units = theme.length(token) / Double(TW.spacing(1)) * (negative ? -1 : 1)
        switch edge {
        case .all: content.m(units)
        case .horizontal: content.mx(units)
        case .vertical: content.my(units)
        case .top: content.mt(units)
        case .bottom: content.mb(units)
        case .start: content.ms(units)
        case .end: content.me(units)
        case .left: content.ml(units)
        case .right: content.mr(units)
        }
    }
}
public extension View {
    func m(_ token: TW.ThemeLength, negative: Bool = false) -> some View { modifier(TWThemedMargin(token: token, negative: negative, edge: .all)) }
    func mx(_ token: TW.ThemeLength, negative: Bool = false) -> some View { modifier(TWThemedMargin(token: token, negative: negative, edge: .horizontal)) }
    func my(_ token: TW.ThemeLength, negative: Bool = false) -> some View { modifier(TWThemedMargin(token: token, negative: negative, edge: .vertical)) }
    func mbs(_ token: TW.ThemeLength, negative: Bool = false) -> some View { mt(token, negative: negative) }
    func mbe(_ token: TW.ThemeLength, negative: Bool = false) -> some View { mb(token, negative: negative) }
    func mt(_ token: TW.ThemeLength, negative: Bool = false) -> some View { modifier(TWThemedMargin(token: token, negative: negative, edge: .top)) }
    func mb(_ token: TW.ThemeLength, negative: Bool = false) -> some View { modifier(TWThemedMargin(token: token, negative: negative, edge: .bottom)) }
    func ms(_ token: TW.ThemeLength, negative: Bool = false) -> some View { modifier(TWThemedMargin(token: token, negative: negative, edge: .start)) }
    func me(_ token: TW.ThemeLength, negative: Bool = false) -> some View { modifier(TWThemedMargin(token: token, negative: negative, edge: .end)) }
    func ml(_ token: TW.ThemeLength, negative: Bool = false) -> some View { modifier(TWThemedMargin(token: token, negative: negative, edge: .left)) }
    func mr(_ token: TW.ThemeLength, negative: Bool = false) -> some View { modifier(TWThemedMargin(token: token, negative: negative, edge: .right)) }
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
        if horizontal { content.spaceX(units, index: index, count: count, reverse: reverse) }
        else { content.spaceY(units, index: index, count: count, reverse: reverse) }
    }
}
public extension View {
    func spaceX(_ token: TW.ThemeLength, index: Int, count: Int, reverse: Bool = false, negative: Bool = false) -> some View {
        modifier(TWThemedSpace(token: token, negative: negative, horizontal: true, index: index, count: count, reverse: reverse))
    }
    func spaceY(_ token: TW.ThemeLength, index: Int, count: Int, reverse: Bool = false, negative: Bool = false) -> some View {
        modifier(TWThemedSpace(token: token, negative: negative, horizontal: false, index: index, count: count, reverse: reverse))
    }
}
