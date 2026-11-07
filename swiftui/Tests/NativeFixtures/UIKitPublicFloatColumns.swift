// Standalone native UIKit/Catalyst fixture. Build against the enable-testing module.
#if os(iOS) || os(visionOS)
import UIKit
import SwiftUI
import Combine
import Darwin
@testable import swiftui

private func demand(_ condition: Bool, _ message: String) {
    guard condition else { print("FAIL \(message)"); fflush(stdout); exit(1) }
}

@MainActor private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }

@MainActor private final class FloatState: ObservableObject {
    let source: NSAttributedString
    @Published var cap: CGFloat
    @Published var childHeight: CGFloat
    @Published var secondHeight: CGFloat
    @Published var direction = LayoutDirection.leftToRight
    @Published var clear = true
    @Published var keep = false
    @Published var modernHeight: AttributedString.LineHeight?
    var frames: [Int: CGRect] = [:]
    weak var input: UITextField?
    var inputCreates = 0
    init(source: NSAttributedString, cap: CGFloat, secondHeight: CGFloat) {
        self.source = source; self.cap = cap; self.childHeight = cap; self.secondHeight = secondHeight
    }
}

private struct OriginalFloatInput: UIViewRepresentable {
    let state: FloatState
    func makeUIView(context: Context) -> UITextField {
        let field = UITextField(frame: .zero)
        field.text = "Kept"; field.accessibilityIdentifier = "original-float-input"
        state.inputCreates += 1; state.input = field
        return field
    }
    func updateUIView(_ field: UITextField, context: Context) {}
}

@MainActor private struct HalfColumnInput: @preconcurrency Layout {
    let height: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: (proposal.width ?? 0) / 2, height: height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
            proposal: ProposedViewSize(bounds.size))
    }
}

private struct FloatRoot: View {
    @ObservedObject var state: FloatState
    var body: some View {
        TW.float(state.source, count: 2, columnGap: 10, fill: .auto,
            fragmentationRanges: state.keep ? [.init(start: 1, end: 2, policy: .init(avoidInside: true))] : []) {
            HalfColumnInput(height: state.childHeight) { OriginalFloatInput(state: state) }
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("float-columns")) }) { state.frames[0] = $0 }
                .floatStart()
            Color.blue.frame(width: 60, height: state.secondHeight)
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("float-columns")) }) { state.frames[1] = $0 }
                .floatEnd().clearBoth(state.clear)
        }
        .coordinateSpace(name: "float-columns")
        .environment(\.layoutDirection, state.direction)
        .lineHeight(state.modernHeight)
        .frame(width: 250, height: state.cap)
    }
}

@MainActor private func reference(_ source: NSAttributedString, modern: Bool) -> UITextView {
    let view = UITextView(usingTextLayoutManager: modern)
    view.frame = CGRect(x: 0, y: 0, width: 120, height: 1)
    view.textContainerInset = .zero
    let box = view.textContainer
    box.widthTracksTextView = false; box.heightTracksTextView = false
    box.size = CGSize(width: 120, height: CGFloat.greatestFiniteMagnitude)
    box.lineFragmentPadding = 0
    view.attributedText = source
    view.typingAttributes = source.attributes(at: source.length - 1, effectiveRange: nil)
    view.layoutIfNeeded()
    return view
}

private struct Row {
    let characters: NSRange
    let height: CGFloat
    let baseline: CGFloat
    let bottom: CGFloat
}

@MainActor private func legacyRows(_ manager: NSLayoutManager, in box: NSTextContainer) -> [Row] {
    manager.ensureLayout(for: box)
    let glyphs = manager.glyphRange(for: box)
    var rows: [Row] = []
    if glyphs.length > 0 {
        manager.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, glyphs, _ in
            rows.append(.init(characters: manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil),
                height: rect.height, baseline: manager.location(forGlyphAt: glyphs.location).y, bottom: rect.maxY))
        }
    }
    return rows
}

@MainActor private func modernRows(_ view: UITextView) -> [Row] {
    guard let manager = view.textLayoutManager, let content = manager.textContentManager else {
        print("FAIL reference lost TextKit2"); exit(1)
    }
    var rows: [Row] = []
    manager.ensureLayout(for: content.documentRange)
    manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
        guard let range = fragment.textElement?.elementRange else { return false }
        let start = content.offset(from: content.documentRange.location, to: range.location)
        for line in fragment.textLineFragments where line.characterRange.length > 0 {
            rows.append(.init(characters: NSRange(location: start + line.characterRange.location,
                length: line.characterRange.length), height: line.typographicBounds.height,
                baseline: line.glyphOrigin.y, bottom: fragment.layoutFragmentFrame.minY + line.typographicBounds.maxY))
        }
        return true
    }
    return rows
}

