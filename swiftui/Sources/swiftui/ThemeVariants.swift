import SwiftUI

private extension TW.Breakpoint {
    var themeReference: TW.ThemeBreakpoint {
        TW.ThemeBreakpoint(self == .xxl ? "2xl" : String(describing: self), fallback: rawValue)
    }
}
private struct TWThemedBreakpoint<Base: View, Content: View>: View {
    @Environment(\.twTheme) private var theme
    let base: Base
    let minimum: TW.ThemeBreakpoint?
    let maximum: TW.ThemeBreakpoint?
    let width: Double?
    let transform: (Base, Bool) -> Content
    @ViewBuilder var body: some View {
        let lower = minimum.map(theme.breakpoint), upper = maximum.map(theme.breakpoint)
        if let width { transform(base, TW.matchesWidth(width, min: lower, max: upper)) }
        else { base.at(minWidth: lower, maxWidth: upper, transform) }
    }
}
public extension View {
    func at<Content: View>(_ minimum: TW.Breakpoint, until maximum: TW.Breakpoint? = nil, width: Double? = nil,
                           _ transform: @escaping (Self, Bool) -> Content) -> some View {
        at(minimum.themeReference, until: maximum?.themeReference, width: width, transform)
    }
    func below<Content: View>(_ maximum: TW.Breakpoint, width: Double? = nil,
                              _ transform: @escaping (Self, Bool) -> Content) -> some View {
        below(maximum.themeReference, width: width, transform)
    }
    func at<Content: View>(_ minimum: TW.ThemeBreakpoint, until maximum: TW.ThemeBreakpoint? = nil, width: Double? = nil,
                           _ transform: @escaping (Self, Bool) -> Content) -> some View {
        TWThemedBreakpoint(base: self, minimum: minimum, maximum: maximum, width: width, transform: transform)
    }
    func below<Content: View>(_ maximum: TW.ThemeBreakpoint, width: Double? = nil,
                              _ transform: @escaping (Self, Bool) -> Content) -> some View {
        TWThemedBreakpoint(base: self, minimum: nil, maximum: maximum, width: width, transform: transform)
    }
}

extension TW.Container {
    var themeReference: TW.ThemeContainer {
        let name: String
        switch self {
        case .xxxs: name = "3xs"
        case .xxs: name = "2xs"
        case .xxl: name = "2xl"
        case .xxxl: name = "3xl"
        case .x4l: name = "4xl"
        case .x5l: name = "5xl"
        case .x6l: name = "6xl"
        case .x7l: name = "7xl"
        default: name = String(describing: self)
        }
        return TW.ThemeContainer(name, fallback: rawValue)
    }
}
private struct TWThemedContainer<Base: View, Content: View>: View {
    @Environment(\.twTheme) private var theme
    let base: Base
    let minimum: TW.ThemeContainer
    let maximum: TW.ThemeContainer?
    let name: String?
    let transform: (Base, Bool) -> Content
    var body: some View {
        base.atContainer(minWidth: theme.container(minimum), maxWidth: maximum.map(theme.container), name: name, transform)
    }
}
public extension View {
    func atContainer<Content: View>(_ minimum: TW.ThemeContainer, until maximum: TW.ThemeContainer? = nil, name: String? = nil,
                                    _ transform: @escaping (Self, Bool) -> Content) -> some View {
        TWThemedContainer(base: self, minimum: minimum, maximum: maximum, name: name, transform: transform)
    }
}
