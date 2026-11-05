import SwiftUI
import Testing
@testable import swiftui
#if os(macOS)
import AppKit
import ApplicationServices
import Combine
@MainActor private final class FocusVariantSource:ObservableObject {
 @Published var target:Int? = nil
 @Published var field="Original field"
 @Published var editor="Original editor"
 var focused:Int? = nil
 var matches:[Int:Bool]=[:]
}
private struct FocusVariantScene:View {
 @ObservedObject var source:FocusVariantSource
 @FocusState private var focused:Int?
 let decorated:Bool
 var body:some View {
  VStack {
   TextField("",text:$source.field).textFieldStyle(.plain)
    .focused($focused,equals:0)
    .variant(decorated && focused == 0) { view,match in
     let _ = { source.matches[0]=match }()
     return view.padding(match ? 2 : 0).opacity(match ? 0.9 : 1)
    }.accessibilityIdentifier("focus-field")
   TextEditor(text:$source.editor).focused($focused,equals:1)
    .variant(decorated && focused == 1) { view,match in
     let _ = { source.matches[1]=match }()
     return view.padding(match ? 2 : 0).opacity(match ? 0.9 : 1)
    }.accessibilityIdentifier("focus-editor")
  }.onChange(of:source.target) { _,value in focused=value }
   .onChange(of:focused) { _,value in source.focused=value }
 }
}
@MainActor private func focusVariantViews(_ root:NSView)->[NSView] {
 [root]+root.subviews.flatMap(focusVariantViews)
}
@MainActor private func focusVariantAX(_ element:any NSAccessibilityProtocol)->[AnyObject] {
 var values:[AnyObject]=[element as AnyObject]
 for child in NSAccessibility.unignoredChildren(from:element.accessibilityChildren() ?? []) {
  if let accessible=child as? any NSAccessibilityProtocol { values += focusVariantAX(accessible) }
 }
 return values
}
extension NativeControlTests {
 @Test func existingVariantConsumesNativeFocusStateWithoutReplacingInputs() async throws {
  try await withNativeApplication(testName:"existingVariantConsumesNativeFocusStateWithoutReplacingInputs") {
   for decorated in [false,true] {
    let source=FocusVariantSource()
    let host=NSHostingView(rootView:FocusVariantScene(source:source,decorated:decorated))
    let window=NSWindow(contentRect:NSRect(x:100,y:100,width:300,height:160),styleMask:[.titled],backing:.buffered,defer:false)
    window.isReleasedWhenClosed=false;window.contentView=host;window.makeKeyAndOrderFront(nil)
    defer { window.close() }
    @MainActor func settle() async throws {
     host.layoutSubtreeIfNeeded();try await Task.sleep(for:.milliseconds(100));host.layoutSubtreeIfNeeded()
    }
    try await settle()
    // Initialize only this process's lazy native accessibility bridge.
    let processID=ProcessInfo.processInfo.processIdentifier
    let axStatus=await Task.detached {
     let application=AXUIElementCreateApplication(processID)
     AXUIElementSetMessagingTimeout(application,1)
     var windows:CFTypeRef?
     return AXUIElementCopyAttributeValue(application,kAXWindowsAttribute as CFString,&windows).rawValue
    }.value
    try #require(axStatus==0)
    let field=try #require(focusVariantViews(host).compactMap { $0 as? NSTextField }.first)
    source.target=0;try await settle()
    try #require(source.focused==0)
    try #require(source.matches[0]==decorated && source.matches[1]==false)
    let fieldEditor=try #require(field.currentEditor() as? NSTextView)
    try #require(window.firstResponder === fieldEditor)
    fieldEditor.setSelectedRange(NSRange(location:2,length:3))
    fieldEditor.setMarkedText("日本語",selectedRange:NSRange(location:1,length:1),replacementRange:fieldEditor.selectedRange())
    let marked=fieldEditor.markedRange();let selection=fieldEditor.selectedRange()
    try await settle()
    try #require(field.currentEditor() === fieldEditor)
    try #require(fieldEditor.markedRange()==marked && marked.location != NSNotFound)
    try #require(fieldEditor.selectedRange()==selection)
    let exposed=focusVariantAX(window).filter {
     guard let element=$0 as? any NSAccessibilityProtocol else { return false }
     return element.accessibilityRole() == .textField || element.accessibilityRole() == .textArea
    }
    try #require(exposed.count >= 2, "Expected actual native field/editor AX controls")
    source.target=1;try await settle()
    try #require(source.focused==1)
    try #require(source.matches[0]==false && source.matches[1]==decorated)
    let textEditor=try #require(window.firstResponder as? NSTextView)
    try #require(textEditor !== fieldEditor)
    textEditor.setSelectedRange(NSRange(location:1,length:2))
    textEditor.setMarkedText("入力",selectedRange:NSRange(location:1,length:1),replacementRange:textEditor.selectedRange())
    let editorMarked=textEditor.markedRange();let editorSelection=textEditor.selectedRange()
    try await settle()
    try #require(window.firstResponder === textEditor)
    try #require(textEditor.markedRange()==editorMarked && editorMarked.location != NSNotFound)
    try #require(textEditor.selectedRange()==editorSelection)
    try #require(focusVariantViews(host).contains { $0 === field })
    let after=focusVariantAX(window)
    try #require(exposed.allSatisfy { original in after.contains { $0 === original } })
    source.target=nil;try await settle()
    try #require(source.focused==nil)
    try #require(source.matches[0]==false && source.matches[1]==false)
   }
  }
 }
}
#endif
