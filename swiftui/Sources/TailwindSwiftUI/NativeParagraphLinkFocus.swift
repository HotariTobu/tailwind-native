#if os(macOS)
    import AppKit
    import ApplicationServices

    private let twNativeParagraphFocusAssociationKey: StaticString =
        "io.github.hotaritobu.tailwind.swiftui.paragraph.originalAXFocus.v1"

    func twNativeParagraphFocusedElement(_ view: NSObject) -> Any? {
        objc_getAssociatedObject(view, UnsafeRawPointer(twNativeParagraphFocusAssociationKey.utf8Start))
    }

    @MainActor
    func twNativeParagraphOriginalAXLink(_ view: NSTextView, range: NSRange) -> Any? {
        guard range.length > 0, NSMaxRange(range) <= (view.textStorage?.length ?? 0),
            let attributed = view.accessibilityAttributedString(for: range), attributed.length > 0,
            let original = attributed.attribute(.accessibilityLink, at: 0, effectiveRange: nil),
            CFGetTypeID(original as CFTypeRef) == AXUIElementGetTypeID()
        else { return nil }
        return original
    }

    @MainActor @discardableResult
    func twNativeParagraphPublishFocusedElement(_ view: NSObject, _ original: Any?) -> Bool {
        let value = original.flatMap { CFGetTypeID($0 as CFTypeRef) == AXUIElementGetTypeID() ? $0 : nil }
        let previous = twNativeParagraphFocusedElement(view)
        let equal: Bool
        if let previous, let value {
            equal = CFEqual(previous as CFTypeRef, value as CFTypeRef)
        } else {
            equal = previous == nil && value == nil
        }
        // Atomic retain publication keeps nonisolated accessibility reads independent
        // of UI state. The runtime retains a returned value while holding its lock.
        objc_setAssociatedObject(
            view, UnsafeRawPointer(twNativeParagraphFocusAssociationKey.utf8Start),
            value, .OBJC_ASSOCIATION_RETAIN)
        return !equal
    }
#endif
