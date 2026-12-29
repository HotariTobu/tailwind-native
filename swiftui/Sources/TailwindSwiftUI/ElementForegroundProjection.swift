import SwiftUI

/// Admission is deliberately narrower than arbitrary View/body traversal.
/// Only primitive foreground leaves and their native modifier values are copied.
@MainActor protocol TWElementLeafProjectionSource: View {
    associatedtype ElementLeaf: View
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> ElementLeaf
    func twFramedElementControl(_ corners: [TWCornerDeclaration]) -> AnyView?
}
extension TWElementLeafProjectionSource {
    func twFramedElementControl(_ corners: [TWCornerDeclaration]) -> AnyView? { nil }
}

// Only native control geometry and styling may move inside the clip.
// In particular, overlay and background modifiers do not adopt this marker.
private protocol TWElementControlGeometry {}
extension _FrameLayout: TWElementControlGeometry {}
extension _FlexFrameLayout: TWElementControlGeometry {}
extension _EnvironmentKeyWritingModifier: TWElementControlGeometry {}

// SwiftUI's public styling API returns an opaque View. Read only the exact
// modifier type from an unmounted value, without inspecting its body or name.
private protocol TWElementModifierType {
    static var twElementModifierType: ObjectIdentifier { get }
}
extension ModifiedContent: TWElementModifierType {
    fileprivate static var twElementModifierType: ObjectIdentifier { ObjectIdentifier(Modifier.self) }
}

@MainActor private let twElementTextFieldStyleModifiers: Set<ObjectIdentifier> = {
    func modifier<S: TextFieldStyle>(_ style: S) -> ObjectIdentifier? {
        let sample = Color.clear.textFieldStyle(style)
        return (type(of: sample) as? any TWElementModifierType.Type)?.twElementModifierType
    }
    var modifiers = [modifier(.automatic), modifier(.plain)]
    #if os(macOS) || os(iOS) || os(visionOS)
        modifiers.append(modifier(.roundedBorder))
    #endif
    #if os(macOS)
        modifiers.append(modifier(.squareBorder))
    #endif
    return Set(modifiers.compactMap { $0 })
}()

@MainActor private protocol TWElementUnpaintedNativeControl {
    var twIsUnpaintedNativeControl: Bool { get }
}
extension TWElementUnpaintedNativeControl {
    fileprivate var twIsUnpaintedNativeControl: Bool { true }
}
#if os(macOS) || os(iOS) || os(visionOS)
    extension TextField: TWElementUnpaintedNativeControl {}
    extension SecureField: TWElementUnpaintedNativeControl {}
    extension TextEditor: TWElementUnpaintedNativeControl {}
#endif
extension ModifiedContent: TWElementUnpaintedNativeControl
where Content: TWElementUnpaintedNativeControl, Modifier: ViewModifier {
    fileprivate var twIsUnpaintedNativeControl: Bool {
        guard content.twIsUnpaintedNativeControl else { return false }
        return modifier is any TWElementControlGeometry
            || twElementTextFieldStyleModifiers.contains(ObjectIdentifier(Modifier.self))
    }
}

extension Color: TWElementLeafProjectionSource {
    @MainActor func twElementLeaf(_ corners: [TWCornerDeclaration]) -> some View { twProjectNativeCorners(corners) }
}
extension Image: TWElementLeafProjectionSource {
    @MainActor func twElementLeaf(_ corners: [TWCornerDeclaration]) -> some View { twProjectNativeCorners(corners) }
}
extension TWObjectFitImage: TWElementLeafProjectionSource {
    @MainActor func twElementLeaf(_ corners: [TWCornerDeclaration]) -> Self { twProjectNativeCorners(corners) }
}
#if os(macOS) || os(iOS) || os(visionOS)
    extension TextField: TWElementLeafProjectionSource {
        @MainActor func twElementLeaf(_ corners: [TWCornerDeclaration]) -> some View { twProjectNativeCorners(corners) }
    }
    extension SecureField: TWElementLeafProjectionSource {
        @MainActor func twElementLeaf(_ corners: [TWCornerDeclaration]) -> some View { twProjectNativeCorners(corners) }
    }
    extension TextEditor: TWElementLeafProjectionSource {
        @MainActor func twElementLeaf(_ corners: [TWCornerDeclaration]) -> some View { twProjectNativeCorners(corners) }
    }
#endif
extension ModifiedContent: TWElementLeafProjectionSource
where Content: TWElementLeafProjectionSource, Modifier: ViewModifier {
    @MainActor func twElementLeaf(_ corners: [TWCornerDeclaration]) -> ModifiedContent<Content.ElementLeaf, Modifier> {
        ModifiedContent<Content.ElementLeaf, Modifier>(content: content.twElementLeaf(corners), modifier: modifier)
    }

    @MainActor func twFramedElementControl(_ corners: [TWCornerDeclaration]) -> AnyView? {
        if Modifier.self == _FrameLayout.self || Modifier.self == _FlexFrameLayout.self,
            (content as? any TWElementUnpaintedNativeControl)?.twIsUnpaintedNativeControl == true
        {
            return AnyView(TWCornerReplacedContent(content: self, declarations: corners))
        }
        guard let control = content.twFramedElementControl(corners) else { return nil }
        return AnyView(ModifiedContent<AnyView, Modifier>(content: control, modifier: modifier))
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
extension TWTextColorDeclaration: TWElementLeafProjectionSource where Content: TWElementLeafProjectionSource {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> TWTextColorDeclaration<Content.ElementLeaf> {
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

@MainActor private func twProjectedElementLeaf<Source: TWElementLeafProjectionSource>(
    _ source: Source,
    decoration: TWElementDecorationState, intrinsic: TWResolvedTextIntrinsicSource?
) -> AnyView {
    let corners = twElementPhysicalCornerDeclarations(decoration.corners)
    if let control = source.twFramedElementControl(corners) { return control }
    return twNativeTextIntrinsicContent(source.twElementLeaf(corners), source: intrinsic)
}

/// Call before Group(subviews:) erases the concrete native source. Both routes
/// preserve the pre-existing immutable Text intrinsic bridge before leaf sizing.
@MainActor func twElementOriginalForeground<Content: View>(
    _ content: Content,
    decoration: TWElementDecorationState, intrinsic: TWResolvedTextIntrinsicSource?
) -> AnyView {
    if let source = content as? any TWElementLeafProjectionSource {
        return twProjectedElementLeaf(source, decoration: decoration, intrinsic: intrinsic)
    }
    if content is any TWTextIntrinsicSource, let source = content as? any TWSizingSource {
        return source.twNativeIntrinsicContent(intrinsic)
    }
    return twNativeTextIntrinsicContent(content, source: intrinsic)
}
