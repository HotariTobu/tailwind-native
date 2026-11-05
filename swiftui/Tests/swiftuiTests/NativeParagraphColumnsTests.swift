#if canImport(AppKit)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor private func paragraphSource(_ size: CGFloat = 16) -> NSAttributedString {
    _ = NSApplication.shared
    return NSAttributedString(string: "alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu\nSecond paragraph retains source.",
        attributes: [.font: NSFont.monospacedSystemFont(ofSize: size, weight: .regular)])
}
@MainActor private func nativeRanges(_ view: TWNativeParagraphColumnsView) -> [NSRange] {
    view.manager.textContainers.map { view.manager.characterRange(forGlyphRange: view.manager.glyphRange(for: $0), actualGlyphRange: nil) }
}
@MainActor @Test func nativeParagraphBalanceAndAutoUseActualTextFlow() {
    let source = paragraphSource()
    let balanced = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 320, height: nil), count: 2, preferredWidth: nil, gap: 20, fill: .balance)
    let auto = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 320, height: nil), count: 2, preferredWidth: nil, gap: 20, fill: .auto)
    #expect(balanced.columnCount == 2)
    #expect(auto.columnCount == 1)
    #expect(balanced.size.height < auto.size.height)
    let finite = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 320, height: 40), count: 2, preferredWidth: nil, gap: 20, fill: .auto)
    #expect(finite.columnCount > 2)
    #expect(finite.size.height == 40)
    #expect(finite.columnWidth == 150)
}
@MainActor @Test func paragraphPlanMatchesFullyInstalledSerifContainerChain() {
    _ = NSApplication.shared
    let text = "Office affine alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu."
    for font in [NSFont(name: "TimesNewRomanPSMT", size: 18)!, .systemFont(ofSize: 18)] {
        for value in [text, text + "\n", "\n"] {
            let source = NSAttributedString(string: value, attributes: [.font: font, .ligature: 1])
            let plan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 260, height: nil),
                count: 2, preferredWidth: nil, gap: 20, fill: .balance)
            let storage = NSTextStorage(attributedString: source), manager = NSLayoutManager()
            storage.addLayoutManager(manager)
            for height in plan.columnHeights {
                let container = NSTextContainer(size: CGSize(width: plan.columnWidth, height: height))
                container.lineFragmentPadding = 0
                manager.addTextContainer(container)
            }
            manager.invalidateLayout(forCharacterRange: NSRange(location: 0, length: source.length), actualCharacterRange: nil)
            var end = 0
            for container in manager.textContainers {
                manager.ensureLayout(for: container)
                let range = manager.characterRange(forGlyphRange: manager.glyphRange(for: container), actualGlyphRange: nil)
                #expect(range.location == end)
                end = NSMaxRange(range)
            }
            #expect(end == source.length)
            if value.hasSuffix("\n") { #expect(manager.extraLineFragmentTextContainer != nil) }
        }
    }
}
@MainActor @Test func paragraphSingleColumnBalancePreservesNativeIntrinsicLineBoxes() {
    _ = NSApplication.shared
    for font in [NSFont(name: "TimesNewRomanPSMT", size: 24) ?? .systemFont(ofSize: 24), .systemFont(ofSize: 18)] {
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
@MainActor @Test func paragraphMeasurementDoesNotMutateNativeSelectionOrLayout() {
    let view = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 320, height: 100))
    view.count = 2; view.gap = 20; view.fill = .auto
    view.update(source: paragraphSource(), font: .systemFont(ofSize: 16))
    view.layoutSubtreeIfNeeded()
    let selection = NSRange(location: 3, length: 60)
    view.textViews[0].setSelectedRange(selection)
    let frames = view.textViews.map(\.frame)
    let identities = view.textViews.map(ObjectIdentifier.init)
    let containers = view.manager.textContainers.map(\.size)
    for proposal in [ProposedViewSize(width: 150, height: 35), .unspecified, ProposedViewSize(width: 400, height: nil)] {
        _ = view.plan(proposal)
        #expect(view.textViews.map(\.frame) == frames)
        #expect(view.textViews.map(ObjectIdentifier.init) == identities)
        #expect(view.manager.textContainers.map(\.size) == containers)
        #expect(view.textViews.allSatisfy { $0.selectedRange() == selection })
    }
}
@MainActor @Test func paragraphNativeSourceSelectionAndStyledRunsSurviveReflow() {
    let source = NSMutableAttributedString(attributedString: paragraphSource())
    let explicit = NSRange(location: 6, length: 12)
    let styled = NSFont.monospacedSystemFont(ofSize: 19, weight: .bold)
    source.addAttributes([.font: styled, .foregroundColor: NSColor.red, .underlineStyle: 1], range: explicit)
    let view = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 320, height: 100))
    view.count = 2; view.gap = 20
    view.update(source: source, font: .systemFont(ofSize: 16)); view.layoutSubtreeIfNeeded()
    let original = ObjectIdentifier(view.storage)
    let first = view.textViews[0]
    let selection = NSRange(location: 3, length: 60)
    first.setSelectedRange(selection)
    for rtl in [false, true] {
        for count in [2, 3] {
            view.count = count; view.rightToLeft = rtl; view.frame.size = CGSize(width: 400, height: 80)
            view.update(source: source, font: .systemFont(ofSize: 40)); view.layoutSubtreeIfNeeded()
            #expect(ObjectIdentifier(view.storage) == original && view.textViews[0] === first)
            #expect(view.textViews.allSatisfy { $0.selectedRange() == selection })
            let ranges = nativeRanges(view)
            #expect(ranges.map { (source.string as NSString).substring(with: $0) }.joined() == source.string)
            #expect(view.storage.attribute(.font, at: explicit.location, effectiveRange: nil) as? NSFont == styled)
            #expect(view.storage.attribute(.foregroundColor, at: explicit.location, effectiveRange: nil) as? NSColor == .red)
            #expect(view.textViews.allSatisfy { !$0.isEditable && $0.isSelectable && $0.accessibilityRole() == .textArea })
            if rtl { #expect(first.frame.maxX == view.bounds.width) }
        }
    }
}

