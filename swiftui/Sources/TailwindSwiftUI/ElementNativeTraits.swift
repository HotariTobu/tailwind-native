import SwiftUI

// The native key's concrete type is intentionally never named. The public
// modifier value supplies the generic key to the public child trait subscript.
@MainActor private protocol TWElementNativeTraitReader {
    func read(_ child: _VariadicView.Children.Element) -> Any
}
extension _TraitWritingModifier: TWElementNativeTraitReader {
    @MainActor fileprivate func read(_ child: _VariadicView.Children.Element) -> Any { child[Trait.self] }
}
@MainActor private protocol TWElementNativeTraitSearch {
    var twNativeTraitReader: (any TWElementNativeTraitReader)? { get }
}
extension ModifiedContent: TWElementNativeTraitSearch where Content: View, Modifier: ViewModifier {
    @MainActor fileprivate var twNativeTraitReader: (any TWElementNativeTraitReader)? {
        if let reader = modifier as? any TWElementNativeTraitReader { return reader }
        return (content as? any TWElementNativeTraitSearch)?.twNativeTraitReader
    }
}

/// Enumerates original native leaves before a new layout boundary is introduced.
/// A container remains one leaf. No source body or descendant hierarchy is read.
@MainActor func twElementOriginalLeaves<Content: View, Leaf: View>(
    content: Content,
    @ViewBuilder makeLeaf: @escaping @MainActor (_VariadicView.Children.Element, Double, Int) -> Leaf
) -> some View {
    let provider = (Color.clear.zIndex(0) as? any TWElementNativeTraitSearch)?.twNativeTraitReader
    return _VariadicView.Tree(TWElementOriginalLeavesRoot(provider: provider, makeLeaf: makeLeaf)) { content }
}

@MainActor private struct TWElementOriginalLeavesRoot<Leaf: View>: _VariadicView_MultiViewRoot {
    let provider: (any TWElementNativeTraitReader)?
    let makeLeaf: @MainActor (_VariadicView.Children.Element, Double, Int) -> Leaf
    func body(children: _VariadicView.Children) -> some View {
        ForEach(children) { child in
            makeLeaf(child, nativeZ(of: child), children.count)
        }
    }
    private func nativeZ(of child: _VariadicView.Children.Element) -> Double {
        guard let provider, let value = provider.read(child) as? Double else {
            preconditionFailure("The public native z-index trait provider is unavailable")
        }
        return value
    }
}
