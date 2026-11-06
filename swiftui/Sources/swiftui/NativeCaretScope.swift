#if os(macOS)
import AppKit
import SwiftUI

private struct TWNativeCaretRegistryKey: EnvironmentKey {
    static let defaultValue: TWNativeCaretRegistry? = nil
}
private struct TWNativeCaretDepthKey: EnvironmentKey { static let defaultValue = 0 }
private extension EnvironmentValues {
    var twNativeCaretRegistry: TWNativeCaretRegistry? {
        get { self[TWNativeCaretRegistryKey.self] }
        set { self[TWNativeCaretRegistryKey.self] = newValue }
    }
    var twNativeCaretDepth: Int {
        get { self[TWNativeCaretDepthKey.self] }
        set { self[TWNativeCaretDepthKey.self] = newValue }
    }
}

@MainActor private final class TWNativeCaretDeclaration: ObservableObject {
    let id = UUID()
    weak var start: TWNativeCaretMarkerView?
    weak var end: TWNativeCaretMarkerView?
    weak var registry: TWNativeCaretRegistry?
    var color = NSColor.textInsertionPointColor
    var active = false
    var depth = 0
    func configure(registry: TWNativeCaretRegistry, root: Bool, color: NSColor, active: Bool, depth: Int) {
        if self.registry !== registry { self.registry?.remove(id) }
        self.registry = registry
        self.color = color; self.active = active; self.depth = depth
        registry.register(self, root: root)
    }
    func detach(_ view: TWNativeCaretMarkerView) {
        if start === view { start = nil }
        if end === view { end = nil }
        if start == nil && end == nil { registry?.remove(id) }
        else { registry?.schedule() }
    }
    isolated deinit { registry?.remove(id) }
}
private final class TWNativeCaretWeakDeclaration {
    weak var value: TWNativeCaretDeclaration?
    let order: Int
    init(_ value: TWNativeCaretDeclaration, order: Int) { self.value = value; self.order = order }
}

/// A root declaration owns one native lease per original input, selecting its
/// innermost active declaration before applying any native color changes.
@MainActor private final class TWNativeCaretRegistry: ObservableObject {
    private var declarations: [UUID: TWNativeCaretWeakDeclaration] = [:]
    private var root: UUID?
    private var nextOrder = 0
    private var owners: [ObjectIdentifier: TWViewCaretOwner] = [:]
    private var scheduled = false
    func register(_ declaration: TWNativeCaretDeclaration, root: Bool) {
        if declarations[declaration.id]?.value !== declaration {
            declarations[declaration.id] = TWNativeCaretWeakDeclaration(declaration, order: nextOrder)
            nextOrder += 1
        }
        if root { self.root = declaration.id }
        schedule()
    }
    func remove(_ id: UUID) { declarations.removeValue(forKey: id); schedule() }
    func schedule() {
        guard !scheduled else { return }
        scheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.scheduled = false
            self.resolve()
        }
    }
    private func resolve() {
        guard let root, let declaration = declarations[root]?.value,
              let rootViews = twCaretViews(between: declaration.start, and: declaration.end) else {
            owners.values.forEach { $0.restore() }; owners = [:]
            return
        }
        let controls = rootViews.filter {
            if let field = $0 as? NSTextField { return field.isEditable }
            if let text = $0 as? NSTextView { return text.isEditable && !text.isFieldEditor }
            return false
        }
        let rootIDs = Set(rootViews.map(ObjectIdentifier.init))
        let entries = declarations.values.compactMap { entry -> (TWNativeCaretDeclaration, Int)? in
            entry.value.map { ($0, entry.order) }
        }.sorted { lhs, rhs in lhs.0.depth == rhs.0.depth ? lhs.1 < rhs.1 : lhs.0.depth < rhs.0.depth }
        var colors: [ObjectIdentifier: NSColor] = [:]
        for (entry, _) in entries where entry.active {
            let views: [NSView]
            if entry.id == root { views = rootViews }
            else {
                guard let start = entry.start, let end = entry.end,
                      rootIDs.contains(ObjectIdentifier(start)), rootIDs.contains(ObjectIdentifier(end)),
                      let scoped = twCaretViews(between: start, and: end) else { continue }
                views = scoped
            }
            for view in views { colors[ObjectIdentifier(view)] = entry.color }
        }
        let targets = Set(controls.compactMap { colors[ObjectIdentifier($0)] == nil ? nil : ObjectIdentifier($0) })
        for id in Array(owners.keys) where !targets.contains(id) { owners.removeValue(forKey: id)?.restore() }
        for control in controls {
            let id = ObjectIdentifier(control)
            guard let color = colors[id] else { continue }
            let owner = owners[id] ?? TWViewCaretOwner()
            owners[id] = owner
            owner.update(editor: control as? NSTextView, field: control as? NSTextField, color: color, active: true)
        }
    }
    isolated deinit { owners.values.forEach { $0.restore() } }
}