@MainActor @Test func paragraphEmptyIntrinsicAndTinyFragmentainersPreserveNativeSource() {
    _ = NSApplication.shared
    let empty = twNativeParagraphPlan(NSAttributedString(string: ""), proposal: .unspecified, count: 2, preferredWidth: nil, gap: 20, fill: .balance)
    #expect(empty.size.height == 0 && empty.columnCount == 0)
    let source = NSMutableAttributedString(attributedString: paragraphSource())
    source.addAttribute(.font, value: NSFont.systemFont(ofSize: 40), range: NSRange(location: 18, length: 7))
    let ideal = twNativeParagraphPlan(source, proposal: .unspecified, count: 2, preferredWidth: nil, gap: 20, fill: .balance)
    let infinite = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: .infinity, height: nil), count: 2, preferredWidth: nil, gap: 20, fill: .balance)
    #expect(ideal.size == infinite.size && ideal.size.width > 20)
    let preferred = twNativeParagraphPlan(source, proposal: .unspecified, count: 2, preferredWidth: 150, gap: 20, fill: .balance)
    #expect(preferred.size.width == 320 && preferred.columnWidth == 150)
    let view = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 320, height: 1))
    view.count = 2; view.gap = 20; view.fill = .auto
    view.update(source: source, font: .systemFont(ofSize: 16)); view.layoutSubtreeIfNeeded()
    let ranges = nativeRanges(view)
    #expect(ranges.count > 2)
    #expect(ranges.map { (source.string as NSString).substring(with: $0) }.joined() == source.string)
    #expect(view.plan(ProposedViewSize(width: 320, height: 1)).size.height == 1)
    #expect(view.manager.textContainers.map { view.manager.usedRect(for: $0).height }.max()! > view.manager.textContainers.map { view.manager.usedRect(for: $0).height }.min()!)
    // Each indivisible native line overflows only its own one-point column.
    for container in view.manager.textContainers {
        var lines = 0
        view.manager.enumerateLineFragments(forGlyphRange: view.manager.glyphRange(for: container)) { _, _, _, _, _ in lines += 1 }
        #expect(lines == 1)
    }
}

@MainActor @Test func paragraphNativeDefaultsStayTransparentAndClampSourceCaret() {
    _ = NSApplication.shared
    let view = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 320, height: 100))
    view.count = 2; view.gap = 20
    let unstyled = NSAttributedString(string: "Unstyled source retains native state and explicit caret.")
    view.update(source: unstyled, font: .systemFont(ofSize: 20), foreground: .green)
    view.layoutSubtreeIfNeeded()
    #expect(view.textViews.allSatisfy { !$0.drawsBackground })
    #expect(view.storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .green)
    view.textViews[0].setSelectedRange(NSRange(location: 30, length: 10))
    view.update(source: NSAttributedString(string: "short"), font: .systemFont(ofSize: 20), foreground: .blue)
    #expect(view.textViews[0].selectedRange() == NSRange(location: 5, length: 0))
    #expect(view.storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .blue)
}
@MainActor @Test func paragraphNativeIntrinsicHasNoArbitraryDimensionCap() {
    _ = NSApplication.shared
    let source = NSAttributedString(string: "mmmmmmmm", attributes: [.font: NSFont.monospacedSystemFont(ofSize: 3_000_000, weight: .regular)])
    let native = source.boundingRect(with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin])
    let plan = twNativeParagraphPlan(source, proposal: .unspecified, count: 1, preferredWidth: nil, gap: 0, fill: .auto)
    #expect(native.width > 10_000_000)
    #expect(plan.size.width == native.width)
    #expect(plan.columnCount == 1 && plan.size.height > 0)
}

