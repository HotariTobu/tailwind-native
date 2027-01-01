import SwiftUI
import TailwindSwiftUI
import Testing

#if os(macOS)
    import AppKit
#endif

@Suite
struct FieldSizingTests {
    #if os(macOS)
        @MainActor
        private func findFirstTextView(in view: NSView) -> NSTextView? {
            if let textView = view as? NSTextView { return textView }
            for subview in view.subviews {
                if let found = findFirstTextView(in: subview) { return found }
            }
            return nil
        }

        @Test
        @MainActor
        func fieldSizingContentExpandsWidthForLongerText() {
            var shortWidth: CGFloat = 0
            var longWidth: CGFloat = 0

            let view = VStack(alignment: .leading, spacing: 12) {
                TextField("", text: .constant("Hi"))
                    .textFieldStyle(.roundedBorder)
                    .fieldSizingContent()
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: {
                        shortWidth = $0
                    }

                TextField("", text: .constant("Field Sizing Content Auto-Expands"))
                    .textFieldStyle(.roundedBorder)
                    .fieldSizingContent()
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: {
                        longWidth = $0
                    }
            }
            .frame(width: 600, height: 200, alignment: .topLeading)

            _ = hostAndMeasure(view, size: CGSize(width: 600, height: 200))

            #expect(shortWidth > 0)
            #expect(longWidth > shortWidth + 80)
        }

        @Test
        @MainActor
        func fieldSizingFixedKeepsConsistentWidthAcrossTextLengths() {
            var shortFixedWidth: CGFloat = 0
            var longFixedWidth: CGFloat = 0

            let view = VStack(alignment: .leading, spacing: 12) {
                TextField("", text: .constant("Hi"))
                    .textFieldStyle(.roundedBorder)
                    .fieldSizingFixed()
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: {
                        shortFixedWidth = $0
                    }

                TextField("", text: .constant("Field Sizing Content Auto-Expands"))
                    .textFieldStyle(.roundedBorder)
                    .fieldSizingFixed()
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: {
                        longFixedWidth = $0
                    }
            }
            .frame(width: 400, height: 200, alignment: .topLeading)

            _ = hostAndMeasure(view, size: CGSize(width: 400, height: 200))

            #expect(shortFixedWidth > 0)
            #expect(abs(longFixedWidth - shortFixedWidth) < 1)
        }

        @Test
        @MainActor
        func fieldSizingContentTextEditorDoesNotWrapOrClipOnFractionalWidth() async throws {
            let text = "Line 1\nLine 2 in TextEditor"
            let view = VStack(alignment: .leading) {
                TextEditor(text: .constant(text))
                    .fieldSizingContent()
                    .font(.system(size: 12))
            }
            .preflight()
            .frame(width: 400, height: 200, alignment: .topLeading)

            let hostingView = NSHostingView(rootView: view)
            let size = CGSize(width: 400, height: 200)
            hostingView.frame = NSRect(origin: .zero, size: size)
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = hostingView
            defer { window.close() }
            for _ in 0..<8 {
                hostingView.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(25))
            }
            hostingView.layoutSubtreeIfNeeded()

            let textView = try #require(findFirstTextView(in: hostingView))
            let scrollView = try #require(textView.enclosingScrollView)

            #expect(scrollView.contentSize.width > 50)
            #expect(textView.frame.height <= scrollView.contentSize.height + 0.5)

            let manager = try #require(textView.textLayoutManager)
            let document = try #require(manager.textContentManager?.documentRange)
            manager.ensureLayout(for: document)
            var lineCount = 0
            manager.enumerateTextLayoutFragments(from: document.location, options: [.ensuresLayout]) { fragment in
                lineCount += fragment.textLineFragments.count
                return true
            }
            #expect(lineCount == 2)
        }

        @Test
        @MainActor
        func fieldSizingContentInsideGridSettlesAndExpandsWidth() {
            var shortWidth: CGFloat = 0
            var longWidth: CGFloat = 0

            let view = TWGridLayout(columns: 2, gap: 2) {
                TextField("", text: .constant("Hi"))
                    .textFieldStyle(.roundedBorder)
                    .fieldSizingContent()
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: {
                        shortWidth = $0
                    }

                TextField("", text: .constant("Field Sizing Content Auto-Expands"))
                    .textFieldStyle(.roundedBorder)
                    .fieldSizingContent()
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: {
                        longWidth = $0
                    }
            }
            .frame(width: 600, height: 120, alignment: .topLeading)

            _ = hostAndMeasure(view, size: CGSize(width: 600, height: 120))

            #expect(shortWidth > 0)
            #expect(longWidth > shortWidth + 80)
        }

        @Test
        @MainActor
        func fieldSizingContentInsideFlexSettlesAndExpandsWidth() {
            var shortWidth: CGFloat = 0
            var longWidth: CGFloat = 0

            let view = TWFlex(direction: .column, gap: 2, items: .start) {
                TextField("", text: .constant("Hi"))
                    .textFieldStyle(.roundedBorder)
                    .fieldSizingContent()
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: {
                        shortWidth = $0
                    }

                TextField("", text: .constant("Field Sizing Content Auto-Expands"))
                    .textFieldStyle(.roundedBorder)
                    .fieldSizingContent()
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: {
                        longWidth = $0
                    }
            }
            .frame(width: 600, height: 200, alignment: .topLeading)

            _ = hostAndMeasure(view, size: CGSize(width: 600, height: 200))

            #expect(shortWidth > 0)
            #expect(longWidth > shortWidth + 80)
        }
    #endif
}
