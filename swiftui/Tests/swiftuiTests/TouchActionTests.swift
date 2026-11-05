#if os(iOS) || os(tvOS) || os(visionOS)
import Testing
import UIKit
@testable import swiftui

#if !os(tvOS)
@MainActor private final class TWTouchZoomDelegate: NSObject, UIScrollViewDelegate {
    let content = UIView(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { content }
}

@Test @MainActor
func touchNoneKeepsNativeRecognizersAndOnlyFiltersDirectTouches() throws {
    let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 200, height: 160))
    let delegate = TWTouchZoomDelegate()
    scroll.delegate = delegate
    scroll.addSubview(delegate.content)
    scroll.contentSize = delegate.content.bounds.size
    scroll.maximumZoomScale = 3
    let pan = scroll.panGestureRecognizer
    let pinch = try #require(scroll.pinchGestureRecognizer)
    let all = [UITouch.TouchType.direct, .indirect, .pencil, .indirectPointer].map { NSNumber(value: $0.rawValue) }
    pan.allowedTouchTypes = all
    pinch.allowedTouchTypes = all
    let panDelegate = pan.delegate, pinchDelegate = pinch.delegate
    let scrollTypes = pan.allowedScrollTypesMask
    let policy = TWNativeDirectTouchPolicy()
    policy.applyNone(to: scroll)
    let indirect = [UITouch.TouchType.indirect, .indirectPointer].map { NSNumber(value: $0.rawValue) }
    #expect(pan.allowedTouchTypes == indirect && pinch.allowedTouchTypes == indirect)
    #expect(scroll.panGestureRecognizer === pan && scroll.pinchGestureRecognizer === pinch)
    #expect(pan.delegate === panDelegate && pinch.delegate === pinchDelegate && scroll.delegate === delegate)
    #expect(scroll.isScrollEnabled && pan.isEnabled && pinch.isEnabled && pan.allowedScrollTypesMask == scrollTypes)
    scroll.setContentOffset(CGPoint(x: 40, y: 70), animated: false)
    #expect(scroll.contentOffset == CGPoint(x: 40, y: 70))
    policy.restore()
    #expect(pan.allowedTouchTypes == all && pinch.allowedTouchTypes == all)
}
#endif

@Test @MainActor
func touchPolicyRestorationPreservesExternalNativeChanges() {
    let scroll = UIScrollView()
    let original = scroll.panGestureRecognizer.allowedTouchTypes
    let policy = TWNativeDirectTouchPolicy()
    policy.applyNone(to: scroll)
    policy.applyNone(to: scroll)
    policy.restore()
    #expect(scroll.panGestureRecognizer.allowedTouchTypes == original)
    policy.applyNone(to: scroll)
    let external = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
    scroll.panGestureRecognizer.allowedTouchTypes = external
    policy.restore()
    #expect(scroll.panGestureRecognizer.allowedTouchTypes == external)
}

@Test @MainActor
func nativeScrollScopeExcludesSiblingsAndRejectsAmbiguousViewports() {
    let window = UIWindow()
    let parent = UIView(), back = UIView(), front = UIView()
    let target = UIScrollView(), sibling = UIScrollView(), nested = UIScrollView()
    window.addSubview(parent)
    for view in [back, target, front, sibling] { parent.addSubview(view) }
    target.addSubview(nested)
    #expect(twScopedNativeScrollView(back: back, front: front) === target)
    #expect(twNativeScrollMarkerPath(back) != nil)
    parent.insertSubview(UIScrollView(), belowSubview: front)
    #expect(twScopedNativeScrollView(back: back, front: front) == nil)
    front.removeFromSuperview()
    #expect(twScopedNativeScrollView(back: back, front: front) == nil)
}
#endif