@MainActor @Observable private final class ParagraphColumnSceneState {
    var count = 2
    var width: CGFloat = 340
    var size: CGFloat = 16
    var rightToLeft = false
    var dark = false
    var color: Color = .primary
    var paragraphColorScheme: ColorScheme?
    let colorObservation = ParagraphColorObservation()
    var opened: [URL] = []
}
private struct ParagraphColumnScene: View {
    let state: ParagraphColumnSceneState
    let source: NSAttributedString
    var body: some View {
        TW.columns(source, count: state.count, columnGap: 20).text(state.color).frame(width: state.width, height: 100)
            .font(.system(size: state.size, weight: .medium, design: .serif))
            .environment(\.layoutDirection, state.rightToLeft ? .rightToLeft : .leftToRight)
            .environment(\.colorScheme, state.dark ? .dark : .light)
            .environment(\.openURL, OpenURLAction { url in state.opened.append(url); return .handled })
    }
}
extension NativeControlTests {
    @Test func nativeParagraphPublicFactoryPreservesDragLinksAXAndFocusedColumnOnReflow() async throws {
        try await withNativeApplication(testName: "nativeParagraphPublicFactoryPreservesDragLinksAXAndFocusedColumnOnReflow") {
        let app = NSApplication.shared
        let state = ParagraphColumnSceneState()
        let source = NSMutableAttributedString(string: paragraphSource().string)
        let styled = NSRange(location: 6, length: 12)
        let explicitFont = NSFont.monospacedSystemFont(ofSize: 19, weight: .bold)
        source.addAttributes([.font: explicitFont, .foregroundColor: NSColor.red, .underlineStyle: 1], range: styled)
        let link = (source.string as NSString).range(of: "theta")
        let url = try #require(URL(string: "https://example.invalid/native-paragraph"))
        source.addAttribute(.link, value: url, range: link)
        let host = NSHostingView(rootView: ParagraphColumnScene(state: state, source: source))
        host.frame = CGRect(x: 0, y: 0, width: 600, height: 220)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        @MainActor func find(_ view: NSView) -> TWNativeParagraphColumnsView? {
            if let native = view as? TWNativeParagraphColumnsView { return native }
            return view.subviews.lazy.compactMap { find($0) }.first
        }
        try await Task.sleep(for: .milliseconds(50)); host.layoutSubtreeIfNeeded()
        let native = try #require(find(host))
        let storage = ObjectIdentifier(native.storage)
        var saved = NSRange(location: 3, length: 55)
        native.textViews[0].setSelectedRange(saved)
        for (rtl, count, size, dark) in [(false, 2, 16.0, false), (true, 2, 16.0, true), (false, 3, 20.0, true), (true, 3, 20.0, false)] {
            state.rightToLeft = rtl; state.count = count; state.size = size; state.dark = dark
            state.width = count == 3 ? 480 : 340
            state.color = count == 3 ? .green : .primary
            try await Task.sleep(for: .milliseconds(40)); host.layoutSubtreeIfNeeded()
            try #require(find(host) === native && ObjectIdentifier(native.storage) == storage)
            try #require(native.textViews.allSatisfy { $0.selectedRange() == saved && !$0.drawsBackground })
            let inherited = try #require(native.storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
            let descriptor = try #require(NSFont.systemFont(ofSize: size, weight: .medium).fontDescriptor.withDesign(.serif))
            let referenceFont = try #require(NSFont(descriptor: descriptor, size: size))
            try #require(abs(inherited.pointSize - referenceFont.pointSize) <= max(inherited.pointSize.ulp, referenceFont.pointSize.ulp) * 8,
                "actual=\(String(format: "%.17g", inherited.pointSize)) native=\(String(format: "%.17g", referenceFont.pointSize))")
            try #require(inherited.fontName == referenceFont.fontName)
            try #require(native.storage.attribute(.font, at: styled.location, effectiveRange: nil) as? NSFont == explicitFont)
            var environment = EnvironmentValues(); environment.colorScheme = dark ? .dark : .light
            let expectedColor = try #require(NSColor(cgColor: state.color.resolve(in: environment).cgColor)?.usingColorSpace(.sRGB))
            let actualColor = try #require((native.storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)?.usingColorSpace(.sRGB))
            try #require(abs(actualColor.redComponent - expectedColor.redComponent) < 0.001)
            let ranges = nativeRanges(native)
            try #require(ranges.map { (source.string as NSString).substring(with: $0) }.joined() == source.string)
            for (index, view) in native.textViews.enumerated() {
                try #require(view.accessibilityVisibleCharacterRange() == ranges[index])
                try #require(view.accessibilitySelectedText() == (source.string as NSString).substring(with: saved))
                let firstGlyph = native.manager.glyphRange(for: native.manager.textContainers[index]).location
                let rect = native.manager.boundingRect(forGlyphRange: NSRange(location: firstGlyph, length: 1), in: native.manager.textContainers[index])
                let expected = window.convertToScreen(view.convert(rect, to: nil))
                let actual = view.accessibilityFrame(for: NSRange(location: ranges[index].location, length: 1))
                try #require(abs(actual.minX - expected.minX) < 1 && abs(actual.minY - expected.minY) < 1)
            }
            let last = try #require(ranges.indices.last)
            let end = min(source.length - 2, ranges[last].location + 5)
            @MainActor func point(_ index: Int, _ column: Int) throws -> NSPoint {
                let container = native.manager.textContainers[column]
                let rect = native.manager.boundingRect(forGlyphRange: NSRange(location: native.manager.glyphIndexForCharacter(at: index), length: 1), in: container)
                let local = NSPoint(x: rect.minX + 0.1, y: rect.midY)
                try #require(native.manager.characterIndex(for: local, in: container, fractionOfDistanceBetweenInsertionPoints: nil) == index)
                return native.textViews[column].convert(NSPoint(x: local.x + native.textViews[column].textContainerOrigin.x,
                    y: local.y + native.textViews[column].textContainerOrigin.y), to: nil)
            }
            @MainActor func event(_ type: NSEvent.EventType, _ point: NSPoint, _ number: Int) throws -> NSEvent {
                try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime + Double(number) * 0.01, windowNumber: window.windowNumber, context: nil, eventNumber: number, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            }
            let start = try point(3, 0), finish = try point(end, last)
            native.textViews[0].setSelectedRange(NSRange(location: 0, length: 0))
            app.postEvent(try event(.leftMouseDragged, finish, 2), atStart: false)
            app.postEvent(try event(.leftMouseUp, finish, 3), atStart: false)
            native.textViews[0].mouseDown(with: try event(.leftMouseDown, start, 1))
            saved = NSRange(location: 3, length: end - 3)
            try #require(native.textViews.allSatisfy { $0.selectedRange() == saved && $0.accessibilitySelectedTextRange() == saved && $0.accessibilityRole() == .textArea })
            let pasteboard = NSPasteboard.withUniqueName(); defer { pasteboard.releaseGlobally() }
            pasteboard.declareTypes(native.textViews[0].writablePasteboardTypes, owner: nil)
            try #require(native.textViews[0].writeSelection(to: pasteboard, types: native.textViews[0].writablePasteboardTypes))
            try #require((pasteboard.string(forType: .string) ?? pasteboard.string(forType: NSPasteboard.PasteboardType("NSStringPboardType"))) == (source.string as NSString).substring(with: saved))
            let richData = try #require(pasteboard.data(forType: .rtf) ?? pasteboard.data(forType: NSPasteboard.PasteboardType("NSRTFPboardType")))
            let rich = try #require(NSAttributedString(rtf: richData, documentAttributes: nil))
            try #require(rich.string == (source.string as NSString).substring(with: saved))
            if NSLocationInRange(styled.location, saved) {
                try #require(rich.attribute(.underlineStyle, at: styled.location - saved.location, effectiveRange: nil) as? Int == 1)
            }
            let column = try #require(ranges.firstIndex { NSLocationInRange(link.location + 1, $0) })
            let linkPoint = try point(link.location + 1, column)
            let before = state.opened.count
            native.textViews[0].setSelectedRange(NSRange(location: 0, length: 0))
            app.postEvent(try event(.leftMouseUp, linkPoint, 5), atStart: false)
            native.textViews[column].mouseDown(with: try event(.leftMouseDown, linkPoint, 4))
            native.textViews[column].mouseUp(with: try event(.leftMouseUp, linkPoint, 5))
            while app.nextEvent(matching: .leftMouseUp, until: .distantPast, inMode: .default, dequeue: true) != nil {}
            try #require(state.opened.count == before + 1 && state.opened.last == url)
            native.textViews[0].setSelectedRange(saved)
        }
        let focused = try #require(native.textViews.last)
        try #require(window.makeFirstResponder(focused))
        focused.setSelectedRange(saved)
        state.count = 1; state.width = 500
        try await Task.sleep(for: .milliseconds(40)); host.layoutSubtreeIfNeeded()
        try #require(native.textViews.contains { $0 === focused } && window.firstResponder === focused)
        try #require(focused.selectedRange() == saved && focused.accessibilitySelectedTextRange() == saved)
    
        }
    }
}

