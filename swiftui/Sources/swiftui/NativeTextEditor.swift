#if os(macOS)
import AppKit

typealias TWNativeTextEditorPlatformView = NSView
typealias TWNativeTextEditorPlatformTextView = NSTextView

final class TWNativeTextEditorMarkerView: NSView {
    var scopeMayHaveChanged: (@MainActor () -> Void)?
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); scopeMayHaveChanged?() }
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); scopeMayHaveChanged?() }
    override func layout() { super.layout(); scopeMayHaveChanged?() }
    override func viewWillDraw() { super.viewWillDraw(); scopeMayHaveChanged?() }
}

#elseif os(iOS) || os(visionOS)
import UIKit

typealias TWNativeTextEditorPlatformView = UIView
typealias TWNativeTextEditorPlatformTextView = UITextView

final class TWNativeTextEditorMarkerView: UIView {
    var scopeMayHaveChanged: (@MainActor () -> Void)?
    override func didMoveToWindow() { super.didMoveToWindow(); scopeMayHaveChanged?() }
    override func didMoveToSuperview() { super.didMoveToSuperview(); scopeMayHaveChanged?() }
    override func layoutSubviews() { super.layoutSubviews(); scopeMayHaveChanged?() }
}
#endif

#if os(macOS) || os(iOS) || os(visionOS)
@MainActor private func twScopedTextInputViews(between start: TWNativeTextEditorPlatformView?, and end: TWNativeTextEditorPlatformView?) -> [TWNativeTextEditorPlatformView]? {
    guard let start, let end, start.window != nil, start.window === end.window else { return nil }
    var common: TWNativeTextEditorPlatformView? = start
    while let current = common, !end.isDescendant(of: current) { common = current.superview }
    guard let common else { return nil }
    func branch(_ view: TWNativeTextEditorPlatformView) -> TWNativeTextEditorPlatformView? {
        var candidate = view
        while let parent = candidate.superview, parent !== common { candidate = parent }
        return candidate.superview === common ? candidate : nil
    }
    guard let first = branch(start), let last = branch(end), first !== last,
          let lower = common.subviews.firstIndex(where: { $0 === first }),
          let upper = common.subviews.firstIndex(where: { $0 === last }), lower < upper else { return nil }
    func descendants(_ view: TWNativeTextEditorPlatformView) -> [TWNativeTextEditorPlatformView] { [view] + view.subviews.flatMap(descendants) }
    let scope = common.subviews[(lower + 1)..<upper].flatMap(descendants)
    guard !scope.contains(where: { $0 is TWNativeTextEditorMarkerView }) else { return nil }
    return scope
}

@MainActor func twScopedTextEditor(between start: TWNativeTextEditorPlatformView?, and end: TWNativeTextEditorPlatformView?) -> TWNativeTextEditorPlatformTextView? {
    guard let scope = twScopedTextInputViews(between: start, and: end) else { return nil }
    let editors = scope.compactMap { $0 as? TWNativeTextEditorPlatformTextView }
    guard editors.count == 1 else { return nil }
    #if os(macOS)
    guard !editors[0].isFieldEditor else { return nil }
    #endif
    return editors.first
}
#if os(macOS)
@MainActor func twScopedTextField(between start: NSView?, and end: NSView?) -> NSTextField? {
    guard let scope = twScopedTextInputViews(between: start, and: end) else { return nil }
    let fields = scope.compactMap { $0 as? NSTextField }
    guard fields.count == 1, !scope.contains(where: { $0 is NSTextView }) else { return nil }
    return fields.first
}
#endif
#endif
