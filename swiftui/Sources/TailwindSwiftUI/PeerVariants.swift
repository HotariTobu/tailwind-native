import SwiftUI

extension TW {
    public indirect enum PeerCondition: Sendable {
        case hover, pressed, focus, disabled, checked, selected, invalid, valid, empty, placeholderShown, readOnly,
            required
        case not(PeerCondition)
        case all([PeerCondition])
        case any([PeerCondition])
    }
}

private struct TWPeerEntry: Equatable {
    var index: Int
    var name: String?
    var hovered: Bool
    var pressed: Bool
    var focused: Bool
    var disabled: Bool
    var checked: Bool
    var selected: Bool
    var invalid: Bool?
    var empty: Bool?
    var placeholderShown: Bool?
    var readOnly: Bool?
    var required: Bool?

    func matches(_ condition: TW.PeerCondition) -> Bool {
        switch condition {
        case .hover: hovered
        case .pressed: pressed
        case .focus: focused
        case .disabled: disabled
        case .checked: checked
        case .selected: selected
        case .invalid: invalid == true
        case .valid: invalid == false
        case .empty: empty == true
        case .placeholderShown: placeholderShown == true
        case .readOnly: readOnly == true
        case .required: required == true
        case .not(let value): !matches(value)
        case .all(let values): values.allSatisfy(matches)
        case .any(let values): values.contains(where: matches)
        }
    }
}

/// Own one instance with StateObject for each native sibling collection.
@MainActor
public final class TWPeerScope: ObservableObject {
    @Published private var entries: [UUID: TWPeerEntry] = [:]
    public init() {}

    fileprivate func update(_ id: UUID, _ entry: TWPeerEntry) {
        if entries[id] != entry { entries[id] = entry }
    }

    fileprivate func remove(_ id: UUID) { entries.removeValue(forKey: id) }

    /// Native collection positions are zero-based. Equal positions never precede each other.
    public func matches(_ condition: TW.PeerCondition, before index: Int, name: String? = nil) -> Bool {
        precondition(index >= 0, "Peer position must be nonnegative")
        return entries.values.contains { $0.index < index && $0.name == name && $0.matches(condition) }
    }
}

private struct TWPeerRegistration: Equatable {
    var scope: ObjectIdentifier
    var entry: TWPeerEntry
}

private struct TWPeerModifier: ViewModifier {
    @Environment(\.isEnabled) private var enabled
    @State private var id: UUID?
    @State private var hovered = false
    @State private var registeredScope: TWPeerScope?
    let scope: TWPeerScope
    let index: Int
    let name: String?
    let suppliedHover: Bool?
    let suppliedEnabled: Bool?
    let pressed: Bool
    let focused: Bool
    let checked: Bool
    let selected: Bool
    let invalid: Bool?
    let empty: Bool?
    let placeholderShown: Bool?
    let readOnly: Bool?
    let required: Bool?

    private func publish(_ entry: TWPeerEntry) {
        let identity = id ?? UUID()
        if id == nil { id = identity }
        if registeredScope !== scope {
            registeredScope?.remove(identity)
            registeredScope = scope
        }
        scope.update(identity, entry)
    }

    func body(content: Content) -> some View {
        let entry = TWPeerEntry(
            index: index, name: name, hovered: suppliedHover ?? hovered,
            pressed: pressed, focused: focused, disabled: !enabled || suppliedEnabled == false, checked: checked,
            selected: selected,
            invalid: invalid, empty: empty, placeholderShown: placeholderShown, readOnly: readOnly, required: required)
        let registration = TWPeerRegistration(scope: ObjectIdentifier(scope), entry: entry)
        let tracked =
            content
            .onAppear { publish(entry) }
            .onChange(of: registration) { _, _ in publish(entry) }
            .onDisappear {
                if let id { registeredScope?.remove(id) }
                registeredScope = nil
            }
        #if os(macOS) || os(iOS)
            tracked.onHover { hovered = $0 }
        #else
            tracked
        #endif
    }
}

private struct TWPeerVariant<Base: View, Content: View>: View, TWVariantDeclarationSource {
    @ObservedObject var scope: TWPeerScope
    let base: Base
    let index: Int
    let name: String?
    let condition: TW.PeerCondition
    var twVariantDeclarations = TWVariantDeclarations()
    let transform: (Base, Bool) -> Content
    var body: some View {
        TWVariantContent(
            content: transform(base, scope.matches(condition, before: index, name: name)),
            declarations: twVariantDeclarations)
    }
}

extension View {
    /// Supply the native collection position and native ButtonStyle/FocusState/binding values.
    /// Input metadata is optional: unknown validation does not match either valid or invalid.
    /// Empty means structurally empty content; placeholderShown means a native prompt is visible.
    /// Supply the native enabled flag when disabled is applied inside this modifier; ancestor disabled is inherited.
    public func peer(
        _ scope: TWPeerScope, index: Int, name: String? = nil, hovered: Bool? = nil,
        enabled: Bool? = nil, pressed: Bool = false, focused: Bool = false, checked: Bool = false,
        selected: Bool = false, invalid: Bool? = nil, empty: Bool? = nil,
        placeholderShown: Bool? = nil, readOnly: Bool? = nil, required: Bool? = nil
    ) -> some View {
        precondition(index >= 0, "Peer position must be nonnegative")
        return modifier(
            TWPeerModifier(
                scope: scope, index: index, name: name,
                suppliedHover: hovered, suppliedEnabled: enabled, pressed: pressed, focused: focused, checked: checked,
                selected: selected, invalid: invalid, empty: empty, placeholderShown: placeholderShown,
                readOnly: readOnly, required: required))
    }

    /// The complete condition must match one preceding peer in this collection's scope.
    public func peerWhen<Content: View>(
        _ condition: TW.PeerCondition, scope: TWPeerScope,
        index: Int, name: String? = nil,
        @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View {
        precondition(index >= 0, "Peer position must be nonnegative")
        return TWPeerVariant(
            scope: scope, base: self, index: index, name: name,
            condition: condition, transform: transform)
    }

    public func peerHover<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.hover, scope: scope, index: index, name: name, transform) }
    public func peerPressed<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.pressed, scope: scope, index: index, name: name, transform) }
    public func peerFocus<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.focus, scope: scope, index: index, name: name, transform) }
    public func peerDisabled<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.disabled, scope: scope, index: index, name: name, transform) }
    public func peerChecked<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.checked, scope: scope, index: index, name: name, transform) }
    public func peerSelected<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.selected, scope: scope, index: index, name: name, transform) }
    public func peerInvalid<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.invalid, scope: scope, index: index, name: name, transform) }
    public func peerValid<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.valid, scope: scope, index: index, name: name, transform) }
    public func peerEmpty<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.empty, scope: scope, index: index, name: name, transform) }
    public func peerPlaceholderShown<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.placeholderShown, scope: scope, index: index, name: name, transform) }
    public func peerReadOnly<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.readOnly, scope: scope, index: index, name: name, transform) }
    public func peerRequired<Content: View>(
        scope: TWPeerScope, index: Int, name: String? = nil, @ViewBuilder _ transform: @escaping (Self, Bool) -> Content
    ) -> some View { peerWhen(.required, scope: scope, index: index, name: name, transform) }
}
