import SwiftUI
import Foundation

struct TWSnapViewport {
    var offset: CGPoint
    var container: CGSize
    var content: CGSize
    var scale: CGFloat
}
@MainActor protocol TWSnapViewportReader: AnyObject {
    func snapViewport(rtl: Bool) -> TWSnapViewport?
    func scrollSnap(to offset: CGPoint, rtl: Bool)
}
private struct TWSnapSelection {
    let x: UUID?
    let y: UUID?
    let frames: [UUID: CGRect]
    let viewport: TWSnapViewport
}
public extension TW {
    /// Keep one instance per scroll view, for example in State.
    final class SnapTargets: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [UUID: CGRect] = [:]
        private var contentOrigin: (owner: UUID, point: CGPoint)?
        private weak var viewport: (any TWSnapViewportReader)?
        private var axes: Axis.Set = []
        private var settlement: (@MainActor @Sendable () -> Void)?
        private var settlementScheduled = false
        private var selection: TWSnapSelection?
        public init() {}
        func set(_ id: UUID, frame: CGRect?) {
            lock.lock()
            let changed = entries[id] != frame
            entries[id] = frame
            lock.unlock()
            if changed { scheduleSettlement() }
        }
        func setContentOrigin(_ point: CGPoint?, owner: UUID, viewport: (any TWSnapViewportReader)? = nil) {
            lock.lock()
            let old = contentOrigin
            if let point, point.x.isFinite, point.y.isFinite {
                contentOrigin = (owner, point); self.viewport = viewport
            } else if contentOrigin?.owner == owner {
                contentOrigin = nil; self.viewport = nil
            }
            let changed = old?.owner != contentOrigin?.owner || old?.point != contentOrigin?.point
            lock.unlock()
            if changed { scheduleSettlement() }
        }
        func setSettlement(_ action: (@MainActor @Sendable () -> Void)?) {
            lock.lock()
            settlement = action
            if settlement == nil { selection = nil }
            lock.unlock()
            scheduleSettlement()
        }
        private func scheduleSettlement() {
            lock.lock()
            guard settlement != nil, !settlementScheduled else { lock.unlock(); return }
            settlementScheduled = true
            lock.unlock()
            Task { @MainActor [weak self] in self?.performSettlement() }
        }
        func scrollOffsetChanged() { scheduleSettlement() }
        private func takeSettlement() -> (@MainActor @Sendable () -> Void)? {
            lock.lock(); defer { lock.unlock() }
            settlementScheduled = false
            return settlement
        }
        @MainActor private func performSettlement() { takeSettlement()?() }
        func setAxes(_ axes: Axis.Set) {
            lock.lock(); defer { lock.unlock() }
            self.axes = axes
        }
        private func scrollState() -> ((any TWSnapViewportReader)?, Axis.Set, TWSnapSelection?) {
            lock.lock(); defer { lock.unlock() }
            return (viewport, axes, selection)
        }
        private func rememberSnapped(x: UUID?, y: UUID?, entries: [(id: UUID, frame: CGRect)], viewport: TWSnapViewport) {
            lock.lock(); defer { lock.unlock() }
            let frames = Dictionary(uniqueKeysWithValues: entries.filter { $0.id == x || $0.id == y }.map { ($0.id, $0.frame) })
            selection = TWSnapSelection(x: x, y: y, frames: frames, viewport: viewport)
        }
        @MainActor func settle(alignment: SnapAlign, padding: EdgeInsets, strictness: SnapStrictness, rtl: Bool) {
            let (reader, axes, previous) = scrollState()
            guard let reader, let viewport = reader.snapViewport(rtl: rtl) else { return }
            var offset = viewport.offset
            let entries = targetFrames()
            let frames = entries.map(\.frame)
            var snappedX: UUID?, snappedY: UUID?
            let tolerance = 0.5 / max(1, viewport.scale)
            func retainedIndex(_ id: UUID?, horizontal: Bool) -> Int? {
                guard let id, let previous, let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
                let oldOffset = horizontal ? previous.viewport.offset.x : previous.viewport.offset.y
                let newOffset = horizontal ? viewport.offset.x : viewport.offset.y
                // A new scroll through unchanged content must release the old target.
                if previous.frames[id] == entries[index].frame,
                   previous.viewport.container == viewport.container, previous.viewport.content == viewport.content,
                   abs(oldOffset - newOffset) > tolerance { return nil }
                return index
            }
            let preferredX = retainedIndex(previous?.x, horizontal: true)
            let preferredY = retainedIndex(previous?.y, horizontal: false)
            if axes.contains(.horizontal), let choice = twMeasuredSnapChoice(
                frames: twHorizontalSnapFrames(frames, contentWidth: viewport.content.width, rtl: rtl), horizontal: true,
                proposed: offset.x, viewport: viewport.container.width, alignment: alignment,
                before: padding.leading, after: padding.trailing, contentLength: viewport.content.width, preferredIndex: preferredX) {
                if preferredX != nil || strictness == .mandatory || abs(choice.offset - offset.x) <= viewport.container.width / 3 {
                    offset.x = choice.offset; snappedX = entries[choice.index].id
                }
            }
            if axes.contains(.vertical), let choice = twMeasuredSnapChoice(frames: frames, horizontal: false,
                proposed: offset.y, viewport: viewport.container.height, alignment: alignment,
                before: padding.top, after: padding.bottom, contentLength: viewport.content.height, preferredIndex: preferredY) {
                if preferredY != nil || strictness == .mandatory || abs(choice.offset - offset.y) <= viewport.container.height / 3 {
                    offset.y = choice.offset; snappedY = entries[choice.index].id
                }
            }
            var settled = viewport
            settled.offset = offset
            rememberSnapped(x: snappedX, y: snappedY, entries: entries, viewport: settled)
            if abs(offset.x - viewport.offset.x) > tolerance || abs(offset.y - viewport.offset.y) > tolerance {
                reader.scrollSnap(to: offset, rtl: rtl)
            }
        }
        func frames() -> [CGRect] {
            targetFrames().map(\.frame)
        }
        private func targetFrames() -> [(id: UUID, frame: CGRect)] {
            lock.lock(); defer { lock.unlock() }
            let origin = contentOrigin?.point ?? .zero
            return entries.map { (id: $0.key, frame: $0.value.offsetBy(dx: origin.x, dy: origin.y)) }
                .sorted { $0.frame.minY == $1.frame.minY ? $0.frame.minX < $1.frame.minX : $0.frame.minY < $1.frame.minY }
        }
    }
}

