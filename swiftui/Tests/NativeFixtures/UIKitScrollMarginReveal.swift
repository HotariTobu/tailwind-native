// Standalone Catalyst fixture importing the actual integration module; no custom scroll components.
#if canImport(UIKit)
import UIKit
import SwiftUI
import Observation
import Darwin
import swiftui

private enum RevealFailure: Error { case failed(String) }
@MainActor private func require(_ condition: Bool, _ message: String) throws {
    if !condition { throw RevealFailure.failed(message) }
}
@MainActor private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
@MainActor private func interval(_ input: UIView & UITextInput, _ range: UITextRange?) -> [Int] {
    guard let range else { return [] }
    return [input.offset(from: input.beginningOfDocument, to: range.start), input.offset(from: input.beginningOfDocument, to: range.end)]
}
@MainActor private func contents(_ input: UIView & UITextInput) -> String {
    guard let range = input.textRange(from: input.beginningOfDocument, to: input.endOfDocument) else { return "" }
    return input.text(in: range) ?? ""
}

@MainActor @Observable private final class RevealState {
    var text = "日本語入力"
    var margin = 3.0
    var rtl = false
    var useSecond = false
    var visible = true
    @ObservationIgnored weak var oracle: UIView?
    let first = TW.BringIntoViewRequester()
    let second = TW.BringIntoViewRequester()
}
private struct Oracle: UIViewRepresentable {
    let state: RevealState
    func makeUIView(context: Context) -> UIView {
        let view = UIView(); view.isUserInteractionEnabled = false; view.isAccessibilityElement = false
        state.oracle = view; return view
    }
    func updateUIView(_ view: UIView, context: Context) { state.oracle = view }
}
private struct InputScene: View {
    let state: RevealState
    let editor: Bool
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 200)
                Group {
                    if editor { TextEditor(text: Binding(get: { state.text }, set: { state.text = $0 })) }
                    else { TextField("", text: Binding(get: { state.text }, set: { state.text = $0 })).textFieldStyle(.plain) }
                }.frame(width: 80, height: 40)
                    .background(Oracle(state: state))
                    .scrollMargin(TW.scrollMargin(bottom: state.margin), requester: state.first)
                Color.clear.frame(height: 200)
            }
        }.frame(width: 100, height: 100)
    }
}
private struct LogicalScene: View {
    let state: RevealState
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                Color.clear.frame(width: 200)
                Color.red.frame(width: 40, height: 40).background(Oracle(state: state))
                    .scrollMargin(TW.scrollMargin(end: 1, start: 3), requester: state.first)
                    .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
                Color.clear.frame(width: 200)
            }
        }.frame(width: 100, height: 100).environment(\.layoutDirection, .leftToRight)
    }
}
private struct NestedScene: View {
    let state: RevealState
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 200)
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 200)
                        if state.visible {
                            Color.red.frame(width: 40, height: 40).background(Oracle(state: state))
                                .scrollMargin(TW.scrollMargin(bottom: 3), requester: state.useSecond ? state.second : state.first)
                        } else { Color.clear.frame(width: 40, height: 40) }
                        Color.clear.frame(height: 200)
                    }
                }.frame(width: 100, height: 80)
                Color.clear.frame(height: 200)
            }
        }.frame(width: 100, height: 100)
    }
}
private struct ScaledScene: View {
    let state: RevealState
    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 100)
            Color.red.frame(width: 20, height: 20).background(Oracle(state: state))
                .scrollMargin(TW.scrollMargin(end: 1, bottom: 3), requester: state.first)
            Color.clear.frame(height: 100)
        }.frame(width: 50, height: 220)
    }
}

