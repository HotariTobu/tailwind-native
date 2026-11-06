import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private func attributedFloatDescendants(_ view: NSView) -> [NSView] {
    [view] + view.subviews.flatMap(attributedFloatDescendants)
}

struct NativeAttributedFloatTests {
    @Test @MainActor func nativeAttributedFloatPreservesExplicitRunsAndInheritsOnlyAbsentDefaults() throws {
        let source = NSMutableAttributedString(string: String(repeating: "Native 漢字 original paragraph. ", count: 8))
        let link = URL(string: "https://example.com/original")!
        source.addAttributes([.font: NSFont.boldSystemFont(ofSize: 18), .foregroundColor: NSColor.red, .link: link],
            range: NSRange(location: 0, length: 6))
        let original = NSAttributedString(attributedString: source)
        let host = NSHostingView(rootView: TW.float(source, selectable: true) {
            Color.blue.frame(width: 80, height: 65).floatLeft()
        }.font(.system(size: 24)).text(Color(red: 0.1, green: 0.7, blue: 0.2)))
        host.sizingOptions = []
        host.frame = CGRect(x: 0, y: 0, width: 240, height: 600)
        host.layoutSubtreeIfNeeded()
        let native = try #require(attributedFloatDescendants(host).compactMap { $0 as? TWNativeParagraphColumnsView }.first)
        let body = try #require(native.textViews.first)
        try #require(source.isEqual(to: original))
        try #require(native.storage.string == source.string)
        try #require(native.storage.attribute(.link, at: 0, effectiveRange: nil) as? URL == link)
        try #require((native.storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize == 18)
        try #require((native.storage.attribute(.font, at: 7, effectiveRange: nil) as? NSFont)?.pointSize == 24)
        let explicit = try #require((native.storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)?.usingColorSpace(.sRGB))
        let inherited = try #require((native.storage.attribute(.foregroundColor, at: 7, effectiveRange: nil) as? NSColor)?.usingColorSpace(.sRGB))
        try #require(abs(explicit.redComponent - 1) < 0.01 && abs(explicit.greenComponent) < 0.01)
        try #require(abs(inherited.redComponent - 0.1) < 0.01 && abs(inherited.greenComponent - 0.7) < 0.01)
        try #require(body.isSelectable && !body.isEditable)
        let container = try #require(body.textContainer)
        try #require(container.exclusionPaths.first?.bounds == CGRect(x: 0, y: 0, width: 80, height: 65))
        try #require(native.manager.lineFragmentUsedRect(forGlyphAt: 0, effectiveRange: nil).minX >= 80)
        let plan = try #require(native.committedPlan)
        try #require(abs(native.manager.usedRect(for: container).maxY - plan.size.height) < 0.01)
    }
}
#endif