public extension View {
    /// Apply to the native content stack that contains the snap targets.
    func snapTargetLayout(in targets: TW.SnapTargets? = nil) -> some View {
        modifier(TWSnapTargetLayoutModifier(targets: targets))
    }
    /// Measure this item without replacing its native view or control.
    func snapTarget(in targets: TW.SnapTargets? = nil, margin: EdgeInsets = EdgeInsets()) -> some View {
        modifier(TWSnapTargetModifier(targets: targets, margin: margin))
    }
}

private struct TWSnapTargetsKey: EnvironmentKey {
    static let defaultValue: TW.SnapTargets? = nil
}
extension EnvironmentValues {
    var twSnapTargets: TW.SnapTargets? {
        get { self[TWSnapTargetsKey.self] }
        set { self[TWSnapTargetsKey.self] = newValue }
    }
}

private struct TWSnapSpace: Sendable {
    let name: UUID
    let targets: TW.SnapTargets
}
private struct TWSnapSpaceKey: EnvironmentKey {
    static let defaultValue: TWSnapSpace? = nil
}
private extension EnvironmentValues {
    var twSnapSpace: TWSnapSpace? {
        get { self[TWSnapSpaceKey.self] }
        set { self[TWSnapSpaceKey.self] = newValue }
    }
}
private struct TWSnapTargetLayoutModifier: ViewModifier {
    let targets: TW.SnapTargets?
    @Environment(\.twSnapTargets) private var inheritedTargets
    @State private var name = UUID()
    @State private var layoutFrame = CGRect.null
    func body(content: Content) -> some View {
        let resolved = targets ?? inheritedTargets
        content.coordinateSpace(name: name)
            .background(TWSnapContentFrameReader(trigger: layoutFrame) {
                resolved?.setContentOrigin($0, owner: name, viewport: $1)
            })
            .environment(\.twSnapSpace, resolved.map { TWSnapSpace(name: name, targets: $0) })
            .scrollTargetLayout()
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { layoutFrame = $0 }
    }
}
private final class TWSnapRegistration: ObservableObject {
    let id = UUID()
    var frame: CGRect?
    private var targets: TW.SnapTargets?
    func attach(to value: TW.SnapTargets, margin: EdgeInsets, rtl: Bool) {
        if targets !== value { targets?.set(id, frame: nil); targets = value }
        value.set(id, frame: frame.map { twSnapArea($0, margin: margin, rtl: rtl) })
    }
    func detach() { targets?.set(id, frame: nil); targets = nil }
}
private struct TWSnapTargetModifier: ViewModifier {
    let targets: TW.SnapTargets?
    let margin: EdgeInsets
    @Environment(\.layoutDirection) private var direction
    @Environment(\.twSnapTargets) private var inheritedTargets
    @Environment(\.twSnapSpace) private var space
    @StateObject private var registration = TWSnapRegistration()
    func body(content: Content) -> some View {
        let resolved = targets ?? inheritedTargets
        let space = space
        content.onGeometryChange(for: CGRect?.self, of: { proxy in
            guard let resolved, let space, space.targets === resolved else { return nil }
            return proxy.frame(in: .named(space.name))
        }) { value in
            registration.frame = value
            if let resolved { registration.attach(to: resolved, margin: margin, rtl: direction == .rightToLeft) } else { registration.detach() }
        }
        .onAppear { if let resolved { registration.attach(to: resolved, margin: margin, rtl: direction == .rightToLeft) } }
        .onChange(of: resolved.map { ObjectIdentifier($0) }) {
            if let resolved { registration.attach(to: resolved, margin: margin, rtl: direction == .rightToLeft) } else { registration.detach() }
        }
        .onChange(of: margin) {
            if let resolved { registration.attach(to: resolved, margin: margin, rtl: direction == .rightToLeft) }
        }
        .onChange(of: direction) {
            if let resolved { registration.attach(to: resolved, margin: margin, rtl: direction == .rightToLeft) }
        }
        .onDisappear { registration.detach() }
    }
}

