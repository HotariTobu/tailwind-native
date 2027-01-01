import SwiftUI
import TailwindSwiftUI
import Testing

#if os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
#endif

@Suite
struct OverscrollTests {
    #if os(iOS) || os(tvOS) || os(visionOS)
        @MainActor
        private func findScrollView(in view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView { return scroll }
            for subview in view.subviews {
                if let found = findScrollView(in: subview) { return found }
            }
            return nil
        }

        @MainActor
        private func hostScrollView<V: View>(_ view: V) async throws -> (
            UIScrollView, UIWindow, UIHostingController<V>
        ) {
            let controller = UIHostingController(rootView: view)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 240, height: 240))
            window.rootViewController = controller
            window.isHidden = false
            controller.view.frame = window.bounds
            for _ in 0..<6 {
                controller.view.setNeedsLayout()
                controller.view.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(25))
            }
            let scrollView = try #require(findScrollView(in: controller.view))
            return (scrollView, window, controller)
        }

        @Test
        @MainActor
        func overscrollContainBlocksParentScrollTransferOnBothAxes() async throws {
            let view = ScrollView([.horizontal, .vertical]) {
                Color.blue.frame(width: 600, height: 600)
            }
            .overscroll(.contain)
            .frame(width: 200, height: 200)

            let (scrollView, window, _) = try await hostScrollView(view)
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }

            #expect(scrollView.transfersHorizontalScrollingToParent == false)
            #expect(scrollView.transfersVerticalScrollingToParent == false)
        }

        @Test
        @MainActor
        func overscrollNoneBlocksParentTransferAndDisablesBounceOnBothAxes() async throws {
            let view = ScrollView([.horizontal, .vertical]) {
                Color.green.frame(width: 600, height: 600)
            }
            .overscroll(.none)
            .frame(width: 200, height: 200)

            let (scrollView, window, _) = try await hostScrollView(view)
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }

            #expect(scrollView.transfersHorizontalScrollingToParent == false)
            #expect(scrollView.transfersVerticalScrollingToParent == false)
            #expect(scrollView.bouncesHorizontally == false)
            #expect(scrollView.bouncesVertically == false)
        }

        @Test
        @MainActor
        func overscrollAutoAllowsParentScrollTransferOnBothAxes() async throws {
            let view = ScrollView([.horizontal, .vertical]) {
                Color.orange.frame(width: 600, height: 600)
            }
            .overscroll(.auto)
            .frame(width: 200, height: 200)

            let (scrollView, window, _) = try await hostScrollView(view)
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }

            #expect(scrollView.transfersHorizontalScrollingToParent == true)
            #expect(scrollView.transfersVerticalScrollingToParent == true)
        }

        @Test
        @MainActor
        func overscrollXAndOverscrollYConfigureAxesIndependently() async throws {
            let view = ScrollView([.horizontal, .vertical]) {
                Color.purple.frame(width: 600, height: 600)
            }
            .overscrollX(.none)
            .overscrollY(.contain)
            .frame(width: 200, height: 200)

            let (scrollView, window, _) = try await hostScrollView(view)
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }

            #expect(scrollView.transfersHorizontalScrollingToParent == false)
            #expect(scrollView.bouncesHorizontally == false)
            #expect(scrollView.transfersVerticalScrollingToParent == false)
        }
    #endif

    #if os(macOS)
        @Test
        @MainActor
        func overscrollModifiersHostCleanlyOnNativeScrollViews() {
            let view = VStack(spacing: 8) {
                ScrollView([.horizontal, .vertical]) {
                    Color.blue.frame(width: 300, height: 300)
                }
                .overscroll(.contain)
                .frame(width: 120, height: 60)

                ScrollView([.horizontal, .vertical]) {
                    Color.green.frame(width: 300, height: 300)
                }
                .overscrollX(.none)
                .overscrollY(.auto)
                .frame(width: 120, height: 60)
            }
            .frame(width: 160, height: 140)

            let hosted = hostAndMeasure(view, size: CGSize(width: 160, height: 140))
            #expect(hosted.bounds.width == 160)
            #expect(hosted.bounds.height == 140)
        }
    #endif
}