@main @MainActor final class FloatFixture: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        setbuf(stdout, nil)
        DispatchQueue.global().asyncAfter(deadline: .now() + 25) { print("FAIL watchdog"); exit(2) }
        Task { @MainActor in
            let font = UIFont.monospacedSystemFont(ofSize: 16, weight: .regular)
            let link = URL(string: "https://example.com/uikit-float-columns")!
            let source = NSAttributedString(string: "aa bb cc dd ee ff gg hh ii jj", attributes: [.font: font, .link: link])
            let wide = reference(source, modern: false)
            let wideRows = legacyRows(wide.layoutManager, in: wide.textContainer)
            demand(wideRows.count == 3, "independent ordinary native reference rows \(wideRows.count)")
            let cap = wideRows.last!.bottom
            let state = FloatState(source: source, cap: cap, secondHeight: wideRows[1].bottom)
            let host = UIHostingController(rootView: FloatRoot(state: state))
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 500, height: 400))
            self.window = window; window.rootViewController = host; window.makeKeyAndVisible()
            @MainActor func settle() async {
                for _ in 0..<5 {
                    host.view.setNeedsLayout(); host.view.layoutIfNeeded()
                    try? await Task.sleep(for: .milliseconds(25))
                }
            }
            await settle()
            guard let owner = descendants(host.view).compactMap({ $0 as? TWNativeParagraphUIKitView }).first,
                let input = state.input else { print("FAIL public UIKit owner/child missing"); exit(1) }
            let manager = owner.manager, storage = owner.storage, interaction = owner.interaction
            demand(window.isKeyWindow && owner.window === window && input.window === window, "positive native window attachment")
            demand(owner.plan.columnWidth == 120 && owner.plan.floatPlacements.map(\.column) == [0, 1], "column width/clear")
            demand(state.frames[0]?.width == 60 && state.frames[0]?.minX == 0 && state.frames[1]?.minX == 190, "actual original child positions \(state.frames)")
            demand(manager.glyphRange(for: owner.containers[0]).length == 0, "child-only native prefix")
            demand(owner.accessibilityTextInputResponder === owner && owner.isAccessibilityElement, "native AX text owner")
            demand(owner.becomeFirstResponder(), "native readonly focus")
            let start = owner.position(from: owner.beginningOfDocument, offset: 1)!
            let end = owner.position(from: owner.beginningOfDocument, offset: 4)!
            owner.selectedTextRange = owner.textRange(from: start, to: end)
            @MainActor func checkIdentity() {
                demand(descendants(host.view).contains { $0 === owner }, "paragraph owner recreated")
                demand(owner.manager === manager && owner.storage === storage && owner.interaction === interaction, "original native graph lost")
                demand(storage.string == source.string && storage.attribute(.font, at: 0, effectiveRange: nil) as? UIFont == font
                    && storage.attribute(.link, at: 0, effectiveRange: nil) as? URL == link, "native source/font/link")
                demand(state.input === input && state.inputCreates == 1, "original native input recreated")
                demand(owner.selectedTextRange.flatMap { owner.text(in: $0) } == "a b", "native selection changed")
            }
            @MainActor func assertKept(_ expected: [Row], independent: UITextView, label: String) {
                checkIdentity()
                demand(owner.isFirstResponder, "\(label) native readonly focus lost")
                let populated = owner.containers.enumerated().filter { manager.glyphRange(for: $0.element).length > 0 }
                demand(populated.count == 1 && populated.first?.offset == 2, "\(label) keep: actual \(populated.map(\.offset))")
                let actual = legacyRows(manager, in: populated[0].element)
                demand(actual.map(\.characters) == expected.map(\.characters), "\(label) whole-source ranges")
                demand(actual.map(\.height) == expected.map(\.height) && actual.map(\.baseline) == expected.map(\.baseline), "\(label) native metrics")
                let caret = owner.caretRect(for: start)
                let independentPosition = independent.position(from: independent.beginningOfDocument, offset: 1)!
                let expectedCaret = independent.caretRect(for: independentPosition).offsetBy(dx: owner.origins[2].x, dy: owner.origins[2].y)
                demand(caret == expectedCaret && caret.height > 0, "\(label) native caret \(caret) expected \(expectedCaret)")
            }
            state.keep = true; await settle()
            let ordinary = reference(owner.originalSource, modern: false)
            if CommandLine.arguments.contains("--caret-trace") {
                let blocked = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 120, height: cap * 2))
                for pathsBeforeSource in [false, true] {
                    let stock = UITextView(usingTextLayoutManager: false)
                    stock.frame = CGRect(x: 0, y: 0, width: 120, height: 1)
                    stock.textContainerInset = .zero; stock.isEditable = false; stock.isSelectable = true
                    stock.textContainer.widthTracksTextView = false; stock.textContainer.heightTracksTextView = false
                    stock.textContainer.size = CGSize(width: 120, height: CGFloat.greatestFiniteMagnitude)
                    stock.textContainer.lineFragmentPadding = 0
                    if pathsBeforeSource { stock.textContainer.exclusionPaths = [blocked] }
                    stock.attributedText = owner.originalSource
                    stock.typingAttributes = owner.originalSource.attributes(at: owner.originalSource.length - 1, effectiveRange: nil)
                    if !pathsBeforeSource { stock.textContainer.exclusionPaths = [blocked] }
                    for mode in ["detached", "fitted", "attached"] {
                        if mode == "fitted" {
                            stock.isScrollEnabled = false; stock.contentInsetAdjustmentBehavior = .never
                            stock.frame.size.height = cap * 3
                        } else if mode == "attached" {
                            stock.isUserInteractionEnabled = false; stock.alpha = 0.001
                            host.view.addSubview(stock)
                        }
                        stock.setNeedsLayout(); stock.layoutIfNeeded()
                        let rows = legacyRows(stock.layoutManager, in: stock.textContainer)
                        let position = stock.position(from: stock.beginningOfDocument, offset: 1)!
                        let caret = stock.caretRect(for: position)
                        let inputView = (stock as any UITextInput).textInputView ?? stock
                        let caretInView = inputView.convert(caret, to: stock)
                        let visibleGlyphs = stock.layoutManager.glyphRange(forBoundingRect: stock.bounds, in: stock.textContainer)
                        let visibleCharacters = stock.layoutManager.characterRange(forGlyphRange: visibleGlyphs, actualGlyphRange: nil)
                        print("STOCK_CARET beforeSource=\(pathsBeforeSource) mode=\(mode) source=\(stock.attributedText.string) caretIndex=1 caret=\(caret) inView=\(caretInView) inputView=\(type(of: inputView)) inputFrame=\(inputView.frame) rows=\(rows.map { ($0.characters, $0.bottom - $0.height, $0.height) }) visible=\(visibleCharacters) contentOffset=\(stock.contentOffset) bounds=\(stock.bounds)")
                    }
                    stock.removeFromSuperview()
                }
            }
            assertKept(legacyRows(ordinary.layoutManager, in: ordinary.textContainer), independent: ordinary, label: "ordinary")
            state.modernHeight = .exact(points: 36); await settle()
            demand(owner.originalSource.attribute(.twNativeModernLineHeight, at: 0, effectiveRange: nil) as? Bool == true, "modern inherited native style not installed")
            let modern = reference(owner.originalSource, modern: true)
            let modernExpected = modernRows(modern)
            demand(modernExpected.count == 3, "independent modern reference rows")
            state.cap = modernExpected.last!.bottom; state.childHeight = state.cap; state.secondHeight = modernExpected[1].bottom
            await settle()
            assertKept(modernExpected, independent: modern, label: "modern")
            state.keep = false; await settle(); checkIdentity()
            let varying = reference(owner.originalSource, modern: true)
            varying.textContainer.exclusionPaths = [UIBezierPath(rect: CGRect(x: 60, y: 0, width: 60, height: modernExpected[1].bottom))]
            let varyingExpected = modernRows(varying)
            demand(varyingExpected.count == 4, "independent modern narrow-to-wide reference")
            varying.isScrollEnabled = false; varying.contentInsetAdjustmentBehavior = .never
            varying.frame.size.height = varyingExpected.last!.bottom
            varying.setNeedsLayout(); varying.layoutIfNeeded()
            varying.textLayoutManager?.textViewportLayoutController.layoutViewport()
            let actual = owner.containers.enumerated().flatMap { column, box in
                legacyRows(manager, in: box).map { (column, $0) }
            }
            demand(actual.map { $0.0 } == [1, 1, 2, 2], "actual modern widow continuation \(actual.map { $0.0 })")
            demand(actual.map { $0.1.characters } == varyingExpected.map(\.characters), "actual modern variable-width source ranges")
            demand(actual.map { $0.1.height } == varyingExpected.map(\.height) && actual.map { $0.1.baseline } == varyingExpected.map(\.baseline),
                "actual modern variable-width metrics")
            let continuation = varyingExpected[2]
            let offset = continuation.characters.location
            let actualPosition = owner.position(from: owner.beginningOfDocument, offset: offset)!
            let referencePosition = varying.position(from: varying.beginningOfDocument, offset: offset)!
            let referenceCaret = varying.caretRect(for: referencePosition).offsetBy(dx: owner.origins[2].x,
                dy: owner.origins[2].y - (continuation.bottom - continuation.height))
            demand(owner.caretRect(for: actualPosition) == referenceCaret && referenceCaret.height > 0, "modern continuation caret")
            demand(input.becomeFirstResponder(), "original UIKit input focus")
            input.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0))
            guard let marked = input.markedTextRange else { print("FAIL positive native composition"); exit(1) }
            let mark = input.text(in: marked)
            state.cap *= 2; state.clear = false; state.direction = .rightToLeft; state.keep = false
            await settle(); checkIdentity()
            demand(input.isFirstResponder && input.markedTextRange.flatMap { input.text(in: $0) } == mark, "original UIKit IME/focus")
            demand(state.frames[0]?.minX == 190 && state.frames[1]?.minX == 130, "actual RTL child placement \(state.frames)")
            print("PASS UIKit public float columns, ordinary+modern native keep/widows/caret, original source/AX/selection/IME")
            window.isHidden = true; self.window = nil; exit(0)
        }
        return true
    }
}
#endif
