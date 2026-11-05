#if os(iOS) || os(visionOS)
import Testing
import UIKit
import SwiftUI
@testable import swiftui

@MainActor
private func updateParagraph(_ view: TWNativeParagraphUIKitView, source: NSAttributedString,
    width: CGFloat = 260, count: Int = 2, rightToLeft: Bool = false) {
    let plan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: width, height: nil),
        count: count, preferredWidth: nil, gap: 20, fill: .balance)
    view.update(source: source, plan: plan, gap: 20, rightToLeft: rightToLeft, displayScale: 2)
    view.frame.size = plan.physicalBounds(gap: 20, rightToLeft: rightToLeft, displayScale: 2).size
}

@Test @MainActor
func uikitParagraphReflowKeepsNativeGraphAndSelection() throws {
    let text = "Office affine alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu."
    let source = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 18)])
    let view = TWNativeParagraphUIKitView(frame: .zero)
    updateParagraph(view, source: source)
    let storage = view.storage, manager = view.manager
    let interaction = try #require(view.interaction)
    let first = try #require(view.containers.first)
    let start = try #require(view.position(from: view.beginningOfDocument, offset: 7))
    let end = try #require(view.position(from: view.beginningOfDocument, offset: 74))
    view.selectedTextRange = view.textRange(from: start, to: end)
    let selected = view.selectedTextRange.flatMap { view.text(in: $0) }

    updateParagraph(view, source: source, width: 360, count: 3, rightToLeft: true)
    #expect(view.storage === storage && view.manager === manager && view.interaction === interaction)
    #expect(view.containers.first === first)
    #expect(view.selectedTextRange.flatMap { view.text(in: $0) } == selected)
    let firstOrigin = try #require(view.origins.first), lastOrigin = try #require(view.origins.last)
    #expect(firstOrigin.x > lastOrigin.x)

    let rich = NSMutableAttributedString(attributedString: source)
    rich.addAttributes([.font: UIFont.systemFont(ofSize: 24), .underlineStyle: NSUnderlineStyle.single.rawValue],
        range: NSRange(location: 7, length: 6))
    updateParagraph(view, source: rich, width: 180, count: 1)
    #expect(view.originalSource.isEqual(to: rich))
    #expect(view.selectedTextRange.flatMap { view.text(in: $0) } == selected)
    #expect(view.storage === storage && view.manager === manager && view.containers.first === first)
}

@Test @MainActor
func uikitParagraphTrailingLineUsesNativeExtraFragment() throws {
    for text in ["\n", "\n\n", "x\n"] {
        let view = TWNativeParagraphUIKitView(frame: .zero)
        updateParagraph(view, source: NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 18)]),
            width: 180, count: 1)
        let end = try #require(view.position(from: view.beginningOfDocument, offset: text.utf16.count))
        let container = try #require(view.manager.extraLineFragmentTextContainer)
        let index = try #require(view.containers.firstIndex(where: { $0 === container }))
        let caret = view.caretRect(for: end)
        #expect(caret.minY == view.manager.extraLineFragmentRect.minY + view.origins[index].y)
        #expect(caret.minX == view.manager.extraLineFragmentUsedRect.minX + view.origins[index].x)
        #expect(caret.height == view.manager.extraLineFragmentRect.height)
    }
}

@Test @MainActor
func uikitParagraphKeepsAllSerifSourceAcrossNativeContainers() {
    let text = "Office affine alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu."
    let font = UIFont(name: "TimesNewRomanPSMT", size: 18) ?? .systemFont(ofSize: 18)
    let source = NSAttributedString(string: text, attributes: [.font: font, .ligature: 1])
    let view = TWNativeParagraphUIKitView(frame: .zero)
    updateParagraph(view, source: source)
    var end = 0
    for container in view.containers {
        let range = view.manager.characterRange(forGlyphRange: view.manager.glyphRange(for: container), actualGlyphRange: nil)
        #expect(range.location == end)
        end = NSMaxRange(range)
    }
    #expect(end == source.length)
}

