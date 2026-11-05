#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

private final class ParagraphContainerSizingObserver: NSObject, NSLayoutManagerDelegate {
    var widths: [[CGFloat]] = []
    func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
        in container: NSTextContainer, forGlyphRange range: NSRange) -> Bool {
        widths.append(manager.textContainers.map { $0.size.width })
        return false
    }
}
@MainActor @Test func paragraphContainersHaveResolvedSizesDuringNativeLinkedLayout() throws {
    let font = NSFont.systemFont(ofSize: 24)
    let style = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: .exact(points: 64)))
    func source(_ value: String) -> NSAttributedString { NSAttributedString(string: value, attributes: [.font: font, .paragraphStyle: style]) }
    let native = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 180, height: 240))
    let observer = ParagraphContainerSizingObserver()
    native.manager.delegate = observer
    native.fill = .auto
    let initial = source("one\ntwo\nthree")
    native.count = 1
    native.committedPlan = twNativeParagraphPlan(initial, proposal: ProposedViewSize(width: 180, height: 240),
        count: 1, preferredWidth: nil, gap: 0, fill: .auto)
    native.update(source: initial, font: font)
    native.layout()
    let selected = try #require(native.textViews.first)
    selected.setSelectedRange(NSRange(location: 1, length: 3))
    let storage = native.storage, manager = native.manager
    for (count, width, value) in [
        (2, CGFloat(240), String(repeating: "alpha beta gamma delta ", count: 6) + "\nsecond"),
        (3, CGFloat(300), String(repeating: "A😀日本語 beta gamma ", count: 8) + "\nthird"),
        (1, CGFloat(180), "restored\nsource"),
    ] {
        let attributed = source(value)
        let plan = twNativeParagraphPlan(attributed, proposal: ProposedViewSize(width: width, height: 240),
            count: count, preferredWidth: nil, gap: 0, fill: .auto)
        observer.widths = []
        native.count = count
        native.committedPlan = plan
        native.update(source: attributed, font: font)
        native.layout()
        #expect(native.storage === storage && native.manager === manager)
        #expect(native.textViews.contains { $0 === selected })
        #expect(selected.selectedRange() == NSRange(location: 1, length: 3))
        #expect(storage.string == value)
        #expect(!observer.widths.isEmpty)
        for widths in observer.widths {
            #expect(widths.allSatisfy { $0 > 0 }, "Uninitialized container exposed during native layout: \(widths)")
            #expect(Set(widths).count <= 1, "Mixed column widths exposed during native layout: \(widths)")
        }
        #expect(manager.textContainers.allSatisfy { $0.size.width == max(1, plan.columnWidth) })
        #expect(manager.textContainers.allSatisfy { !$0.widthTracksTextView && !$0.heightTracksTextView })
    }
}
#endif
