import SwiftUI
import TailwindSwiftUI
import Testing

#if os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
#endif

@Suite
struct TouchActionTests {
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
        func touchNoneStripsDirectAndPencilTouchTypesFromScrollRecognizers() async throws {
            let view = ScrollView([.horizontal, .vertical]) {
                Color.blue.frame(width: 600, height: 600)
            }
            .touchNone()
            .frame(width: 200, height: 200)

            let (scrollView, window, _) = try await hostScrollView(view)
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }

            let directRaw = UITouch.TouchType.direct.rawValue
            let pencilRaw = UITouch.TouchType.pencil.rawValue
            let panAllowed = Set(scrollView.panGestureRecognizer.allowedTouchTypes.map(\.intValue))
            #expect(!panAllowed.contains(directRaw))
            #expect(!panAllowed.contains(pencilRaw))
            #if !os(tvOS)
                if let pinch = scrollView.pinchGestureRecognizer {
                    let pinchAllowed = Set(pinch.allowedTouchTypes.map(\.intValue))
                    #expect(!pinchAllowed.contains(directRaw))
                    #expect(!pinchAllowed.contains(pencilRaw))
                }
            #endif
        }

        @Test
        @MainActor
        func touchAutoPreservesNativeScrollTouchTypesAndInactiveTouchNoneIsNoOp() async throws {
            let baselineView = ScrollView([.horizontal, .vertical]) {
                Color.gray.frame(width: 600, height: 600)
            }
            .frame(width: 200, height: 200)
            let (baselineScroll, baselineWindow, _) = try await hostScrollView(baselineView)
            let baselineAllowed = baselineScroll.panGestureRecognizer.allowedTouchTypes
            baselineWindow.isHidden = true
            baselineWindow.rootViewController = nil

            let autoView = ScrollView([.horizontal, .vertical]) {
                Color.green.frame(width: 600, height: 600)
            }
            .touchAuto()
            .frame(width: 200, height: 200)
            let (autoScroll, autoWindow, _) = try await hostScrollView(autoView)
            defer {
                autoWindow.isHidden = true
                autoWindow.rootViewController = nil
            }
            #expect(autoScroll.panGestureRecognizer.allowedTouchTypes == baselineAllowed)

            let inactiveNoneView = ScrollView([.horizontal, .vertical]) {
                Color.orange.frame(width: 600, height: 600)
            }
            .touchNone(false)
            .frame(width: 200, height: 200)
            let (inactiveScroll, inactiveWindow, _) = try await hostScrollView(inactiveNoneView)
            defer {
                inactiveWindow.isHidden = true
                inactiveWindow.rootViewController = nil
            }
            #expect(inactiveScroll.panGestureRecognizer.allowedTouchTypes == baselineAllowed)
        }
    #endif

    #if os(macOS)
        @Test
        @MainActor
        func touchActionModifiersHostCleanlyOnNativeScrollViews() {
            let view = VStack(spacing: 8) {
                ScrollView([.horizontal, .vertical]) {
                    Color.blue.frame(width: 300, height: 300)
                }
                .touchNone()
                .frame(width: 120, height: 60)

                ScrollView([.horizontal, .vertical]) {
                    Color.green.frame(width: 300, height: 300)
                }
                .touchAuto()
                .frame(width: 120, height: 60)
            }
            .frame(width: 160, height: 140)

            let hosted = hostAndMeasure(view, size: CGSize(width: 160, height: 140))
            #expect(hosted.bounds.width == 160)
            #expect(hosted.bounds.height == 140)
        }
    #endif
}
