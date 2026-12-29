import SwiftUI

private struct TWGroupEntry {
    var name: String?
    var hovered: Bool
    var pressed: Bool
    var focused: Bool
    var disabled: Bool
    var checked: Bool
    var selected: Bool
    var invalid: Bool
}
private struct TWGroupsKey: EnvironmentKey { static let defaultValue: [TWGroupEntry] = [] }
extension EnvironmentValues {
    fileprivate var twGroups: [TWGroupEntry] {
        get { self[TWGroupsKey.self] }
        set { self[TWGroupsKey.self] = newValue }
    }
}
private struct TWGroupModifier: ViewModifier {
    @Environment(\.twGroups) private var inherited
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false
    let name: String?
    let suppliedHover: Bool?
    let pressed: Bool
    let focused: Bool
    let checked: Bool
    let selected: Bool
    let invalid: Bool
    func body(content: Content) -> some View {
        let group = TWGroupEntry(
            name: name, hovered: suppliedHover ?? hovered, pressed: pressed, focused: focused, disabled: !enabled,
            checked: checked, selected: selected, invalid: invalid)
        #if os(macOS) || os(iOS)
            content.environment(\.twGroups, inherited + [group]).onHover { hovered = $0 }
        #else
            content.environment(\.twGroups, inherited + [group])
        #endif
    }
}
private struct TWGroupVariant<Base: View, Content: View>: View, TWVariantDeclarationSource {
    @Environment(\.twGroups) private var groups
    let base: Base
    let name: String?
    let matches: (TWGroupEntry) -> Bool
    var twVariantDeclarations = TWVariantDeclarations()
    let transform: (Base, Bool) -> Content
    var body: some View {
        TWVariantContent(
            content: transform(base, groups.contains(where: { $0.name == name && matches($0) })),
            declarations: twVariantDeclarations)
    }
}
extension View {
    /// Tracks native hover, or shares an existing native hover state when supplied.
    public func group(
        name: String? = nil, hovered: Bool? = nil, pressed: Bool = false, focused: Bool = false, checked: Bool = false,
        selected: Bool = false, invalid: Bool = false
    ) -> some View {
        modifier(
            TWGroupModifier(
                name: name, suppliedHover: hovered, pressed: pressed, focused: focused, checked: checked,
                selected: selected, invalid: invalid))
    }
    public func groupHover<Content: View>(
        name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        TWGroupVariant(base: self, name: name, matches: { $0.hovered }, transform: transform)
    }
}

extension View {
    /// Pass native ButtonStyleConfiguration.isPressed to group(pressed:).
    public func groupPressed<Content: View>(
        name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        TWGroupVariant(base: self, name: name, matches: { $0.pressed }, transform: transform)
    }
    /// Pass the native control's FocusState value to group(focused:).
    public func groupFocus<Content: View>(
        name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        TWGroupVariant(base: self, name: name, matches: { $0.focused }, transform: transform)
    }
    public func groupDisabled<Content: View>(
        name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        TWGroupVariant(base: self, name: name, matches: { $0.disabled }, transform: transform)
    }
}

extension View {
    public func groupChecked<Content: View>(
        name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        TWGroupVariant(base: self, name: name, matches: { $0.checked }, transform: transform)
    }
    public func groupSelected<Content: View>(
        name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        TWGroupVariant(base: self, name: name, matches: { $0.selected }, transform: transform)
    }
    public func groupInvalid<Content: View>(
        name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        TWGroupVariant(base: self, name: name, matches: { $0.invalid }, transform: transform)
    }
}

extension TW {
    public indirect enum GroupCondition: Sendable {
        case hover, pressed, focus, disabled, checked, selected, invalid
        case not(GroupCondition)
        case all([GroupCondition])
        case any([GroupCondition])
    }
}
private func twGroupMatches(_ condition: TW.GroupCondition, _ entry: TWGroupEntry) -> Bool {
    switch condition {
    case .hover: return entry.hovered
    case .pressed: return entry.pressed
    case .focus: return entry.focused
    case .disabled: return entry.disabled
    case .checked: return entry.checked
    case .selected: return entry.selected
    case .invalid: return entry.invalid
    case .not(let value): return !twGroupMatches(value, entry)
    case .all(let values): return values.allSatisfy { twGroupMatches($0, entry) }
    case .any(let values): return values.contains { twGroupMatches($0, entry) }
    }
}
extension View {
    /// Evaluates the whole condition against each matching ancestor group.
    public func groupWhen<Content: View>(
        _ condition: TW.GroupCondition, name: String? = nil,
        @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        TWGroupVariant(base: self, name: name, matches: { twGroupMatches(condition, $0) }, transform: transform)
    }
}
