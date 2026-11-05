import SwiftUI

public extension TW {
    enum FloatSide: Sendable { case none, left, right, start, end }
    enum ClearSide: Sendable { case none, left, right, both, start, end }

    /// A floating region in the native text container's coordinate system.
    struct FloatRegion: Sendable {
        public var side: FloatSide
        public var size: CGSize
        public var y: CGFloat
        public var clear: ClearSide
        public init(side: FloatSide, size: CGSize, y: CGFloat = 0, clear: ClearSide = .none) {
            self.side = side; self.size = size; self.y = y; self.clear = clear
        }
    }
}

func twNativeFloatFrames(_ regions: [TW.FloatRegion], width: CGFloat, direction: LayoutDirection) -> [CGRect?] {
    precondition(width.isFinite && width >= 0)
    var installed: [(left: Bool, frame: CGRect)] = []
    return regions.map { region in
        precondition(region.size.width.isFinite && region.size.height.isFinite && region.y.isFinite &&
            region.size.width >= 0 && region.size.height >= 0 && region.y >= 0)
        guard region.side != .none else { return nil }
        let left = region.side == .left || region.side == .start && direction == .leftToRight ||
            region.side == .end && direction == .rightToLeft
        let clearLeft = region.clear == .left || region.clear == .both ||
            region.clear == .start && direction == .leftToRight || region.clear == .end && direction == .rightToLeft
        let clearRight = region.clear == .right || region.clear == .both ||
            region.clear == .start && direction == .rightToLeft || region.clear == .end && direction == .leftToRight
        // A later float cannot rise above an earlier float's top edge.
        var y = max(region.y, installed.last?.frame.minY ?? 0)
        for previous in installed where previous.left ? clearLeft : clearRight {
            y = max(y, previous.frame.maxY)
        }
        while true {
            let overlapping = installed.filter {
                $0.frame.maxY > y && $0.frame.minY < y + region.size.height
            }
            let leading = overlapping.filter(\.left).map(\.frame.maxX).max() ?? 0
            let trailing = overlapping.filter { !$0.left }.map(\.frame.minX).min() ?? width
            if region.size.width <= trailing - leading || overlapping.isEmpty {
                let frame = CGRect(x: left ? leading : trailing - region.size.width, y: y,
                    width: region.size.width, height: region.size.height)
                installed.append((left, frame))
                return frame
            }
            y = overlapping.map(\.frame.maxY).min()!
        }
    }
}

#if os(macOS) || os(iOS) || os(visionOS)
#if os(macOS)
import AppKit
private typealias TWFloatPath = NSBezierPath
#else
import UIKit
private typealias TWFloatPath = UIBezierPath
#endif
import ObjectiveC

@MainActor private var twNativeFloatKey: UInt8 = 0
private final class TWNativeFloatPaths {
    let paths: [TWFloatPath]
    init(_ paths: [TWFloatPath]) { self.paths = paths }
}

public extension NSTextContainer {
    /// Reserve native text-flow regions without replacing the text, editor, or layout manager.
    /// Returned frames place the associated floating content in container coordinates.
    /// Only this helper's paths are removed when regions change or the helper is disabled.
    @MainActor @discardableResult
    func flowAround(_ regions: [TW.FloatRegion], layoutDirection: LayoutDirection = .leftToRight,
                    active: Bool = true) -> [CGRect?] {
        let previous = objc_getAssociatedObject(self, &twNativeFloatKey) as? TWNativeFloatPaths
        let foreign = exclusionPaths.filter { path in !(previous?.paths.contains { $0 === path } ?? false) }
        let frames = active ? twNativeFloatFrames(regions, width: size.width, direction: layoutDirection) : regions.map { _ in nil }
        let paths = frames.compactMap { frame -> TWFloatPath? in
            guard let frame, frame.width > 0 && frame.height > 0 else { return nil }
            return TWFloatPath(rect: frame)
        }
        exclusionPaths = foreign + paths
        // TextKit may retain geometrically equal existing paths. Track the
        // installed objects, so a repeated update can still remove only ours.
        let installed = Array(exclusionPaths.suffix(paths.count))
        objc_setAssociatedObject(self, &twNativeFloatKey, paths.isEmpty ? nil : TWNativeFloatPaths(installed), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return frames
    }
}
#endif
