import Foundation
import SwiftUI

#if os(macOS)
    import AppKit
#elseif canImport(UIKit)
    import UIKit
#endif

extension TW {
    /// Paints supplied background data through standard native Text glyphs.
    /// Only foreground colors are replaced; an explicit box uses text-local coordinates.
    /// Existing background modifiers are not inspected or masked.
    @MainActor public static func bgClipText(
        _ source: AttributedString, _ active: Bool = true,
        background: some ShapeStyle, paintBox: CGRect? = nil
    ) -> some View {
        if active, let paintBox {
            precondition(
                [paintBox.origin.x, paintBox.origin.y, paintBox.width, paintBox.height].allSatisfy(\.isFinite)
                    && paintBox.width >= 0 && paintBox.height >= 0,
                "Text background paint box must be finite and nonnegative in size")
        }
        return TWBackgroundText(source: source, active: active, background: background, paintBox: paintBox)
    }

    @MainActor public static func bgClipText(
        _ source: String, _ active: Bool = true,
        background: some ShapeStyle, paintBox: CGRect? = nil
    ) -> some View {
        bgClipText(AttributedString(source), active, background: background, paintBox: paintBox)
    }
}

private struct TWTextShadowOnlyAttribute: TextAttribute {}

private struct TWBackgroundText<Paint: ShapeStyle>: View {
    let source: AttributedString
    let active: Bool
    let background: Paint
    let paintBox: CGRect?
    @State private var textSize: CGSize = .zero
    @Environment(\.twTextShadowLayers) private var shadows

    var body: some View {
        var host = source
        var white = source
        if active {
            host.swiftUI.foregroundColor = .clear
            white.swiftUI.foregroundColor = .white
            #if os(macOS)
                host.appKit.foregroundColor = .clear
                white.appKit.foregroundColor = .white
            #elseif canImport(UIKit)
                host.uiKit.foregroundColor = .clear
                white.uiKit.foregroundColor = .white
            #endif
        }
        let box = paintBox ?? CGRect(origin: .zero, size: textSize)
        return Text(host).background {
            if active {
                ZStack {
                    if let shadows, let first = shadows.first {
                        Text(white).customAttribute(TWTextShadowOnlyAttribute())
                            .textRenderer(
                                TWTextShadowRenderer(
                                    color: first.color, blur: first.blur, x: first.x, y: first.y,
                                    additional: Array(shadows.dropFirst()))
                            )
                            .twDisableTextSelection()
                    }
                    if !box.isEmpty {
                        Rectangle().fill(background.in(box)).mask {
                            Group {
                                if shadows?.isEmpty == false {
                                    Text(white).textRenderer(TWPlainBackgroundMaskRenderer())
                                } else {
                                    Text(white)
                                }
                            }.twDisableTextSelection()
                        }
                    }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .onGeometryChange(for: CGSize.self, of: { $0.size }, action: { textSize = $0 })
    }
}

extension View {
    @ViewBuilder fileprivate func twDisableTextSelection() -> some View {
        #if os(tvOS)
            self
        #else
            textSelection(.disabled)
        #endif
    }
}

struct TWInheritedTextShadowKey: EnvironmentKey {
    static var defaultValue: [TW.TextShadow]? { nil }
}
extension EnvironmentValues {
    var twTextShadowLayers: [TW.TextShadow]? {
        get { self[TWInheritedTextShadowKey.self] }
        set { self[TWInheritedTextShadowKey.self] = newValue }
    }
}

// Suppresses only the foreground of the auxiliary shadow pass.
func twDrawTextBackgroundForeground(layout: Text.Layout, in context: inout GraphicsContext) {
    let shadowOnly = layout.lazy.flatMap { $0 }.contains { $0[TWTextShadowOnlyAttribute.self] != nil }
    if !shadowOnly { for line in layout { context.draw(line) } }
}

private struct TWPlainBackgroundMaskRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
    }
}
