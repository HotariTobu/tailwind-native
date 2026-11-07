import SwiftUI

/// Admission is deliberately narrower than arbitrary View/body traversal.
/// Only primitive foreground leaves and their native modifier values are copied.
@MainActor protocol TWElementLeafProjectionSource: View {
    associatedtype ElementLeaf: View
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> ElementLeaf
}
extension Color: TWElementLeafProjectionSource {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> some View { twProjectNativeCorners(corners) }
}
extension Image: TWElementLeafProjectionSource {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> some View { twProjectNativeCorners(corners) }
}
#if os(macOS) || os(iOS) || os(visionOS)
extension TextField: TWElementLeafProjectionSource {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> some View { twProjectNativeCorners(corners) }
}
extension SecureField: TWElementLeafProjectionSource {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> some View { twProjectNativeCorners(corners) }
}
extension TextEditor: TWElementLeafProjectionSource {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> some View { twProjectNativeCorners(corners) }
}
#endif
extension ModifiedContent: TWElementLeafProjectionSource where Content: TWElementLeafProjectionSource, Modifier: ViewModifier {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> ModifiedContent<Content.ElementLeaf, Modifier> {
        ModifiedContent<Content.ElementLeaf, Modifier>(content: content.twElementLeaf(corners), modifier: modifier)
    }
}

extension TWOpacityDeclaration: TWElementLeafProjectionSource where Content: TWElementLeafProjectionSource {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> TWOpacityDeclaration<Content.ElementLeaf> {
        twRebindingCornerContent(content.twElementLeaf(corners))
    }
}
extension TWVisibilityDeclaration: TWElementLeafProjectionSource where Content: TWElementLeafProjectionSource {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> TWVisibilityDeclaration<Content.ElementLeaf> {
        twRebindingCornerContent(content.twElementLeaf(corners))
    }
}

private func twElementPhysicalCornerDeclarations(_ corners: [TW.Radius]) -> [TWCornerDeclaration] {
    if let first = corners.first, corners.allSatisfy({ $0 == first }) {
        return [TWCornerDeclaration(target: .all, radius: first)]
    }
    return zip([TWCornerDeclaration.Target.tl, .tr, .br, .bl], corners).map { target, radius in
        TWCornerDeclaration(target: target, radius: radius)
    }
}

@MainActor private func twProjectedElementLeaf<Source: TWElementLeafProjectionSource>(_ source: Source,
    decoration: TWElementDecorationState, intrinsic: TWResolvedTextIntrinsicSource?) -> AnyView {
    twNativeTextIntrinsicContent(source.twElementLeaf(twElementPhysicalCornerDeclarations(decoration.corners)), source: intrinsic)
}

/// Call before Group(subviews:) erases the concrete native source. Both routes
/// preserve the pre-existing immutable Text intrinsic bridge before leaf sizing.
@MainActor func twElementOriginalForeground<Content: View>(_ content: Content,
    decoration: TWElementDecorationState, intrinsic: TWResolvedTextIntrinsicSource?) -> AnyView {
    if let source = content as? any TWElementLeafProjectionSource {
        return twProjectedElementLeaf(source, decoration: decoration, intrinsic: intrinsic)
    }
    if content is any TWTextIntrinsicSource, let source = content as? any TWSizingSource {
        return source.twNativeIntrinsicContent(intrinsic)
    }
    return twNativeTextIntrinsicContent(content, source: intrinsic)
}
