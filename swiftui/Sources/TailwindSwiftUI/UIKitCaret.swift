#if os(iOS) || os(tvOS) || os(visionOS)
    import SwiftUI
    import UIKit
    import ObjectiveC

    @MainActor private var twUIKitCaretOwnerKey: UInt8 = 0
    @MainActor private final class TWUIKitCaretLease {
        weak var owner: TWViewCaretOwner?
        init(_ owner: TWViewCaretOwner) { self.owner = owner }
    }

    /// Uses the original input's system selection display. This never activates a
    /// display or changes the input/highlight/handle tint. The public selection
    /// display manages an owned standard cursor while active; the untouched original
    /// cursor is restored when ownership ends.
    @MainActor final class TWViewCaretOwner: NSObject, ObservableObject {
        private weak var input: UIView?
        private weak var display: UITextSelectionDisplayInteraction?
        private var original: (UIView & UITextCursorView)?
        private var installed: UIStandardTextCursorView?
        private var requested: UIColor?
        private var scheduled = false

        func update(editor: UITextView?, field: UITextField?, color: UIColor, active: Bool) {
            let target: UIView?
            if let field { target = field } else { target = editor }
            guard active, let target else {
                restore()
                return
            }
            if input !== target {
                restore()
                input = target
                let names: [Notification.Name] =
                    target is UITextField
                    ? [
                        UITextField.textDidBeginEditingNotification, UITextField.textDidEndEditingNotification,
                        UITextField.textDidChangeNotification,
                    ]
                    : [
                        UITextView.textDidBeginEditingNotification, UITextView.textDidEndEditingNotification,
                        UITextView.textDidChangeNotification,
                    ]
                for name in names {
                    NotificationCenter.default.addObserver(
                        self, selector: #selector(inputChanged), name: name, object: target)
                }
            }
            requested = color
            apply()
        }
        @objc private func inputChanged(_ notification: Notification) {
            guard !scheduled else { return }
            scheduled = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.scheduled = false
                self.apply()
            }
        }
        private func apply() {
            guard let input, input.isFirstResponder, let textInput = input as? any UITextInput, let requested else {
                restoreCursor()
                return
            }
            func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
            let matches = descendants(input).flatMap(\.interactions)
                .compactMap { $0 as? UITextSelectionDisplayInteraction }
                .filter { ($0.textInput as AnyObject?) === (textInput as AnyObject) }
            guard matches.count == 1, let display = matches.first else {
                restoreCursor()
                return
            }
            if self.display !== display || display.cursorView !== installed {
                restoreCursor()
                let previous = objc_getAssociatedObject(display, &twUIKitCaretOwnerKey) as? TWUIKitCaretLease
                previous?.owner?.restoreCursor()
                self.display = display
                original = display.cursorView
                let cursor = UIStandardTextCursorView(frame: .zero)
                cursor.tintColor = requested
                installed = cursor
                objc_setAssociatedObject(
                    display, &twUIKitCaretOwnerKey, TWUIKitCaretLease(self), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                display.cursorView = cursor
                display.setNeedsSelectionUpdate()
            } else if installed?.tintColor != requested {
                installed?.tintColor = requested
            }
        }
        private func restoreCursor() {
            if let display,
                (objc_getAssociatedObject(display, &twUIKitCaretOwnerKey) as? TWUIKitCaretLease)?.owner === self
            {
                if display.cursorView === installed, let original {
                    display.cursorView = original
                    display.setNeedsSelectionUpdate()
                }
                objc_setAssociatedObject(display, &twUIKitCaretOwnerKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            }
            display = nil
            original = nil
            installed = nil
        }
        func restore() {
            restoreCursor()
            NotificationCenter.default.removeObserver(self)
            input = nil
            requested = nil
        }
        isolated deinit { restore() }
    }
#endif
