import SwiftUI
import Testing
@testable import swiftui
#if os(macOS)
import AppKit
import Combine
@MainActor private final class EnabledState:ObservableObject {
 @Published var active=true
 @Published var text="native"
 var disabledMatch=false
 var enabledMatch=false
}
private struct EnabledScene:View {
 @ObservedObject var state:EnabledState
 var body:some View {
  TextField("",text:$state.text).textFieldStyle(.plain)
   .enabled { field,match in let _ = { state.enabledMatch=match }(); return field.opacity(match ? 1 : 0.8) }
   .disabled { field,match in let _ = { state.disabledMatch=match }(); return field.padding(match ? 2 : 0) }
   .disabled(!state.active).frame(width:180,height:40)
 }
}
@Suite(.serialized) @MainActor struct EnabledVariantTests {
 @Test func nativeEnabledEnvironmentKeepsTheControlAcrossAvailabilityChanges() async throws {
  _ = NSApplication.shared
  let state=EnabledState();let host=NSHostingView(rootView:EnabledScene(state:state))
  let window=NSWindow(contentRect:NSRect(x:0,y:0,width:200,height:60),styleMask:[.titled],backing:.buffered,defer:false)
  window.isReleasedWhenClosed=false;window.contentView=host;window.makeKeyAndOrderFront(nil)
  defer { window.close() }
  func settle() async throws { host.layoutSubtreeIfNeeded();try await Task.sleep(for:.milliseconds(100));host.layoutSubtreeIfNeeded() }
  func fields(_ view:NSView)->[NSTextField] { (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields) }
  try await settle();let field=try #require(fields(host).first)
  try #require(state.enabledMatch && !state.disabledMatch);try #require(field.isEnabled)
  try #require(window.makeFirstResponder(field));let editor=try #require(field.currentEditor())
  editor.selectedRange=NSRange(location:1,length:3)
  let originalSelection=editor.selectedRange
  // A native disabled transition may end editing; variants must match that control behavior.
  state.active=false;try await settle()
  try #require(fields(host).first === field);try #require(!field.isEnabled)
  try #require(!state.enabledMatch && state.disabledMatch);try #require(state.text=="native")
  state.active=true;try await settle()
  try #require(fields(host).first === field);try #require(field.isEnabled)
  try #require(state.enabledMatch && !state.disabledMatch)
  try #require(window.makeFirstResponder(field));let restored=try #require(field.currentEditor() as? NSTextView)
  restored.selectedRange=originalSelection
  restored.insertText("X",replacementRange:originalSelection)
  try #require(state.text=="nXve")
 }
 @Test func disabledVariantsKeepNativeButtonActionSuppression() async throws {
  try await withNativeApplication(testName: "disabledVariantsKeepNativeButtonActionSuppression") {
  _ = NSApplication.shared
  for decorated in [false,true] {
   let state=EnabledState();var clicks=0
   struct ButtonScene:View {
    @ObservedObject var state:EnabledState
    let decorated:Bool;let action:()->Void
    var body:some View {
     let button=Button("Native",action:action).buttonStyle(.bordered).frame(width:100,height:40)
     Group {
      if decorated {
       button.disabled { view,match in view.opacity(match ? 0.8 : 1) }
        .enabled { view,match in view.padding(match ? 0 : 2) }
      } else { button }
     }.disabled(!state.active).frame(width:140,height:70)
    }
   }
   let host=NSHostingView(rootView:ButtonScene(state:state,decorated:decorated) { clicks+=1 })
   let window=NSWindow(contentRect:NSRect(x:0,y:0,width:140,height:70),styleMask:[.titled],backing:.buffered,defer:false)
   window.isReleasedWhenClosed=false;window.contentView=host;window.makeKeyAndOrderFront(nil)
   defer { window.close() }
   @MainActor func click() async throws {
    host.layoutSubtreeIfNeeded();try await Task.sleep(for:.milliseconds(80))
    let point=host.convert(NSPoint(x:70,y:35),to:nil)
    let time=ProcessInfo.processInfo.systemUptime
    let down=try #require(NSEvent.mouseEvent(with:.leftMouseDown,location:point,modifierFlags:[],timestamp:time,windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1))
    let up=try #require(NSEvent.mouseEvent(with:.leftMouseUp,location:point,modifierFlags:[],timestamp:time+0.01,windowNumber:window.windowNumber,context:nil,eventNumber:2,clickCount:1,pressure:0))
    // Native NSButton mouse tracking synchronously consumes its queued mouse-up.
    NSApplication.shared.postEvent(up,atStart:true)
    NSApplication.shared.sendEvent(down)
    while let pending=NSApplication.shared.nextEvent(matching:.leftMouseUp,until:.distantPast,inMode:.default,dequeue:true) { window.sendEvent(pending) }

   }
   try await click();try #require(clicks==1)
   state.active=false;try await click();try #require(clicks==1)
   state.active=true;try await click();try #require(clicks==2)
  }
  }
 }

}
#endif
