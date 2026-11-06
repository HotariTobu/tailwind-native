// Standalone UIKit/Catalyst native fixture; compares original native controls and preserves their input state.
import UIKit
import SwiftUI
import Darwin
@testable import swiftui
func check(_ value:Bool,_ message:String) {if !value {print("FAIL",message);exit(1)}}
@main @MainActor final class App:UIResponder,UIApplicationDelegate {
 var window:UIWindow?
 func application(_ application:UIApplication,didFinishLaunchingWithOptions options:[UIApplication.LaunchOptionsKey:Any]?=nil)->Bool {
  setbuf(stdout,nil);DispatchQueue.global().asyncAfter(deadline:.now()+15){print("FAIL watchdog");exit(2)}
  Task { @MainActor in
   let root=UIViewController();root.loadViewIfNeeded();let window=UIWindow(frame:CGRect(x:0,y:0,width:320,height:260));self.window=window;window.rootViewController=root
   let original=UITextView(usingTextLayoutManager:true);original.frame=CGRect(x:0,y:0,width:240,height:160);original.text="original";root.view.addSubview(original);window.makeKeyAndVisible()
   check(original.becomeFirstResponder(),"original native focus positive");original.setMarkedText("仮",selectedRange:NSRange(location:1,length:0))
   guard let originalEngine=original.textLayoutManager,let marked=original.markedTextRange else {print("FAIL original native TK2/CJK positive");exit(1)}
   let text=original.text,selection=original.selectedRange
   let markedRange=NSRange(location:original.offset(from:original.beginningOfDocument,to:marked.start),length:original.offset(from:marked.start,to:marked.end))
   let resolver=TWEditorParagraphResolver();var count=0
   for size:CGFloat in [24,60] {for height:AttributedString.LineHeight in [.exact(points:0),.multiple(factor:0)] {for string in ["one\ntwo\ngyp","one\n","\n",""] {
    guard let paragraph=resolver.resolve(.default,font:UIFont.systemFont(ofSize:size),height:height) else {print("FAIL native paragraph positive");exit(1)}
    let source=NSAttributedString(string:string,attributes:[.font:UIFont.systemFont(ofSize:size),.paragraphStyle:paragraph,.twNativeModernLineHeight:true])
    let reference=UITextView(usingTextLayoutManager:true)
    reference.frame=CGRect(x:0,y:0,width:240,height:360);reference.textContainerInset = .zero
    reference.textContainer.lineFragmentPadding=0;reference.textContainer.widthTracksTextView=false;reference.textContainer.heightTracksTextView=false
    reference.textContainer.size=CGSize(width:240,height:CGFloat.greatestFiniteMagnitude)
    reference.font=UIFont.systemFont(ofSize:size);reference.attributedText=source
    reference.typingAttributes=[.font:UIFont.systemFont(ofSize:size),.paragraphStyle:paragraph]
    reference.layoutIfNeeded()
    guard let native=reference.textLayoutManager,let content=native.textContentManager else {check(false,"native text view modern engine");return}
    native.ensureLayout(for:content.documentRange)
    var nativeHeight:CGFloat=0,rows=0
    native.enumerateTextLayoutFragments(from:nil,options:[.ensuresLayout,.ensuresExtraLineFragment]) { fragment in
     nativeHeight=max(nativeHeight,fragment.layoutFragmentFrame.maxY)
     for row in fragment.textLineFragments {check(row.typographicBounds.height==0,"native zero row contract");rows+=1};return true
    }
    check((string.isEmpty || rows>0) && nativeHeight==0 && native.usageBoundsForTextContainer.height==0,"native zero natural height positive")
    for fill:TW.ColumnFill in [.auto,.balance] {
     let plan=twNativeParagraphPlan(source,proposal:ProposedViewSize(width:240,height:nil),count:1,preferredWidth:nil,gap:0,fill:fill)
     print("LOGICAL_ZERO",count,"font",size,"height",height,"source",string.debugDescription,"fill",fill,"native",nativeHeight,"nativeUsage",native.usageBoundsForTextContainer,"actual",plan.size,"columns",plan.columnHeights)
     check(plan.size.height==nativeHeight,"logical natural height differs from native")
     check((string.isEmpty ? plan.columnHeights.isEmpty : !plan.columnHeights.isEmpty) && plan.columnHeights.allSatisfy{$0==0},"zero logical column capacities lost")
     count+=1
    }
   }}}
   let currentMarked=original.markedTextRange.map{NSRange(location:original.offset(from:original.beginningOfDocument,to:$0.start),length:original.offset(from:$0.start,to:$0.end))}
   check(window.isKeyWindow && original.isFirstResponder && original.textLayoutManager === originalEngine && original.text==text && original.selectedRange==selection && currentMarked==markedRange,"original native input changed")
   print("NATIVE_LOGICAL_ZERO_PASS",count);window.isHidden=true;self.window=nil;exit(0)
  };return true
 }
}
