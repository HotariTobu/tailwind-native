import AppKit
import SwiftUI
@testable import swiftui
func check(_ value:Bool,_ message:String) {if !value {print("FAIL",message);exit(1)}}
@MainActor private struct NativeZeroReference: View {
 @State var value: AttributedString
 let size: CGFloat
 let height: AttributedString.LineHeight
 var body: some View { TextEditor(text: $value).font(.system(size: size)).lineHeight(height).frame(width: 240, height: 360) }
}
@MainActor private func nativeZeroDescendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(nativeZeroDescendants) }
@main @MainActor struct App {
 static func main() {
  let application=NSApplication.shared
  _ = application.setActivationPolicy(.prohibited)
  var count=0
  let persistent=TWNativeParagraphColumnsView(frame:CGRect(x:0,y:0,width:240,height:1))
  let originalManager=persistent.manager
  var originalTextView:NSTextView?
  for size:CGFloat in [24,60] {for (height,isZero):(AttributedString.LineHeight,Bool) in [(.exact(points:0),true),(.multiple(factor:0),true),(.exact(points:64),false),(.multiple(factor:1.5),false)] {for text in ["one\ntwo\ngyp","one\n","\n","日本語😀\n"] {
   let host=NSHostingView(rootView:NativeZeroReference(value:AttributedString(text),size:size,height:height))
   host.frame=CGRect(x:0,y:0,width:240,height:360);host.layoutSubtreeIfNeeded()
   guard let reference=nativeZeroDescendants(host).compactMap({$0 as? NSTextView}).first,reference.window==nil,
      let native=reference.textLayoutManager,let content=native.textContentManager,let original=reference.textStorage else {print("FAIL original native TK2 positive");exit(1)}
   reference.textContainerInset = .zero;reference.textContainer?.lineFragmentPadding=0
   native.ensureLayout(for:content.documentRange)
   let marked=NSMutableAttributedString(attributedString:original)
   marked.addAttribute(.twNativeModernLineHeight,value:true,range:NSRange(location:0,length:marked.length))
   let source=NSAttributedString(attributedString:marked)
   var rows=0,extraRows=0,nativeHeight:CGFloat=0,expected:[NSRange:(CGFloat,CGFloat)]=[:]
   native.enumerateTextLayoutFragments(from:nil,options:[.ensuresLayout,.ensuresExtraLineFragment]) { fragment in
    nativeHeight=max(nativeHeight,fragment.layoutFragmentFrame.maxY)
    guard let elementRange=fragment.textElement?.elementRange else {return false}
    let offset=content.offset(from:content.documentRange.location,to:elementRange.location)
    for row in fragment.textLineFragments {
     if isZero {check(row.typographicBounds.height==0,"native zero row height")}
     let range=NSRange(location:offset+row.characterRange.location,length:row.characterRange.length)
     expected[range]=(row.typographicBounds.height,row.glyphOrigin.y)
     rows+=1;if row.characterRange.length==0 {extraRows+=1}
    };return true
   }
   check(rows>0,"native source rows positive")
   if isZero {check(nativeHeight==0 && native.usageBoundsForTextContainer.height==0,"native zero usage positive")}
   for fill:TW.ColumnFill in [.auto,.balance] {
    let plan=twNativeParagraphPlan(source,proposal:ProposedViewSize(width:240,height:nil),count:1,preferredWidth:nil,gap:0,fill:fill)
    print("MAC_LOGICAL_ZERO",count,"font",size,"height",height,"text",text.debugDescription,"native",nativeHeight,"plan",plan.size,"columns",plan.columnHeights)
    check(plan.size.height==nativeHeight,"Mac natural logical height differs from native")
    check(plan.columnCount==1,"native zero source lost from plan")
    let owner=persistent
    owner.count=1;owner.fill=fill;owner.committedPlan=plan;owner.update(source:source,font:NSFont.systemFont(ofSize:size));owner.layout()
    guard let column=owner.manager.textContainers.first,let textView=owner.textViews.first else {print("FAIL native zero owner missing");exit(1)}
    if let originalTextView {check(textView === originalTextView,"original native text view replaced")} else {originalTextView=textView}
    check(owner.manager === originalManager,"original native manager replaced")
    let glyphs=owner.manager.glyphRange(for:column)
    let coverage=owner.manager.characterRange(forGlyphRange:glyphs,actualGlyphRange:nil)
    check(coverage==NSRange(location:0,length:source.length),"zero source UTF16 coverage lost")
    var actualRows=0
    owner.manager.enumerateLineFragments(forGlyphRange:glyphs) { rect,_,_,range,_ in
     let characters=owner.manager.characterRange(forGlyphRange:range,actualGlyphRange:nil)
     guard let target=expected[characters] else {print("FAIL no native reference row",characters);exit(1)}
     check(rect.height==target.0 && owner.manager.location(forGlyphAt:range.location).y==target.1,"actual native height/baseline changed")
     actualRows+=1
    }
    check(actualRows>0,"zero source has no native glyph rows")
    let actualExtra=owner.manager.extraLineFragmentTextContainer != nil ? 1 : 0
    check(actualRows+actualExtra==rows,"native empty/source row count differs")
    if extraRows>0 {check(actualExtra==extraRows && owner.manager.extraLineFragmentRect.height==expected[NSRange(location:source.length,length:0)]?.0,"native extra row lost")}
    let selection=NSRange(location:0,length:source.length)
    textView.setSelectedRange(selection)
    check(textView.accessibilitySelectedTextRange()==selection && textView.accessibilitySelectedText()==text && textView.accessibilityRole() == .textArea,"native AX source/selection lost")
    check((owner.manager.delegate as? TWNativeParagraphLineGeometry)?.unmatchedLines.isEmpty==true,"unprepared/unmatched native source cache")
    print("MAC_ZERO_SOURCE",count,"UTF16",coverage,"nativeRows",actualRows,"AXselection",textView.accessibilitySelectedTextRange(),"frame",textView.frame)
    count+=1
   }
  }}}
  var styleTransitions=0
  for size:CGFloat in [24,60,24] {for height:AttributedString.LineHeight in [.exact(points:64),.multiple(factor:1.5),.exact(points:0)] {
   let host=NSHostingView(rootView:NativeZeroReference(value:AttributedString("one\ntwo\ngyp"),size:size,height:height))
   host.frame=CGRect(x:0,y:0,width:240,height:360);host.layoutSubtreeIfNeeded()
   guard let reference=nativeZeroDescendants(host).compactMap({$0 as? NSTextView}).first,let manager=reference.textLayoutManager,let content=manager.textContentManager,let text=reference.textStorage else {print("FAIL native style transition reference");exit(1)}
   reference.textContainerInset = .zero;reference.textContainer?.lineFragmentPadding=0;manager.ensureLayout(for:content.documentRange)
   let source=NSMutableAttributedString(attributedString:text);source.addAttribute(.twNativeModernLineHeight,value:true,range:NSRange(location:0,length:source.length))
   let plan=twNativeParagraphPlan(source,proposal:ProposedViewSize(width:240,height:nil),count:1,preferredWidth:nil,gap:0,fill:.auto)
   persistent.committedPlan=plan;persistent.fill = .auto;persistent.update(source:source,font:NSFont.systemFont(ofSize:size));persistent.layout()
   check(plan.size.height==manager.usageBoundsForTextContainer.maxY,"same-text font/leading failed to invalidate source style epoch")
   check(persistent.manager === originalManager && persistent.textViews.first === originalTextView,"same-text style update replaced native objects")
   styleTransitions+=1;print("SOURCE_STYLE_TRANSITION",styleTransitions,"font",size,"height",height,"actual",plan.size)
  }}
  for fill:TW.ColumnFill in [.auto,.balance] {
   let empty=twNativeParagraphPlan(NSAttributedString(string:""),proposal:ProposedViewSize(width:240,height:nil),count:1,preferredWidth:nil,gap:0,fill:fill)
   check(empty.size.height==0 && empty.columnCount==0,"empty paragraph has nonzero logical box")
  }
  check(application.windows.allSatisfy({!$0.isVisible && !$0.isKeyWindow && !$0.isMainWindow}) && !application.isActive,"NoWindow proof activated native application")
  print("MAC_NATIVE_LOGICAL_ZERO_PASS",count,"emptyControls",2,"sameTextStyleTransitions",styleTransitions)
 }
}
