#if os(macOS)
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

@MainActor private final class TWAppKitSpinnerTintLease: ObservableObject {
    fileprivate weak var start: TWAppKitSpinnerTintMarker?
    fileprivate weak var end: TWAppKitSpinnerTintMarker?
    private weak var target: NSProgressIndicator?
    private weak var layer: CALayer?
    private var installed: CIFilter?
    private var appliedTint: Color.Resolved?
    fileprivate var tint: Color.Resolved?
    private var resolutionScheduled = false

    fileprivate func scheduleResolution() {
        guard !resolutionScheduled else { return }
        resolutionScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            resolutionScheduled = false
            reconcile()
        }
    }

    fileprivate func detach(_ marker: TWAppKitSpinnerTintMarker) {
        if start === marker { start = nil }
        if end === marker { end = nil }
        if start == nil || end == nil { release() }
    }

    // Resolve only a unique spinner inside this mounted view's two marker branches.
    private func resolve() -> NSProgressIndicator? {
        guard let start, let end, let window = start.window, end.window === window else { return nil }
        var common = start.superview
        while let ancestor = common, !end.isDescendant(of: ancestor) { common = ancestor.superview }
        guard let common else { return nil }

        func branch(_ marker: NSView) -> NSView? {
            var view = marker
            while let parent = view.superview, parent !== common { view = parent }
            return view.superview === common ? view : nil
        }

        let children = common.subviews
        guard let first = branch(start), let last = branch(end),
              let lower = children.firstIndex(where: { $0 === first }),
              let upper = children.firstIndex(where: { $0 === last }), lower < upper else { return nil }

        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let boundaries = descendants(first) + descendants(last)
        guard !boundaries.contains(where: {
            $0 is TWAppKitSpinnerTintMarker && $0 !== start && $0 !== end
        }) else { return nil }
        let interval = children[(lower + 1)..<upper].flatMap(descendants)
        guard !interval.contains(where: { $0 is TWAppKitSpinnerTintMarker }) else { return nil }
        let candidates = interval.compactMap { $0 as? NSProgressIndicator }
        guard candidates.count == 1, let view = candidates.first, view.window === window,
              view.isIndeterminate, view.style == .spinning else { return nil }
        return view
    }

    private func reconcile() {
        let current = resolve()
        guard let current, let currentLayer = current.layer, !current.isOpaque, !currentLayer.isOpaque else {
            release()
            return
        }
        if target !== current || layer !== currentLayer {
            release()
            target = current
            layer = currentLayer
        }
        var filters = current.contentFilters
        let previous = installed.flatMap { old in filters.firstIndex(where: { $0 === old }) }
        guard appliedTint != tint || (tint != nil && previous == nil) else { return }
        if let tint {
            let replacement = CIFilter.colorMatrix()
            let zero = CIVector(x: 0, y: 0, z: 0, w: 0)
            replacement.rVector = zero
            replacement.gVector = zero
            replacement.bVector = zero
            replacement.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
            replacement.biasVector = CIVector(x: CGFloat(tint.linearRed), y: CGFloat(tint.linearGreen), z: CGFloat(tint.linearBlue), w: 0)
            if let previous { filters[previous] = replacement } else { filters.append(replacement) }
            installed = replacement
        } else {
            guard let previous else {
                installed = nil
                appliedTint = nil
                return
            }
            filters.remove(at: previous)
            installed = nil
        }
        appliedTint = tint
        current.contentFilters = filters
    }

    private func release() {
        if let target, let installed {
            var filters = target.contentFilters
            if let index = filters.firstIndex(where: { $0 === installed }) {
                filters.remove(at: index)
                target.contentFilters = filters
            }
        }
        target = nil
        layer = nil
        appliedTint = nil
        installed = nil
    }
}

private final class TWAppKitSpinnerTintMarker: NSView {
    var scopeChanged: (@MainActor () -> Void)?
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); scopeChanged?() }
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); scopeChanged?() }
    override func layout() { super.layout(); scopeChanged?() }
    override func viewWillDraw() { super.viewWillDraw(); scopeChanged?() }
}

private struct TWAppKitSpinnerTintBoundary: NSViewRepresentable {
    let lease: TWAppKitSpinnerTintLease
    let leading: Bool
    let tint: Color.Resolved?

    func makeCoordinator() -> TWAppKitSpinnerTintLease { lease }
    func makeNSView(context: Context) -> TWAppKitSpinnerTintMarker {
        let marker = TWAppKitSpinnerTintMarker()
        if leading { lease.start = marker } else { lease.end = marker }
        marker.scopeChanged = { [weak lease] in lease?.scheduleResolution() }
        return marker
    }
    func updateNSView(_ view: TWAppKitSpinnerTintMarker, context: Context) {
        if leading { lease.tint = tint }
        lease.scheduleResolution()
    }
    static func dismantleNSView(_ view: TWAppKitSpinnerTintMarker, coordinator: TWAppKitSpinnerTintLease) {
        view.scopeChanged = nil
        coordinator.detach(view)
    }
}

struct TWAppKitCircularProgressTint<Content: View>: View {
    let content: Content
    let tint: Color.Resolved?
    @StateObject private var lease = TWAppKitSpinnerTintLease()

    init(content: Content, tint: Color.Resolved?) {
        self.content = content
        self.tint = tint
    }

    var body: some View {
        content
            .background { TWAppKitSpinnerTintBoundary(lease: lease, leading: true, tint: tint).allowsHitTesting(false) }
            .overlay { TWAppKitSpinnerTintBoundary(lease: lease, leading: false, tint: nil).allowsHitTesting(false) }
    }
}
#endif
