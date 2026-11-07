import SwiftUI
import Testing
import Synchronization
@testable import swiftui

#if os(macOS)
import AppKit

private final class TextMinContentSamples: Sendable { let size = Mutex(CGSize.zero) }
private struct TextMinContentOffer: Layout {
    let width: CGFloat?
    var samples: TextMinContentSamples? = nil
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let size = child.sizeThatFits(ProposedViewSize(width: width, height: nil))
        samples?.size.withLock { $0 = size }
        return size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: width, height: nil))
    }
}
@MainActor private func textMinContentSize<V: View>(_ view: V, width: CGFloat? = 200) -> CGSize {
    NSHostingView(rootView: TextMinContentOffer(width: width) { view }).fittingSize
}
@MainActor private func textMinContentRawWidth<V: View>(_ view: V) -> CGFloat {
    let samples = TextMinContentSamples()
    _ = NSHostingView(rootView: TextMinContentOffer(width: nil, samples: samples) { view }).fittingSize
    return samples.size.withLock { $0.width }
}
private func textMinContentSource() -> AttributedString {
    var source = AttributedString("Alpha beta")
    source.font = .system(size: 20)
    return source
}

@MainActor @Test func sourceMinContentWidthParticipatesInTheSameLastWidthDeclaration() {
    let source = textMinContentSource(), text = Text(source)
    let minimum = textMinContentSize(Text("Alpha").font(.system(size: 20))).width
    let minimumSize = textMinContentSize(text.frame(width: minimum))
    let maximum = textMinContentSize(text), fixed = textMinContentSize(text.w(40))
    for proposal: CGFloat? in [nil, 0, 200] {
        for view in [AnyView(text.wMin(source)), AnyView(text.wMax().wMin(source)),
                     AnyView(text.w(40).wMin(source)), AnyView(text.wFraction(0.5).wMin(source))] {
            #expect(textMinContentSize(view, width: proposal) == minimumSize)
        }
        #expect(textMinContentSize(text.wMin(source).wMax(), width: proposal) == maximum)
        #expect(textMinContentSize(text.wMin(source).w(40), width: proposal) == fixed)
        let fraction = textMinContentSize(text.wMin(source).wFraction(0.5), width: proposal)
        let nativeFraction = textMinContentSize(text.wFraction(0.5), width: proposal)
        #expect(fraction == nativeFraction)
    }
}

@MainActor @Test func inactiveSourceMinContentDoesNotReplaceWidthAndMetadataStaysIndependent() {
    let source = textMinContentSource(), text = Text(source)
    for proposal: CGFloat? in [nil, 0, 200] {
        #expect(textMinContentSize(text.w(40).wMin(source, false), width: proposal) == textMinContentSize(text.w(40), width: proposal))
        #expect(textMinContentSize(text.wMax().wMin(source, false), width: proposal) == textMinContentSize(text.wMax(), width: proposal))
        #expect(textMinContentSize(text.wFraction(0.5).wMin(source, false), width: proposal)
                == textMinContentSize(text.wFraction(0.5), width: proposal))
    }
    for view in [AnyView(text.textIntrinsic(source).w(40)), AnyView(text.w(40).textIntrinsic(source))] {
        #expect(textMinContentSize(view) == textMinContentSize(text.w(40)))
    }
    for view in [AnyView(text.textIntrinsic(source).wMax()), AnyView(text.wMax().textIntrinsic(source))] {
        #expect(textMinContentSize(view) == textMinContentSize(text.wMax()))
    }

}

