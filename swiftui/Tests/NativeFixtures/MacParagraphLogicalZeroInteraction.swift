// Standalone native fixture. Modes: default, --overlap, --positive, --left-shadow, --no-hit.
// Requires its own active/key window. Drag events go through that native window.
import AppKit
import SwiftUI
@testable import swiftui
@MainActor struct AdapterRoot:View {
 let source:NSAttributedString
 let height:CGFloat
 var body:some View {ZStack(alignment:.topLeading) {Color.white;TW.columns(source,count:1,columnGap:0,fill:.auto).font(.system(size:24)).lineHeight(.exact(points:height)).allowsHitTesting(!CommandLine.arguments.contains("--no-hit")).frame(width:240,alignment:.topLeading).fixedSize(horizontal:false,vertical:true).offset(x:100,y:100)}.frame(width:760,height:480)}
}
@MainActor final class Root:NSView {override var isFlipped:Bool {true};override func draw(_ dirty:NSRect) {NSColor.white.setFill();bounds.fill()}}
@MainActor func descendants(_ view:NSView)->[NSView] {[view]+view.subviews.flatMap(descendants)}
func require(_ condition:Bool,_ message:String) {if !condition {print("FAIL",message);exit(1)}}
@MainActor struct Proof {
 static func runBody() async {
 let app=NSApplication.shared
 let lineHeight:CGFloat = CommandLine.arguments.contains("--positive") ? 24 : (CommandLine.arguments.contains("--overlap") ? 12 : 0)
 let root=Root(frame:CGRect(x:0,y:0,width:760,height:600)),window=NSWindow(contentRect:CGRect(x:80,y:80,width:760,height:600),styleMask:[.titled],backing:.buffered,defer:false)
 window.isReleasedWhenClosed=false;window.contentView=root
 let field=NSTextField(string:"original");field.frame=CGRect(x:100,y:520,width:300,height:28);root.addSubview(field)
 app.activate();window.makeKeyAndOrderFront(nil)
 for _ in 0..<50 { if app.isActive && window.isKeyWindow { break }; try? await Task.sleep(for:.milliseconds(20)) }
 window.makeFirstResponder(field)
 guard let editor=field.currentEditor() as? NSTextView else {fatalError("original native editor positive")}
 editor.setSelectedRange(NSRange(location:0,length:field.stringValue.utf16.count));editor.setMarkedText("かな",selectedRange:NSRange(location:2,length:0),replacementRange:NSRange(location:NSNotFound,length:0))
 let marked=editor.markedRange(),selected=editor.selectedRange()
 print("ACTIVATION_NATIVE_BASELINE",app.isRunning,app.isActive,"policy",app.activationPolicy().rawValue,"visible",window.isVisible,"key",window.isKeyWindow,"canKey",window.canBecomeKey,"marked",editor.hasMarkedText(),"firstResponder",window.firstResponder===editor)
 require(app.isRunning && app.isActive && window.isKeyWindow && editor.hasMarkedText() && window.firstResponder === editor,"original active/key/marked editor positive")
 let shadow=NSShadow();shadow.shadowOffset=CGSize(width:CommandLine.arguments.contains("--left-shadow") ? -40:12,height:8);shadow.shadowBlurRadius=7;shadow.shadowColor=NSColor.red
 let source=NSAttributedString(string:"one\ntwo\ngyp",attributes:[.font:NSFont.systemFont(ofSize:24),.foregroundColor:NSColor.black,.shadow:shadow])
 let host=NSHostingView(rootView:AdapterRoot(source:source,height:lineHeight));host.frame=CGRect(x:0,y:0,width:760,height:480);root.addSubview(host,positioned:.below,relativeTo:field)
 for _ in 0..<4 {host.layoutSubtreeIfNeeded();window.displayIfNeeded();try? await Task.sleep(for:.milliseconds(80))}
 guard let owner=descendants(host).compactMap({$0 as? TWNativeParagraphColumnsView}).first,let actual=owner.textViews.first,let plan=owner.committedPlan else {fatalError("actual SwiftUI native adapter positive")}
 require(plan.size.height==lineHeight*3 && plan.columnCount==1,"actual SwiftUI logical zero/source")
 require(field.currentEditor() === editor && window.firstResponder === editor && editor.hasMarkedText() && editor.markedRange()==marked && editor.selectedRange()==selected,"adapter layout changed original field/editor/IME")
 print("ORIGINAL_NATIVE_IME_POSITIVE",marked,selected,"key",window.isKeyWindow,"active",app.isActive)
 var ancestor:NSView?=actual;var depth=0
 while let current=ancestor {print("ADAPTER_NATIVE_ANCESTOR",depth,"frame",current.frame,"bounds",current.bounds,"visible",current.visibleRect,"clips",current.clipsToBounds,"defaultClip",current.wantsDefaultClipping,"wantsLayer",current.wantsLayer,"masks",String(describing:current.layer?.masksToBounds));ancestor=current.superview;depth+=1}
 let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:760,pixelsHigh:480,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:3040,bitsPerPixel:32)!
 let backing=NSGraphicsContext(bitmapImageRep:bitmap)!,context=NSGraphicsContext(cgContext:backing.cgContext,flipped:true)
 NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=context;NSColor.white.setFill();CGRect(x:0,y:0,width:760,height:480).fill();context.cgContext.translateBy(x:0,y:480);context.cgContext.scaleBy(x:1,y:-1);context.cgContext.clip(to:CGRect(x:0,y:0,width:760,height:480));root.displayIgnoringOpacity(root.bounds,in:context);context.flushGraphics();NSGraphicsContext.restoreGraphicsState()
 let origin=actual.convert(actual.textContainerOrigin,to:root)
 var foreground=0,red=0,firstInk:CGPoint?
 for y in max(0,Int(origin.y))..<min(480,Int(origin.y)+100) {for x in max(0,Int(origin.x))..<min(760,Int(origin.x)+120) {let p=bitmap.bitmapData!+y*bitmap.bytesPerRow+x*4;if p[0]<80 && p[1]<80 && p[2]<80 {foreground+=1;if firstInk==nil {firstInk=CGPoint(x:CGFloat(x)+0.5,y:CGFloat(y)+0.5)}};if Int(p[0])-Int(p[1])>30 {red+=1}}}
 require(foreground>0 && red>0,"actual adapter foreground/shadow ink positive")
 guard let pixel=firstInk else {fatalError("actual visible glyph")}
 let local=actual.convert(pixel,from:root),hit=root.hitTest(root.convert(pixel,to:root.superview)),nativeHit=actual.hitTest(actual.convert(local,to:actual.superview))
 print("ACTUAL_ADAPTER_INK",foreground,"shadow",red,"logical",plan.size,"physical",plan.physicalBounds(gap:0,rightToLeft:false),"frame",owner.frame,"origin",origin,"glyphPixel",pixel,"nativeLocal",local,"rootHitActual",hit===actual || hit?.isDescendant(of:actual)==true,"nativeHitActual",nativeHit===actual)
 let reference=NSTextView(usingTextLayoutManager:true);reference.frame=CGRect(x:400,y:100,width:240,height:360);reference.isEditable=false;reference.isSelectable=true;reference.isVerticallyResizable=false;reference.isHorizontallyResizable=false;reference.drawsBackground=false;reference.textContainerInset = .zero;reference.textContainer?.widthTracksTextView=false;reference.textContainer?.heightTracksTextView=false;reference.textContainer?.lineFragmentPadding=0;reference.textContainer?.size=CGSize(width:240,height:CGFloat.greatestFiniteMagnitude)
 let referenceSource=NSAttributedString(attributedString:owner.storage);reference.font=referenceSource.attribute(.font,at:referenceSource.length-1,effectiveRange:nil) as? NSFont;reference.defaultParagraphStyle=referenceSource.attribute(.paragraphStyle,at:referenceSource.length-1,effectiveRange:nil) as? NSParagraphStyle;reference.textStorage?.setAttributedString(referenceSource);reference.typingAttributes=referenceSource.attributes(at:referenceSource.length-1,effectiveRange:nil);root.addSubview(reference)
 guard let modern=reference.textLayoutManager,let content=modern.textContentManager else {fatalError("native TK2 reference")};modern.ensureLayout(for:content.documentRange)
 let sourcePoint=CGPoint(x:local.x-actual.textContainerOrigin.x,y:local.y-actual.textContainerOrigin.y),refPoint=CGPoint(x:sourcePoint.x+reference.textContainerOrigin.x,y:sourcePoint.y+reference.textContainerOrigin.y)
 require(reference.hitTest(reference.convert(refPoint,to:reference.superview))===reference,"independent native reference hit positive")
 let selection=NSRange(location:0,length:3);actual.setSelectedRange(selection);reference.setSelectedRange(selection)
 let actualAX=actual.accessibilityFrame(for:selection),referenceAX=reference.accessibilityFrame(for:selection)
 if let manager=actual.layoutManager,let container=actual.textContainer {
  let glyphs=manager.glyphRange(forCharacterRange:selection,actualCharacterRange:nil)
  manager.enumerateEnclosingRects(forGlyphRange:glyphs,withinSelectedGlyphRange:NSRange(location:NSNotFound,length:0),in:container) { rect,_ in print("ACTUAL_NATIVE_SELECTION_RECT",rect) }
  print("ACTUAL_NATIVE_GLYPH_BOUNDS",manager.boundingRect(forGlyphRange:glyphs,in:container))
 }

