import AppKit
import SwiftUI
import QuartzCore
import ScreenCaptureKit
import ImageIO
import CoreGraphics
import swiftui

private let rgb=CGColorSpace(name:CGColorSpace.sRGB)!
private func savePNG(_ image:CGImage,_ url:URL)throws {
 guard let destination=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil) else{throw NSError(domain:"PNG",code:1)}
 CGImageDestinationAddImage(destination,image,nil)
 guard CGImageDestinationFinalize(destination) else{throw NSError(domain:"PNG",code:2)}
}
@MainActor private func capture(_ host:NSView,_ window:NSWindow,_ url:URL)async throws->([UInt8],Int,Int) {
 let shared=try await SCShareableContent.currentProcess
 guard let own=shared.windows.first(where:{$0.windowID==CGWindowID(window.windowNumber)}),own.owningApplication?.processID==ProcessInfo.processInfo.processIdentifier else{throw NSError(domain:"ExactOwnedWindow",code:1)}
 let scale=window.backingScaleFactor,config=SCStreamConfiguration()
 config.width=Int((window.frame.width*scale).rounded());config.height=Int((window.frame.height*scale).rounded())
 config.colorSpaceName=CGColorSpace.sRGB;config.ignoreShadowsSingleWindow=true;config.showsCursor=false
 let raw=try await SCScreenshotManager.captureImage(contentFilter:SCContentFilter(desktopIndependentWindow:own),configuration:config)
 try savePNG(raw,url.appendingPathExtension("raw.png"))
 let sx=CGFloat(raw.width)/window.frame.width,sy=CGFloat(raw.height)/window.frame.height
 guard abs(sx-scale)<0.000001,abs(sy-scale)<0.000001 else{throw NSError(domain:"BackingMismatch",code:1)}
 let rect=host.convert(host.bounds,to:nil)
 let crop=CGRect(x:rect.minX*sx,y:(window.frame.height-rect.maxY)*sy,width:rect.width*sx,height:rect.height*sy)
 guard crop==crop.integral,let image=raw.cropping(to:crop),image.width==Int(320*scale),image.height==Int(240*scale) else{throw NSError(domain:"ExactPhysicalROI",code:1)}
 let w=image.width,h=image.height
 guard let context=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),let data=context.data else{throw NSError(domain:"sRGB",code:1)}
 context.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
 try savePNG(context.makeImage()!,url.appendingPathExtension("srgb.png"))
 print("LIVE_OWN_WINDOW",own.windowID,"scale",scale,"raw",raw.width,raw.height,"roi",crop,"profile",String(describing:raw.colorSpace))
 return (Array(UnsafeBufferPointer(start:data.assumingMemoryBound(to:UInt8.self),count:w*h*4)),w,h)
}
func reference(_ url:URL)throws->[UInt8] {
 guard let source=CGImageSourceCreateWithURL(url as CFURL,nil),let image=CGImageSourceCreateImageAtIndex(source,0,nil),image.width==320,image.height==240,
  let c=CGContext(data:nil,width:320,height:240,bitsPerComponent:8,bytesPerRow:1280,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),let data=c.data else {throw NSError(domain:"Reference",code:1)}
 c.draw(image,in:CGRect(x:0,y:0,width:320,height:240))
 return Array(UnsafeBufferPointer(start:data.assumingMemoryBound(to:UInt8.self),count:320*240*4))
}

