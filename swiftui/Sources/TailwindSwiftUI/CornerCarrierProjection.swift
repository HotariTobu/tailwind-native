import SwiftUI

extension TWOpacityDeclaration: TWCornerDeclarationSource {
    var twCornerDeclarations: [TWCornerDeclaration] {
        (content as? any TWCornerDeclarationSource)?.twCornerDeclarations ?? []
    }
    var twHasCornerOwner: Bool { (content as? any TWCornerDeclarationSource)?.twHasCornerOwner == true }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self {
        var copy = self
        if let source = content as? any TWCornerDeclarationSource,
            let original = source.twApplyingCornerDeclarations(declarations) as? Content
        {
            copy.content = original
        }
        return copy
    }
}
extension TWVisibilityDeclaration: TWCornerDeclarationSource {
    var twCornerDeclarations: [TWCornerDeclaration] {
        (content as? any TWCornerDeclarationSource)?.twCornerDeclarations ?? []
    }
    var twHasCornerOwner: Bool { (content as? any TWCornerDeclarationSource)?.twHasCornerOwner == true }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self {
        var copy = self
        if let source = content as? any TWCornerDeclarationSource,
            let original = source.twApplyingCornerDeclarations(declarations) as? Content
        {
            copy.content = original
        }
        return copy
    }
}
extension TWTextColorDeclaration: TWCornerDeclarationSource {
    var twCornerDeclarations: [TWCornerDeclaration] {
        (content as? any TWCornerDeclarationSource)?.twCornerDeclarations ?? []
    }
    var twHasCornerOwner: Bool { (content as? any TWCornerDeclarationSource)?.twHasCornerOwner == true }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self {
        var copy = self
        if let source = content as? any TWCornerDeclarationSource,
            let original = source.twApplyingCornerDeclarations(declarations) as? Content
        {
            copy.content = original
        }
        return copy
    }
}
extension TWOpacityDeclaration: TWNativeCornerProjectionSource where Content: TWNativeCornerProjectionSource {
    func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> TWOpacityDeclaration<
        Content.ProjectedCornerContent
    > {
        twRebindingCornerContent(content.twProjectNativeCorners(declarations))
    }
}
extension TWVisibilityDeclaration: TWNativeCornerProjectionSource where Content: TWNativeCornerProjectionSource {
    func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> TWVisibilityDeclaration<
        Content.ProjectedCornerContent
    > {
        twRebindingCornerContent(content.twProjectNativeCorners(declarations))
    }
}
extension TWTextColorDeclaration: TWNativeCornerProjectionSource where Content: TWNativeCornerProjectionSource {
    func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> TWTextColorDeclaration<
        Content.ProjectedCornerContent
    > {
        twRebindingCornerContent(content.twProjectNativeCorners(declarations))
    }
}
extension TWPadding: TWCornerDeclarationSource {
    var twCornerDeclarations: [TWCornerDeclaration] {
        (content as? any TWCornerDeclarationSource)?.twCornerDeclarations ?? []
    }
    var twHasCornerOwner: Bool { (content as? any TWCornerDeclarationSource)?.twHasCornerOwner == true }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self {
        var copy = self
        if let source = content as? any TWCornerDeclarationSource,
            let original = source.twApplyingCornerDeclarations(declarations) as? Content
        {
            copy.content = original
        }
        return copy
    }
}
extension TWPadding: TWNativeCornerProjectionSource where Content: TWNativeCornerProjectionSource {
    func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> TWPadding<Content.ProjectedCornerContent> {
        var copy = TWPadding<Content.ProjectedCornerContent>(
            content: content.twProjectNativeCorners(declarations), edges: edges, length: length)
        copy.paddingID = paddingID
        copy.later = later
        copy.selectsOwnPadding = selectsOwnPadding
        return copy
    }
}
extension TWCornerProjection: TWPaddingSource where Content: TWPaddingSource {
    var twHasPadding: Bool { content.twHasPadding }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.content = content.twAppendingPadding(values)
        return copy
    }
}
extension TWCornerProjection: TWOpacityDeclarationSource where Content: TWOpacityDeclarationSource {
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingOpacityDeclaration()
        return copy
    }
}
extension TWCornerProjection: TWVisibilityDeclarationSource where Content: TWVisibilityDeclarationSource {
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingVisibilityDeclaration()
        return copy
    }
}
extension TWCornerProjection: TWTextColorDeclarationSource where Content: TWTextColorDeclarationSource {
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingTextColorDeclaration()
        return copy
    }
}

extension TWCornerProjection: TWElementDeclarationSource, TWStaticElementDeclarationSource,
    TWElementConditionalRelaySource
{
    static var twStaticallyHasElementScope: Bool {
        (Content.self as? any TWStaticElementDeclarationSource.Type)?.twStaticallyHasElementScope == true
    }
    var twHasConditionalElementScope: Bool {
        (content as? any TWElementConditionalRelaySource)?.twHasConditionalElementScope == true
    }
    var twHasElementScope: Bool { (content as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.content = twElementAppending(content, records)
        return copy
    }
}
extension TWOpacityDeclaration: TWStaticElementDeclarationSource, TWElementConditionalRelaySource {
    static var twStaticallyHasElementScope: Bool {
        (Content.self as? any TWStaticElementDeclarationSource.Type)?.twStaticallyHasElementScope == true
    }
    var twHasConditionalElementScope: Bool {
        (content as? any TWElementConditionalRelaySource)?.twHasConditionalElementScope == true
    }
}
extension TWVisibilityDeclaration: TWStaticElementDeclarationSource, TWElementConditionalRelaySource {
    static var twStaticallyHasElementScope: Bool {
        (Content.self as? any TWStaticElementDeclarationSource.Type)?.twStaticallyHasElementScope == true
    }
    var twHasConditionalElementScope: Bool {
        (content as? any TWElementConditionalRelaySource)?.twHasConditionalElementScope == true
    }
}
extension TWTextColorDeclaration: TWStaticElementDeclarationSource, TWElementConditionalRelaySource {
    static var twStaticallyHasElementScope: Bool {
        (Content.self as? any TWStaticElementDeclarationSource.Type)?.twStaticallyHasElementScope == true
    }
    var twHasConditionalElementScope: Bool {
        (content as? any TWElementConditionalRelaySource)?.twHasConditionalElementScope == true
    }
}
