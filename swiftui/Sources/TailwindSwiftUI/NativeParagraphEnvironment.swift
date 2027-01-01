#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    import SwiftUI
    import Combine
    #if os(macOS)
        import AppKit
        typealias TWNativeParagraphFont = NSFont
        typealias TWNativeParagraphColor = NSColor
        private typealias TWParagraphResolverView = NSView
    #else
        import UIKit
        typealias TWNativeParagraphFont = UIFont
        typealias TWNativeParagraphColor = UIColor
        private typealias TWParagraphResolverView = UIView
    #endif

    #if !os(tvOS)
        @MainActor private final class TWEditorParagraphResolverState: ObservableObject {
            @Published var value = AttributedString("x")
            @Published var font = Font.system(size: 24)
            @Published var height: AttributedString.LineHeight?
        }
        private struct TWEditorParagraphResolverScene: View {
            @ObservedObject var state: TWEditorParagraphResolverState
            var body: some View {
                TextEditor(text: $state.value).font(state.font).lineHeight(state.height).frame(width: 220, height: 100)
            }
        }
    #endif
    // Ask the native rich editor to resolve SwiftUI’s public LineHeight. Legacy min/max
    // paragraph heights have different baseline placement. Only this fixed sample is hosted.
    @MainActor final class TWEditorParagraphResolver {
        #if os(tvOS)
            func resolve(
                _ paragraph: NSParagraphStyle, font: TWNativeParagraphFont, height: AttributedString.LineHeight?
            )
                -> NSParagraphStyle?
            {
                nil
            }
        #else
            private let state = TWEditorParagraphResolverState()
            #if os(macOS)
                private let host: NSHostingView<TWEditorParagraphResolverScene>
            #else
                private let controller: UIHostingController<TWEditorParagraphResolverScene>
                private var referenceWindow: UIWindow?
            #endif
            init() {
                #if os(macOS)
                    host = NSHostingView(rootView: TWEditorParagraphResolverScene(state: state))
                    host.frame = CGRect(x: 0, y: 0, width: 220, height: 100)
                #else
                    controller = UIHostingController(rootView: TWEditorParagraphResolverScene(state: state))
                    controller.loadViewIfNeeded()
                    controller.view.frame = CGRect(x: 0, y: 0, width: 220, height: 100)
                #endif
            }
            #if !os(macOS)
                private func detachReferenceWindow() {
                    referenceWindow?.isHidden = true
                    controller.viewIfLoaded?.removeFromSuperview()
                    referenceWindow?.rootViewController = nil
                    referenceWindow?.windowScene = nil
                    referenceWindow = nil
                }
                isolated deinit { detachReferenceWindow() }

                private func attachReferenceWindow() -> Bool {
                    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                    if let current = referenceWindow?.windowScene, scenes.contains(where: { $0 === current }) {
                        return true
                    }
                    detachReferenceWindow()
                    guard
                        let scene = scenes.first(where: { $0.activationState == .foregroundActive })
                            ?? scenes.first(where: { $0.activationState == .foregroundInactive })
                    else { return false }
                    let window = UIWindow(windowScene: scene)
                    window.frame = CGRect(x: 0, y: 0, width: 220, height: 100)
                    window.isHidden = true
                    window.isUserInteractionEnabled = false
                    window.accessibilityElementsHidden = true
                    window.rootViewController = controller
                    controller.view.isUserInteractionEnabled = false
                    controller.view.accessibilityElementsHidden = true
                    // Window attachment materializes UIKit's rich editor even while hidden.
                    window.addSubview(controller.view)
                    controller.view.frame = window.bounds
                    referenceWindow = window
                    return true
                }
            #endif

            func resolve(
                _ paragraph: NSParagraphStyle, font: TWNativeParagraphFont, height: AttributedString.LineHeight?
            )
                -> NSParagraphStyle?
            {
                let input = NSAttributedString(string: "x", attributes: [.paragraphStyle: paragraph, .font: font])
                #if os(macOS)
                    guard var value = try? AttributedString(input, including: \.appKit) else { return nil }
                #else
                    guard var value = try? AttributedString(input, including: \.uiKit) else { return nil }
                #endif
                value.font = Font(font)
                value.lineHeight = height
                state.value = value
                state.font = Font(font)
                state.height = height
                #if os(macOS)
                    host.needsLayout = true
                    host.layoutSubtreeIfNeeded()
                    let editors = twParagraphResolverDescendants(host).compactMap { $0 as? NSTextView }
                    guard editors.count == 1, let editor = editors.first, editor.window == nil, editor.isRichText,
                        let resolved = editor.textStorage?.attribute(.paragraphStyle, at: 0, effectiveRange: nil)
                            as? NSParagraphStyle
                    else { return nil }
                #else
                    guard attachReferenceWindow() else { return nil }
                    controller.view.setNeedsLayout()
                    controller.view.layoutIfNeeded()
                    let editors = twParagraphResolverDescendants(controller.view).compactMap { $0 as? UITextView }
                    guard editors.count == 1, let editor = editors.first, editor.window === referenceWindow,
                        referenceWindow?.isHidden == true, referenceWindow?.isKeyWindow == false,
                        editor.textLayoutManager != nil, let attributed = editor.attributedText, attributed.length > 0,
                        let resolved = attributed.attribute(.paragraphStyle, at: 0, effectiveRange: nil)
                            as? NSParagraphStyle
                    else { return nil }
                #endif
                return resolved.copy() as? NSParagraphStyle
            }
        #endif
    }

    #if !os(tvOS)
        @MainActor private func twParagraphResolverDescendants(_ view: TWParagraphResolverView)
            -> [TWParagraphResolverView]
        {
            [view] + view.subviews.flatMap(twParagraphResolverDescendants)
        }
    #endif

    /// Resolve only fixed sample metrics; never mount or duplicate the caller's content.
    @MainActor final class TWNativeParagraphDefaults: ObservableObject {
        private lazy var resolver = TWEditorParagraphResolver()
        private var cachedFont: TWNativeParagraphFont?
        private var cachedHeight: AttributedString.LineHeight?
        private var cachedRule: NSParagraphStyle?

        func resolve(
            font: TWNativeParagraphFont, height: AttributedString.LineHeight?,
            alignment: TextAlignment, direction: LayoutDirection,
            fallbackHeight: TWLineHeightSpec? = nil
        ) -> NSParagraphStyle? {
            let baseline: NSParagraphStyle
            var applyFallback = false
            if let height {
                if cachedFont != font || cachedHeight != height || cachedRule == nil {
                    cachedRule = resolver.resolve(.default, font: font, height: height)
                    cachedFont = font
                    cachedHeight = height
                }
                if let rule = cachedRule {
                    baseline = rule
                } else if fallbackHeight != nil {
                    baseline = .default
                    applyFallback = true
                } else {
                    return nil
                }
            } else {
                baseline = .default
            }
            let paragraph = baseline.mutableCopy() as! NSMutableParagraphStyle
            if applyFallback, let fallbackHeight {
                switch fallbackHeight {
                case .exact(let points):
                    paragraph.minimumLineHeight = points
                    paragraph.maximumLineHeight = points
                case .multiple(let factor):
                    paragraph.lineHeightMultiple = factor
                }
            }
            switch alignment {
            case .center: paragraph.alignment = .center
            case .leading: paragraph.alignment = direction == .rightToLeft ? .right : .left
            case .trailing: paragraph.alignment = direction == .rightToLeft ? .left : .right
            }
            return paragraph.copy() as? NSParagraphStyle
        }
    }

    /// Fill absent native attributes only. A supplied paragraph style owns all its native properties.
    @MainActor func twNativeParagraphSource(
        _ source: NSAttributedString, font: TWNativeParagraphFont,
        foreground: TWNativeParagraphColor, paragraph: NSParagraphStyle? = nil,
        modernLineHeight: Bool = false
    ) -> NSAttributedString {
        let result = NSMutableAttributedString(attributedString: source)
        let full = NSRange(location: 0, length: source.length)
        source.enumerateAttribute(.font, in: full) { value, range, _ in
            if value == nil { result.addAttribute(.font, value: font, range: range) }
        }
        source.enumerateAttribute(.foregroundColor, in: full) { value, range, _ in
            if value == nil { result.addAttribute(.foregroundColor, value: foreground, range: range) }
        }
        if let paragraph {
            source.enumerateAttribute(.paragraphStyle, in: full) { value, range, _ in
                if value == nil {
                    result.addAttribute(.paragraphStyle, value: paragraph, range: range)
                    if modernLineHeight { result.addAttribute(.twNativeModernLineHeight, value: true, range: range) }
                }
            }
        }
        return NSAttributedString(attributedString: result)
    }
#endif