@MainActor private func twCaretViews(between start: NSView?, and end: NSView?) -> [NSView]? {
    guard let start, let end, start.window != nil, start.window === end.window else { return nil }
    var common: NSView? = start
    while let current = common, !end.isDescendant(of: current) { common = current.superview }
    guard let common else { return nil }
    func branch(_ view: NSView) -> NSView? {
        var node = view
        while let parent = node.superview, parent !== common { node = parent }
        return node.superview === common ? node : nil
    }
    guard let first = branch(start), let last = branch(end), first !== last,
          let lower = common.subviews.firstIndex(where: { $0 === first }),
          let upper = common.subviews.firstIndex(where: { $0 === last }), lower < upper else { return nil }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    return common.subviews[(lower + 1)..<upper].flatMap(descendants)
}

private final class TWNativeCaretMarkerView: NSView {
    weak var declaration: TWNativeCaretDeclaration?
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); declaration?.registry?.schedule() }
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); declaration?.registry?.schedule() }
    override func layout() { super.layout(); declaration?.registry?.schedule() }
    override func viewWillDraw() { super.viewWillDraw(); declaration?.registry?.schedule() }
}
private struct TWNativeCaretMarker: NSViewRepresentable {
    let declaration: TWNativeCaretDeclaration
    let registry: TWNativeCaretRegistry
    let root: Bool
    let color: NSColor
    let active: Bool
    let depth: Int
    let start: Bool
    func makeCoordinator() -> TWNativeCaretDeclaration { declaration }
    func makeNSView(context: Context) -> TWNativeCaretMarkerView {
        let view = TWNativeCaretMarkerView()
        view.declaration = declaration
        updateNSView(view, context: context)
        return view
    }
    func updateNSView(_ view: TWNativeCaretMarkerView, context: Context) {
        if start { declaration.start = view } else { declaration.end = view }
        declaration.configure(registry: registry, root: root, color: color, active: active, depth: depth)
    }
    static func dismantleNSView(_ view: TWNativeCaretMarkerView, coordinator: TWNativeCaretDeclaration) {
        view.declaration = nil
        coordinator.detach(view)
    }
}

struct TWNativeCaretScope<Content: View>: View {
    let content: Content
    let color: Color
    let active: Bool
    @Environment(\.self) private var environment
    @Environment(\.twNativeCaretRegistry) private var inherited
    @Environment(\.twNativeCaretDepth) private var depth
    @StateObject private var own = TWNativeCaretRegistry()
    @StateObject private var declaration = TWNativeCaretDeclaration()
    var body: some View {
        let registry = inherited ?? own
        let native = NSColor(cgColor: color.resolve(in: environment).cgColor)!
        content
            .background(TWNativeCaretMarker(declaration: declaration, registry: registry, root: inherited == nil,
                color: native, active: active, depth: depth, start: true))
            .overlay(TWNativeCaretMarker(declaration: declaration, registry: registry, root: inherited == nil,
                color: native, active: active, depth: depth, start: false).allowsHitTesting(false))
            .environment(\.twNativeCaretRegistry, registry)
            .environment(\.twNativeCaretDepth, depth + 1)
    }
}
#endif