@MainActor private final class ParagraphColorObservation {
    var environment: EnvironmentValues?
}
private struct ParagraphColorEnvironmentProbe: NSViewRepresentable {
    let observation: ParagraphColorObservation
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) { observation.environment = context.environment }
}

private struct ParagraphThemeScene: View {
    let state: ParagraphColumnSceneState
    let source: NSAttributedString
    var body: some View {
        TW.columns(source, count: 2)
            .background(ParagraphColorEnvironmentProbe(observation: state.colorObservation)
                .frame(width: 1, height: 1).allowsHitTesting(false).accessibilityHidden(true))
            .text(TW.ThemeColor("paragraph", fallback: .orange))
            .environment(\.twTheme, TW.Theme(colors: ["paragraph": state.color]))
            .font(.system(size: state.size)).frame(width: 340, height: 100)
            .transformEnvironment(\.colorScheme) { if let scheme = state.paragraphColorScheme { $0 = scheme } }
    }
}
extension NativeControlTests {
    @Test func nativeParagraphPublicFactoryInheritsThemedTextWithoutReplacingExplicitRuns() async throws {
        try await withNativeApplication(testName: "nativeParagraphPublicFactoryInheritsThemedTextWithoutReplacingExplicitRuns") {
        _ = NSApplication.shared
        let state = ParagraphColumnSceneState(); state.color = .green
        let source = NSMutableAttributedString(string: paragraphSource().string)
        source.addAttribute(.foregroundColor, value: NSColor.red, range: NSRange(location: 6, length: 12))
        let host = NSHostingView(rootView: ParagraphThemeScene(state: state, source: source))
        host.frame = CGRect(x: 0, y: 0, width: 400, height: 200)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        @MainActor func find(_ view: NSView) -> TWNativeParagraphColumnsView? {
            if let native = view as? TWNativeParagraphColumnsView { return native }
            return view.subviews.lazy.compactMap { find($0) }.first
        }
        try await Task.sleep(for: .milliseconds(40)); host.layoutSubtreeIfNeeded()
        let native = try #require(find(host))
        let storage = ObjectIdentifier(native.storage)
        let selection = NSRange(location: 3, length: 55); native.textViews[0].setSelectedRange(selection)
        // Adaptive colors must resolve in the same environment as the native paragraph.
        for scheme: ColorScheme? in [nil, .light, .dark, .light] {
            state.paragraphColorScheme = scheme
            for color in [Color.green, .purple, Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6)] {
                state.color = color; state.size = 24
                try await Task.sleep(for: .milliseconds(40)); host.layoutSubtreeIfNeeded()
                try #require(find(host) === native && ObjectIdentifier(native.storage) == storage)
                let environment = try #require(state.colorObservation.environment)
                if let scheme { try #require(environment.colorScheme == scheme) }
                let actual = try #require((native.storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)?.usingColorSpace(.sRGB))
                let expected = try #require(NSColor(cgColor: color.resolve(in: environment).cgColor)?.usingColorSpace(.sRGB))
                try #require(abs(actual.redComponent - expected.redComponent) < 0.001 && abs(actual.greenComponent - expected.greenComponent) < 0.001)
                try #require(abs(actual.blueComponent - expected.blueComponent) < 0.001 && abs(actual.alphaComponent - expected.alphaComponent) < 0.001)
                try #require(native.storage.attribute(.foregroundColor, at: 6, effectiveRange: nil) as? NSColor == .red)
                try #require(native.textViews.allSatisfy { $0.selectedRange() == selection })
            }
        }
    
        }
    }
}

@MainActor @Test func paragraphBalanceRetainsNativeLineHeightAndTrailingEmptyFragments() {
    _ = NSApplication.shared
    for text in ["x", "x\n", "\n", "x\n\n", "x\u{2029}"] {
        let source = NSAttributedString(string: text, attributes: [.font: NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)])
        let storage = NSTextStorage(attributedString: source)
        let manager = NSLayoutManager(); storage.addLayoutManager(manager)
        let reference = NSTextContainer(size: CGSize(width: 150, height: CGFloat.greatestFiniteMagnitude))
        reference.lineFragmentPadding = 0; manager.addTextContainer(reference); manager.ensureLayout(for: reference)
        let expectedHeight = max(manager.usedRect(for: reference).maxY, manager.extraLineFragmentTextContainer == nil ? 0 : manager.extraLineFragmentRect.maxY)
        var minimumLineHeight = manager.extraLineFragmentRect.height
        manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: reference)) { _, used, _, _, _ in
            minimumLineHeight = max(minimumLineHeight, used.height)
        }
        let auto = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 320, height: nil), count: 2, preferredWidth: nil, gap: 20, fill: .auto)
        #expect(auto.size.height == expectedHeight)
        let balance = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 320, height: nil), count: 2, preferredWidth: nil, gap: 20, fill: .balance)
        #expect(balance.size.height >= minimumLineHeight && balance.size.height <= ceil(expectedHeight))
        let native = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 320, height: balance.size.height))
        native.count = 2; native.gap = 20; native.update(source: source, font: .systemFont(ofSize: 16)); native.layoutSubtreeIfNeeded()
        #expect(nativeRanges(native).map { (text as NSString).substring(with: $0) }.joined() == text)
        if manager.extraLineFragmentTextContainer != nil {
            #expect(native.manager.extraLineFragmentTextContainer != nil)
            #expect(native.manager.extraLineFragmentRect.height > 0)
        }
        if text == "x\n" || text == "\n" { #expect(balance.columnCount == 2) }
    }
}

