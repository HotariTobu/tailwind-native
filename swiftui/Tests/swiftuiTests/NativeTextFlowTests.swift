import SwiftUI
import Testing
@testable import swiftui
@Test func nativeFloatPlacementHonorsPhysicalLogicalAndClearEdges() throws {
    let regions: [TW.FloatRegion] = [
        .init(side: .left, size: CGSize(width: 70, height: 60)),
        .init(side: .right, size: CGSize(width: 50, height: 30)),
        .init(side: .left, size: CGSize(width: 20, height: 10), clear: .right),
        .init(side: .right, size: CGSize(width: 80, height: 20), clear: .both)
    ]
    let frames = twNativeFloatFrames(regions, width: 180, direction: .leftToRight)
    #expect(frames == [CGRect(x: 0, y: 0, width: 70, height: 60),
        CGRect(x: 130, y: 0, width: 50, height: 30), CGRect(x: 70, y: 30, width: 20, height: 10),
        CGRect(x: 100, y: 60, width: 80, height: 20)])
    #expect(twNativeFloatFrames([.init(side: .start, size: CGSize(width: 30, height: 20))],
        width: 180, direction: .rightToLeft)[0] == CGRect(x: 150, y: 0, width: 30, height: 20))
    #expect(twNativeFloatFrames([.init(side: .none, size: CGSize(width: 30, height: 20))],
        width: 180, direction: .leftToRight)[0] == nil)
    let stacked = twNativeFloatFrames([.init(side: .left, size: CGSize(width: 120, height: 20)),
        .init(side: .right, size: CGSize(width: 80, height: 40))], width: 180, direction: .leftToRight)
    #expect(stacked[1] == CGRect(x: 100, y: 20, width: 80, height: 40))
}
#if os(macOS)
import AppKit

