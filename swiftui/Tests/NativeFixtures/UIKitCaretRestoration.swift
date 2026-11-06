// Standalone UIKit app: native inherited/explicit tint restoration, standard cursor blinking, and retained CJK state.
// Compile this fixture separately against the actual enable-testing swiftui module.
// Catalyst verifies native state/property behavior; hidden zero-sized cursors do not prove drawing.
#if os(iOS) || os(visionOS)
import UIKit
import Darwin
@testable import swiftui

@MainActor func require(_ condition:@autoclosure()->Bool,_ message:String){if !condition(){print("FAIL",message);fflush(stdout);exit(1)}}
@MainActor func descendants(_ view:UIView)->[UIView]{[view]+view.subviews.flatMap(descendants)}
@MainActor func display(_ field:UITextField)->UITextSelectionDisplayInteraction {
 let matches=descendants(field).flatMap(\.interactions).compactMap{$0 as? UITextSelectionDisplayInteraction}.filter{($0.textInput as AnyObject?) === field}
 require(matches.count==1,"original display positive");return matches[0]
}
@main final class TintApp:UIResponder,UIApplicationDelegate {
 var window:UIWindow?
 func application(_ application:UIApplication,didFinishLaunchingWithOptions options:[UIApplication.LaunchOptionsKey:Any]?=nil)->Bool {
  let root=UIViewController(),window=UIWindow(frame:CGRect(x:0,y:0,width:420,height:300));window.rootViewController=root;self.window=window;window.makeKeyAndVisible()
  Task { @MainActor in
   @MainActor func settle() async {root.view.layoutIfNeeded();try? await Task.sleep(for:.milliseconds(90));root.view.layoutIfNeeded()}
   for explicit in [false,true] {
    let parent=UIView(frame:CGRect(x:20,y:40,width:360,height:80));parent.tintColor = .blue;root.view.addSubview(parent)
    let baseline=UITextField(frame:CGRect(x:0,y:0,width:160,height:40)),candidate=UITextField(frame:CGRect(x:180,y:0,width:160,height:40))
    baseline.text="Native baseline";candidate.text="Owned original";parent.addSubview(baseline);parent.addSubview(candidate)
    require(baseline.becomeFirstResponder(),"baseline first responder");await settle();let nativeCursor=display(baseline).cursorView
    require(candidate.becomeFirstResponder(),"candidate first responder");await settle();let ownedCursor=display(candidate).cursorView
    if explicit {nativeCursor.tintColor = .purple;ownedCursor.tintColor = .purple} else {nativeCursor.tintColor=nil;ownedCursor.tintColor=nil}
    await settle();require(nativeCursor.tintColor==ownedCursor.tintColor,"independent native initial tint")
    let selection=display(candidate),highlight=display(candidate).highlightView,handles=display(candidate).handleViews
    let source=candidate.text,range=candidate.selectedTextRange.map{NSRange(location:candidate.offset(from:candidate.beginningOfDocument,to:$0.start),length:candidate.offset(from:$0.start,to:$0.end))}
    let owner=TWViewCaretOwner();owner.update(editor:nil,field:candidate,color:.red,active:true)
    let custom=selection.cursorView
    selection.setNeedsSelectionUpdate();selection.layoutManagedSubviews();await settle()
    require(selection.cursorView === custom && (selection.textInput as AnyObject?) === candidate,"public managed custom cursor ownership")
    require(custom.tintColor == .red,"owned standard cursor red")
    require(custom.isBlinking==ownedCursor.isBlinking,"native-managed standard cursor blinking parity")
    print("ACTIVE_BLINK",custom.isBlinking,"native",ownedCursor.isBlinking)
    parent.tintColor = .green;await settle();require(custom.tintColor == .red,"active override after inherited tint change")
    owner.restore()
    selection.setNeedsSelectionUpdate();selection.layoutManagedSubviews();await settle()
    require(selection.cursorView === ownedCursor,"original unmanaged cursor restored by identity")
    require(selection.highlightView === highlight && zip(selection.handleViews,handles).allSatisfy{$0.0 === $0.1},"original highlight/handles retained")
    require(candidate.text==source && candidate.selectedTextRange.map{NSRange(location:candidate.offset(from:candidate.beginningOfDocument,to:$0.start),length:candidate.offset(from:$0.start,to:$0.end))}==range,"source/native selection retained")
    print("RESTORE",explicit,"native",nativeCursor.tintColor as Any,"owned",ownedCursor.tintColor as Any,"originalFrame",ownedCursor.frame,"hidden",ownedCursor.isHidden,"blinking",ownedCursor.isBlinking,"customFrame",custom.frame)
    require(ownedCursor.tintColor==nativeCursor.tintColor,"inactive native restoration after parent theme change explicit=\(explicit)")
    parent.tintColor = .orange;await settle()
    require(ownedCursor.tintColor==nativeCursor.tintColor,"future inherited tint behavior explicit=\(explicit)")
    require(candidate.isFirstResponder && display(candidate).cursorView === ownedCursor,"original input/cursor identity")
    candidate.setMarkedText("日本語",selectedRange:NSRange(location:1,length:1))
    require(candidate.markedTextRange != nil,"native CJK marked positive")
    let marked=candidate.markedTextRange.map{NSRange(location:candidate.offset(from:candidate.beginningOfDocument,to:$0.start),length:candidate.offset(from:$0.start,to:$0.end))},composed=candidate.text
    owner.update(editor:nil,field:candidate,color:.red,active:true);selection.setNeedsSelectionUpdate();selection.layoutManagedSubviews();await settle()
    owner.restore();selection.setNeedsSelectionUpdate();selection.layoutManagedSubviews();await settle()
    require(candidate.isFirstResponder && candidate.text==composed && candidate.markedTextRange.map{NSRange(location:candidate.offset(from:candidate.beginningOfDocument,to:$0.start),length:candidate.offset(from:$0.start,to:$0.end))}==marked,"original CJK state survives managed cursor ownership")
    parent.removeFromSuperview()
   }
   print("PRODUCT_OWNED_CURSOR_RESTORATION_COMPLETE glyphProven=false");window.isHidden=true;self.window=nil;fflush(stdout);exit(0)
  }
  DispatchQueue.global().asyncAfter(deadline:.now()+10){exit(2)}
  return true
 }
}

#endif