func twSnapArea(_ frame: CGRect, margin: EdgeInsets, rtl: Bool) -> CGRect {
    precondition([margin.top, margin.leading, margin.bottom, margin.trailing].allSatisfy(\.isFinite),
        "Scroll margins must be finite")
    let left = rtl ? margin.trailing : margin.leading
    let right = rtl ? margin.leading : margin.trailing
    return CGRect(x: frame.minX - left, y: frame.minY - margin.top,
        width: max(0, frame.width + left + right), height: max(0, frame.height + margin.top + margin.bottom))
}

struct TWMeasuredSnap: ScrollTargetBehavior {
    let targets: TW.SnapTargets
    let alignment: TW.SnapAlign
    let padding: EdgeInsets
    let fallback: AnyScrollTargetBehavior
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        targets.setAxes(context.axes)
        let proposed = target.rect.origin
        var measured = false
        fallback.updateTarget(&target, context: context)
        let frames = targets.frames()
        let horizontalFrames = twHorizontalSnapFrames(frames, contentWidth: context.contentSize.width,
            rtl: context.layoutDirection == .rightToLeft)
        if context.axes.contains(.horizontal), let x = twMeasuredSnapOffset(frames: horizontalFrames, horizontal: true,
            proposed: proposed.x, viewport: context.containerSize.width, alignment: alignment,
            before: padding.leading, after: padding.trailing, contentLength: context.contentSize.width) {
            target.rect.origin.x = x
            measured = true
        }
        if context.axes.contains(.vertical), let y = twMeasuredSnapOffset(frames: frames, horizontal: false,
            proposed: proposed.y, viewport: context.containerSize.height, alignment: alignment,
            before: padding.top, after: padding.bottom, contentLength: context.contentSize.height) {
            target.rect.origin.y = y
            measured = true
        }
        if measured {
            target.rect.size = context.containerSize
            target.anchor = .topLeading
        }
    }
    func properties(context: PropertiesContext) -> Properties { fallback.properties(context: context) }
}

