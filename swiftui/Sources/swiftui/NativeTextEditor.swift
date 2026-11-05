#if os(macOS)
import AppKit

final class TWNativeTextEditorMarkerView: NSView {
    var scopeMayHaveChanged: (@MainActor () -> Void)?
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); scopeMayHaveChanged?() }
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); scopeMayHaveChanged?() }
    override func layout() { super.layout(); scopeMayHaveChanged?() }
    override func viewWillDraw() { super.viewWillDraw(); scopeMayHaveChanged?() }
}

@MainActor func twScopedTextEditor(between start: NSView?, and end: NSView?) -> NSTextView? {
    guard let start, let end, start.window != nil, start.window === end.window else { return nil }
    var common: NSView? = start
    while let current = common, !end.isDescendant(of: current) { common = current.superview }
    guard let common else { return nil }
    func branch(_ view: NSView) -> NSView? {
        var candidate = view
        while let parent = candidate.superview, parent !== common { candidate = parent }
        return candidate.superview === common ? candidate : nil
    }
    guard let first = branch(start), let last = branch(end), first !== last,
          let lower = common.subviews.firstIndex(where: { $0 === first }),
          let upper = common.subviews.firstIndex(where: { $0 === last }), lower < upper else { return nil }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    let scope = common.subviews[(lower + 1)..<upper].flatMap(descendants)
    guard !scope.contains(where: { $0 is TWNativeTextEditorMarkerView }) else { return nil }
    let editors = scope.compactMap { $0 as? NSTextView }
    return editors.count == 1 && !editors[0].isFieldEditor ? editors.first : nil
}
#endif