@Test @MainActor
func uikitParagraphDirectionalPositionsMatchNativeSourceBoundaries() throws {
    let values = [
        "Office affine alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu.",
        "Office affine\nalpha beta gamma\ndelta epsilon zeta eta theta",
        "שלום עולם טקסט עברי עם English words ועוד מילים ארוכות לבדיקת עמודות",
        "Office ffi ﬃ A👨‍👩‍👧‍👦e\u{301} 🇯🇵 हिन्दी العربية end.", "x\n", "\n", "",
    ]
    for value in values {
        let source = NSAttributedString(string: value, attributes: [
            .font: UIFont(name: "TimesNewRomanPSMT", size: 18) ?? .systemFont(ofSize: 18), .ligature: 1,
        ])
        let native = UITextView(usingTextLayoutManager: false)
        native.frame = CGRect(x: 0, y: 0, width: 120, height: 1000)
        native.textContainerInset = .zero
        native.textContainer.lineFragmentPadding = 0
        native.attributedText = source
        native.isEditable = false
        native.isSelectable = true
        native.typingAttributes = source.length > 0
            ? source.attributes(at: source.length - 1, effectiveRange: nil) : [:]
        native.layoutManager.invalidateLayout(
            forCharacterRange: NSRange(location: 0, length: source.length), actualCharacterRange: nil)
        native.layoutIfNeeded()
        native.layoutManager.ensureLayout(for: native.textContainer)
        let view = TWNativeParagraphUIKitView(frame: .zero)
        updateParagraph(view, source: source)
        for index in 0...source.length {
            let a = try #require(native.position(from: native.beginningOfDocument, offset: index))
            let b = try #require(view.position(from: view.beginningOfDocument, offset: index))
            for direction in [UITextLayoutDirection.left, .right, .up, .down] {
                for distance in [-2, -1, 0, 1, 2, 3] {
                    let expected = native.position(from: a, in: direction, offset: distance)
                        .map { native.offset(from: native.beginningOfDocument, to: $0) }
                    let actual = view.position(from: b, in: direction, offset: distance)
                        .map { view.offset(from: view.beginningOfDocument, to: $0) }
                    #expect(actual == expected)
                }
            }
        }
    }
}

@Test @MainActor
func uikitParagraphSingleColumnBalancePreservesNativeIntrinsicLineBoxes() {
    for font in [UIFont(name: "TimesNewRomanPSMT", size: 24) ?? .systemFont(ofSize: 24), .systemFont(ofSize: 18)] {
        for value in ["\n\n", "x\n\n", "alpha beta gamma delta epsilon zeta eta theta"] {
            let source = NSAttributedString(string: value, attributes: [.font: font])
            let storage = NSTextStorage(attributedString: source), manager = NSLayoutManager()
            storage.addLayoutManager(manager)
            let container = NSTextContainer(size: CGSize(width: 120, height: CGFloat.greatestFiniteMagnitude))
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            manager.ensureLayout(for: container)
            let intrinsic = max(manager.usedRect(for: container).maxY,
                manager.extraLineFragmentTextContainer == nil ? 0 : manager.extraLineFragmentRect.maxY)
            let balanced = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 120, height: nil),
                count: 1, preferredWidth: nil, gap: 20, fill: .balance)
            #expect(balanced.size.height == ceil(intrinsic))
        }
    }
}

@Test @MainActor
func uikitParagraphSourceShrinkAndCollapsedMenuAreSafe() throws {
    let view = TWNativeParagraphUIKitView(frame: .zero)
    updateParagraph(view, source: NSAttributedString(string: "abcdef", attributes: [.font: UIFont.systemFont(ofSize: 18)]))
    let start = try #require(view.position(from: view.beginningOfDocument, offset: 4))
    view.selectedTextRange = view.textRange(from: start, to: view.endOfDocument)
    updateParagraph(view, source: NSAttributedString(string: ""), count: 1)
    let selected = try #require(view.selectedTextRange)
    #expect(selected.isEmpty && view.offset(from: view.beginningOfDocument, to: selected.start) == 0)
    #expect(!view.hasText && !view.isEditable && view.plan.size.height == 0)
    #expect(!view.canPerformAction(#selector(TWNativeParagraphUIKitView.copy(_:)), withSender: nil))
    #expect(view.editMenu(for: selected, suggestedActions: []) == nil)
}
#endif