func twMeasuredSnapOffset(frames: [CGRect], horizontal: Bool, proposed: CGFloat, viewport: CGFloat,
                          alignment: TW.SnapAlign, before: CGFloat, after: CGFloat, contentLength: CGFloat? = nil) -> CGFloat? {
    twMeasuredSnapChoice(frames: frames, horizontal: horizontal, proposed: proposed, viewport: viewport,
        alignment: alignment, before: before, after: after, contentLength: contentLength)?.offset
}

struct TWSnapChoice {
    let index: Int
    var offset: CGFloat
}

func twMeasuredSnapChoice(frames: [CGRect], horizontal: Bool, proposed: CGFloat, viewport: CGFloat,
                          alignment: TW.SnapAlign, before: CGFloat, after: CGFloat, contentLength: CGFloat? = nil,
                          preferredIndex: Int? = nil) -> TWSnapChoice? {
    let fraction: CGFloat = switch alignment { case .start: 0; case .center: 0.5; case .end: 1 }
    let span = max(0, viewport - before - after)
    let port = before + span * fraction
    let areas = frames.enumerated().compactMap { index, rect -> (index: Int, start: CGFloat, size: CGFloat)? in
        guard !rect.isNull, !rect.isInfinite, rect.minX.isFinite, rect.minY.isFinite,
              rect.width.isFinite, rect.height.isFinite else { return nil }
        return (index, horizontal ? rect.minX : rect.minY, horizontal ? rect.width : rect.height)
    }
    // A known target may move outside the viewport after layout changes.
    // Unknown lazy destinations must not be pulled to the last measured item.
    guard let first = areas.map(\.start).min(), let last = areas.map({ $0.start + $0.size }).max(),
          preferredIndex != nil || (proposed + port >= first && proposed + port <= last) else { return nil }
    let positions = areas.map { $0.start + $0.size * fraction - port }.sorted()
    let selected = preferredIndex.map { preferred in areas.filter { $0.index == preferred } } ?? areas
    var candidates = selected.map { TWSnapChoice(index: $0.index, offset: $0.start + $0.size * fraction - port) }
    if span > 0 {
        let boundaries = [-CGFloat.infinity] + positions + [CGFloat.infinity]
        for area in selected where area.size > span {
            let low = area.start - before
            let high = area.start + area.size - viewport + after
            for (previous, next) in zip(boundaries, boundaries.dropFirst()) where next - previous > span {
                let start = max(low, previous), end = min(high, next)
                if start <= end { candidates.append(TWSnapChoice(index: area.index, offset: min(max(proposed, start), end))) }
            }
        }
    }
    let reachable = candidates.map { choice in
        guard let contentLength else { return choice }
        return TWSnapChoice(index: choice.index, offset: min(max(0, choice.offset), max(0, contentLength - viewport)))
    }
    return reachable.min {
        let left = abs($0.offset - proposed), right = abs($1.offset - proposed)
        return left == right ? $0.offset < $1.offset : left < right
    }

}

func twHorizontalSnapFrames(_ frames: [CGRect], contentWidth: CGFloat, rtl: Bool) -> [CGRect] {
    guard rtl else { return frames }
    return frames.map { CGRect(x: contentWidth - $0.maxX, y: $0.minY, width: $0.width, height: $0.height) }
}
