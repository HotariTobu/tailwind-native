#if os(iOS) || os(visionOS)
import Testing
import UIKit
@testable import swiftui

@MainActor @Test func preflightEditorInsetLeasePreservesNativeTextObjects() {
    let editor = UITextView()
    editor.text = "Original 日本語"
    editor.selectedRange = NSRange(location: 9, length: 3)
    let storage = editor.textStorage
    let manager = editor.layoutManager
    let container = editor.textContainer
    let initialInset = editor.textContainerInset
    let initialPadding = container.lineFragmentPadding
    let lease = TWUIKitPreflightTextInsetsLease()
    lease.apply(to: editor)
    #expect(editor.textContainerInset == .zero)
    #expect(container.lineFragmentPadding == 0)
    #expect(editor.text == "Original 日本語")
    #expect(editor.selectedRange == NSRange(location: 9, length: 3))
    #expect(editor.textStorage === storage && editor.layoutManager === manager && editor.textContainer === container)
    lease.release()
    #expect(editor.textContainerInset == initialInset)
    #expect(container.lineFragmentPadding == initialPadding)
}

@MainActor @Test func preflightEditorInsetLeasePreservesLaterNativeOverrides() {
    let editor = UITextView()
    let lease = TWUIKitPreflightTextInsetsLease()
    lease.apply(to: editor)
    let custom = UIEdgeInsets(top: 13, left: 17, bottom: 19, right: 23)
    editor.textContainerInset = custom
    editor.textContainer.lineFragmentPadding = 7
    lease.apply(to: editor)
    #expect(editor.textContainerInset == custom && editor.textContainer.lineFragmentPadding == 7)
    lease.release()
    #expect(editor.textContainerInset == custom && editor.textContainer.lineFragmentPadding == 7)
}

@MainActor @Test func preflightEditorInsetLeaseRestoresEachOwnedPropertyIndependently() {
    let first = UITextView(), second = UITextView()
    let originalInset = first.textContainerInset
    let secondInset = second.textContainerInset
    let lease = TWUIKitPreflightTextInsetsLease()
    lease.apply(to: first)
    first.textContainer.lineFragmentPadding = 9
    lease.apply(to: second)
    #expect(first.textContainerInset == originalInset && first.textContainer.lineFragmentPadding == 9)
    #expect(second.textContainerInset == .zero && second.textContainer.lineFragmentPadding == 0)
    lease.apply(to: nil)
    #expect(second.textContainerInset == secondInset)
}
#endif
