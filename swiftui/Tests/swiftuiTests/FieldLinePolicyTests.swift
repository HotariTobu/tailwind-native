import SwiftUI
import Testing
import Synchronization
@testable import swiftui
#if os(macOS)
import AppKit

private final class FieldPolicyCounter: Sendable { let value = Mutex(0) }
private final class FieldPolicyExternalDelegate: NSObject, NSTextLayoutManagerDelegate {
    func textLayoutManager(_ manager: NSTextLayoutManager, shouldBreakLineBefore location: any NSTextLocation, hyphenating: Bool) -> Bool { true }
}
private final class FieldPolicyRenderingDelegate: NSObject, NSTextLayoutManagerDelegate {
    let font: NSFont
    var calls = 0
    init(font: NSFont) { self.font = font }
    func textLayoutManager(_ manager: NSTextLayoutManager, renderingAttributesForLink link: Any,
                           at location: any NSTextLocation, defaultAttributes: [NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any]? {
        calls += 1
        return [.font: font]
    }
}

@MainActor @Test func nativeManualPolicyDelegateKVOIncludesActivationAndReplacement() throws {
    let manager = NSTextLayoutManager(), external = FieldPolicyExternalDelegate()
    let count = FieldPolicyCounter()
    let observation = manager.observe(\.delegate, options: [.new]) { _, _ in count.value.withLock { $0 += 1 } }
    defer { observation.invalidate() }
    var previous = 0
    func changed() throws {
        let current = count.value.withLock { $0 }
        try #require(current > previous)
        previous = current
    }
    manager.hyphensManual(); try changed()
    let proxy = try #require(manager.delegate)
    manager.hyphensManual(); try #require(manager.delegate === proxy)
    manager.hyphensManual(false); try changed()
    manager.delegate = external; try changed()
    try #require(manager.twNativeManualHyphenationSnapshot() == nil)
    manager.hyphensManual(); try changed()
    try #require(manager.twNativeManualHyphenationSnapshot() == nil)
}

@MainActor @Test func nativeManualPolicySnapshotCopiesOnlyItsOwnDecision() throws {
    let manager = NSTextLayoutManager()
    #expect(try #require(manager.twNativeManualHyphenationSnapshot()).makeDelegate() == nil)
    manager.hyphensManual()
    let snapshot = try #require(manager.twNativeManualHyphenationSnapshot())
    #expect(snapshot.enabled)
    let first = try #require(snapshot.makeDelegate()), second = try #require(snapshot.makeDelegate())
    #expect(first !== second && first !== manager.delegate)
    manager.usesHyphenation = false
    #expect(manager.twNativeManualHyphenationSnapshot() == snapshot)
    withExtendedLifetime([first, second]) {}
}

@MainActor @Test func nativeManualPolicyLinkEligibilityIsSourceScoped() throws {
    let manager = NSTextLayoutManager(), content = NSTextContentStorage()
    content.addTextLayoutManager(manager)
    let renderer = FieldPolicyRenderingDelegate(font: NSFont.systemFont(ofSize: 80))
    content.textStorage?.setAttributedString(NSAttributedString(string: "plain native text"))
    manager.delegate = renderer
    #expect(manager.twNativeManualHyphenationSnapshot() != nil)
    #expect(manager.twNativeManualHyphenationSnapshot(linksMayBeDetected: true) == nil)
    manager.hyphensManual()
    #expect(manager.twNativeManualHyphenationSnapshot()?.enabled == true)
    content.textStorage?.addAttribute(.link, value: URL(string: "https://example.com")!, range: NSRange(location: 0, length: 5))
    #expect(manager.twNativeManualHyphenationSnapshot() == nil)
    manager.hyphensManual(false)
    #expect(manager.twNativeManualHyphenationSnapshot() == nil)
    content.textStorage?.removeAttribute(.link, range: NSRange(location: 0, length: 5))
    #expect(manager.twNativeManualHyphenationSnapshot() != nil)
    #expect(renderer.calls == 0, "Snapshot capture must not invoke application callbacks")
}

@MainActor @Test(arguments: ["none", "document", "rendering"])
func nativeLinkRenderingDelegateMetricsDependOnAnActualLink(_ kind: String) throws {
    let linked = kind == "document"
    let manager = NSTextLayoutManager(), content = NSTextContentStorage()
    content.addTextLayoutManager(manager)
    manager.textContainer = NSTextContainer(size: CGSize(width: 100, height: 1000))
    let link = URL(string: "https://example.com")!
    var attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 20)]
    if kind == "document" { attributes[.link] = link }
    content.textStorage?.setAttributedString(NSAttributedString(string: "Linked text with several words", attributes: attributes))
    func bounds() -> CGRect {
        manager.ensureLayout(for: content.documentRange)
        return manager.usageBoundsForTextContainer
    }
    func pixels() throws -> Data {
        let bitmap = try #require(CGContext(data: nil, width: 400, height: 1000, bitsPerComponent: 8,
            bytesPerRow: 1600, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        manager.enumerateTextLayoutFragments(from: content.documentRange.location, options: [.ensuresLayout]) { fragment in
            fragment.draw(at: .zero, in: bitmap)
            return true
        }
        return Data(bytes: try #require(bitmap.data), count: 1_600_000)
    }
    if kind == "rendering" { manager.setRenderingAttributes([.link: link], for: content.documentRange) }
    let beforePixels = try pixels(), native = bounds()
    try #require(beforePixels.contains { $0 != 0 }, "The native bitmap must contain actual glyphs")
    let rendering = FieldPolicyRenderingDelegate(font: NSFont.systemFont(ofSize: 80))
    manager.delegate = rendering
    manager.invalidateLayout(for: content.documentRange)
    if kind == "rendering" { manager.setRenderingAttributes([.link: link], for: content.documentRange) }
    let afterPixels = try pixels(), after = bounds()
    print("LINK_METRICS kind=\(kind) callbacks=\(rendering.calls) before=\(native) after=\(after) changedPaint=\(afterPixels != beforePixels)")
    if linked {
        #expect(rendering.calls > 0)
        #expect(after != native)
        #expect(afterPixels != beforePixels)
    } else {
        #expect(rendering.calls == 0)
        #expect(after == native)
        #expect(afterPixels == beforePixels)
    }
}
#endif