@MainActor @Test func nativeModernTextContainerExclusionChangesActualLineGeometry() throws {
    let editor = NSTextView(usingTextLayoutManager: true)
    editor.frame = CGRect(x: 0, y: 0, width: 240, height: 600)
    editor.textContainerInset = .zero
    let manager = try #require(editor.textLayoutManager)
    let container = try #require(editor.textContainer)
    let storage = try #require(editor.textStorage)
    container.widthTracksTextView = false
    container.heightTracksTextView = false
    container.size = CGSize(width: 240, height: 600)
    container.lineFragmentPadding = 0
    let text = String(repeating: "Native 漢字 flowing text around an original floating region. ", count: 8)
    storage.setAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 20)]))
    editor.setSelectedRange(NSRange(location: 7, length: 2))
    func lines() -> [CGRect] {
        let content = manager.textContentManager!
        manager.ensureLayout(for: content.documentRange)
        var result: [CGRect] = []
        manager.enumerateTextLayoutFragments(from: content.documentRange.location, options: [.ensuresLayout]) { fragment in
            for line in fragment.textLineFragments {
                result.append(line.typographicBounds.offsetBy(dx: fragment.layoutFragmentFrame.minX, dy: fragment.layoutFragmentFrame.minY))
            }
            return true
        }
        return result
    }
    let before = lines()
    let foreign = NSBezierPath(rect: CGRect(x: 239, y: 500, width: 1, height: 1))
    container.exclusionPaths = [foreign]
    container.flowAround([.init(side: .left, size: CGSize(width: 70, height: 65))])
    try #require(container.exclusionPaths.count == 2 && container.exclusionPaths[0] === foreign)
    manager.invalidateLayout(for: manager.textContentManager!.documentRange)
    let wrapped = lines()
    print("NATIVE_FLOAT before=\(before.prefix(5)) after=\(wrapped.prefix(7))")
    try #require(before.count > 4 && wrapped.count > 4)
    try #require(wrapped[0].minX >= 70 && wrapped[0].maxX <= 240.01)
    try #require(wrapped.contains { $0.minY >= 65 && abs($0.minX) < 0.01 })
    try #require(editor.string == text && editor.textStorage === storage && editor.textLayoutManager === manager)
    try #require(editor.selectedRange() == NSRange(location: 7, length: 2))
    container.flowAround([], active: false)
    try #require(container.exclusionPaths.count == 1 && container.exclusionPaths[0] === foreign)
    manager.invalidateLayout(for: manager.textContentManager!.documentRange)
    try #require(lines() == before)
}
#endif
#if os(macOS)
@MainActor @Test func nativeFloatOwnedPathsRemainIdempotent() throws {
    let editor = NSTextView(usingTextLayoutManager: true)
    editor.frame = CGRect(x: 0, y: 0, width: 240, height: 400)
    let container = try #require(editor.textContainer)
    container.widthTracksTextView = false; container.heightTracksTextView = false
    container.size = CGSize(width: 240, height: 400)
    let foreign = NSBezierPath(rect: CGRect(x: 0, y: 0, width: 70, height: 65))
    container.exclusionPaths = [foreign]
    for (index, active) in [true, true, false, true, false].enumerated() {
        let frames = container.flowAround([.init(side: .start, size: CGSize(width: 70, height: 65)),
            .init(side: .right, size: CGSize(width: 40, height: 20), clear: .both)], active: active)
        print("FLOAT_PATH_OWNERSHIP index=\(index) active=\(active) frames=\(frames) actual=\(container.exclusionPaths.map { $0.bounds })")
        try #require(container.exclusionPaths.count == (active ? 3 : 1))
        try #require(container.exclusionPaths[0] === foreign)
    }
}
extension NativeControlTests {
    @Test func nativeFloatFlowKeepsOriginalFocusedMarkedEditor() async throws {
        try await withNativeApplication(testName: "nativeFloatFlowKeepsOriginalFocusedMarkedEditor") {
            let editor = NSTextView(usingTextLayoutManager: true)
            editor.frame = CGRect(x: 0, y: 0, width: 240, height: 400)
            editor.textContainerInset = .zero
            let manager = try #require(editor.textLayoutManager)
            let container = try #require(editor.textContainer)
            let storage = try #require(editor.textStorage)
            container.widthTracksTextView = false; container.heightTracksTextView = false
            container.size = CGSize(width: 240, height: 400); container.lineFragmentPadding = 0
            storage.setAttributedString(NSAttributedString(string: String(repeating: "Native 漢字 flowing paragraph. ", count: 8),
                attributes: [.font: NSFont.systemFont(ofSize: 20)]))
            let window = NSWindow(contentRect: editor.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = editor
            defer { window.close() }
            try #require(window.makeFirstResponder(editor))
            editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: 7, length: 2))
            let text = NSAttributedString(attributedString: storage)
            let marked = editor.markedRange(), selected = editor.selectedRange()
            try #require(editor.hasMarkedText() && marked.length > 0)
            let foreign = NSBezierPath(rect: CGRect(x: 300, y: 0, width: 5, height: 20))
            container.exclusionPaths = [foreign]
            for active in [true, true, false, true, false] {
                container.flowAround([.init(side: .start, size: CGSize(width: 70, height: 65)),
                    .init(side: .right, size: CGSize(width: 40, height: 20), clear: .both)], active: active)
                manager.ensureLayout(for: manager.textContentManager!.documentRange)
                try #require(storage.isEqual(to: text) && editor.textStorage === storage && editor.textLayoutManager === manager)
                try #require(editor.markedRange() == marked && editor.selectedRange() == selected && window.firstResponder === editor)
                print("FLOAT_NATIVE_OWNERSHIP active=\(active) paths=\(container.exclusionPaths.map { $0.bounds })")
                try #require(container.exclusionPaths.count == (active ? 3 : 1) && container.exclusionPaths[0] === foreign)
            }
            editor.insertText("確", replacementRange: editor.markedRange())
            try #require(!editor.hasMarkedText() && editor.string.contains("確") && window.firstResponder === editor)
        }
    }
}
#endif
