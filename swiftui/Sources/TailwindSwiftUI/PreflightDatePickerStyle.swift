#if os(macOS)
    import AppKit
    import SwiftUI

    struct TWPreflightDatePickerStyle: DatePickerStyle {
        func makeBody(configuration: Configuration) -> some View {
            TWDatePickerParameters(content: DefaultDatePickerStyle().makeBody(configuration: configuration))
        }
    }

    private struct TWDatePickerParameters<Content: View>: View {
        let content: Content
        @Environment(\.font) private var font
        @Environment(\.fontResolutionContext) private var fontContext
        @StateObject private var scope = TWDatePickerScope()

        var body: some View {
            let native = font.flatMap { source -> NSFont? in
                let resolved = source.resolve(in: fontContext).ctFont as NSObject
                return resolved as? NSFont
            }
            content
                .background(TWDatePickerMarker(scope: scope, start: true, font: native))
                .overlay(TWDatePickerMarker(scope: scope, start: false, font: native).allowsHitTesting(false))
        }
    }

    @MainActor private final class TWDatePickerScope: ObservableObject {
        weak var start: NSView?
        weak var end: NSView?
        var font: NSFont?
        private weak var picker: NSDatePicker?
        private var originalFont: NSFont?
        private var originalBezel = false
        private var ownedFont: NSFont?
        private var ownsBezel = false
        private var generation = 0

        func schedule() {
            generation += 1
            let current = generation
            Task { @MainActor [weak self] in
                guard let self, self.generation == current else { return }
                self.apply()
            }
        }

        func detach(_ marker: NSView) {
            if start === marker { start = nil }
            if end === marker { end = nil }
            generation += 1
            restore()
        }

        private func resolve() -> NSDatePicker? {
            guard let views = twNativeViews(between: start, and: end) else { return nil }
            guard !views.contains(where: { $0 is TWDatePickerMarkerView }) else { return nil }
            let controls = views.compactMap { $0 as? NSDatePicker }
            return controls.count == 1 ? controls.first : nil
        }

        private func restore() {
            if let picker {
                var changed = false
                if let ownedFont, picker.font == ownedFont {
                    picker.font = originalFont
                    changed = true
                }
                if ownsBezel, !picker.isBezeled {
                    picker.isBezeled = originalBezel
                    changed = true
                }
                if changed { picker.invalidateIntrinsicContentSize() }
            }
            picker = nil
            ownedFont = nil
            ownsBezel = false
        }

        private func apply() {
            guard let target = resolve(),
                target.datePickerStyle == .textField || target.datePickerStyle == .textFieldAndStepper
            else {
                restore()
                return
            }
            if target !== picker {
                restore()
                picker = target
                originalFont = target.font
                originalBezel = target.isBezeled
            }
            var changed = false
            if let font, target.font != font {
                if target.font != ownedFont { originalFont = target.font }
                target.font = font
                ownedFont = font
                changed = true
            } else if font == nil, let ownedFont {
                if target.font == ownedFont {
                    target.font = originalFont
                    changed = true
                }
                self.ownedFont = nil
            }
            if target.isBezeled {
                target.isBezeled = false
                ownsBezel = true
                changed = true
            }
            if changed { target.invalidateIntrinsicContentSize() }
        }
    }

    private struct TWDatePickerMarker: NSViewRepresentable {
        let scope: TWDatePickerScope
        let start: Bool
        let font: NSFont?
        func makeNSView(context: Context) -> TWDatePickerMarkerView {
            let view = TWDatePickerMarkerView()
            view.setAccessibilityElement(false)
            view.connect(scope: scope, start: start)
            return view
        }
        func updateNSView(_ view: TWDatePickerMarkerView, context: Context) {
            view.connect(scope: scope, start: start)
            scope.font = font
            scope.schedule()
        }
        static func dismantleNSView(_ view: TWDatePickerMarkerView, coordinator: ()) { view.disconnect() }
    }

    private final class TWDatePickerMarkerView: NSView {
        private weak var scope: TWDatePickerScope?
        private var start = false
        func connect(scope: TWDatePickerScope, start: Bool) {
            if self.scope !== scope || self.start != start {
                self.scope?.detach(self)
                self.scope = scope
                self.start = start
                if start { scope.start = self } else { scope.end = self }
            }
        }
        func disconnect() {
            scope?.detach(self)
            scope = nil
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            scope?.schedule()
        }
        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            scope?.schedule()
        }
        override func layout() {
            super.layout()
            scope?.schedule()
        }
        override func viewWillDraw() {
            super.viewWillDraw()
            scope?.schedule()
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    @MainActor private func twNativeViews(between start: NSView?, and end: NSView?) -> [NSView]? {
        guard let start, let end, start.window != nil, start.window === end.window else { return nil }
        var common: NSView? = start
        while let view = common, !end.isDescendant(of: view) { common = view.superview }
        guard let common else { return nil }
        func branch(_ view: NSView) -> NSView? {
            var value = view
            while let parent = value.superview, parent !== common { value = parent }
            return value.superview === common ? value : nil
        }
        guard let first = branch(start), let last = branch(end), first !== last,
            let lower = common.subviews.firstIndex(where: { $0 === first }),
            let upper = common.subviews.firstIndex(where: { $0 === last }), lower < upper
        else { return nil }
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        return common.subviews[(lower + 1)..<upper].flatMap(descendants)
    }
#endif