@MainActor @Test func sourceMinContentPreservesNativeFrameFloorsAndPaddingBoundaries() {
    let source = textMinContentSource(), text = Text(source)
    let minimum = textMinContentSize(Text("Alpha").font(.system(size: 20))).width
    #expect(textMinContentSize(text.frame(minWidth: 80).wMin(source)) == textMinContentSize(text.frame(width: 80)))
    #expect(textMinContentSize(text.frame(width: 120).wMin(source)) == textMinContentSize(text.frame(width: 120)))
    #expect(textMinContentSize(text.wMin(source).frame(width: 120).w(40))
            == textMinContentSize(text.frame(width: minimum).frame(width: 120).frame(width: 160)))
    #expect(textMinContentSize(text.wMin(source).padding(.horizontal, 10))
            == textMinContentSize(text.frame(width: minimum).padding(.horizontal, 10)))
    #expect(textMinContentSize(text.padding(.horizontal, 10).wMin(source))
            == textMinContentSize(text.padding(.horizontal, 10).frame(width: minimum)))
    #expect(textMinContentSize(text.wMin(source).padding(.horizontal, 10).wMax())
            == textMinContentSize(text.padding(.horizontal, 10).wMax()))
    #expect(textMinContentSize(text.wMin(source).padding(.horizontal, 10).w(40))
            == textMinContentSize(text.padding(.horizontal, 10).w(40)))
    #expect(textMinContentSize(text.wMin(source).minW(20)) == textMinContentSize(text.frame(width: 80)))
    #expect(textMinContentSize(text.wMin(source).maxW(10)) == textMinContentSize(text.frame(width: 40)))
}

@MainActor @Test func sourceMinContentGeometryMatchesIndependentNativeFrameRasters() throws {
    let source = textMinContentSource()
    let text = Text(source).foregroundColor(.black)
    let minimum = textMinContentSize(Text("Alpha").font(.system(size: 20))).width
    func compare<A: View, B: View>(_ actual: A, _ native: B, label: String) throws {
        let image = try renderedImage(actual.background(.white))
        let reference = try renderedImage(native.background(.white))
        let pixels = try #require(image.dataProvider?.data) as Data
        let nativePixels = try #require(reference.dataProvider?.data) as Data
        #expect(image.width == reference.width && image.height == reference.height,
            "\(label): actual \(image.width)×\(image.height), native \(reference.width)×\(reference.height)")
        #expect(pixels == nativePixels, "\(label)")
    }
    try compare(text.wMin(source).frame(width: 120).w(40),
        text.frame(width: minimum).frame(width: 120).frame(width: 160), label: "native frame separates width owners")
    try compare(text.wMin(source).padding(.horizontal, 10).w(40),
        text.padding(.horizontal, 10).frame(width: 160), label: "later width includes native padding")
    try compare(text.wMin(source).padding(.horizontal, 10),
        text.frame(width: minimum).padding(.horizontal, 10), label: "padding outside an earlier declaration")
    try compare(text.wMin(source).w(40), text.frame(width: 160), label: "consecutive widths reduce at one owner")
}

@MainActor @Test func sourceMinContentWidthOrdersRemainIndependentInReusedNativeCollections() {
    let source = textMinContentSource()
    let minimum = textMinContentRawWidth(Text("Alpha").font(.system(size: 20)))
    let rows = ForEach(0..<2, id: \.self) { _ in Text(source).wMin(source) }
    let frames = ForEach(0..<2, id: \.self) { _ in Text(source).frame(width: minimum) }
    let maxRows = ForEach(0..<2, id: \.self) { _ in Text(source).wMin(source).wMax() }
    let minRows = ForEach(0..<2, id: \.self) { _ in Text(source).wMax().wMin(source) }
    let nativeMax = ForEach(0..<2, id: \.self) { _ in Text(source).fixedSize(horizontal: true, vertical: false) }
    #expect(textMinContentSize(TWFlex { maxRows }, width: nil) == textMinContentSize(TWFlex { nativeMax }, width: nil))
    #expect(textMinContentSize(TWFlex { minRows }, width: nil) == textMinContentSize(TWFlex { frames }, width: nil))
    // ForEach itself is a native collection boundary; outer width does not erase a row's declaration.
    #expect(textMinContentSize(TWFlex { rows.wMax(); rows.w(40) }, width: nil)
            == textMinContentSize(TWFlex { frames.wMax(); frames.w(40) }, width: nil))
    let collection = ForEach(0..<2, id: \.self) { _ in Text(source) }
    #expect(textMinContentSize(TWFlex { collection.wMin(source) }, width: nil)
            == textMinContentSize(TWFlex { frames }, width: nil))
    #expect(textMinContentSize(TWFlex { Group { Text(source); Text(source) }.wMin(source) }, width: nil)
            == textMinContentSize(TWFlex { frames }, width: nil))
    #expect(textMinContentSize(EmptyView().wMin(source)) == .zero)

}

