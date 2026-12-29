#if os(iOS) || os(visionOS)
    import Combine
    import SwiftUI
    import UIKit

    struct TWUIKitPreflightTextEditorStyle: TextEditorStyle {
        func makeBody(configuration: Configuration) -> some View {
            TWNativeTextEditorContextScope {
                PlainTextEditorStyle().makeBody(configuration: configuration)
                    .background(TWUIKitPreflightEditorInsets())
            }
        }
    }

    @MainActor final class TWUIKitPreflightTextInsetsLease {
        private weak var editor: UITextView?
        private var originalInset: UIEdgeInsets = .zero
        private var originalPadding: CGFloat = 0

        func apply(to target: UITextView?) {
            guard editor !== target else { return }
            release()
            guard let target else { return }
            editor = target
            originalInset = target.textContainerInset
            originalPadding = target.textContainer.lineFragmentPadding
            target.textContainerInset = .zero
            target.textContainer.lineFragmentPadding = 0
        }

        func release() {
            guard let editor else { return }
            if editor.textContainerInset == .zero { editor.textContainerInset = originalInset }
            if editor.textContainer.lineFragmentPadding == 0 {
                editor.textContainer.lineFragmentPadding = originalPadding
            }
            self.editor = nil
        }
    }

    private struct TWUIKitPreflightEditorInsets: UIViewRepresentable {
        @Environment(\.twNativeTextEditorContext) private var editorContext
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            return view
        }
        func makeCoordinator() -> Coordinator { Coordinator() }
        func updateUIView(_ view: UIView, context: Context) { context.coordinator.configure(editorContext) }
        static func dismantleUIView(_ view: UIView, coordinator: Coordinator) { coordinator.stop() }

        @MainActor final class Coordinator {
            weak var context: TWNativeTextEditorContext?
            var observation: AnyCancellable?
            let lease = TWUIKitPreflightTextInsetsLease()
            func configure(_ context: TWNativeTextEditorContext?) {
                if self.context !== context {
                    observation?.cancel()
                    lease.release()
                    self.context = context
                    observation = context?.$revision.sink { [weak self] _ in self?.refresh() }
                }
                refresh()
            }
            func refresh() { lease.apply(to: context?.editor) }
            func stop() {
                observation?.cancel()
                observation = nil
                lease.release()
                context = nil
            }
        }
    }
#endif