private struct OverflowParagraphScene: View {
    let state: ParagraphColumnSceneState
    let source: NSAttributedString
    var body: some View {
        TW.columns(source, count: state.count, columnGap: 20, fill: .auto).font(.system(size: 16))
            .frame(width: state.width, height: 40)
            .environment(\.layoutDirection, state.rightToLeft ? .rightToLeft : .leftToRight)
            .environment(\.openURL, OpenURLAction { url in state.opened.append(url); return .handled })
            .padding(.leading, state.rightToLeft ? 440 : 0)
            .frame(width: 800, height: 200, alignment: .topLeading)
    }
}
extension NativeControlTests {
    @Test func nativeParagraphWindowDispatchRequiresStandardNativePositiveControl() async throws {
        try await withNativeApplication(testName: "nativeParagraphWindowDispatchRequiresStandardNativePositiveControl") {
        let app = NSApplication.shared
        let state = ParagraphColumnSceneState()
        let source = NSMutableAttributedString(string: "alpha baseline\nbeta gamma\ndelta epsilon\nretains source.")
        let paragraph = NSMutableParagraphStyle(); paragraph.minimumLineHeight = 40; paragraph.maximumLineHeight = 40
        source.addAttribute(.paragraphStyle, value: paragraph.copy(), range: NSRange(location: 0, length: source.length))
        let link = (source.string as NSString).range(of: "retains")
        let url = try #require(URL(string: "https://example.invalid/overflow-paragraph"))
        source.addAttribute(.link, value: url, range: link)
        source.addAttribute(.link, value: url, range: NSRange(location: 0, length: 5))
        let host = NSHostingView(rootView: OverflowParagraphScene(state: state, source: source))
        host.frame = CGRect(x: 0, y: 0, width: 800, height: 200)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try #require(app.setActivationPolicy(.regular))
        app.activate()
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(80))
        try #require(app.isActive && window.isKeyWindow, "Public native application/window activation must succeed before dispatch")
        @MainActor func find(_ view: NSView) -> TWNativeParagraphColumnsView? {
            if let native = view as? TWNativeParagraphColumnsView { return native }
            return view.subviews.lazy.compactMap { find($0) }.first
        }
        for (rtl, count, width) in [(false, 2, 320.0), (true, 2, 320.0), (false, 3, 420.0), (true, 3, 420.0)] {
            state.rightToLeft = rtl; state.count = count; state.width = width
            try await Task.sleep(for: .milliseconds(50)); host.layoutSubtreeIfNeeded()
            let native = try #require(find(host))
            let ranges = nativeRanges(native)
            let column = try #require(ranges.firstIndex { NSLocationInRange(link.location + 1, $0) })
            try #require(column >= count)
            let view = native.textViews[column]
            let logical = try #require(native.committedPlan)
            let logicalColumn = logical.columnFrame(column, gap: 20, rightToLeft: rtl)
            try #require(rtl ? logicalColumn.maxX <= 0 : logicalColumn.minX >= logical.size.width)
            let container = native.manager.textContainers[column]
            let rect = native.manager.boundingRect(forGlyphRange: NSRange(location: native.manager.glyphIndexForCharacter(at: link.location + 1), length: 1), in: container)
            let local = NSPoint(x: rect.midX, y: rect.midY)
            let point = view.convert(local, to: nil)
            let parent = try #require(host.superview)
            let hit = host.hitTest(parent.convert(point, from: nil))
            let nativeParent = try #require(native.superview)
            let ownHit = native.hitTest(nativeParent.convert(point, from: nil))
            print("OVERFLOW_HIT rtl=\(rtl) column=\(column) nativeBounds=\(native.bounds) childFrame=\(view.frame) own=\(String(describing: ownHit)) ancestor=\(String(describing: hit))")
            fflush(stdout)
            try #require(hit === view || hit?.isDescendant(of: view) == true)
            @MainActor func event(_ type: NSEvent.EventType, _ number: Int) throws -> NSEvent {
                try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime + Double(number) * 0.01, windowNumber: window.windowNumber, context: nil, eventNumber: number, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            }
            let controlView = native.textViews[0]
            let controlRect = native.manager.boundingRect(forGlyphRange: NSRange(location: native.manager.glyphIndexForCharacter(at: 2), length: 1), in: native.manager.textContainers[0])
            let controlPoint = controlView.convert(NSPoint(x: controlRect.midX, y: controlRect.midY), to: nil)
            let controlHit = host.hitTest(parent.convert(controlPoint, from: nil))
            try #require(controlHit === controlView || controlHit?.isDescendant(of: controlView) == true)
            @MainActor func controlEvent(_ type: NSEvent.EventType, _ number: Int) throws -> NSEvent {
                try #require(NSEvent.mouseEvent(with: type, location: controlPoint, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime + Double(number) * 0.01, windowNumber: window.windowNumber, context: nil, eventNumber: number, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            }
            let controlBefore = state.opened.count
            controlView.setSelectedRange(NSRange(location: 0, length: 0))
            app.postEvent(try controlEvent(.leftMouseDown, 7), atStart: false)
            app.postEvent(try controlEvent(.leftMouseUp, 8), atStart: false)
            try await Task.sleep(for: .milliseconds(50))
            print("WINDOW_LINK_CONTROL rtl=\(rtl) active=\(app.isActive) key=\(window.isKeyWindow) opened=\(state.opened.count-controlBefore)"); fflush(stdout)
            try #require(state.opened.count == controlBefore + 1 && state.opened.last == url,
                "In-bounds standard native NSTextView window-event positive control failed")
            let before = state.opened.count
            native.textViews[0].setSelectedRange(NSRange(location: 0, length: 0))
            app.postEvent(try event(.leftMouseDown, 1), atStart: false)
            app.postEvent(try event(.leftMouseUp, 2), atStart: false)
            try await Task.sleep(for: .milliseconds(50))
            try #require(state.opened.count == before + 1 && state.opened.last == url)
            try #require(window.makeFirstResponder(view))
            let selection = NSRange(location: link.location, length: link.length)
            view.setSelectedRange(selection)
            try #require(view.accessibilitySelectedTextRange() == selection && view.accessibilitySelectedText() == "retains")
        }
    
        }
    }
}

