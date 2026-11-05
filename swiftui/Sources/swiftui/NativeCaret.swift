import SwiftUI

#if os(macOS)
import AppKit
import ObjectiveC
import Combine

public extension NSTextView {
    /// Changes only the native insertion-point color, preserving selection and control accents.
    @discardableResult
    func caret(_ color: Color) -> Self {
        insertionPointColor = NSColor(color)
        return self
    }
}

@MainActor private var twFieldCaretKey: UInt8 = 0
@MainActor private var twEditorCaretOwnerKey: UInt8 = 0

@MainActor private final class TWFieldCaretOwner {
    weak var owner: TWFieldCaret?
    let identity: ObjectIdentifier
    init(_ owner: TWFieldCaret) { self.owner = owner; identity = ObjectIdentifier(owner) }
}

@MainActor private final class TWFieldCaret: NSObject {
    weak var field: NSTextField?
    weak var editor: NSTextView?
    var color: NSColor
    var original: NSColor?
    var installed: NSColor?

    init(field: NSTextField, color: NSColor) {
        self.field = field
        self.color = color
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(beginEditing),
            name: NSControl.textDidBeginEditingNotification, object: field)
        NotificationCenter.default.addObserver(self, selector: #selector(endEditing),
            name: NSControl.textDidEndEditingNotification, object: field)
        NotificationCenter.default.addObserver(self, selector: #selector(editorUpdated),
            name: NSTextView.didChangeSelectionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(editorUpdated),
            name: NSWindow.didUpdateNotification, object: nil)
    }

    isolated deinit {
        restore()
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func beginEditing(_ notification: Notification) { apply() }
    @objc private func endEditing(_ notification: Notification) { restore() }
    @objc private func editorUpdated(_ notification: Notification) {
        guard let window = field?.window else { restore(); return }
        if notification.object as? NSWindow === window || (notification.object as? NSTextView)?.window === window {
            apply()
        }
    }

    func apply() {
        guard let current = field?.currentEditor() as? NSTextView else { restore(); return }
        if editor !== current {
            restore()
            let previous = objc_getAssociatedObject(current, &twEditorCaretOwnerKey) as? TWFieldCaretOwner
            previous?.owner?.restore()
            editor = current
            original = current.insertionPointColor
            objc_setAssociatedObject(current, &twEditorCaretOwnerKey, TWFieldCaretOwner(self), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        } else if let installed, current.insertionPointColor != installed {
            // Preserve native appearance or explicit user changes made while this utility is active.
            original = current.insertionPointColor
        }
        if current.insertionPointColor != color { current.insertionPointColor = color }
        installed = color
    }

    func restore() {
        if let editor,
           (objc_getAssociatedObject(editor, &twEditorCaretOwnerKey) as? TWFieldCaretOwner)?.identity == ObjectIdentifier(self) {
            if editor.insertionPointColor == installed, let original { editor.insertionPointColor = original }
            objc_setAssociatedObject(editor, &twEditorCaretOwnerKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        editor = nil; original = nil; installed = nil
    }
}

public extension NSTextField {
    /// Colors this field's native cursor only while it owns the shared field editor.
    /// Inactive variants restore the preceding native color.
    @discardableResult
    func caret(_ color: Color, _ active: Bool = true) -> Self {
        let previous = objc_getAssociatedObject(self, &twFieldCaretKey) as? TWFieldCaret
        guard active else {
            previous?.restore()
            objc_setAssociatedObject(self, &twFieldCaretKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return self
        }
        let controller = previous ?? TWFieldCaret(field: self, color: NSColor(color))
        controller.color = NSColor(color)
        objc_setAssociatedObject(self, &twFieldCaretKey, controller, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        controller.apply()
        return self
    }
}

@MainActor private var twViewCaretOwnerKey: UInt8 = 0
@MainActor private final class TWViewCaretLease {
    weak var owner: TWViewCaretOwner?
    init(_ owner: TWViewCaretOwner) { self.owner = owner }
}

@MainActor private final class TWViewCaretOwner: ObservableObject {
    private var fieldCaret: TWFieldCaret?
    private weak var editor: NSTextView?
    private var original: NSColor?
    private var installed: NSColor?
    func update(editor target: NSTextView?, field: NSTextField?, color: NSColor, active: Bool) {
        guard active else { restore(); return }
        if let field {
            if fieldCaret?.field !== field {
                restore()
                fieldCaret = TWFieldCaret(field: field, color: color)
            }
            fieldCaret?.color = color
            fieldCaret?.apply()
        } else if let target {
            if editor !== target {
                restore()
                let previous = objc_getAssociatedObject(target, &twViewCaretOwnerKey) as? TWViewCaretLease
                previous?.owner?.restore()
                editor = target
                original = target.insertionPointColor
                objc_setAssociatedObject(target, &twViewCaretOwnerKey, TWViewCaretLease(self), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            } else if let installed, target.insertionPointColor != installed {
                original = target.insertionPointColor
            }
            target.insertionPointColor = color
            installed = color
        } else { restore() }
    }
    func restore() {
        fieldCaret?.restore()
        fieldCaret = nil
        if let editor, (objc_getAssociatedObject(editor, &twViewCaretOwnerKey) as? TWViewCaretLease)?.owner === self {
            if editor.insertionPointColor == installed, let original { editor.insertionPointColor = original }
            objc_setAssociatedObject(editor, &twViewCaretOwnerKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        editor = nil; original = nil; installed = nil
    }
    isolated deinit { restore() }
}

private struct TWViewCaretConsumer<Content: View>: View {
    let content: Content
    let color: Color
    let active: Bool
    @Environment(\.twNativeTextEditorContext) private var context
    @Environment(\.self) private var environment
    @StateObject private var owner = TWViewCaretOwner()
    private var nativeColor: NSColor { NSColor(cgColor: color.resolve(in: environment).cgColor)! }
    private func update() {
        owner.update(editor: context?.editor, field: context?.field, color: nativeColor, active: active)
    }
    var body: some View {
        content.onReceive(context?.$revision.eraseToAnyPublisher() ?? Just(0).eraseToAnyPublisher()) { _ in update() }
            .onAppear { update() }
            .onChange(of: nativeColor) { _, _ in update() }
            .onChange(of: active) { _, _ in update() }
            .onDisappear { owner.restore() }
    }
}

public extension View {
    /// Colors the original native input's caret without changing selection accents.
    func caret(_ color: Color, _ active: Bool = true) -> some View {
        TWNativeTextEditorContextScope { TWViewCaretConsumer(content: self, color: color, active: active) }
    }
}
#endif