@MainActor @Test func reusedSourceMinContentTemplatesResolveTheirOwnNativeFontEnvironment() {
    let source = AttributedString("Alpha beta")
    let template = Text("Alpha beta").wMin(source)
    let small = textMinContentRawWidth(Text("Alpha").font(.system(size: 20)))
    let large = textMinContentRawWidth(Text("Alpha").font(.system(size: 30)))
    let expected = TWFlex(items: .start) {
        Text("Alpha beta").font(.system(size: 20)).frame(width: small)
        Text("Alpha beta").font(.system(size: 30)).frame(width: large)
    }
    #expect(textMinContentSize(TWFlex(items: .start) { template.font(.system(size: 20)); template.font(.system(size: 30)) }, width: nil)
            == textMinContentSize(expected, width: nil))
}

@MainActor @Observable private final class SourceMinContentControlState {
    var minimum = false
    var rtl = false
    var first = "Alpha beta"
    var second = "Alpha beta"
    var firstSource = textMinContentSource()
    let secondSource = textMinContentSource()
}
private struct SourceMinContentControlScene: View {
    @Bindable var state: SourceMinContentControlState
    var body: some View {
        TWFlex(items: .start) {
            ForEach(0..<2, id: \.self) { index in
                TextField("Input", text: index == 0 ? $state.first : $state.second).textFieldStyle(.plain)
                    .w(40).wMin(index == 0 ? state.firstSource : state.secondSource, state.minimum)
                    .font(.system(size: 20))
            }
        }.frame(width: 400, height: 80)
            .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}
@MainActor private func sourceMinContentFields(_ view: NSView) -> [NSTextField] {
    if let field = view as? NSTextField, field.isEditable { return [field] }
    return view.subviews.flatMap(sourceMinContentFields)
}

extension NativeControlTests {
    @Test func sourceMinContentWidthChangesKeepForEachNativeEditorsAndComposition() async throws {
        _ = NSApplication.shared
        let state = SourceMinContentControlState()
        let host = NSHostingView(rootView: SourceMinContentControlScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 80),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let fields = sourceMinContentFields(host)
        try #require(fields.count == 2)
        let originalIDs = Set(fields.map(ObjectIdentifier.init))
        let fixedWidths = fields.map { $0.bounds.width }
        try #require(window.makeFirstResponder(fields[0]))
        let editor = try #require(fields[0].currentEditor() as? NSTextView)
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
                             replacementRange: NSRange(location: 6, length: 4))
        let text = editor.string, selection = editor.selectedRange(), marked = editor.markedRange()
        try #require(marked.location != NSNotFound)
        var source = AttributedString(text); source.font = .system(size: 20); state.firstSource = source
        for rtl in [false, true] {
            for minimum in [false, true, false, true, true, false] {
                state.rtl = rtl; state.minimum = minimum
                try await Task.sleep(for: .milliseconds(30))
                host.layoutSubtreeIfNeeded()
                #expect(Set(sourceMinContentFields(host).map(ObjectIdentifier.init)) == originalIDs)
                #expect(window.firstResponder === editor)
                #expect(editor.string == text && editor.selectedRange() == selection && editor.markedRange() == marked)
                for (field, fixed) in zip(fields, fixedWidths) {
                    #expect(field.bounds.width > 0)
                    if minimum { #expect(field.bounds.width < fixed) }
                    else { #expect(field.bounds.width == fixed) }
                }
            }
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.first == expected)
        #expect(state.second == "Alpha beta")
        #expect(window.firstResponder === editor)
    }
}
#endif