@MainActor @Observable private final class ParagraphExtentState {
    var source: NSAttributedString = NSAttributedString(string: "alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu\nSecond paragraph retains source.")
    var width: CGFloat? = 320
    var height: CGFloat? = 40
    var count = 2
    var fontSize: CGFloat = 16
    var rightToLeft = false
    var fill: TW.ColumnFill = .auto
    var geometryChanges = 0
    var logicalSize: CGSize = .zero
}
private struct ParagraphExtentScene: View {
    let state: ParagraphExtentState
    var body: some View {
        TW.columns(state.source, count: state.count, columnGap: 20, fill: state.fill)
            .font(.system(size: state.fontSize))
            .fixedSize(horizontal: state.width == nil, vertical: state.height == nil)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
                state.logicalSize = size; state.geometryChanges += 1
            }
            .frame(width: state.width, height: state.height)
            .environment(\.layoutDirection, state.rightToLeft ? .rightToLeft : .leftToRight)
            .padding(.leading, state.rightToLeft ? 600 : 0)
            .frame(width: 1800, height: 400, alignment: .topLeading)
    }
}
extension NativeControlTests {
    @Test func nativeParagraphPhysicalOverlayKeepsLogicalSizingNativeHitAXAndIdentity() async throws {
        try await withNativeApplication(testName: "nativeParagraphPhysicalOverlayKeepsLogicalSizingNativeHitAXAndIdentity") {
        _ = NSApplication.shared
        let state = ParagraphExtentState()
        let host = NSHostingView(rootView: ParagraphExtentScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 1800, height: 400)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        @MainActor func all<T: NSView>(_ root: NSView, _ type: T.Type) -> [T] {
            (root as? T).map { [$0] } ?? root.subviews.flatMap { all($0, type) }
        }
        try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
        let native = try #require(all(host, TWNativeParagraphColumnsView.self).first)
        let storage = ObjectIdentifier(native.storage)
        let focused = try #require(native.textViews.last)
        try #require(window.makeFirstResponder(focused))
        var selection = NSRange(location: 3, length: 55)
        focused.setSelectedRange(selection)
        let cases: [(TW.ColumnFill, Int, CGFloat?, CGFloat?, CGFloat, Bool)] = [
            (.auto, 2, 320, 40, 16, false), (.auto, 2, 320, 40, 16, true),
            (.balance, 3, 420, nil, 20, true), (.balance, 3, 420, 80, 20, false),
            (.auto, 2, 320, nil, 16, false), (.balance, 2, nil, nil, 16, true)]
        for (fill, count, width, height, fontSize, rtl) in cases {
            state.fill = fill; state.count = count; state.width = width; state.height = height
            state.fontSize = fontSize; state.rightToLeft = rtl
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            try #require(all(host, TWNativeParagraphColumnsView.self).count == 1)
            try #require(all(host, TWNativeParagraphColumnsView.self).first === native)
            try #require(ObjectIdentifier(native.storage) == storage)
            try #require(native.textViews.contains { $0 === focused } && window.firstResponder === focused)
            try #require(native.textViews.allSatisfy { $0.selectedRange() == selection })
            let measure = try #require(all(host, TWNativeParagraphMeasuringView.self).first)
            try #require(all(host, TWNativeParagraphMeasuringView.self).count == 1)
            try #require(!measure.isAccessibilityElement() && (measure.accessibilityChildren()?.isEmpty ?? true))
            let measureParent = try #require(measure.superview)
            try #require(measure.hitTest(measureParent.convert(NSPoint(x: measure.bounds.midX, y: measure.bounds.midY), from: measure)) == nil)
            let expected = twNativeParagraphPlan(native.storage, proposal: ProposedViewSize(width: width, height: height), count: count, preferredWidth: nil, gap: 20, fill: fill)
            let committed = try #require(native.committedPlan)
            try #require(committed.size == state.logicalSize && committed.size == expected.size)
            let physical = committed.physicalBounds(gap: 20, rightToLeft: rtl, displayScale: window.backingScaleFactor)
            try #require(native.bounds.size == physical.size)
            let logicalOrigin = native.convert(NSPoint(x: -physical.minX, y: -physical.minY), to: nil)
            let measuredOrigin = measure.convert(NSPoint(x: measure.bounds.minX, y: measure.isFlipped ? measure.bounds.minY : measure.bounds.maxY), to: nil)
            print("OVERLAY_GEOMETRY fill=\(fill) count=\(count) width=\(String(describing: width)) height=\(String(describing: height)) rtl=\(rtl) logical=\(committed.size) physical=\(physical) nativeFrame=\(native.frame) measureFrame=\(measure.frame) actualOrigin=\(logicalOrigin) measureOrigin=\(measuredOrigin)"); fflush(stdout)
            try #require(abs(logicalOrigin.x - measuredOrigin.x) <= max(logicalOrigin.x.ulp, measuredOrigin.x.ulp) * 8)
            try #require(abs(logicalOrigin.y - measuredOrigin.y) <= max(logicalOrigin.y.ulp, measuredOrigin.y.ulp) * 8)
            let ranges = nativeRanges(native)
            try #require(ranges.map { (native.storage.string as NSString).substring(with: $0) }.joined() == native.storage.string)
            let referenceStorage = NSTextStorage(attributedString: native.storage)
            let referenceManager = NSLayoutManager(); referenceManager.backgroundLayoutEnabled = false
            referenceStorage.addLayoutManager(referenceManager)
            var referenceContainers: [NSTextContainer] = []
            for columnHeight in committed.columnHeights {
                let container = NSTextContainer(size: CGSize(width: max(1, committed.columnWidth), height: columnHeight))
                container.lineFragmentPadding = 0; referenceManager.addTextContainer(container); referenceContainers.append(container)
            }
            if let last = referenceContainers.last { referenceManager.ensureLayout(for: last) }
            for (index, view) in native.textViews.enumerated() {
                let raw = committed.columnFrame(index, gap: 20, rightToLeft: rtl)
                let region = committed.columnRegion(index)
                let projected = committed.pixelColumnFrame(index, gap: 20, rightToLeft: rtl, displayScale: window.backingScaleFactor)
                try #require(view.frame == projected.offsetBy(dx: -physical.minX, dy: -physical.minY))
                try #require(native.manager.textContainers[index].size == CGSize(width: max(1, committed.columnWidth), height: committed.columnHeights[index]))
                let actualGlyphOrigin = view.convert(view.textContainerOrigin, to: native)
                let expectedGlyphOrigin = NSPoint(x: raw.minX - region.minX - physical.minX, y: raw.minY - region.minY - physical.minY)
                try #require(abs(actualGlyphOrigin.x - expectedGlyphOrigin.x) <= max(actualGlyphOrigin.x.ulp, expectedGlyphOrigin.x.ulp) * 8)
                try #require(abs(actualGlyphOrigin.y - expectedGlyphOrigin.y) <= max(actualGlyphOrigin.y.ulp, expectedGlyphOrigin.y.ulp) * 8)
                let glyphs = native.manager.glyphRange(for: native.manager.textContainers[index])
                guard glyphs.length > 0 else { continue }
                let referenceGlyph = referenceManager.glyphIndexForCharacter(at: ranges[index].location)
                let glyph = referenceManager.boundingRect(forGlyphRange: NSRange(location: referenceGlyph, length: 1), in: referenceContainers[index])
                let expectedNativeGlyph = glyph.offsetBy(dx: expectedGlyphOrigin.x, dy: expectedGlyphOrigin.y)
                let point = native.convert(NSPoint(x: expectedNativeGlyph.midX, y: expectedNativeGlyph.midY), to: nil)
                let parent = try #require(host.superview)
                let hit = host.hitTest(parent.convert(point, from: nil))
                try #require(hit === view || hit?.isDescendant(of: view) == true)
                try #require(view.accessibilitySelectedTextRange() == selection && view.accessibilitySelectedText() == (native.storage.string as NSString).substring(with: selection))
                let actualAX = view.accessibilityFrame(for: NSRange(location: ranges[index].location, length: 1))
                let expectedAX = window.convertToScreen(native.convert(expectedNativeGlyph, to: nil))
                try #require(abs(actualAX.minX - expectedAX.minX) < 1 && abs(actualAX.minY - expectedAX.minY) < 1)
            }
            let settled = state.geometryChanges
            try await Task.sleep(for: .milliseconds(60)); host.layoutSubtreeIfNeeded()
            try #require(state.geometryChanges == settled)
        }
        state.source = NSAttributedString(string: "short source\n")
        selection = NSRange(location: 3, length: state.source.length - 3)
        try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
        try #require(all(host, TWNativeParagraphColumnsView.self).first === native)
        try #require(native.textViews.contains { $0 === focused } && window.firstResponder === focused)
        try #require(native.textViews.allSatisfy { $0.selectedRange() == selection })
        try #require(native.manager.extraLineFragmentTextContainer != nil)
        }
    }
}

