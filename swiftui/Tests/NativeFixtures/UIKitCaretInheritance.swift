// Standalone UIKit app: parent/nested caret declarations, three original inputs, and retained CJK state.
// Compile this fixture separately against the actual enable-testing swiftui module.
// Catalyst verifies native state/property behavior; hidden zero-sized cursors do not prove drawing.
#if os(iOS) || os(visionOS)
import UIKit
import SwiftUI
import Darwin
import swiftui
@MainActor final class CaretUIState:ObservableObject {
 @Published var first="Original first"
 @Published var second="Original second"
 @Published var editor="Original editor"
 @Published var parent=false
 @Published var child=false
 @Published var alternate=false
}
struct CaretUIRoot:View {
 @ObservedObject var state:CaretUIState
 var body:some View {
  VStack {
   TextField("",text:$state.first).textFieldStyle(.plain).caret(Color(.sRGB,red:0,green:0,blue:1),state.child)
   TextField("",text:$state.second).textFieldStyle(.plain)
   TextEditor(text:$state.editor).frame(height:80)
  }.font(.system(size:24)).frame(width:360,height:220)
   .caret(Color(.sRGB,red:state.alternate ? 0:1,green:state.alternate ? 1:0,blue:0),state.parent)
 }
}
@MainActor func check(_ condition:@autoclosure()->Bool,_ message:String) {if !condition(){print("FAIL",message);fflush(stdout);exit(1)}}
@MainActor func views(_ v:UIView)->[UIView] {[v]+v.subviews.flatMap(views)}
@MainActor func selectionDisplay(_ input:UIView)->UITextSelectionDisplayInteraction {
 let matches=views(input).flatMap(\.interactions).compactMap{$0 as? UITextSelectionDisplayInteraction}.filter{($0.textInput as AnyObject?) === input}
 check(matches.count==1,"unique existing public display");return matches[0]
}
@MainActor func positions(_ input:any UITextInput,_ range:UITextRange?)->NSRange? {
 guard let range else{return nil}
 let start=input.offset(from:input.beginningOfDocument,to:range.start)
 return NSRange(location:start,length:input.offset(from:range.start,to:range.end))
}
@MainActor func color(_ value:UIColor?,_ expected:(CGFloat,CGFloat,CGFloat),traits:UITraitCollection) {
 guard let value else{check(false,"missing native cursor tint");return}
 var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
 check(value.resolvedColor(with:traits).getRed(&r,green:&g,blue:&b,alpha:&a),"convert actual native tint")
 check(abs(r-expected.0)<0.001 && abs(g-expected.1)<0.001 && abs(b-expected.2)<0.001 && abs(a-1)<0.001,"requested native cursor tint \(r),\(g),\(b),\(a)")
}
@main final class CaretUIApp:UIResponder,UIApplicationDelegate {
 var window:UIWindow?
 func application(_ app:UIApplication,didFinishLaunchingWithOptions options:[UIApplication.LaunchOptionsKey:Any]?=nil)->Bool {
  print("APPLICATION_DID_FINISH");fflush(stdout)
  let state=CaretUIState(),host=UIHostingController(rootView:CaretUIRoot(state:state))
  let window=UIWindow(frame:CGRect(x:0,y:0,width:420,height:300));window.rootViewController=host;self.window=window;window.makeKeyAndVisible()
  Task { @MainActor in
   print("PROPERTY_TASK_ENTERED");fflush(stdout)
   @MainActor func settle() async {host.view.setNeedsLayout();host.view.layoutIfNeeded();try? await Task.sleep(for:.milliseconds(90));host.view.layoutIfNeeded()}
   await settle()
   print("INITIAL_SETTLE_COMPLETE");fflush(stdout)
   guard let first=views(host.view).compactMap({$0 as? UITextField}).first(where:{$0.text==state.first}),let second=views(host.view).compactMap({$0 as? UITextField}).first(where:{$0.text==state.second}),let editor=views(host.view).compactMap({$0 as? UITextView}).first(where:{$0.text==state.editor}) else {check(false,"original SwiftUI native inputs");return}
   let inputs:[UIView & UITextInput]=[first,second,editor]
   var originals:[ObjectIdentifier:UIColor]=[:]
   var accents:[ObjectIdentifier:(UIColor?,UIColor?,[UIColor?])]=[:]
   for input in inputs {
    check(input.becomeFirstResponder(),"native focus baseline");await settle()
    let display=selectionDisplay(input)
    originals[ObjectIdentifier(input)]=display.cursorView.tintColor
    accents[ObjectIdentifier(input)]=(input.tintColor,display.highlightView.tintColor,display.handleViews.map{$0.tintColor})
   }
   for phase in 0..<5 {
    state.parent=phase != 2 && phase != 3;state.child=phase==1 || phase==2 || phase==4;state.alternate=phase==4
    await settle()
    for (index,input) in inputs.enumerated() {
     check(input.becomeFirstResponder(),"native focus phase \(phase):\(index)");await settle()
     let display=selectionDisplay(input),snapshot=accents[ObjectIdentifier(input)]!
     check(input.tintColor==snapshot.0 && display.highlightView.tintColor==snapshot.1 && zip(display.handleViews,snapshot.2).allSatisfy({$0.0.tintColor==$0.1}),"selection accents preserved")
     if index==0 && state.child {color(display.cursorView.tintColor,(0,0,1),traits:input.traitCollection)}
     else if state.parent {color(display.cursorView.tintColor,state.alternate ? (0,1,0):(1,0,0),traits:input.traitCollection)}
     else {check(display.cursorView.tintColor==originals[ObjectIdentifier(input)],"native tint restored")}
     check(views(host.view).contains(where:{$0 === input}),"original native input remains")
     print("PHASE",phase,"input",index,"color",display.cursorView.tintColor as Any,"cursorFrame",display.cursorView.frame,"hidden",display.cursorView.isHidden)
    }
   }
   check(second.becomeFirstResponder(),"native composition focus");await settle()
   let start=second.position(from:second.beginningOfDocument,offset:1)!,end=second.position(from:start,offset:2)!
   second.selectedTextRange=second.textRange(from:start,to:end)
   second.setMarkedText("日本語",selectedRange:NSRange(location:1,length:1))
   check(second.markedTextRange != nil,"actual native marked range positive")
   let marked=positions(second,second.markedTextRange),selected=positions(second,second.selectedTextRange),text=second.text
   for active in [false,true,false] {
    state.parent=active;await settle()
    check(second.isFirstResponder && positions(second,second.markedTextRange)==marked && positions(second,second.selectedTextRange)==selected && second.text==text,"original CJK focus/selection/source")
    check(views(host.view).contains(where:{$0 === second}) && views(host.view).contains(where:{$0 === editor}),"no replacement during composition")
   }
   print("UIKIT_SWIFTUI_CARET_PROPERTY_COMPLETE glyphProven=false")
   window.isHidden=true;self.window=nil;fflush(stdout);exit(0)
  }
  DispatchQueue.global().asyncAfter(deadline:.now()+15){print("FAIL watchdog");fflush(stdout);exit(2)}
  return true
 }
}

#endif