 print("ADAPTER_NATIVE_SELECTION_AX",actual.selectedRange(),String(describing:actual.accessibilitySelectedText()),String(describing:actual.accessibilityRole()),"actualFrame",actualAX,"referenceFrame",referenceAX,"actualInsertion",actual.characterIndexForInsertion(at:local),"nativeInsertion",reference.characterIndexForInsertion(at:refPoint))
 require(actual.accessibilitySelectedTextRange()==selection && actual.accessibilitySelectedText()=="one" && actual.accessibilityRole()==reference.accessibilityRole(),"original native selection/AX source")
 let actualLocalAX = actual.convert(window.convertFromScreen(actualAX),from:nil).offsetBy(dx:-actual.textContainerOrigin.x,dy:-actual.textContainerOrigin.y)
 let referenceLocalAX = reference.convert(window.convertFromScreen(referenceAX),from:nil).offsetBy(dx:-reference.textContainerOrigin.x,dy:-reference.textContainerOrigin.y)
 print("NORMALIZED_NATIVE_AX",actualLocalAX,referenceLocalAX)
 require(actualLocalAX==referenceLocalAX,"native modern selected range AX geometry")
 var allRangesMatch = true
 for range in [NSRange(location:3,length:1),NSRange(location:0,length:4),NSRange(location:0,length:11),NSRange(location:0,length:1),NSRange(location:1,length:1),NSRange(location:4,length:3),NSRange(location:0,length:7),NSRange(location:8,length:3)] {
  let a=actual.convert(window.convertFromScreen(actual.accessibilityFrame(for:range)),from:nil).offsetBy(dx:-actual.textContainerOrigin.x,dy:-actual.textContainerOrigin.y)
  let b=reference.convert(window.convertFromScreen(reference.accessibilityFrame(for:range)),from:nil).offsetBy(dx:-reference.textContainerOrigin.x,dy:-reference.textContainerOrigin.y)
  print("NATIVE_AX_RANGE",range,a,b)
  if let start=content.location(content.documentRange.location,offsetBy:range.location),let end=content.location(start,offsetBy:range.length),let nativeRange=NSTextRange(location:start,end:end) {
   modern.enumerateTextSegments(in:nativeRange,type:.standard,options:[]) { _,rect,baseline,_ in print("MODERN_AX_SOURCE_SEGMENT",range,rect,baseline); return true }
  }

  allRangesMatch = allRangesMatch && a==b
 }
 require(allRangesMatch,"native modern range geometry across all tested ranges")
 require(reference.textLayoutManager===modern,"reference TK2 manager replaced")
 require(field.currentEditor()===editor && window.firstResponder===editor && editor.hasMarkedText() && editor.markedRange()==marked,"native paragraph interaction changed original editor")
 if CommandLine.arguments.contains("--no-hit") {
  require(hit !== actual && hit?.isDescendant(of:actual) != true,"caller disabled hit testing")
  editor.unmarkText();window.orderOut(nil);window.close()
  print("ACTUAL_SWIFTUI_NO_HIT_PASS",lineHeight);exit(0)
 }
 var shadowHits=0,shadowPixels=0
 for y in max(0,Int(origin.y))..<min(480,Int(origin.y)+100) {
  for x in max(0,Int(origin.x)-24)..<min(760,Int(origin.x)+120) {
   let p=bitmap.bitmapData!+y*bitmap.bytesPerRow+x*4
   if Int(p[0])-Int(p[1])>30 {
    let rootPoint=CGPoint(x:CGFloat(x)+0.5,y:CGFloat(y)+0.5)
    let containerPoint=CGPoint(x:rootPoint.x-origin.x,y:rootPoint.y-origin.y)
    if containerPoint.x < 0 || containerPoint.x >= 240 {
     shadowPixels += 1
     let hit=root.hitTest(root.convert(rootPoint,to:root.superview))
     if hit===actual || hit?.isDescendant(of:actual)==true {shadowHits += 1}
    }
   }
  }
 }
 print("SHADOW_OUTSIDE_LOGICAL_WIDTH",shadowPixels,"hits",shadowHits)
 if CommandLine.arguments.contains("--left-shadow") {require(shadowPixels>0,"shadow-only negative has visible native shadow pixels");require(shadowHits==0,"shadow-only paint became an input target")}
 editor.unmarkText()
 let originalCommit=editor.string
 func drag(_ target:NSTextView, from start:CGPoint, to end:CGPoint) -> NSRange {
  target.setSelectedRange(NSRange(location:0,length:0))
  let time=ProcessInfo.processInfo.systemUptime
  func event(_ type:NSEvent.EventType,_ point:CGPoint,_ number:Int)->NSEvent {
   NSEvent.mouseEvent(with:type,location:target.convert(point,to:nil),modifierFlags:[],timestamp:time+Double(number)*0.02,windowNumber:window.windowNumber,context:nil,eventNumber:number,clickCount:1,pressure:type == .leftMouseUp ? 0:1)!
  }
  app.postEvent(event(.leftMouseDragged,end,2),atStart:false)
  app.postEvent(event(.leftMouseUp,end,3),atStart:false)
  require(root.hitTest(root.convert(target.convert(start,to:root),to:root.superview))===target,"native drag target is actually hit by its own window")
  print("BEFORE_NATIVE_DRAG",target===reference ? "reference":"actual","firstResponder",window.firstResponder===target,"hit",root.hitTest(root.convert(target.convert(start,to:root),to:root.superview))===target,"accepts",target.acceptsFirstResponder,"selection",target.selectedRange(),"insertion",target.characterIndexForInsertion(at:start))
  window.sendEvent(event(.leftMouseDown,start,1))
  print("AFTER_NATIVE_DRAG",target===reference ? "reference":"actual","firstResponder",window.firstResponder===target,"selection",target.selectedRange())
  return target.selectedRange()
 }
 let dragStart=CGPoint(x:2.5,y:8.5),dragEnd=CGPoint(x:30.5,y:8.5)
 let nativeSelection=drag(reference,from:CGPoint(x:dragStart.x+reference.textContainerOrigin.x,y:dragStart.y+reference.textContainerOrigin.y),to:CGPoint(x:dragEnd.x+reference.textContainerOrigin.x,y:dragEnd.y+reference.textContainerOrigin.y))
 let actualSelection=drag(actual,from:CGPoint(x:dragStart.x+actual.textContainerOrigin.x,y:dragStart.y+actual.textContainerOrigin.y),to:CGPoint(x:dragEnd.x+actual.textContainerOrigin.x,y:dragEnd.y+actual.textContainerOrigin.y))
 print("NATIVE_DRAG_SELECTION",actualSelection,nativeSelection,"commit",field.stringValue,originalCommit,"firstResponder",window.firstResponder===actual)
 require(actualSelection==nativeSelection,"native drag selection parity")
 require(field.stringValue==originalCommit && actual.layoutManager===owner.manager && reference.textLayoutManager===modern,"drag preserved original input commit and native engines")
 let hitSuccess=hit===actual || hit?.isDescendant(of:actual)==true
 editor.unmarkText();window.orderOut(nil);window.close()
 require(hitSuccess,"visible adapter glyph outside logical0 is not hittable")
 print("ACTUAL_SWIFTUI_ZERO_ADAPTER_PASS",lineHeight);exit(0)
 }
}

@MainActor final class ApplicationDelegate:NSObject,NSApplicationDelegate {
 func applicationDidFinishLaunching(_ notification:Notification) {
  Task { @MainActor in await Proof.runBody() }
 }
}
@main @MainActor struct Driver {
 static func main() {
  let app=NSApplication.shared
  _ = app.setActivationPolicy(.regular)
  let delegate=ApplicationDelegate();app.delegate=delegate
  withExtendedLifetime(delegate) {app.run()}
 }
}
