import Combine
import Foundation
import SwiftUI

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
private struct TWSnapSettlementLease {
    let id: UUID
    weak var registration: TWSnapSettlementRegistration?
}
private struct TWSnapLayoutLease {
    let id: UUID
    weak var registration: TWSnapLayoutRegistration?
}

private struct TWSnapSelection {
    let x: UUID?
    let y: UUID?
    let frames: [UUID: CGRect]
    let viewport: TWSnapViewport
}
extension TW {
    /// Keep one instance per scroll view, for example in State.
    public final class SnapTargets: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [UUID: CGRect] = [:]
        private var entryOwners: [UUID: UUID] = [:]
        private var layoutOwners: [TWSnapLayoutLease] = []
        private var activeContentOwner: UUID?
        private var usesLayoutOwnership = false
        private var contentOrigin: (owner: UUID, point: CGPoint)?
        private weak var viewport: (any TWSnapViewportReader)?
        private var axes: Axis.Set = []
        private var settlement: (@MainActor @Sendable () -> Void)?
        private var settlementOwners: [TWSnapSettlementLease] = []
        private var activeSettlementOwner: UUID?
        private var settlementScheduled = false
        private var selection: TWSnapSelection?
        public init() {}
        func set(_ id: UUID, frame: CGRect?, layoutOwner: UUID? = nil) {
            lock.lock()
            let nextOwner = frame == nil ? nil : layoutOwner
            let changed = entries[id] != frame || entryOwners[id] != nextOwner
            entries[id] = frame
            entryOwners[id] = nextOwner
            lock.unlock()
            if changed { scheduleSettlement() }
        }
        func activateLayout(_ registration: TWSnapLayoutRegistration) {
            lock.lock()
            layoutOwners.removeAll { $0.id == registration.id || $0.registration == nil }
            layoutOwners.append(TWSnapLayoutLease(id: registration.id, registration: registration))
            let changed = activeContentOwner != registration.id
            activeContentOwner = registration.id
            usesLayoutOwnership = true
            if changed {
                contentOrigin = nil
                viewport = nil
            }
            lock.unlock()
            registration.publishCachedOrigin(to: self)
            if changed { scheduleSettlement() }
        }
        func deactivateLayout(_ id: UUID) {
            lock.lock()
            let previous = activeContentOwner
            layoutOwners.removeAll { $0.id == id || $0.registration == nil }
            let fallback = layoutOwners.last?.registration
            activeContentOwner = layoutOwners.last?.id
            let changed = previous != activeContentOwner
            if changed {
                contentOrigin = nil
                viewport = nil
            }
            lock.unlock()
            if changed {
                fallback?.publishCachedOrigin(to: self)
                scheduleSettlement()
            }
        }
        func setContentOrigin(_ point: CGPoint?, owner: UUID, viewport: (any TWSnapViewportReader)? = nil) {
            lock.lock()
            guard !usesLayoutOwnership || activeContentOwner == owner else {
                lock.unlock()
                return
            }
            let old = contentOrigin
            if let point, point.x.isFinite, point.y.isFinite {
                contentOrigin = (owner, point)
                self.viewport = viewport
            } else if contentOrigin?.owner == owner {
                contentOrigin = nil
                self.viewport = nil
            }
            let changed = old?.owner != contentOrigin?.owner || old?.point != contentOrigin?.point
            lock.unlock()
            if changed { scheduleSettlement() }
        }
        @MainActor func activateSettlement(_ registration: TWSnapSettlementRegistration) {
            lock.lock()
            settlementOwners.removeAll { $0.id == registration.id || $0.registration == nil }
            settlementOwners.append(TWSnapSettlementLease(id: registration.id, registration: registration))
            if activeSettlementOwner != registration.id {
                settlement = nil
                selection = nil
            }
            activeSettlementOwner = registration.id
            lock.unlock()
            registration.publishCachedAction(to: self)
        }
        @MainActor func deactivateSettlement(_ id: UUID) {
            lock.lock()
            let previous = activeSettlementOwner
            settlementOwners.removeAll { $0.id == id || $0.registration == nil }
            let fallback = settlementOwners.last?.registration
            activeSettlementOwner = settlementOwners.last?.id
            let changed = previous != activeSettlementOwner
            if changed {
                settlement = nil
                selection = nil
            }
            lock.unlock()
            if changed { fallback?.publishCachedAction(to: self) }
        }
        func setSettlement(_ action: (@MainActor @Sendable () -> Void)?, owner: UUID) {
            lock.lock()
            guard activeSettlementOwner == owner else {
                lock.unlock()
                return
            }
            settlement = action
            if settlement == nil { selection = nil }
            lock.unlock()
            scheduleSettlement()
        }
        private func scheduleSettlement() {
            lock.lock()
            guard settlement != nil, !settlementScheduled else {
                lock.unlock()
                return
            }
            settlementScheduled = true
            lock.unlock()
            Task { @MainActor [weak self] in self?.performSettlement() }
        }
        func scrollOffsetChanged() { scheduleSettlement() }
        private func takeSettlement() -> (@MainActor @Sendable () -> Void)? {
            lock.lock()
            defer { lock.unlock() }
            settlementScheduled = false
            return settlement
        }
        @MainActor func performSettlement() { takeSettlement()?() }
        func setAxes(_ axes: Axis.Set) {
            lock.lock()
            defer { lock.unlock() }
            self.axes = axes
        }
        private func scrollState() -> ((any TWSnapViewportReader)?, Axis.Set, TWSnapSelection?) {
            lock.lock()
            defer { lock.unlock() }
            return (viewport, axes, selection)
        }
        private func rememberSnapped(x: UUID?, y: UUID?, entries: [(id: UUID, frame: CGRect)], viewport: TWSnapViewport)
        {
            lock.lock()
            defer { lock.unlock() }
            let frames = Dictionary(
                uniqueKeysWithValues: entries.filter { $0.id == x || $0.id == y }.map { ($0.id, $0.frame) })
            selection = TWSnapSelection(x: x, y: y, frames: frames, viewport: viewport)
        }
        @MainActor func settle(alignment: SnapAlign, padding: EdgeInsets, strictness: SnapStrictness, rtl: Bool) {
            let (reader, axes, previous) = scrollState()
            guard let reader, let viewport = reader.snapViewport(rtl: rtl) else { return }
            var offset = viewport.offset
            let entries = targetFrames()
            let frames = entries.map(\.frame)
            var snappedX: UUID?
            var snappedY: UUID?
            let tolerance = 0.5 / max(1, viewport.scale)
            func retainedIndex(_ id: UUID?, horizontal: Bool) -> Int? {
                guard let id, let previous, let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
                let oldOffset = horizontal ? previous.viewport.offset.x : previous.viewport.offset.y
                let newOffset = horizontal ? viewport.offset.x : viewport.offset.y
                // A new scroll through unchanged content must release the old target.
                if previous.frames[id] == entries[index].frame,
                    previous.viewport.container == viewport.container, previous.viewport.content == viewport.content,
                    abs(oldOffset - newOffset) > tolerance
                {
                    return nil
                }
                return index
            }
            let preferredX = retainedIndex(previous?.x, horizontal: true)
            let preferredY = retainedIndex(previous?.y, horizontal: false)
            if axes.contains(.horizontal),
                let choice = twMeasuredSnapChoice(
                    frames: twHorizontalSnapFrames(frames, contentWidth: viewport.content.width, rtl: rtl),
                    horizontal: true,
                    proposed: offset.x, viewport: viewport.container.width, alignment: alignment,
                    before: padding.leading, after: padding.trailing, contentLength: viewport.content.width,
                    preferredIndex: preferredX, containmentTolerance: tolerance)
            {
                if preferredX != nil || strictness == .mandatory
                    || abs(choice.offset - offset.x) <= viewport.container.width / 3
                {
                    offset.x = choice.offset
                    snappedX = entries[choice.index].id
                }
            }
            if axes.contains(.vertical),
                let choice = twMeasuredSnapChoice(
                    frames: frames, horizontal: false,
                    proposed: offset.y, viewport: viewport.container.height, alignment: alignment,
                    before: padding.top, after: padding.bottom, contentLength: viewport.content.height,
                    preferredIndex: preferredY, containmentTolerance: tolerance)
            {
                if preferredY != nil || strictness == .mandatory
                    || abs(choice.offset - offset.y) <= viewport.container.height / 3
                {
                    offset.y = choice.offset
                    snappedY = entries[choice.index].id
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
        func registrationIDs() -> Set<UUID> { Set(targetFrames().map(\.id)) }
        private func targetFrames() -> [(id: UUID, frame: CGRect)] {
            lock.lock()
            defer { lock.unlock() }
            let origin = contentOrigin?.point ?? .zero
            return entries.compactMap { entry -> (id: UUID, frame: CGRect)? in
                if let owner = entryOwners[entry.key], owner != activeContentOwner { return nil }
                return (id: entry.key, frame: entry.value.offsetBy(dx: origin.x, dy: origin.y))
            }.sorted { $0.frame.minY == $1.frame.minY ? $0.frame.minX < $1.frame.minX : $0.frame.minY < $1.frame.minY }
        }
    }
}

extension View {
    /// Apply to the native content stack that contains the snap targets.
    public func snapTargetLayout(in targets: TW.SnapTargets? = nil) -> some View {
        modifier(TWSnapTargetLayoutModifier(targets: targets))
    }
    /// Measure this item without replacing its native view or control.
    public func snapTarget(in targets: TW.SnapTargets? = nil, margin: EdgeInsets = EdgeInsets()) -> some View {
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

struct TWSnapSpace: Sendable {
    let name: UUID
    let targets: TW.SnapTargets
}
private struct TWSnapSpaceKey: EnvironmentKey {
    static let defaultValue: TWSnapSpace? = nil
}
extension EnvironmentValues {
    var twSnapSpace: TWSnapSpace? {
        get { self[TWSnapSpaceKey.self] }
        set { self[TWSnapSpaceKey.self] = newValue }
    }
}
final class TWSnapLayoutRegistration: ObservableObject {
    let id = UUID()
    let objectWillChange = ObservableObjectPublisher()
    private(set) var generation: UInt64 = 0
    private var isActive = false
    private var point: CGPoint?
    private var pointGeneration: UInt64?
    private weak var pointTargets: TW.SnapTargets?
    private weak var viewport: (any TWSnapViewportReader)?
    private weak var targets: TW.SnapTargets?

    func updateTargets(in targets: TW.SnapTargets?) {
        guard self.targets !== targets else { return }
        let validCache =
            pointGeneration == generation && (isActive ? pointTargets === self.targets : pointTargets === targets)
        generation &+= 1
        if validCache {
            pointGeneration = generation
            pointTargets = targets
        }
        if isActive { self.targets?.deactivateLayout(id) }
        self.targets = targets
        if isActive {
            objectWillChange.send()
            targets?.activateLayout(self)
        }
    }
    func updateOrigin(
        _ point: CGPoint?, viewport: (any TWSnapViewportReader)? = nil, in targets: TW.SnapTargets?,
        generation: UInt64? = nil
    ) {
        guard generation == nil || generation == self.generation,
            !isActive || self.targets === targets
        else { return }
        self.point = point
        self.viewport = viewport
        pointGeneration = self.generation
        pointTargets = targets
        if let targets { publishCachedOrigin(to: targets) }
    }
    func appear(in targets: TW.SnapTargets?) {
        if !isActive, pointGeneration != generation || pointTargets !== targets {
            point = nil
            viewport = nil
            pointGeneration = nil
            pointTargets = nil
        }
        updateTargets(in: targets)
        let wasInactive = !isActive
        isActive = true
        if wasInactive { objectWillChange.send() }
        targets?.activateLayout(self)
    }
    func disappear() {
        isActive = false
        generation &+= 1
        targets?.deactivateLayout(id)
        targets = nil
    }
    func publishCachedOrigin(to targets: TW.SnapTargets) {
        guard isActive, self.targets === targets, pointGeneration == generation, pointTargets === targets else {
            return
        }
        targets.setContentOrigin(point, owner: id, viewport: viewport)
    }
}

private struct TWSnapTargetLayoutModifier: ViewModifier {
    let targets: TW.SnapTargets?
    @Environment(\.twSnapTargets) private var inheritedTargets
    @StateObject private var registration = TWSnapLayoutRegistration()
    @State private var layoutFrame = CGRect.null
    func body(content: Content) -> some View {
        let resolved = targets ?? inheritedTargets
        let name = registration.id
        let generation = registration.generation
        content.coordinateSpace(name: name)
            .background(
                TWSnapContentFrameReader(trigger: layoutFrame) {
                    registration.updateOrigin($0, viewport: $1, in: resolved, generation: generation)
                }
            )
            .environment(\.twSnapSpace, resolved.map { TWSnapSpace(name: name, targets: $0) })
            .scrollTargetLayout()
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { layoutFrame = $0 }
            .onAppear { registration.appear(in: resolved) }
            .onChange(of: resolved.map { ObjectIdentifier($0) }) { registration.updateTargets(in: resolved) }
            .onDisappear { registration.disappear() }
    }
}
struct TWSnapMeasurement: Equatable {
    let layoutOwner: UUID?
    let frame: CGRect?
    // A handoff must reread even an unchanged rectangle with the new callback generation.
    let generation: UInt64
    init(layoutOwner: UUID?, frame: CGRect?, generation: UInt64 = 0) {
        self.layoutOwner = layoutOwner
        self.frame = frame
        self.generation = generation
    }
}

final class TWSnapRegistration: ObservableObject {
    let id = UUID()
    let objectWillChange = ObservableObjectPublisher()
    private(set) var generation: UInt64 = 0
    private var isActive = false
    private var measurement = TWSnapMeasurement(layoutOwner: nil, frame: nil)
    private weak var measurementTargets: TW.SnapTargets?
    private var scopedMeasurement = false
    private var targets: TW.SnapTargets?
    func measure(_ value: TWSnapMeasurement) {
        measurement = TWSnapMeasurement(layoutOwner: value.layoutOwner, frame: value.frame, generation: generation)
        measurementTargets = nil
        scopedMeasurement = false
    }
    func appear(to value: TW.SnapTargets?, margin: EdgeInsets, rtl: Bool, layoutOwner: UUID? = nil) {
        if measurement.generation != generation || (scopedMeasurement && measurementTargets !== value) {
            measurement = TWSnapMeasurement(layoutOwner: nil, frame: nil, generation: generation)
            measurementTargets = nil
            scopedMeasurement = false
        }
        isActive = true
        if let value { attach(to: value, margin: margin, rtl: rtl, layoutOwner: layoutOwner) } else { disconnect() }
    }
    func attach(to value: TW.SnapTargets, margin: EdgeInsets, rtl: Bool, layoutOwner: UUID? = nil) {
        guard isActive else { return }
        if targets !== value {
            let validCache =
                measurement.generation == generation
                && (!scopedMeasurement || measurementTargets === targets || measurementTargets === value)
            generation &+= 1
            if validCache {
                measurement = TWSnapMeasurement(
                    layoutOwner: measurement.layoutOwner, frame: measurement.frame, generation: generation)
                if scopedMeasurement { measurementTargets = value }
            }
            targets?.set(id, frame: nil)
            targets = value
            objectWillChange.send()
        }
        publish(to: value, margin: margin, rtl: rtl, layoutOwner: layoutOwner)
    }
    func publishMeasurement(
        _ value: TWSnapMeasurement, to expected: TW.SnapTargets?, margin: EdgeInsets, rtl: Bool,
        layoutOwner: UUID? = nil
    ) {
        guard value.generation == generation, !isActive || targets === expected else { return }
        measurement = value
        measurementTargets = expected
        scopedMeasurement = true
        publish(to: expected, margin: margin, rtl: rtl, layoutOwner: layoutOwner)
    }
    func publish(to expected: TW.SnapTargets?, margin: EdgeInsets, rtl: Bool, layoutOwner: UUID? = nil) {
        guard isActive, let expected, targets === expected else { return }
        let valid = measurement.generation == generation && (!scopedMeasurement || measurementTargets === expected)
        let frame = valid && measurement.layoutOwner == layoutOwner ? measurement.frame : nil
        expected.set(id, frame: frame.map { twSnapArea($0, margin: margin, rtl: rtl) }, layoutOwner: layoutOwner)
    }
    func disconnect() {
        if targets != nil {
            let validCache =
                isActive && measurement.generation == generation
                && (!scopedMeasurement || measurementTargets === targets)
            generation &+= 1
            if validCache {
                measurement = TWSnapMeasurement(
                    layoutOwner: measurement.layoutOwner, frame: measurement.frame, generation: generation)
                if scopedMeasurement { measurementTargets = nil }
            }
        }
        targets?.set(id, frame: nil)
        targets = nil
    }
    func detach() {
        isActive = false
        disconnect()
    }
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
        let generation = registration.generation
        let coordinateOwner = resolved.flatMap { resolved in
            space.flatMap { $0.targets === resolved ? $0.name : nil }
        }
        content.onGeometryChange(
            for: TWSnapMeasurement.self,
            of: { proxy in
                guard let coordinateOwner else {
                    return TWSnapMeasurement(layoutOwner: nil, frame: nil, generation: generation)
                }
                return TWSnapMeasurement(
                    layoutOwner: coordinateOwner, frame: proxy.frame(in: .named(coordinateOwner)),
                    generation: generation)
            }
        ) { value in
            registration.publishMeasurement(
                value, to: resolved, margin: margin, rtl: direction == .rightToLeft, layoutOwner: coordinateOwner)
        }
        .onAppear {
            registration.appear(
                to: resolved, margin: margin, rtl: direction == .rightToLeft, layoutOwner: coordinateOwner)
        }
        .onChange(of: resolved.map { ObjectIdentifier($0) }) {
            if let resolved {
                registration.attach(
                    to: resolved, margin: margin, rtl: direction == .rightToLeft, layoutOwner: coordinateOwner)
            } else {
                registration.disconnect()
            }
        }
        .onChange(of: margin) {
            if let resolved {
                registration.publish(
                    to: resolved, margin: margin, rtl: direction == .rightToLeft, layoutOwner: coordinateOwner)
            }
        }
        .onChange(of: direction) {
            if let resolved {
                registration.publish(
                    to: resolved, margin: margin, rtl: direction == .rightToLeft, layoutOwner: coordinateOwner)
            }
        }
        .onDisappear { registration.detach() }
    }
}

func twSnapArea(_ frame: CGRect, margin: EdgeInsets, rtl: Bool) -> CGRect {
    precondition(
        [margin.top, margin.leading, margin.bottom, margin.trailing].allSatisfy(\.isFinite),
        "Scroll margins must be finite")
    let left = rtl ? margin.trailing : margin.leading
    let right = rtl ? margin.leading : margin.trailing
    return CGRect(
        x: frame.minX - left, y: frame.minY - margin.top,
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
        let horizontalFrames = twHorizontalSnapFrames(
            frames, contentWidth: context.contentSize.width,
            rtl: context.layoutDirection == .rightToLeft)
        if context.axes.contains(.horizontal),
            let x = twMeasuredSnapOffset(
                frames: horizontalFrames, horizontal: true,
                proposed: proposed.x, viewport: context.containerSize.width, alignment: alignment,
                before: padding.leading, after: padding.trailing, contentLength: context.contentSize.width)
        {
            target.rect.origin.x = x
            measured = true
        }
        if context.axes.contains(.vertical),
            let y = twMeasuredSnapOffset(
                frames: frames, horizontal: false,
                proposed: proposed.y, viewport: context.containerSize.height, alignment: alignment,
                before: padding.top, after: padding.bottom, contentLength: context.contentSize.height)
        {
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

func twMeasuredSnapOffset(
    frames: [CGRect], horizontal: Bool, proposed: CGFloat, viewport: CGFloat,
    alignment: TW.SnapAlign, before: CGFloat, after: CGFloat, contentLength: CGFloat? = nil
) -> CGFloat? {
    twMeasuredSnapChoice(
        frames: frames, horizontal: horizontal, proposed: proposed, viewport: viewport,
        alignment: alignment, before: before, after: after, contentLength: contentLength)?.offset
}

struct TWSnapChoice {
    let index: Int
    var offset: CGFloat
}

func twMeasuredSnapChoice(
    frames: [CGRect], horizontal: Bool, proposed: CGFloat, viewport: CGFloat,
    alignment: TW.SnapAlign, before: CGFloat, after: CGFloat, contentLength: CGFloat? = nil,
    preferredIndex: Int? = nil, containmentTolerance: CGFloat = 0
) -> TWSnapChoice? {
    let fraction: CGFloat =
        switch alignment {
        case .start: 0
        case .center: 0.5
        case .end: 1
        }
    let span = max(0, viewport - before - after)
    let port = before + span * fraction
    let areas = frames.enumerated().compactMap { index, rect -> (index: Int, start: CGFloat, size: CGFloat)? in
        guard !rect.isNull, !rect.isInfinite, rect.minX.isFinite, rect.minY.isFinite,
            rect.width.isFinite, rect.height.isFinite
        else { return nil }
        return (index, horizontal ? rect.minX : rect.minY, horizontal ? rect.width : rect.height)
    }
    // A known target may move outside the viewport after layout changes.
    // Unknown lazy destinations must not be pulled to the last measured item.
    guard let first = areas.map(\.start).min(), let last = areas.map({ $0.start + $0.size }).max(),
        preferredIndex != nil
            || (proposed + port >= first - containmentTolerance && proposed + port <= last + containmentTolerance)
    else { return nil }
    let positions = areas.map { $0.start + $0.size * fraction - port }.sorted()
    let selected = preferredIndex.map { preferred in areas.filter { $0.index == preferred } } ?? areas
    var candidates = selected.map { TWSnapChoice(index: $0.index, offset: $0.start + $0.size * fraction - port) }
    if span > 0 {
        let boundaries = [-CGFloat.infinity] + positions + [CGFloat.infinity]
        for area in selected where area.size > span {
            let low = area.start - before
            let high = area.start + area.size - viewport + after
            for (previous, next) in zip(boundaries, boundaries.dropFirst()) where next - previous > span {
                let start = max(low, previous)
                let end = min(high, next)
                if start <= end {
                    candidates.append(TWSnapChoice(index: area.index, offset: min(max(proposed, start), end)))
                }
            }
        }
    }
    let reachable = candidates.map { choice in
        guard let contentLength else { return choice }
        return TWSnapChoice(index: choice.index, offset: min(max(0, choice.offset), max(0, contentLength - viewport)))
    }
    return reachable.min {
        let left = abs($0.offset - proposed)
        let right = abs($1.offset - proposed)
        return left == right ? $0.offset < $1.offset : left < right
    }

}

func twHorizontalSnapFrames(_ frames: [CGRect], contentWidth: CGFloat, rtl: Bool) -> [CGRect] {
    guard rtl else { return frames }
    return frames.map { CGRect(x: contentWidth - $0.maxX, y: $0.minY, width: $0.width, height: $0.height) }
}