@main @MainActor final class ScrollMarginDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        setbuf(stdout, nil)
        DispatchQueue.global().asyncAfter(deadline: .now() + 25) { print("FAIL watchdog"); exit(2) }
        Task { @MainActor in
            do {
                try await input(editor: false)
                try await input(editor: true)
                try await logical()
                try await nested()
                try await scaled()
                print("PASS UIKit scroll margin 5 native cases"); exit(0)
            } catch { print("FAIL \(error)"); exit(1) }
        }
        return true
    }
    private func host<C: View>(_ root: C) -> UIHostingController<C> {
        let controller = UIHostingController(rootView: root)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 320))
        window.rootViewController = controller; self.window = window; window.makeKeyAndVisible()
        controller.loadViewIfNeeded(); controller.view.frame = window.bounds
        return controller
    }
    private func settle(_ view: UIView) async {
        view.setNeedsLayout(); view.layoutIfNeeded()
        try? await Task.sleep(for: .milliseconds(30))
        view.setNeedsLayout(); view.layoutIfNeeded()
    }
    private func input(editor: Bool) async throws {
        let state = RevealState()
        let host = host(InputScene(state: state, editor: editor))
        await settle(host.view)
        let scroll = try unwrap(descendants(host.view).compactMap { $0 as? UIScrollView }.first {
            !($0 is UITextView) && abs($0.contentSize.height - 440) < 1
        }, "native outer scroll")
        let input: UIView & UITextInput
        if editor { input = try unwrap(descendants(host.view).compactMap { $0 as? UITextView }.first, "native text view") }
        else { input = try unwrap(descendants(host.view).compactMap { $0 as? UITextField }.first, "native text field") }
        try require(input.becomeFirstResponder(), "native input focus")
        let start = try unwrap(input.position(from: input.beginningOfDocument, offset: 1), "selection start")
        let end = try unwrap(input.position(from: input.beginningOfDocument, offset: 3), "selection end")
        input.selectedTextRange = input.textRange(from: start, to: end)
        input.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0))
        try require(input.markedTextRange != nil, "actual CJK marked input")
        let text = contents(input), selected = interval(input, input.selectedTextRange), marked = interval(input, input.markedTextRange)
        let oracle = try unwrap(state.oracle, "native target oracle")
        for value in [3.0, -2.0, 0.0] {
            state.margin = value; await settle(host.view)
            scroll.setContentOffset(.zero, animated: false)
            state.first.bringIntoView()
            let target = oracle.convert(oracle.bounds, to: scroll)
            print("INPUT editor=\(editor) margin=\(value) target=\(target) offset=\(scroll.contentOffset) viewport=\(scroll.bounds.size)")
            try require(target.height == 40, "unchanged native target border box")
            try require(scroll.bounds.maxY == target.maxY + value * 4, "signed native reveal area")
            try require(input.isFirstResponder && descendants(host.view).contains { $0 === input }, "same focused native input")
            try require(descendants(host.view).contains { $0 === scroll }, "same native scroll")
            try require(contents(input) == text && interval(input, input.selectedTextRange) == selected, "native CJK text/selection")
            try require(interval(input, input.markedTextRange) == marked && input.markedTextRange != nil, "native CJK marked range")
        }
        input.unmarkText()
        let range = interval(input, input.selectedTextRange)
        let committed = (contents(input) as NSString).replacingCharacters(in: NSRange(location: range[0], length: range[1] - range[0]), with: "!")
        input.insertText("!"); await settle(host.view)
        try require(state.text == committed, "original SwiftUI input binding commits")
        input.resignFirstResponder()
        print("PASS native \(editor ? "UITextView" : "UITextField") identity/CJK/signed")
    }
    private func logical() async throws {
        let state = RevealState()
        let host = host(LogicalScene(state: state))
        await settle(host.view)
        let scroll = try unwrap(descendants(host.view).compactMap { $0 as? UIScrollView }.first { abs($0.contentSize.width - 440) < 1 }, "horizontal scroll")
        let oracle = try unwrap(state.oracle, "logical oracle")
        for rtl in [false, true] {
            state.rtl = rtl; await settle(host.view); scroll.setContentOffset(.zero, animated: false)
            state.first.bringIntoView()
            let target = oracle.convert(oracle.bounds, to: scroll)
            try require(target.width == 40, "logical target unchanged")
            try require(scroll.bounds.maxX == target.maxX + (rtl ? 12 : 4), "target-local logical reveal")
            try require(descendants(host.view).contains { $0 === scroll }, "same horizontal scroll")
        }
        print("PASS target-local RTL")
    }
    private func nested() async throws {
        let state = RevealState()
        let host = host(NestedScene(state: state))
        await settle(host.view)
        let views = descendants(host.view).compactMap { $0 as? UIScrollView }.filter { $0.contentSize.height > 400 }
        try require(views.count == 2, "two native nested scrollers")
        let outer = views[0], inner = views[1], oracle = try unwrap(state.oracle, "nested oracle")
        state.first.bringIntoView()
        try require(inner.bounds.maxY == 252 && outer.bounds.maxY == 280, "per-ancestor current conversion")
        try require(outer.bounds.maxY == oracle.convert(oracle.bounds, to: outer).maxY + 12, "independent nested oracle")
        state.useSecond = true; await settle(host.view)
        for view in views { view.setContentOffset(.zero, animated: false) }
        state.first.bringIntoView()
        try require(views.allSatisfy { $0.contentOffset.y == 0 }, "retired requester noop")
        state.second.bringIntoView()
        try require(inner.bounds.maxY == 252 && outer.bounds.maxY == 280, "rebound requester")
        try require(state.oracle === oracle && views.allSatisfy { view in descendants(host.view).contains { $0 === view } }, "same nested native targets")
        state.visible = false; await settle(host.view)
        for view in views { view.setContentOffset(.zero, animated: false) }
        state.second.bringIntoView()
        try require(views.allSatisfy { $0.contentOffset.y == 0 }, "removed target noop")
        print("PASS nested/rebind/removal")
    }
    private func scaled() async throws {
        let state = RevealState(), controller = UIViewController()
        let host = UIHostingController(rootView: ScaledScene(state: state))
        controller.addChild(host); host.loadViewIfNeeded()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        scroll.contentSize = CGSize(width: 800, height: 800)
        let wrapper = UIView(frame: CGRect(x: 200, y: 200, width: 50, height: 220))
        wrapper.transform = CGAffineTransform(scaleX: 2, y: 2)
        host.view.frame = wrapper.bounds; wrapper.addSubview(host.view); scroll.addSubview(wrapper)
        controller.view.addSubview(scroll); host.didMove(toParent: controller)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 320))
        window.rootViewController = controller; self.window = window; window.makeKeyAndVisible()
        await settle(controller.view); await settle(host.view)
        let oracle = try unwrap(state.oracle, "scaled oracle")
        let target = oracle.convert(oracle.bounds, to: scroll)
        try require(target.width == 40 && target.height == 40, "native actual 2x transformed target")
        state.first.bringIntoView()
        try require(scroll.bounds.maxX == target.maxX + 4, "physical horizontal margin after scale")
        try require(scroll.bounds.maxY == target.maxY + 12, "physical vertical margin after scale")
        print("PASS native scaled conversion")
    }
    private func unwrap<T>(_ value: T?, _ message: String) throws -> T {
        guard let value else { throw RevealFailure.failed(message) }; return value
    }
}
#endif
