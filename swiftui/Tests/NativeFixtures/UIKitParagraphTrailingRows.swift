// Standalone UIKit/Catalyst native fixture; compares original native controls and preserves their input state.
import UIKit
import SwiftUI
import Combine
import Darwin
@testable import swiftui
@MainActor final class Sample:ObservableObject {
 @Published var value=AttributedString("x")
 @Published var font=Font.system(size:24)
 @Published var height:AttributedString.LineHeight?
}
struct SampleRoot:View {
 @ObservedObject var state:Sample
 var body:some View { TextEditor(text:$state.value).font(state.font).lineHeight(state.height).frame(width:220,height:100) }
}
@MainActor func all(_ v:UIView)->[UIView] {[v]+v.subviews.flatMap(all)}
@MainActor func report(_ host:UIHostingController<SampleRoot>,phase:String) {
 let editors=all(host.view).compactMap{$0 as? UITextView}
 print("SAMPLE phase=\(phase) editorCount=\(editors.count) subviews=\(host.view.subviews.count) windowNil=\(host.view.window == nil)")
 for editor in editors {
  let length=editor.attributedText?.length ?? 0
  let paragraph=length>0 ? editor.attributedText.attribute(.paragraphStyle,at:0,effectiveRange:nil) as? NSParagraphStyle : nil
  print("SAMPLE_EDITOR length=\(length) windowNil=\(editor.window == nil) paragraph=\(paragraph != nil) min=\(paragraph?.minimumLineHeight ?? -1) max=\(paragraph?.maximumLineHeight ?? -1) tk2=\(editor.textLayoutManager != nil)")
 }
}
struct NativeRow: Sendable { let range:NSRange;let height:CGFloat;let baseline:CGFloat }
final class NativeRows: NSObject,NSLayoutManagerDelegate {
 let rows:[NativeRow]
 let extra:NativeRow?
 @MainActor init(source:NSAttributedString,width:CGFloat) {
  let reference=UITextView(usingTextLayoutManager:true)
  reference.frame=CGRect(x:0,y:0,width:width,height:1);reference.textContainerInset = .zero
  reference.textContainer.widthTracksTextView=false;reference.textContainer.heightTracksTextView=false
  reference.textContainer.size=CGSize(width:width,height:CGFloat.greatestFiniteMagnitude);reference.textContainer.lineFragmentPadding=0
  reference.font=source.attribute(.font,at:source.length-1,effectiveRange:nil) as? UIFont
  reference.attributedText=source;reference.typingAttributes=source.attributes(at:source.length-1,effectiveRange:nil)
  reference.layoutIfNeeded()
  let layout=reference.textLayoutManager!,content=layout.textContentManager!
  layout.ensureLayout(for:content.documentRange)
  var rows:[NativeRow]=[];var extra:NativeRow?
  layout.enumerateTextLayoutFragments(from:nil,options:[.ensuresLayout,.ensuresExtraLineFragment]) { fragment in
   guard let range=fragment.textElement?.elementRange else {return false}
   let offset=content.offset(from:content.documentRange.location,to:range.location)
   for line in fragment.textLineFragments {
    let row=NativeRow(range:NSRange(location:offset+line.characterRange.location,length:line.characterRange.length),height:line.typographicBounds.height,baseline:line.glyphOrigin.y)
    if row.range.length>0 {rows.append(row)} else {extra=row}
   };return true
  }
  withExtendedLifetime(reference) {}
  self.rows=rows;self.extra=extra
 }
 func layoutManager(_ manager:NSLayoutManager,shouldSetLineFragmentRect rect:UnsafeMutablePointer<CGRect>,lineFragmentUsedRect used:UnsafeMutablePointer<CGRect>,baselineOffset:UnsafeMutablePointer<CGFloat>,in container:NSTextContainer,forGlyphRange glyphs:NSRange)->Bool {
  let range=manager.characterRange(forGlyphRange:glyphs,actualGlyphRange:nil)
  guard let row=rows.first(where:{$0.range==range}) else {print("MISMATCH \(range)");return false}
  rect.pointee.size.height=row.height;used.pointee.size.height=row.height;baselineOffset.pointee=row.baseline
  return true
 }
}
func check(_ condition:Bool,_ message:String) {if !condition {print("FAIL \(message)");exit(1)}}
@main @MainActor final class Delegate:UIResponder,UIApplicationDelegate {
 var window:UIWindow?
 func application(_ application:UIApplication,didFinishLaunchingWithOptions options:[UIApplication.LaunchOptionsKey:Any]?=nil)->Bool {
  setbuf(stdout,nil)
  DispatchQueue.global().asyncAfter(deadline:.now()+15) {print("FAIL watchdog");exit(2)}
  Task { @MainActor in
   let state=Sample();let reference=UIHostingController(rootView:SampleRoot(state:state))
   let window=UIWindow(frame:CGRect(x:0,y:0,width:320,height:240));self.window=window;window.rootViewController=reference;window.makeKeyAndVisible()
   try? await Task.sleep(for:.milliseconds(100));reference.view.layoutIfNeeded()
   guard let original=all(reference.view).compactMap({$0 as? UITextView}).first,let originalManager=original.textLayoutManager else {print("FAIL original TK2 positive");exit(1)}
   check(original.becomeFirstResponder(),"original focus positive")
   original.setMarkedText("仮",selectedRange:NSRange(location:1,length:0))
   let originalText=original.text,originalSelection=original.selectedRange
   let originalMarked=original.markedTextRange.map {NSRange(location:original.offset(from:original.beginningOfDocument,to:$0.start),length:original.offset(from:$0.start,to:$0.end))}
   check(originalMarked != nil,"original CJK positive")
   let resolver=TWEditorParagraphResolver();var count=0
   for height:AttributedString.LineHeight? in [nil,.exact(points:64),.multiple(factor:1.5),.multiple(factor:1),.multiple(factor:0.5),.exact(points:16),.exact(points:0),.multiple(factor:0)] {
    for mixed in [false,true] {
     guard let paragraph=resolver.resolve(.default,font:UIFont.systemFont(ofSize:24),height:height) else {print("FAIL resolver");exit(1)}
     for text in ["one\n", "one\n\nthree\n", "\n"] {
     let source=NSMutableAttributedString(string:text,attributes:[.font:UIFont.systemFont(ofSize:24),.paragraphStyle:paragraph,.twNativeModernLineHeight:true])
     if mixed {source.addAttribute(.font,value:UIFont.systemFont(ofSize:60),range:NSRange(location:0,length:min(3,source.length)))}
     let canonical=NativeRows(source:source,width:180)
     guard let geometry=TWUIKitParagraphLineGeometry(source:source,width:180) else {print("FAIL actual helper inactive");exit(1)}
     check(geometry.lines.allSatisfy{$0.modern},"actual helper silently fell back from native row")
     check(canonical.extra != nil,"native trailing extra line positive")
     for budget in [10.0,72.0,108.0] {
      let storage=NSTextStorage(attributedString:source);let manager=TWUIKitParagraphLayoutManager();manager.nativeLineGeometry=geometry;manager.delegate=geometry;storage.addLayoutManager(manager)
      var actual:[(NSRange,CGFloat,CGFloat)]=[]
      for _ in 0..<(source.length+2) {
       let box=TWUIKitParagraphTextContainer(size:.zero);box.lineFragmentPadding=0;box.configure(width:180,height:budget,geometry:geometry);manager.addTextContainer(box);manager.ensureLayout(for:box)
       let glyphs=manager.glyphRange(for:box)
       if glyphs.length==0 {break}
       manager.enumerateLineFragments(forGlyphRange:glyphs) { rect,_,_,range,_ in
        actual.append((manager.characterRange(forGlyphRange:range,actualGlyphRange:nil),rect.height,manager.location(forGlyphAt:range.location).y))
       }
       if NSMaxRange(manager.characterRange(forGlyphRange:glyphs,actualGlyphRange:nil))==source.length && manager.extraLineFragmentTextContainer != nil {break}
      }
      print("EXTRA height=\(manager.extraLineFragmentRect.height) used=\(manager.extraLineFragmentUsedRect.height) native=\(canonical.extra?.height ?? -1) budget=\(budget) sourceUTF16=\(source.length) heightRule=\(String(describing:height))")
      check(manager.extraLineFragmentTextContainer != nil && manager.extraLineFragmentRect.height==canonical.extra?.height,"trailing extra-line height")
      let extraRect=manager.extraLineFragmentRect
      check(extraRect.minY==0 || extraRect.maxY<=budget,"trailing extra line exceeds logical column budget")
      check(actual.count==canonical.rows.count,"row count budget=\(budget) actual=\(actual.count)")
      for (a,b) in zip(actual,canonical.rows) {check(a.0==b.range && a.1==b.height && a.2==b.baseline,"native range/height/baseline \(a) != \(b)")}
      count+=1;print("PASS native prefit case=\(count) height=\(String(describing:height)) mixed=\(mixed) budget=\(budget)")
     }
     }
    }
   }
   let currentMarked=original.markedTextRange.map {NSRange(location:original.offset(from:original.beginningOfDocument,to:$0.start),length:original.offset(from:$0.start,to:$0.end))}
   check(window.isKeyWindow && original.isFirstResponder && original.textLayoutManager === originalManager && original.text==originalText && original.selectedRange==originalSelection && currentMarked==originalMarked,"original input/key/TK2 changed")
   check(all(reference.view).contains{$0 === original},"original control replaced")
   print("UIKIT_ACTUAL_HELPER_EXTRA_PASS cases=\(count)");window.isHidden=true;self.window=nil;exit(0)
  };return true
 }
}
