// Standalone macOS LIVE SwiftUI backend measurement; this is NOT a CSS conformance test.
// The tested driver below is preserved unchanged from SHA256
// 715003fac28b14b55096a15b3b6ab050d29462f91666804ebed3f98e15311301 (native run 81313).

import AppKit
import SwiftUI
import ScreenCaptureKit
import QuartzCore
import ImageIO
import UniformTypeIdentifiers

private struct Failure:Error { let message:String }
private func require(_ value:Bool,_ message:String)throws { if !value { throw Failure(message:message) } }
@MainActor private final class Model:NSObject,ObservableObject {
 @Published var active=false
 var rootBodies=0,nativeMakes=0,nativeUpdates=0,clicks=0
 var rootIdentity:UUID?
 weak var source:OriginalNativeSource?
 func record(_ identity:UUID) { rootBodies += 1;rootIdentity=identity }
 @objc func clicked(_ sender:Any?) { clicks += 1 }
}
@MainActor private final class OriginalNativeSource:NSView {
 let field=NSTextField(frame:CGRect(x:10,y:68,width:210,height:28))
 let button=NSButton(frame:CGRect(x:10,y:10,width:80,height:28))
 init(model:Model) {
  super.init(frame:CGRect(x:0,y:0,width:240,height:120));wantsLayer=true
  field.stringValue="abcdef";field.isEditable=true;field.isSelectable=true
  field.isBordered=false;field.isBezeled=false;field.drawsBackground=true;field.backgroundColor = .white;field.textColor = .black;field.focusRingType = .none
  field.setAccessibilityIdentifier("original-native-field")
  button.title="Action";button.bezelStyle = .rounded;button.target=model;button.action=#selector(Model.clicked(_:))
  button.setAccessibilityIdentifier("original-native-button")
  addSubview(field);addSubview(button)
 }
 required init?(coder:NSCoder) { fatalError() }
 override func draw(_ dirtyRect:NSRect) {
  NSColor(srgbRed:0.8,green:0.3,blue:0.1,alpha:1).setFill();bounds.intersection(dirtyRect).fill()
 }
}
private struct NativeSource:NSViewRepresentable {
 let model:Model
 func makeNSView(context:Context)->OriginalNativeSource { model.nativeMakes += 1;let view=OriginalNativeSource(model:model);model.source=view;return view }
 func updateNSView(_ view:OriginalNativeSource,context:Context) { model.nativeUpdates += 1 }
 func sizeThatFits(_ proposal:ProposedViewSize,nsView:OriginalNativeSource,context:Context)->CGSize? { CGSize(width:240,height:120) }
}
private struct Scene:View {
 @ObservedObject var model:Model
 @State private var identity=UUID()
 var body:some View {
  let _ = model.record(identity)
  ZStack {
   Color(.sRGB,red:0.2,green:0.4,blue:0.8,opacity:1)
   HStack(spacing:20) {
    Color(.sRGB,red:0.8,green:0.3,blue:0.1,opacity:1)
     .frame(width:120,height:120)
     .blendMode(model.active ? .softLight:.normal)
    NativeSource(model:model)
     .frame(width:240,height:120)
     .blendMode(model.active ? .softLight:.normal)
   }
  }.frame(width:420,height:160)
 }
}
private struct Capture {
 let image:CGImage
 let windowFrame:CGRect
 func roi(_ pointInWindow:CGPoint)->[UInt8]? {
  let sx=CGFloat(image.width)/windowFrame.width,sy=CGFloat(image.height)/windowFrame.height
  let x=(pointInWindow.x*sx).rounded(),y=((windowFrame.height-pointInWindow.y)*sy).rounded()
  let rect=CGRect(x:x-4,y:y-4,width:8,height:8)
  guard let crop=image.cropping(to:rect) else { return nil }
  var bytes=[UInt8](repeating:0,count:8*8*4)
  let made=bytes.withUnsafeMutableBytes { raw -> Bool in
   guard let context=CGContext(data:raw.baseAddress,width:8,height:8,bitsPerComponent:8,bytesPerRow:8*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
   context.interpolationQuality = .none;context.draw(crop,in:CGRect(x:0,y:0,width:8,height:8));return true
  }
  return made ? bytes:nil
 }
}
@MainActor private func snapshot(_ window:NSWindow,label:String)async throws->Capture {
 let content=try await SCShareableContent.currentProcess
 guard let owned=content.windows.first(where:{$0.windowID==CGWindowID(window.windowNumber)}) else { throw Failure(message:"Exact own window not available") }
 try require(owned.owningApplication?.processID==ProcessInfo.processInfo.processIdentifier,"Capture window is not owned by this process")
 let config=SCStreamConfiguration();config.width=Int((window.frame.width*window.backingScaleFactor).rounded());config.height=Int((window.frame.height*window.backingScaleFactor).rounded())
 config.colorSpaceName=CGColorSpace.sRGB;config.ignoreShadowsSingleWindow=true;config.showsCursor=false
 let image=try await SCScreenshotManager.captureImage(contentFilter:SCContentFilter(desktopIndependentWindow:owned),configuration:config)
 let artifact=URL(fileURLWithPath:"/tmp/tailwind-native-original-swiftui-softlight-\(ProcessInfo.processInfo.processIdentifier)-\(label).png")
 guard let destination=CGImageDestinationCreateWithURL(artifact as CFURL,UTType.png.identifier as CFString,1,nil) else { throw Failure(message:"Owned raw capture artifact destination unavailable") }
 CGImageDestinationAddImage(destination,image,nil)
 try require(CGImageDestinationFinalize(destination),"Owned raw physical capture artifact failed")
 print("OWN_PHYSICAL_CAPTURE_ARTIFACT \(artifact.path)")
 print("ORIGINAL_SWIFTUI_SCK ownWindow=\(owned.windowID) pid=\(ProcessInfo.processInfo.processIdentifier) physical=\(image.width)x\(image.height) windowFrame=\(window.frame) profile=\(String(describing:image.colorSpace))")
 return Capture(image:image,windowFrame:window.frame)
}
@MainActor private func settle(_ host:NSView,_ window:NSWindow)async {
 for _ in 0..<12 { host.layoutSubtreeIfNeeded();host.displayIfNeeded();window.displayIfNeeded();CATransaction.flush();try? await Task.sleep(for:.milliseconds(25)) }
}
private func firstPixel(_ bytes:[UInt8])->[UInt8] { Array(bytes.prefix(4)) }
private func uniform(_ bytes:[UInt8])->Bool {
 let first=firstPixel(bytes)
 return stride(from:0,to:bytes.count,by:4).allSatisfy { Array(bytes[$0..<$0+4])==first }
}
private func nominalCSS(_ source:[Double],_ backdrop:[Double])->[Double] {
 zip(source,backdrop).map { s,b in
  if s<=0.5 { return (b-(1-2*s)*b*(1-b))*255 }
  let d=b<=0.25 ? ((16*b-12)*b+4)*b:sqrt(b)
  return (b+(2*s-1)*(d-b))*255
 }
}
@MainActor private func run()async throws {
 let model=Model()
 let host=NSHostingView(rootView:Scene(model:model));host.frame=CGRect(x:0,y:0,width:420,height:160);host.wantsLayer=true;host.sizingOptions=[];host.safeAreaRegions=[]
 let window=NSWindow(contentRect:CGRect(x:80,y:80,width:420,height:160),styleMask:[.titled],backing:.buffered,defer:false)
 window.isReleasedWhenClosed=false;window.title="Tailwind Native Original SwiftUI Blend Proof";window.contentView=host;window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
 defer { window.close() }
 DispatchQueue.global().asyncAfter(deadline:.now()+25) { print("OWN_WINDOW_WATCHDOG");exit(2) }
 await settle(host,window)
 print("AX_SNAPSHOT_TIMELINE mounted+settled before original field focus")
 guard let source=model.source else { throw Failure(message:"Original native source was not created") }
 let field=source.field,button=source.button
 field.selectText(nil);await settle(host,window)
 print("AX_SNAPSHOT_TIMELINE focused+settled before marked text")
 guard let editor=field.currentEditor() as? NSTextView,let inputContext=editor.inputContext else { throw Failure(message:"Original native editor/context missing") }
 try require(window.isKeyWindow && NSApp.isActive && window.firstResponder === editor,"Native active/key/focus baseline failed")
 editor.setMarkedText("入力",selectedRange:NSRange(location:2,length:0),replacementRange:NSRange(location:1,length:2))
 let text=editor.string,selection=editor.selectedRange(),marked=editor.markedRange()
 print("AX_SNAPSHOT_TIMELINE initial field AX snapshot immediately after setMarkedText; no post-mark settle yet")
 let fieldRole=field.accessibilityRole(),fieldElement=field.isAccessibilityElement(),fieldValue=field.accessibilityValue()
 print("ORIGINAL_NATIVE_AX_BASELINE fieldRole=\(String(describing:fieldRole)) fieldElement=\(fieldElement) fieldValue=\(String(describing:fieldValue)) editorRole=\(String(describing:editor.accessibilityRole())) editorElement=\(editor.isAccessibilityElement()) editorValue=\(String(describing:editor.accessibilityValue())) buttonRole=\(String(describing:button.accessibilityRole())) buttonElement=\(button.isAccessibilityElement()) buttonLabel=\(String(describing:button.accessibilityLabel()))")
 let unignoredButton=NSAccessibility.unignoredDescendant(of:button)
 let unignoredField=NSAccessibility.unignoredDescendant(of:field)
 let buttonAX=unignoredButton as? NSAccessibilityProtocol
 let fieldAX=unignoredField as? NSAccessibilityProtocol
 print("PUBLIC_UNIGNORED_BASELINE buttonType=\(String(describing:unignoredButton.map{type(of:$0)})) buttonRole=\(String(describing:buttonAX?.accessibilityRole())) buttonElement=\(String(describing:buttonAX?.isAccessibilityElement())) fieldType=\(String(describing:unignoredField.map{type(of:$0)})) fieldRole=\(String(describing:fieldAX?.accessibilityRole())) fieldElement=\(String(describing:fieldAX?.isAccessibilityElement()))")
 let buttonRole=button.accessibilityRole(),buttonElement=button.isAccessibilityElement()
 let buttonAXID=unignoredButton.map{ObjectIdentifier($0 as AnyObject)}
 let fieldAXID=unignoredField.map{ObjectIdentifier($0 as AnyObject)}
 try require(buttonAX?.accessibilityRole() == .button && buttonAX?.isAccessibilityElement() == true && fieldAX?.accessibilityRole() == .textField && fieldAX?.isAccessibilityElement() == true,"Original unignored field/button AX positive failed")
 let identity=model.rootIdentity
 try require(editor.hasMarkedText() && editor.accessibilityRole() == .textArea && editor.isAccessibilityElement() && editor.accessibilityValue()==text && editor.accessibilitySelectedTextRange()==selection,"Original native marked-text/AX baseline failed")
 func nativeState(_ phase:String)throws {
  try require(model.nativeMakes==1 && model.source === source && source.field === field && source.button === button,"Original native source/control replaced \(phase)")
  try require(model.rootIdentity==identity && source.window === window && field.superview === source && button.superview === source,"Original graph/state/hierarchy changed \(phase)")
  try require(field.currentEditor() === editor && window.firstResponder === editor && window.isKeyWindow && NSApp.isActive && editor.inputContext === inputContext,"Original editor/context/focus changed \(phase)")
  try require(editor.string==text && editor.hasMarkedText() && editor.markedRange()==marked && editor.selectedRange()==selection,"Original CJK/selection changed \(phase)")
  try require(editor.accessibilityRole() == .textArea && editor.isAccessibilityElement() && editor.accessibilityValue()==text && editor.accessibilitySelectedTextRange()==selection,"Original editor AX changed \(phase)")
  let currentButton=NSAccessibility.unignoredDescendant(of:button) as? NSAccessibilityProtocol
  let currentField=NSAccessibility.unignoredDescendant(of:field) as? NSAccessibilityProtocol
  print("PUBLIC_UNIGNORED_CURRENT phase=\(phase) buttonRole=\(String(describing:currentButton?.accessibilityRole())) buttonElement=\(String(describing:currentButton?.isAccessibilityElement())) fieldRole=\(String(describing:currentField?.accessibilityRole())) fieldElement=\(String(describing:currentField?.isAccessibilityElement()))")
  print("ORIGINAL_NATIVE_AX_CURRENT phase=\(phase) fieldRole=\(String(describing:field.accessibilityRole())) fieldElement=\(field.isAccessibilityElement()) fieldValue=\(String(describing:field.accessibilityValue())) expectedFieldRole=\(String(describing:fieldRole)) expectedFieldElement=\(fieldElement) expectedFieldValue=\(String(describing:fieldValue)) buttonRole=\(String(describing:button.accessibilityRole())) buttonElement=\(button.isAccessibilityElement())")
  try require(field.accessibilityRole()==fieldRole && field.isAccessibilityElement()==fieldElement && field.accessibilityValue()==fieldValue && button.accessibilityRole()==buttonRole && button.isAccessibilityElement()==buttonElement,"Original native ignored field/button AX shape changed \(phase)")
  let currentButtonObject=NSAccessibility.unignoredDescendant(of:button)
  let currentFieldObject=NSAccessibility.unignoredDescendant(of:field)
  try require(currentButtonObject.map{ObjectIdentifier($0 as AnyObject)}==buttonAXID && currentFieldObject.map{ObjectIdentifier($0 as AnyObject)}==fieldAXID,"Original unignored native AX element replaced \(phase)")
  try require(currentButton?.accessibilityRole() == .button && currentButton?.isAccessibilityElement() == true && currentField?.accessibilityRole() == .textField && currentField?.isAccessibilityElement() == true,"Original unignored field/button AX positive changed \(phase)")
 }
 let samples:[(String,CGPoint)] = [
  ("plainColor",host.convert(CGPoint(x:80,y:80),to:nil)),
  ("nativeSourcePaint",source.convert(CGPoint(x:232,y:20),to:nil)),
  ("nativeFieldWhiteInterior",source.convert(CGPoint(x:205,y:82),to:nil)),
  ("externalBackdrop",host.convert(CGPoint(x:410,y:80),to:nil))
 ]
 let originalFieldRect=field.convert(field.bounds,to:host),originalButtonRect=button.convert(button.bounds,to:host)
 var baseline:[String:[UInt8]]=[:]
 for (phase,active) in [("normalBefore",false),("softLight",true),("normalRestored",false)] {
  CATransaction.begin();CATransaction.setDisableActions(true);model.active=active;CATransaction.commit()
  await settle(host,window)
  let first=try await snapshot(window,label:phase+"-first");try await Task.sleep(for:.milliseconds(100));let second=try await snapshot(window,label:phase+"-second")
  try nativeState(phase)
  try require(field.convert(field.bounds,to:host)==originalFieldRect && button.convert(button.bounds,to:host)==originalButtonRect,"Original native geometry changed")
  print("ORIGINAL_NATIVE_STATE_PASS phase=\(phase) rootBodies=\(model.rootBodies) nativeMakes=\(model.nativeMakes) nativeUpdates=\(model.nativeUpdates) fieldRect=\(originalFieldRect) buttonRect=\(originalButtonRect)")
  for (label,point) in samples {
   guard let a=first.roi(point),let b=second.roi(point) else { throw Failure(message:"Own-window ROI unavailable \(label)") }
   print("ORIGINAL_SWIFTUI_PIXEL phase=\(phase) source=\(label) windowPoint=\(point) first=\(firstPixel(a)) second=\(firstPixel(b)) physicalROI=8x8 uniformFirst=\(uniform(a)) uniformSecond=\(uniform(b))")
   try require(uniform(a) && uniform(b) && a==b,"Physical source ROI not uniform/stable \(phase) \(label)")
   let pixel=firstPixel(b)
   if phase=="normalBefore" {
    let expected:[Int]=label=="externalBackdrop" ? [51,102,204,255]:(label=="nativeFieldWhiteInterior" ? [255,255,255,255]:[204,77,26,255])
    try require(zip(pixel,expected).allSatisfy{abs(Int($0)-$1)<=2},"Original normal capture positive failed \(label)")
    baseline[label]=pixel
   } else if phase=="normalRestored" || label=="externalBackdrop" { try require(pixel==baseline[label],"Original normal/external backdrop not restored \(phase) \(label)") }
  }
 }
 editor.unmarkText();editor.insertText("X",replacementRange:NSRange(location:1,length:2));window.endEditing(for:nil)
 try require(field.stringValue=="aXdef","Original native CJK commit failed")
 button.performClick(nil);try require(model.clicks==1,"Original native control action failed")
 print("INDEPENDENT_W3C_NOMINAL plainOrNativePaintUnrounded8=\(nominalCSS([0.8,0.3,0.1],[0.2,0.4,0.8])) whiteUnrounded8=\(nominalCSS([1,1,1],[0.2,0.4,0.8]))")
 for label in ["plainColor","nativeSourcePaint","nativeFieldWhiteInterior"] {
  let s=baseline[label]!.prefix(3).map{Double($0)/255},d=baseline["externalBackdrop"]!.prefix(3).map{Double($0)/255}
  print("INDEPENDENT_W3C_FROM_NORMAL_RGBA8 source=\(label) unrounded8=\(nominalCSS(s,d)); baseline8isMeasurementNotNominalColorDefinition=true")
 }
 print("PASS originalLiveSwiftUISoftLightMeasurementAndOriginalNativeState; no CSS parity assertion or backend substitution")
}
@main private struct Main {
 @MainActor static func main() {
  let app=NSApplication.shared;app.setActivationPolicy(.regular);app.finishLaunching()
  Task { @MainActor in do { try await run();exit(0) } catch { print("FAIL \(error)");exit(1) } }
  app.run()
 }
}