@MainActor @Test func paragraphFractionalColumnEdgesHaveNoPhantomOverflow() {
    let source = paragraphSource()
    let plan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 420, height: nil), count: 3, preferredWidth: nil, gap: 20, fill: .balance)
    #expect(plan.columnCount == 3)
    for scale: CGFloat in [1, 2, 3] { for rtl in [false, true] {
        let physical = plan.physicalBounds(gap: 20, rightToLeft: rtl, displayScale: scale)
        #expect(physical.minX == 0 && physical.width == 420)
        let last = plan.columnFrame(2, gap: 20, rightToLeft: rtl)
        #expect(rtl ? last.minX == 0 : last.maxX == 420)
    } }
}

@MainActor @Test func paragraphPhysicalExtentRoundsOutwardWithoutChangingLogicalColumns() {
    let source = paragraphSource(20)
    let plan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 420, height: 40), count: 3, preferredWidth: nil, gap: 20, fill: .auto)
    #expect(plan.size.width == 420 && plan.columnCount > 3)
    for scale: CGFloat in [1, 2, 3] { for rtl in [false, true] {
        let physical = plan.physicalBounds(gap: 20, rightToLeft: rtl, displayScale: scale)
        #expect(physical.minX * scale == floor(physical.minX * scale))
        #expect(physical.maxX * scale == ceil(physical.maxX * scale))
        for index in 0..<plan.columnCount {
            let column = plan.columnFrame(index, gap: 20, rightToLeft: rtl)
            #expect(physical.minX <= column.minX && physical.maxX >= column.maxX)
            #expect(physical.minY <= column.minY && physical.maxY >= column.maxY)
        }
        #expect(plan.size.width == 420 && plan.columnWidth == 380 / 3)
    } }
}

@MainActor @Test func paragraphGapsThatExceedLogicalWidthKeepTheirNativeSpacing() throws {
    _ = NSApplication.shared
    let source = NSAttributedString(string: "a b c d e f g h i", attributes: [.font: NSFont.systemFont(ofSize: 16)])
    let plan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 20, height: 1), count: 3, preferredWidth: nil, gap: 20, fill: .auto)
    try #require(plan.columnCount >= 3 && plan.columnWidth == 0)
    #expect(plan.columnFrame(0, gap: 20, rightToLeft: false).minX == 0)
    #expect(plan.columnFrame(1, gap: 20, rightToLeft: false).minX == 20)
    #expect(plan.columnFrame(2, gap: 20, rightToLeft: false).minX == 40)
    #expect(plan.columnFrame(2, gap: 20, rightToLeft: true).minX == -20)
}

