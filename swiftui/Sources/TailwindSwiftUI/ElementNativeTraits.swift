import SwiftUI

private struct TWZIndexContainerKey: ContainerValueKey {
    static let defaultValue: Double? = nil
}

extension ContainerValues {
    var twZIndex: Double? {
        get { self[TWZIndexContainerKey.self] }
        set { self[TWZIndexContainerKey.self] = newValue }
    }
}

/// Enumerates original native leaves before a new layout boundary is introduced.
/// A container remains one leaf. No source body or descendant hierarchy is read.
@MainActor func twElementOriginalLeaves<Content: View, Leaf: View>(
    content: Content,
    @ViewBuilder makeLeaf: @escaping @MainActor (Subview, Double, Int) -> Leaf
) -> some View {
    Group(subviews: content) { subviews in
        ForEach(subviews) { subview in
            makeLeaf(subview, subview.containerValues.twZIndex ?? 0, subviews.count)
        }
    }
}

/// Bridges layout traits published via `ContainerValues` across `Group(subviews:)` boundaries
/// where inner `LayoutValueKey`s do not propagate automatically to enclosing `Layout`s.
extension LayoutSubview {
    var twFractionContext: TWPreferredSizeContext? {
        self[TWFractionContextKey.self]
            ?? containerValues.twElementSizingPublication?.context
            ?? containerValues.twNativeSizingContext
    }

    var twPreferredWidthContext: TWPreferredSizeContext? {
        if let context = self[TWPreferredWidthKey.self] { return context }
        if let pub = containerValues.twElementSizingPublication {
            let options = pub.options
            if options.width != nil || options.widthFraction != nil || options.widthMaxContent
                || options.widthMinContent
            {
                return pub.context
            }
        }
        return nil
    }

    var twPreferredHeightContext: TWPreferredSizeContext? {
        if let context = self[TWPreferredHeightKey.self] { return context }
        if let pub = containerValues.twElementSizingPublication {
            let options = pub.options
            if options.height != nil || options.heightFraction != nil || options.heightMaxContent {
                return pub.context
            }
        }
        return nil
    }

    var twTextIntrinsicContext: TWPreferredSizeContext? {
        if let context = self[TWTextIntrinsicContextKey.self] { return context }
        if let pub = containerValues.twElementSizingPublication, pub.intrinsicText {
            return pub.context
        }
        return nil
    }

    var twElementSizingMetadata: TWElementSizingMetadata? {
        self[TWElementSizingMetadataKey.self]
            ?? containerValues.twElementSizingPublication.map { TWElementSizingMetadata($0.options) }
    }

    var twElementParentLayoutTraits: TWElementParentLayoutTraits? {
        self[TWElementParentLayoutTraitsKey.self] ?? containerValues.twElementParentLayoutTraits
    }

    var twFlexAllocation: TWFlexAllocationContext? {
        self[TWFlexAllocationKey.self] ?? containerValues.twFlexAllocation
    }

    var twTableAllocation: TWTableAllocationContext? {
        self[TWTableAllocationKey.self] ?? containerValues.twTableAllocation
    }

    var twSizingContexts: [TWPreferredSizeContext] {
        [twPreferredWidthContext, twPreferredHeightContext, twFractionContext].compactMap { $0 }
    }
}
