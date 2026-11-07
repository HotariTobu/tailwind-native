import SwiftUI

public extension View {
    func m(_ value: Double) -> some View { modifier(TWMargin(top: value, bottom: value, first: value, last: value)) }
    func mx(_ value: Double) -> some View { modifier(TWMargin(first: value, last: value)) }
    func my(_ value: Double) -> some View { modifier(TWMargin(top: value, bottom: value)) }
    func mbs(_ value: Double) -> some View { mt(value) }
    func mbe(_ value: Double) -> some View { mb(value) }
    func mt(_ value: Double) -> some View { modifier(TWMargin(top: value)) }
    func mb(_ value: Double) -> some View { modifier(TWMargin(bottom: value)) }
    func ms(_ value: Double) -> some View { modifier(TWMargin(first: value)) }
    func me(_ value: Double) -> some View { modifier(TWMargin(last: value)) }
    func ml(_ value: Double) -> some View { modifier(TWMargin(first: value, physical: true)) }
    func mr(_ value: Double) -> some View { modifier(TWMargin(last: value, physical: true)) }
}

private struct TWMargin: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    var top: Double = 0
    var bottom: Double = 0
    var first: Double = 0
    var last: Double = 0
    var physical = false

    func body(content: Content) -> some View {
        let swap = physical && direction == .rightToLeft
        content.padding(EdgeInsets(top: TW.signedSpacing(top),
            leading: TW.signedSpacing(swap ? last : first), bottom: TW.signedSpacing(bottom),
            trailing: TW.signedSpacing(swap ? first : last)))
    }
}

public extension View {
    /// Signed spacing between collection children; source indices are unchanged by reverse layout.
    func spaceX(_ value: Double, index: Int, count: Int, reverse: Bool = false) -> some View {
        let points = TW.signedSpacing(value)
        let amount = TW.matchesChild(.last, index: index, count: count) ? 0 : points
        return padding(EdgeInsets(top: 0, leading: reverse ? amount : 0,
                                  bottom: 0, trailing: reverse ? 0 : amount))
    }
    func spaceY(_ value: Double, index: Int, count: Int, reverse: Bool = false) -> some View {
        let points = TW.signedSpacing(value)
        let amount = TW.matchesChild(.last, index: index, count: count) ? 0 : points
        return padding(EdgeInsets(top: reverse ? amount : 0, leading: 0,
                                  bottom: reverse ? 0 : amount, trailing: 0))
    }
}

struct TWAutoMarginsKey: LayoutValueKey {
    static var defaultValue: Set<TW.Edge>? { nil }
}

public extension View {
    /// Auto margins resolved by Tailwind Native's Flex and Grid layouts.
    func autoMargins(_ edges: Set<TW.Edge>) -> some View {
        TWElementDeclaration(content:layoutValue(key:TWAutoMarginsKey.self,value:edges),
            own:[.layoutTrait(.autoMargins(edges))])
    }
}