@MainActor @Test func paragraphNativeOriginProjectionPreservesRawGlyphCoordinatesAtEveryScale() throws {
    let source = paragraphSource(20)
    let plan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 420, height: 40), count: 3, preferredWidth: nil, gap: 20, fill: .auto)
    for scale: CGFloat in [1, 2, 3] { for rtl in [false, true] {
        let physical = plan.physicalBounds(gap: 20, rightToLeft: rtl, displayScale: scale)
        let root = TWNativeParagraphColumnsView(frame: CGRect(origin: .zero, size: physical.size))
        root.count = 3; root.gap = 20; root.fill = .auto; root.rightToLeft = rtl
        root.displayScale = scale; root.committedPlan = plan
        root.update(source: source, font: .systemFont(ofSize: 20)); root.layoutSubtreeIfNeeded()
        for (index, view) in root.textViews.enumerated() {
            let raw = plan.columnFrame(index, gap: 20, rightToLeft: rtl)
            let region = plan.columnRegion(index)
            let frame = plan.pixelColumnFrame(index, gap: 20, rightToLeft: rtl, displayScale: scale)
                .offsetBy(dx: -physical.minX, dy: -physical.minY)
            try #require(view.frame == frame)
            try #require(root.manager.textContainers[index].size == CGSize(width: plan.columnWidth, height: plan.columnHeights[index]))
            let actual = view.convert(view.textContainerOrigin, to: root)
            let expected = NSPoint(x: raw.minX - region.minX - physical.minX, y: raw.minY - region.minY - physical.minY)
            try #require(abs(actual.x - expected.x) <= max(actual.x.ulp, expected.x.ulp) * 8)
            try #require(abs(actual.y - expected.y) <= max(actual.y.ulp, expected.y.ulp) * 8)
        }
    } }
}

@MainActor private final class ParagraphGlyphReferenceView: NSView {
    let storage: NSTextStorage
    let manager: NSLayoutManager
    let glyphs: NSRange
    var origin: NSPoint = .zero
    override var isFlipped: Bool { true }
    init(frame: CGRect, storage: NSTextStorage, manager: NSLayoutManager, glyphs: NSRange) {
        self.storage = storage; self.manager = manager; self.glyphs = glyphs
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { return nil }
    override func draw(_ dirtyRect: NSRect) {
        manager.drawBackground(forGlyphRange: glyphs, at: origin)
        manager.drawGlyphs(forGlyphRange: glyphs, at: origin)
    }
}
@MainActor private func paragraphRedGlyphMask(_ view: NSView) throws -> [Int] {
    view.needsDisplay = true
    let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    var mask: [Int] = []
    for y in 0..<bitmap.pixelsHigh { for x in 0..<bitmap.pixelsWide {
        let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        mask.append(Int((max(0, color.redComponent - color.greenComponent) * 255).rounded()))
    } }
    return mask
}
extension NativeControlTests {
    @Test func nativeParagraphFractionalOriginPaintMatchesIndependentNativeGlyphs() async throws {
        try await withNativeApplication(testName: "nativeParagraphFractionalOriginPaintMatchesIndependentNativeGlyphs") {
        _ = NSApplication.shared
        let source = NSMutableAttributedString(attributedString: paragraphSource(20))
        source.addAttribute(.foregroundColor, value: NSColor.red, range: NSRange(location: 0, length: source.length))
        let plan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 420, height: 40), count: 3, preferredWidth: nil, gap: 20, fill: .auto)
        let window = NSWindow(contentRect: CGRect(x: 40, y: 40, width: 1200, height: 180), styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .aqua); window.isReleasedWhenClosed = false
        let scale = window.backingScaleFactor
        let physical = plan.physicalBounds(gap: 20, rightToLeft: true, displayScale: scale)
        let root = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: physical.width, height: 180))
        root.count = 3; root.gap = 20; root.fill = .auto; root.rightToLeft = true
        root.displayScale = scale; root.committedPlan = plan
        root.update(source: source, font: .systemFont(ofSize: 20))
        window.contentView = root; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(40)); root.layoutSubtreeIfNeeded()
        let index = try #require(root.textViews.indices.first { index in
            let origin = root.textViews[index].textContainerOrigin.x
            return origin > 0.01 && abs(origin - origin.rounded()) > 0.01
        })
        let actualView = root.textViews[index]
        actualView.setSelectedRange(NSRange(location: 0, length: 0)); _ = window.makeFirstResponder(nil)
        let referenceStorage = NSTextStorage(attributedString: source)
        let referenceManager = NSLayoutManager(); referenceManager.backgroundLayoutEnabled = false
        referenceStorage.addLayoutManager(referenceManager)
        var referenceContainers: [NSTextContainer] = []
        for height in plan.columnHeights {
            let c = NSTextContainer(size: CGSize(width: plan.columnWidth, height: height)); c.lineFragmentPadding = 0
            referenceManager.addTextContainer(c); referenceContainers.append(c)
        }
        let control = NSTextView(frame: CGRect(x: 0, y: 70, width: actualView.bounds.width, height: actualView.bounds.height), textContainer: referenceContainers[index])
        control.drawsBackground = false; control.isEditable = false; control.isSelectable = true
        control.textContainerInset = .zero; control.isHorizontallyResizable = false; control.isVerticallyResizable = false
        referenceContainers[index].widthTracksTextView = false; referenceContainers[index].heightTracksTextView = false
        referenceContainers[index].size = CGSize(width: plan.columnWidth, height: plan.columnHeights[index])
        root.addSubview(control)
        if let last = referenceContainers.last { referenceManager.ensureLayout(for: last) }
        let glyphs = referenceManager.glyphRange(for: referenceContainers[index])
        let reference = ParagraphGlyphReferenceView(frame: CGRect(x: 150, y: 70, width: actualView.bounds.width, height: actualView.bounds.height),
            storage: referenceStorage, manager: referenceManager, glyphs: glyphs)
        root.addSubview(reference)
        reference.origin = control.textContainerOrigin
        let controlMask = try paragraphRedGlyphMask(control)
        let referenceControlMask = try paragraphRedGlyphMask(reference)
        try #require(controlMask.contains { $0 > 0 })
        try #require(controlMask == referenceControlMask, "Standard NSTextView must match the native glyph drawing reference before testing fractional placement")
        let exact = try #require(actualView.columnOrigin)
        reference.origin = exact
        let expected = try paragraphRedGlyphMask(reference)
        let actual = try paragraphRedGlyphMask(actualView)
        try #require(actual == expected, "Native fractional-origin paint must match independent NSLayoutManager drawing")
        actualView.columnOrigin = nil
        let uncorrected = try paragraphRedGlyphMask(actualView)
        actualView.columnOrigin = exact
        try #require(actual != uncorrected, "The origin correction must affect actual glyph pixels")
        }
    }
}
#endif
