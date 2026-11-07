#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
#if os(macOS)
import AppKit
typealias TWNativeScrollScopeView = NSView
typealias TWNativeScrollScopeScrollView = NSScrollView
#else
import UIKit
typealias TWNativeScrollScopeView = UIView
typealias TWNativeScrollScopeScrollView = UIScrollView
#endif

// Public native-view relationships between a modifier's existing front/back markers.
@MainActor func twNativeScrollMarkerPath(_ back: TWNativeScrollScopeView?) -> [Int]? {
    guard let back, let window = back.window else { return nil }
    #if os(macOS)
    guard let root = window.contentView else { return nil }
    #else
    let root = window
    #endif
    var path: [Int] = []
    var current: TWNativeScrollScopeView = back
    while current !== root {
        guard let parent = current.superview, let index = parent.subviews.firstIndex(where: { $0 === current }) else { return nil }
        path.append(index); current = parent
    }
    return path.reversed()
}

@MainActor func twScopedNativeScrollView(back: TWNativeScrollScopeView?, front: TWNativeScrollScopeView?) -> TWNativeScrollScopeScrollView? {
    guard let back, let front, let window = back.window, front.window === window else { return nil }
    var ancestors: Set<ObjectIdentifier> = []
    var current: TWNativeScrollScopeView? = back.superview
    while let view = current { ancestors.insert(ObjectIdentifier(view)); current = view.superview }
    current = front.superview
    while let view = current, !ancestors.contains(ObjectIdentifier(view)) { current = view.superview }
    guard let common = current else { return nil }
    func branch(_ marker: TWNativeScrollScopeView) -> TWNativeScrollScopeView? {
        var view = marker
        while view.superview !== common {
            guard let parent = view.superview else { return nil }
            view = parent
        }
        return view
    }
    guard let before = branch(back), let after = branch(front),
          let start = common.subviews.firstIndex(where: { $0 === before }),
          let end = common.subviews.firstIndex(where: { $0 === after }), start < end else { return nil }
    func topLevelScrolls(_ view: TWNativeScrollScopeView) -> [TWNativeScrollScopeScrollView] {
        if let scroll = view as? TWNativeScrollScopeScrollView { return [scroll] }
        return view.subviews.flatMap(topLevelScrolls)
    }
    let candidates = common.subviews[(start + 1)..<end].flatMap(topLevelScrolls)
    return candidates.count == 1 ? candidates[0] : nil
}
#endif