@MainActor final class HostedProducerLedger {
 var factories=0,bodies=0
 var source:NativeSource?;var nativeFactories=0
 var identities=Set<UUID>()
 var latestIdentity:UUID?,latestCounter:Int?,binding:Binding<Int>?
 func record(_ identity:UUID,_ counter:Int,_ binding:Binding<Int>){bodies += 1;identities.insert(identity);latestIdentity=identity;latestCounter=counter;self.binding=binding}
}
@MainActor final class NativeSource:NSView {
 var pressCount=0
 var onPress:(()->Void)?
 @objc func press(_ sender:Any?){pressCount += 1;onPress?()}
 let field=NSTextField(frame:CGRect(x:4,y:4,width:72,height:22))
 let button=NSButton(frame:CGRect(x:4,y:30,width:72,height:24))
 override init(frame:NSRect) {
  super.init(frame:frame);wantsLayer=true;layer!.backgroundColor=CGColor(colorSpace:rgb,components:[1,0,0,1])
  field.stringValue="";field.isEditable=true;field.isSelectable=true;field.isBordered=false;field.isBezeled=false;field.drawsBackground=true;field.backgroundColor = .red;field.textColor = .red;field.focusRingType = .none
  field.setAccessibilityIdentifier("original-near-field")
  button.title="";button.isBordered=false;button.target=self;button.action=#selector(press(_:));button.setAccessibilityIdentifier("original-near-button")
  addSubview(field);addSubview(button)
 }
 required init?(coder:NSCoder){fatalError()}
}
private struct OriginalNativeControls:NSViewRepresentable {
 let ledger:HostedProducerLedger
 func makeNSView(context:Context)->NativeSource {let view=NativeSource(frame:CGRect(x:0,y:0,width:80,height:60));ledger.nativeFactories += 1;ledger.source=view;return view}
 func updateNSView(_ view:NativeSource,context:Context){view.onPress={if let binding=ledger.binding{binding.wrappedValue += 1}}}
}
private struct OriginalHostedProducer:View {
 let ledger:HostedProducerLedger
 @State private var identity=UUID()
 @State private var counter=0
 var body:some View {
  let _=ledger.record(identity,counter,$counter)
  OriginalNativeControls(ledger:ledger).frame(width:80,height:60)
 }
}
private enum HostedPose:String {case identity,nativeAffine,front,behind,straddle}
private struct OriginalHostedSourceRoot:View {
 let pose:HostedPose,ledger:HostedProducerLedger,revision:Int
 var body:some View {
  let _={ledger.factories += 1}()
  let original=OriginalHostedProducer(ledger:ledger)
  let depth=pose == .front ? 50.0:pose == .behind ? 100.0:pose == .straddle ? 2.5:0
  let firstDistance:Double?=pose == .front || pose == .behind ? 300:nil
  let lastDistance:Double?=pose == .straddle ? 40:nil
  let angle=pose == .straddle ? -60.0:0
  ZStack(alignment:.topLeading) {
   Color.clear
   original.scaleEffect(pose == .nativeAffine ? 3.0:1,anchor:.topLeading)
    .translateZ(depth,perspective:firstDistance,origin:.topLeading)
    .rotateY(angle,perspective:lastDistance,origin:.topLeading)
    .offset(x:80,y:80)
  }.frame(width:320,height:240).clipped()
 }
}
@main struct LiveNearPlaneProbe {
 @MainActor static func main() {
  let app=NSApplication.shared;app.setActivationPolicy(.accessory);app.finishLaunching()
  DispatchQueue.global().asyncAfter(deadline:.now()+45){print("WATCHDOG");fflush(stdout);exit(124)}
  Task{@MainActor in do{try await run();exit(0)}catch{print("LIVE_ERROR",error);fflush(stdout);exit(2)}}
  app.run()
 }
 @MainActor private static func run()async throws {
  let fixtures=URL(fileURLWithPath:CommandLine.arguments[1]),output=URL(fileURLWithPath:CommandLine.arguments[2]),ledger=HostedProducerLedger()
  try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
  let host=NSHostingView(rootView:OriginalHostedSourceRoot(pose:.identity,ledger:ledger,revision:0))
  host.frame=CGRect(x:0,y:0,width:320,height:240);host.sizingOptions=[];host.safeAreaRegions=[];host.wantsLayer=true;host.layer!.backgroundColor=CGColor(gray:1,alpha:1)
  let window=NSWindow(contentRect:CGRect(x:80,y:80,width:360,height:280),styleMask:[.titled],backing:.buffered,defer:false)
  let content=NSView(frame:CGRect(x:0,y:0,width:360,height:280));content.wantsLayer=true;content.layer!.backgroundColor=CGColor(gray:1,alpha:1)
  host.frame=CGRect(x:20,y:20,width:320,height:240);content.addSubview(host)
  window.isReleasedWhenClosed=false;window.contentView=content;window.makeKeyAndOrderFront(nil);NSApplication.shared.activate(ignoringOtherApps:true)
  defer{window.close()}
  @MainActor func settle()async {for _ in 0..<12{host.layoutSubtreeIfNeeded();host.displayIfNeeded();window.displayIfNeeded();CATransaction.flush();try? await Task.sleep(for:.milliseconds(25))}}
  await settle()
  guard let identity=ledger.latestIdentity,let binding=ledger.binding,let source=ledger.source else{throw NSError(domain:"OriginalMissing",code:1)}
  let field=source.field,button=source.button
  binding.wrappedValue=17;await settle()
  var valid=true
  for (i,pose) in [HostedPose.identity,.nativeAffine,.front,.behind,.straddle,.front,.identity].enumerated(){
   host.rootView=OriginalHostedSourceRoot(pose:pose,ledger:ledger,revision:i+1);await settle()
   let (bytes,w,h)=try await capture(host,window,output.appendingPathComponent("\(i)-\(pose.rawValue)"))
   let state=ledger.latestIdentity==identity && ledger.latestCounter==17 && ledger.identities.count==1 && ledger.nativeFactories==1 && ledger.source===source && source.field===field && source.button===button && source.window===window
   guard state else{throw NSError(domain:"OriginalStateOrControlsReplaced",code:1)}
   let scale=w/320
   guard scale>0,w==320*scale,h==240*scale else{throw NSError(domain:"NonIntegralBackingScale",code:1)}
   func pixel(_ x:Int,_ y:Int)->[UInt8]{Array(bytes[(y*w+x)*4..<(y*w+x)*4+4])}
   var wrong=0,red=0,compared=0
   if pose == .identity {
    for y in 0..<h{for x in 0..<w{let expected:[UInt8]=(80*scale..<160*scale).contains(x) && (80*scale..<140*scale).contains(y) ? [255,0,0,255]:[255,255,255,255];if pixel(x,y)==[255,0,0,255]{red += 1};if pixel(x,y) != expected{wrong += 1}}}
    print("LIVE_4800_BASELINE",i,"redPhysical",red,"expected",4800*scale*scale,"wrong",wrong)
    guard wrong==0 else{throw NSError(domain:"MandatoryLiveBaseline",code:1)}
   }else{
    let name=pose == .nativeAffine ? "front":pose.rawValue
    let oracle=try reference(fixtures.appendingPathComponent("near-\(name).png"))
    func ref(_ x:Int,_ y:Int)->[UInt8]{Array(oracle[(y*320+x)*4..<(y*320+x)*4+4])}
    for y in 2..<238{for x in 2..<318{let expected=ref(x,y);guard (expected==[255,0,0,255] || expected==[255,255,255,255]),(-2...2).allSatisfy({dy in (-2...2).allSatisfy{dx in ref(x+dx,y+dy)==expected}}) else{continue}
     for dy in 0..<scale{for dx in 0..<scale{compared += 1;if pixel(x*scale+dx,y*scale+dy) != expected{wrong += 1}}}
    }}
    print("LIVE_BROWSER_CORE",pose.rawValue,"comparedPhysical",compared,"wrong",wrong,"sameOriginalControls",state)
    if pose == .nativeAffine && wrong != 0{throw NSError(domain:"MandatoryLiveAffineBaseline",code:1)}
    if wrong != 0 || compared<60000*scale*scale{valid=false}
   }
   fflush(stdout)
  }
  print("LIVE_PAINT_VALID",valid,"nativeInputNotYetProven",true)
  if !valid{exit(1)}
 }
}
