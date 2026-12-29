#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    import SwiftUI
    #if os(macOS)
        import AppKit
        private typealias TWNativeCaretPlatformView = NSView
        private typealias TWNativeCaretPlatformField = NSTextField
        private typealias TWNativeCaretPlatformEditor = NSTextView
        private typealias TWNativeCaretPlatformColor = NSColor
    #else
        import UIKit
        private typealias TWNativeCaretPlatformView = UIView
        private typealias TWNativeCaretPlatformField = UITextField
        private typealias TWNativeCaretPlatformEditor = UITextView
        private typealias TWNativeCaretPlatformColor = UIColor
    #endif

    private struct TWNativeCaretRegistryKey: EnvironmentKey {
        static let defaultValue: TWNativeCaretRegistry? = nil
    }
    private struct TWNativeCaretDepthKey: EnvironmentKey { static let defaultValue = 0 }
    extension EnvironmentValues {
        fileprivate var twNativeCaretRegistry: TWNativeCaretRegistry? {
            get { self[TWNativeCaretRegistryKey.self] }
            set { self[TWNativeCaretRegistryKey.self] = newValue }
        }
        fileprivate var twNativeCaretDepth: Int {
            get { self[TWNativeCaretDepthKey.self] }
            set { self[TWNativeCaretDepthKey.self] = newValue }
        }
    }

    @MainActor private final class TWNativeCaretDeclaration: ObservableObject {
        let id = UUID()
        weak var start: TWNativeCaretMarkerView?
        weak var end: TWNativeCaretMarkerView?
        weak var registry: TWNativeCaretRegistry?
        var color = TWNativeCaretPlatformColor.clear
        var active = false
        var depth = 0
        func configure(
            registry: TWNativeCaretRegistry, root: Bool, color: TWNativeCaretPlatformColor, active: Bool, depth: Int
        ) {
            if self.registry !== registry { self.registry?.remove(id) }
            self.registry = registry
            self.color = color
            self.active = active
            self.depth = depth
            registry.register(self, root: root)
        }
        func detach(_ view: TWNativeCaretMarkerView) {
            if start === view { start = nil }
            if end === view { end = nil }
            if start == nil && end == nil { registry?.remove(id) } else { registry?.schedule() }
        }
        isolated deinit { registry?.remove(id) }
    }
    private final class TWNativeCaretWeakDeclaration {
        weak var value: TWNativeCaretDeclaration?
        let order: Int
        init(_ value: TWNativeCaretDeclaration, order: Int) {
            self.value = value
            self.order = order
        }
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
        func remove(_ id: UUID) {
            declarations.removeValue(forKey: id)
            schedule()
        }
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
                let rootViews = twCaretViews(between: declaration.start, and: declaration.end)
            else {
                for owner in owners.values { owner.restore() }
                owners = [:]
                return
            }
            let controls = rootViews.filter {
                #if os(macOS)
                    if let field = $0 as? TWNativeCaretPlatformField { return field.isEditable }
                    if let text = $0 as? TWNativeCaretPlatformEditor { return text.isEditable && !text.isFieldEditor }
                #else
                    if $0 is TWNativeCaretPlatformField { return true }
                    if let text = $0 as? TWNativeCaretPlatformEditor {
                        var parent = text.superview
                        while let view = parent {
                            if view is TWNativeCaretPlatformField { return false }
                            parent = view.superview
                        }
                        #if os(tvOS)
                            return false
                        #else
                            return text.isEditable
                        #endif
                    }
                #endif
                return false
            }
            let rootIDs = Set(rootViews.map(ObjectIdentifier.init))
            let entries = declarations.values.compactMap { entry -> (TWNativeCaretDeclaration, Int)? in
                entry.value.map { ($0, entry.order) }
            }.sorted { lhs, rhs in lhs.0.depth == rhs.0.depth ? lhs.1 < rhs.1 : lhs.0.depth < rhs.0.depth }
            var colors: [ObjectIdentifier: TWNativeCaretPlatformColor] = [:]
            for (entry, _) in entries where entry.active {
                let views: [TWNativeCaretPlatformView]
                if entry.id == root {
                    views = rootViews
                } else {
                    guard let start = entry.start, let end = entry.end,
                        rootIDs.contains(ObjectIdentifier(start)), rootIDs.contains(ObjectIdentifier(end)),
                        let scoped = twCaretViews(between: start, and: end)
                    else { continue }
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
                owner.update(
                    editor: control as? TWNativeCaretPlatformEditor, field: control as? TWNativeCaretPlatformField,
                    color: color, active: true)
            }
        }
        isolated deinit {
            for owner in owners.values { owner.restore() }
        }
    }

    @MainActor private func twCaretViews(between start: TWNativeCaretPlatformView?, and end: TWNativeCaretPlatformView?)
        -> [TWNativeCaretPlatformView]?
    {
        guard let start, let end, start.window != nil, start.window === end.window else { return nil }
        var common: TWNativeCaretPlatformView? = start
        while let current = common, !end.isDescendant(of: current) { common = current.superview }
        guard let common else { return nil }
        func branch(_ view: TWNativeCaretPlatformView) -> TWNativeCaretPlatformView? {
            var node = view
            while let parent = node.superview, parent !== common { node = parent }
            return node.superview === common ? node : nil
        }
        guard let first = branch(start), let last = branch(end), first !== last,
            let lower = common.subviews.firstIndex(where: { $0 === first }),
            let upper = common.subviews.firstIndex(where: { $0 === last }), lower < upper
        else { return nil }
        func descendants(_ view: TWNativeCaretPlatformView) -> [TWNativeCaretPlatformView] {
            [view] + view.subviews.flatMap(descendants)
        }
        return common.subviews[(lower + 1)..<upper].flatMap(descendants)
    }

    private final class TWNativeCaretMarkerView: TWNativeCaretPlatformView {
        weak var declaration: TWNativeCaretDeclaration?
        #if os(macOS)
            override func hitTest(_ point: NSPoint) -> NSView? { nil }
            // AppKit can ask from the accessibility client's executor.
            nonisolated override func isAccessibilityElement() -> Bool { false }
            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                declaration?.registry?.schedule()
            }
            override func viewDidMoveToSuperview() {
                super.viewDidMoveToSuperview()
                declaration?.registry?.schedule()
            }
            override func layout() {
                super.layout()
                declaration?.registry?.schedule()
            }
            override func viewWillDraw() {
                super.viewWillDraw()
                declaration?.registry?.schedule()
            }
        #else
            override init(frame: CGRect) {
                super.init(frame: frame)
                isUserInteractionEnabled = false
                isAccessibilityElement = false
            }
            required init?(coder: NSCoder) { nil }
            override func didMoveToWindow() {
                super.didMoveToWindow()
                declaration?.registry?.schedule()
            }
            override func didMoveToSuperview() {
                super.didMoveToSuperview()
                declaration?.registry?.schedule()
            }
            override func layoutSubviews() {
                super.layoutSubviews()
                declaration?.registry?.schedule()
            }
        #endif
    }
    @MainActor private struct TWNativeCaretMarker {
        let declaration: TWNativeCaretDeclaration
        let registry: TWNativeCaretRegistry
        let root: Bool
        let color: TWNativeCaretPlatformColor
        let active: Bool
        let depth: Int
        let start: Bool
        func makeCoordinator() -> TWNativeCaretDeclaration { declaration }
        func makeMarker() -> TWNativeCaretMarkerView {
            let view = TWNativeCaretMarkerView(frame: .zero)
            view.declaration = declaration
            updateMarker(view)
            return view
        }
        func updateMarker(_ view: TWNativeCaretMarkerView) {
            if start { declaration.start = view } else { declaration.end = view }
            declaration.configure(registry: registry, root: root, color: color, active: active, depth: depth)
        }
        static func dismantleMarker(_ view: TWNativeCaretMarkerView, coordinator: TWNativeCaretDeclaration) {
            view.declaration = nil
            coordinator.detach(view)
        }
    }
    #if os(macOS)
        extension TWNativeCaretMarker: NSViewRepresentable {
            func makeNSView(context: Context) -> TWNativeCaretMarkerView { makeMarker() }
            func updateNSView(_ view: TWNativeCaretMarkerView, context: Context) { updateMarker(view) }
            static func dismantleNSView(_ view: TWNativeCaretMarkerView, coordinator: TWNativeCaretDeclaration) {
                dismantleMarker(view, coordinator: coordinator)
            }
        }
    #else
        extension TWNativeCaretMarker: UIViewRepresentable {
            func makeUIView(context: Context) -> TWNativeCaretMarkerView { makeMarker() }
            func updateUIView(_ view: TWNativeCaretMarkerView, context: Context) { updateMarker(view) }
            static func dismantleUIView(_ view: TWNativeCaretMarkerView, coordinator: TWNativeCaretDeclaration) {
                dismantleMarker(view, coordinator: coordinator)
            }
        }
    #endif

    struct TWNativeCaretScope<Content: View>: View {
        var content: Content
        let color: Color
        let active: Bool
        @Environment(\.self) private var environment
        @Environment(\.twNativeCaretRegistry) private var inherited
        @Environment(\.twNativeCaretDepth) private var depth
        @StateObject private var own = TWNativeCaretRegistry()
        @StateObject private var declaration = TWNativeCaretDeclaration()
        var body: some View {
            let registry = inherited ?? own
            #if os(macOS)
                let native = NSColor(cgColor: color.resolve(in: environment).cgColor)!
            #else
                let native = UIColor(cgColor: color.resolve(in: environment).cgColor)
            #endif
            content
                .background(
                    TWNativeCaretMarker(
                        declaration: declaration, registry: registry, root: inherited == nil,
                        color: native, active: active, depth: depth, start: true)
                )
                .overlay(
                    TWNativeCaretMarker(
                        declaration: declaration, registry: registry, root: inherited == nil,
                        color: native, active: active, depth: depth, start: false
                    ).allowsHitTesting(false)
                )
                .environment(\.twNativeCaretRegistry, registry)
                .environment(\.twNativeCaretDepth, depth + 1)
        }
    }

    extension View {
        /// Colors original native input carets; nested declarations override inherited colors.
        public func caret(_ color: Color, _ active: Bool = true) -> some View {
            TWNativeCaretScope(content: self, color: color, active: active).twAdmittingElementScope()
        }
    }

    // Forward declarations only through the original foreground value. Native
    // ownership, projection tokens and state wrappers remain in this same value.
    extension TWNativeCaretScope: TWPaddingSource where Content: TWPaddingSource {
        var twHasPadding: Bool { content.twHasPadding }
        func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
            var copy = self
            copy.content = content.twAppendingPadding(values)
            return copy
        }
    }
    extension TWNativeCaretScope: TWOpacityDeclarationSource where Content: TWOpacityDeclarationSource {
        func twNeutralizingOpacityDeclaration() -> Self {
            var copy = self
            copy.content = content.twNeutralizingOpacityDeclaration()
            return copy
        }
    }
    extension TWNativeCaretScope: TWVisibilityDeclarationSource where Content: TWVisibilityDeclarationSource {
        func twNeutralizingVisibilityDeclaration() -> Self {
            var copy = self
            copy.content = content.twNeutralizingVisibilityDeclaration()
            return copy
        }
    }
    extension TWNativeCaretScope: TWTextColorDeclarationSource where Content: TWTextColorDeclarationSource {
        func twNeutralizingTextColorDeclaration() -> Self {
            var copy = self
            copy.content = content.twNeutralizingTextColorDeclaration()
            return copy
        }
    }
#endif

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)

    extension TWNativeCaretScope: TWElementDeclarationSource {
        var twHasElementScope: Bool { (content as? any TWElementDeclarationSource)?.twHasElementScope == true }
        func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
            var copy = self
            copy.content = twElementAppending(content, records)
            return copy
        }
    }
    extension TWNativeCaretScope: TWElementLeafProjectionSource where Content: TWElementLeafProjectionSource {
        func twElementLeaf(_ corners: [TWCornerDeclaration]) -> TWNativeCaretScope<Content.ElementLeaf> {
            var copy = TWNativeCaretScope<Content.ElementLeaf>(
                content: content.twElementLeaf(corners), color: color, active: active)
            copy._environment = _environment
            copy._inherited = _inherited
            copy._depth = _depth
            copy._own = _own
            copy._declaration = _declaration
            return copy
        }
    }
#endif
