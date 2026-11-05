// Standalone UIKit application fixture; compile against an enable-testing swiftui module.
// The default mode verifies the retained native paragraph control. --zero retains the open zero-height regression.
#if os(iOS) || os(visionOS)
import UIKit
import SwiftUI
import Combine
import Darwin
@testable import swiftui
@MainActor final class EnvironmentSource:ObservableObject {
 @Published var alignment=TextAlignment.leading
 @Published var height:AttributedString.LineHeight?
 @Published var direction=LayoutDirection.leftToRight
}
struct FactoryRoot:View {
 @ObservedObject var source:EnvironmentSource
 var body:some View {
  TW.columns(NSAttributedString(string:"one\ntwo\nthree"),count:1,columnGap:0,fill:.auto)
   .font(.system(size:24)).multilineTextAlignment(strategy:.layoutBased).multilineTextAlignment(source.alignment)
   .lineHeight(source.height).environment(\.layoutDirection,source.direction).frame(width:240,height:240)
 }
}
struct ReferenceRoot:View {
 @State var value=AttributedString("one\ntwo\nthree")
 @ObservedObject var source:EnvironmentSource
 var body:some View {
  TextEditor(text:$value).font(.system(size:24)).multilineTextAlignment(strategy:.layoutBased)
   .multilineTextAlignment(source.alignment).lineHeight(source.height).environment(\.layoutDirection,source.direction).frame(width:240,height:240)
 }
}
@MainActor func descendants(_ view:UIView)->[UIView] { [view]+view.subviews.flatMap(descendants) }
func check(_ condition:Bool,_ message:String) { if !condition { print("FAIL \(message)");fflush(stdout);exit(1) } }
struct Metrics { let alignment:NSTextAlignment;let direction:NSWritingDirection;let lines:[CGRect];let glyphs:[CGPoint] }
@MainActor func metrics(_ storage:NSTextStorage,_ manager:NSLayoutManager,_ container:NSTextContainer)->Metrics {
 let paragraph=storage.attribute(.paragraphStyle,at:0,effectiveRange:nil) as? NSParagraphStyle
 check(paragraph != nil,"native paragraph defaults missing")
 manager.ensureLayout(for:container)
 var lines:[CGRect]=[];var glyphs:[CGPoint]=[]
 manager.enumerateLineFragments(forGlyphRange:manager.glyphRange(for:container)) { rect,_,_,range,_ in
  let glyph=manager.location(forGlyphAt:range.location)
  lines.append(rect);glyphs.append(CGPoint(x:rect.minX+glyph.x,y:rect.minY+glyph.y))
 }
 return Metrics(alignment:paragraph!.alignment,direction:paragraph!.baseWritingDirection,lines:lines,glyphs:glyphs)
}
// Read modern editor geometry without requesting its destructive legacy compatibility manager.
@MainActor func modernMetrics(_ editor:UITextView)->Metrics {
 guard let manager=editor.textLayoutManager else {print("FAIL reference lost native TextKit2 manager");exit(1)}
 guard let paragraph=editor.attributedText.attribute(.paragraphStyle,at:0,effectiveRange:nil) as? NSParagraphStyle else {print("FAIL native reference paragraph missing");exit(1)}
 if let range=manager.textContentManager?.documentRange {manager.ensureLayout(for:range)}
 var lines:[CGRect]=[];var glyphs:[CGPoint]=[]
 manager.enumerateTextLayoutFragments(from:nil,options:[.ensuresLayout]) { fragment in
  for line in fragment.textLineFragments where line.characterRange.length>0 {
   let origin=fragment.layoutFragmentFrame.origin
   // Native line X already carries paragraph alignment; fragment X is its aggregate usage bound.
   let rect=line.typographicBounds.offsetBy(dx:0,dy:origin.y)
   let glyph=CGPoint(x:rect.minX+line.glyphOrigin.x,y:rect.minY+line.glyphOrigin.y)
   let character=line.locationForCharacter(at:line.characterRange.location)
   check(glyph.x==character.x && glyph.y==origin.y+character.y,"native public character-location coordinate regression")
   lines.append(rect)
   glyphs.append(glyph)
  }
  return true
 }
 check(editor.textLayoutManager === manager,"reference TextKit2 engine changed")
 return Metrics(alignment:paragraph.alignment,direction:paragraph.baseWritingDirection,lines:lines,glyphs:glyphs)
}
@MainActor func settle<C:View>(_ controller:UIHostingController<C>) async {
 controller.view.setNeedsLayout();controller.view.layoutIfNeeded()
 try? await Task.sleep(for:.milliseconds(30))
 controller.view.setNeedsLayout();controller.view.layoutIfNeeded()
}
@main @MainActor final class Delegate:UIResponder,UIApplicationDelegate {
 var window:UIWindow?
 func application(_ application:UIApplication,didFinishLaunchingWithOptions options:[UIApplication.LaunchOptionsKey:Any]?=nil)->Bool {
  setbuf(stdout,nil);print("BOOT owned UIKit window oracle")
  DispatchQueue.global().asyncAfter(deadline:.now()+15) { print("FAIL watchdog");exit(2) }
  Task { @MainActor in
   let source=EnvironmentSource();let host=UIHostingController(rootView:FactoryRoot(source:source))
   let parent=UIViewController();let window=UIWindow(frame:CGRect(x:0,y:0,width:600,height:320))
   window.rootViewController=parent;self.window=window
   parent.addChild(host);host.loadViewIfNeeded();parent.view.addSubview(host.view);host.didMove(toParent:parent)
   host.view.frame=CGRect(x:20,y:20,width:240,height:240)
   let reference=UIHostingController(rootView:ReferenceRoot(source:source))
   parent.addChild(reference);reference.loadViewIfNeeded();parent.view.addSubview(reference.view);reference.didMove(toParent:parent)
   reference.view.frame=CGRect(x:300,y:20,width:240,height:240)
   window.makeKeyAndVisible();await settle(host);await settle(reference)
   print("WINDOW key=\(window.isKeyWindow) appState=\(application.applicationState.rawValue)")
   guard let native=descendants(host.view).compactMap({$0 as? TWNativeParagraphUIKitView}).first else { print("FAIL factory native view absent");exit(1) }
   check(native.window === window && window.isKeyWindow,"native window positive absent")
   check(native.becomeFirstResponder(),"readonly focus rejected")
   let originalInteraction=native.interaction
   guard let start=native.position(from:native.beginningOfDocument,offset:1),let end=native.position(from:native.beginningOfDocument,offset:4),let selection=native.textRange(from:start,to:end) else { print("FAIL native selection range");exit(1) }
   native.selectedTextRange=selection
   var count=0
   for direction in [LayoutDirection.leftToRight,.rightToLeft] {
    for alignment in [TextAlignment.leading,.center,.trailing] {
     let heights:[AttributedString.LineHeight?] = CommandLine.arguments.contains("--zero")
      ? [.exact(points:0)] : [nil,.exact(points:64),.multiple(factor:1.5)]
     for height in heights {
      source.direction=direction;source.alignment=alignment;source.height=height;await settle(host)
      check(descendants(host.view).contains {$0 === native},"native control replaced")
      check(native.interaction === originalInteraction && native.isEditable == false,"readonly native interaction changed")
      guard let range=native.selectedTextRange else {print("FAIL selection lost");exit(1)}
      check(native.offset(from:native.beginningOfDocument,to:range.start)==1 && native.offset(from:native.beginningOfDocument,to:range.end)==4,"selected range changed")
      guard let container=native.containers.first else {print("FAIL NoWindow native container not installed");exit(1)}
      let actual=metrics(native.storage,native.manager,container)
      await settle(reference)
      guard let editor=descendants(reference.view).compactMap({$0 as? UITextView}).first else {print("FAIL reference text view absent");exit(1)}
      editor.textContainerInset = .zero;editor.textContainer.lineFragmentPadding=0
      let expected=modernMetrics(editor)
      check(actual.alignment==expected.alignment && actual.direction==expected.direction,"paragraph alignment/direction mismatch")
      check(actual.lines.count==3 && expected.lines.count==3,"line count mismatch")
      for (a,b) in zip(actual.lines,expected.lines) {check(abs(a.minY-b.minY)<0.001 && abs(a.height-b.height)<0.001,"line metrics mismatch \(a) vs \(b)")}
      for (a,b) in zip(actual.glyphs,expected.glyphs) {check(abs(a.x-b.x)<0.001 && abs(a.y-b.y)<0.001,"glyph mismatch \(a) vs \(b)")}
      check(editor.window === window && native.window === window,"native window identity changed")
      check(native.isFirstResponder,"readonly first responder changed")
      count+=1;print("PASS case=\(count) direction=\(direction) alignment=\(alignment) height=\(String(describing:height))")
     }
    }
   }
   let explicit=NSMutableParagraphStyle();explicit.alignment = .right;explicit.minimumLineHeight=41;explicit.maximumLineHeight=41;explicit.firstLineHeadIndent=7
   let authored=NSMutableAttributedString(string:"explicit\ninherited")
   authored.addAttributes([.paragraphStyle:explicit,.font:UIFont.boldSystemFont(ofSize:32),.foregroundColor:UIColor.red],range:NSRange(location:0,length:9))
   let before=NSAttributedString(attributedString:authored)
   let fallback=native.storage.attribute(.paragraphStyle,at:0,effectiveRange:nil) as? NSParagraphStyle
   let filled=twNativeParagraphSource(authored,font:UIFont.systemFont(ofSize:24),foreground:.blue,paragraph:fallback)
   check(authored.isEqual(to:before),"authored source mutated")
   check((filled.attribute(.paragraphStyle,at:0,effectiveRange:nil) as? NSParagraphStyle)?.isEqual(explicit)==true,"explicit native paragraph changed")
   check((filled.attribute(.font,at:0,effectiveRange:nil) as? UIFont)==UIFont.boldSystemFont(ofSize:32),"explicit native font changed")
   check((filled.attribute(.foregroundColor,at:0,effectiveRange:nil) as? UIColor)==UIColor.red,"explicit native color changed")
   check((filled.attribute(.paragraphStyle,at:9,effectiveRange:nil) as? NSParagraphStyle)?.isEqual(fallback)==true,"missing paragraph default absent")
   print("PASS explicit native paragraph/font/color preserved; source unchanged")
   print("NATIVE_UIKIT_PARAGRAPH_ENV_PASS cases=\(count) sameControl=true sameInteraction=true selection=1:4 focus=true windows=1")
   window.isHidden=true;self.window=nil
   exit(0)
  }
  return true
 }
}

#endif
