import SwiftUI
import Testing
@testable import swiftui

#if os(iOS) || os(tvOS) || os(visionOS)
import UIKit

@MainActor private final class OverscrollNativeState: ObservableObject {
    @Published var text = "Kept"
    @Published var contain = false
    @Published var none = false
    @Published var auto = false
    @Published var outer = false
    @Published var noneX = false
    @Published var containY = false
    @Published var autoX = false
    @Published var indicatorTone: TW.ScrollbarTone?
    @Published var laterIndicatorTone: TW.ScrollbarTone?
}
private struct OverscrollNativeScene: View {
    @ObservedObject var state: OverscrollNativeState
    var body: some View {
        VStack {
            ScrollView {
                VStack {
                    Text("Outer")
                    ScrollView {
                        VStack {
                            TextField("Input", text: Binding(get: { state.text }, set: { state.text = $0 }))
                            ForEach(0..<20) { Text("Inner \($0)") }
                        }
                    }
                    .overscrollContain(state.contain)
                    .overscrollNone(state.none)
                    .overscrollAuto(state.auto)
                    .overscrollNone(state.noneX, axes: .horizontal)
                    .overscrollContain(state.containY, axes: .vertical)
                    .overscrollAuto(state.autoX, axes: .horizontal)
                    .scrollbarTone(state.indicatorTone)
                    .scrollbarTone(state.laterIndicatorTone)
                    .frame(height: 100)
                    ForEach(0..<20) { Text("Outer \($0)") }
                }
            }.overscrollContain(state.outer).frame(height: 240)
            ScrollView { Text("Sibling") }.frame(height: 50)
        }.frame(width: 300, height: 380)
    }
}
private struct OverscrollNativeFlags: Equatable, CustomStringConvertible {
    var x, y, bounceX, bounceY: Bool
    @MainActor init(_ scroll: UIScrollView) {
        x = scroll.transfersHorizontalScrollingToParent; y = scroll.transfersVerticalScrollingToParent
        bounceX = scroll.bouncesHorizontally; bounceY = scroll.bouncesVertically
    }
    func transfers(_ value: Bool, axes: Axis.Set = [.horizontal, .vertical]) -> Self {
        var copy = self
        if axes.contains(.horizontal) { copy.x = value }
        if axes.contains(.vertical) { copy.y = value }
        return copy
    }
    func bounces(_ value: Bool, axes: Axis.Set = [.horizontal, .vertical]) -> Self {
        var copy = self
        if axes.contains(.horizontal) { copy.bounceX = value }
        if axes.contains(.vertical) { copy.bounceY = value }
        return copy
    }
    var description: String { "transfer=(\(x),\(y)) bounce=(\(bounceX),\(bounceY))" }
}
private struct OverscrollInputSnapshot: Equatable {
    let text: String?
    let selection: NSRange?
    let marked: NSRange?
    let focused: Bool
    let accessible: Bool
    @MainActor init(_ field: UITextField) {
        text = field.text
        @MainActor func range(_ value: UITextRange?) -> NSRange? {
            value.map { NSRange(location: field.offset(from: field.beginningOfDocument, to: $0.start),
                length: field.offset(from: $0.start, to: $0.end)) }
        }
        selection = range(field.selectedTextRange); marked = range(field.markedTextRange)
        focused = field.isFirstResponder; accessible = field.isAccessibilityElement
    }
}
private struct OverscrollNativeCheck {
    let label: String
    let passed: Bool
}
private enum OverscrollNativeFailure: Error { case missingNativeControl, focus, composition }

@MainActor private func overscrollNativeChecks() async throws -> [OverscrollNativeCheck] {
    let state = OverscrollNativeState()
    let host = UIHostingController(rootView: OverscrollNativeScene(state: state))
    let window: UIWindow
    if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
        window = UIWindow(windowScene: scene)
    } else { window = UIWindow(frame: CGRect(x: 0, y: 0, width: 340, height: 440)) }
    window.rootViewController = host
    window.makeKeyAndVisible()
    defer { window.isHidden = true; window.rootViewController = nil }
    @MainActor func settle() async throws {
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(80))
        window.layoutIfNeeded()
    }
    try await settle()
    @MainActor func views<T: UIView>(_ root: UIView, _ type: T.Type) -> [T] {
        ((root as? T).map { [$0] } ?? []) + root.subviews.flatMap { views($0, type) }
    }
    @MainActor func ancestorScroll(_ view: UIView) -> UIScrollView? {
        var ancestor = view.superview
        while let current = ancestor {
            if let scroll = current as? UIScrollView { return scroll }
            ancestor = current.superview
        }
        return nil
    }
    guard let field = views(host.view, UITextField.self).first,
          let inner = ancestorScroll(field), let outer = ancestorScroll(inner),
          let sibling = views(host.view, UIScrollView.self).first(where: { $0 !== inner && $0 !== outer && ancestorScroll($0) == nil })
    else { throw OverscrollNativeFailure.missingNativeControl }
    let initialInner = OverscrollNativeFlags(inner), initialOuter = OverscrollNativeFlags(outer), initialSibling = OverscrollNativeFlags(sibling)
    guard field.becomeFirstResponder() else { throw OverscrollNativeFailure.focus }
    guard let start = field.position(from: field.beginningOfDocument, offset: 1),
          let end = field.position(from: field.beginningOfDocument, offset: 3) else { throw OverscrollNativeFailure.composition }
    field.selectedTextRange = field.textRange(from: start, to: end)
    field.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0))
    field.sendActions(for: .editingChanged)
    try await settle()
    guard field.markedTextRange != nil, field.isFirstResponder else { throw OverscrollNativeFailure.composition }
    let input = OverscrollInputSnapshot(field)
    var checks: [OverscrollNativeCheck] = []
    @MainActor func record(_ label: String, inner expectedInner: OverscrollNativeFlags, outer expectedOuter: OverscrollNativeFlags) {
        checks.append(OverscrollNativeCheck(label: "\(label): inner \(OverscrollNativeFlags(inner))", passed: OverscrollNativeFlags(inner) == expectedInner))
        checks.append(OverscrollNativeCheck(label: "\(label): outer", passed: OverscrollNativeFlags(outer) == expectedOuter))
        checks.append(OverscrollNativeCheck(label: "\(label): sibling", passed: OverscrollNativeFlags(sibling) == initialSibling))
        checks.append(OverscrollNativeCheck(label: "\(label): native input identity", passed: views(host.view, UITextField.self).first === field))
        checks.append(OverscrollNativeCheck(label: "\(label): native selection/composition/focus/accessibility", passed: OverscrollInputSnapshot(field) == input))
    }
    state.contain = true; try await settle()
    record("contain", inner: initialInner.transfers(false), outer: initialOuter)
    state.none = true; try await settle()
    record("last none", inner: initialInner.transfers(false).bounces(false), outer: initialOuter)
    state.none = false; try await settle()
    record("none inactive", inner: initialInner.transfers(false), outer: initialOuter)
    state.auto = true; try await settle()
    record("last auto", inner: initialInner.transfers(true), outer: initialOuter)
    state.auto = false; state.outer = true; try await settle()
    record("independent outer", inner: initialInner.transfers(false), outer: initialOuter.transfers(false))
    state.contain = false; try await settle()
    record("inner inactive", inner: initialInner, outer: initialOuter.transfers(false))
    state.outer = false; try await settle()
    record("native restored", inner: initialInner, outer: initialOuter)
    state.contain = true; try await settle()
    inner.bouncesHorizontally = false; inner.bouncesVertically = false
    state.contain = false; try await settle()
    record("external native bounces preserved", inner: initialInner.bounces(false), outer: initialOuter)
    inner.transfersHorizontalScrollingToParent = false
    let external = OverscrollNativeFlags(inner)
    state.none = true; try await settle()
    record("none over external values", inner: external.transfers(false).bounces(false), outer: initialOuter)
    state.none = false; try await settle()
    record("external native values restored", inner: external, outer: initialOuter)
    inner.transfersHorizontalScrollingToParent = true
    inner.transfersVerticalScrollingToParent = true
    inner.bouncesHorizontally = true
    inner.bouncesVertically = true
    let axisBaseline = OverscrollNativeFlags(inner)
    state.noneX = true; try await settle()
    record("horizontal none", inner: axisBaseline.transfers(false, axes: .horizontal).bounces(false, axes: .horizontal),
        outer: initialOuter)
    state.containY = true; try await settle()
    record("horizontal none and vertical contain", inner: axisBaseline.transfers(false).bounces(false, axes: .horizontal),
        outer: initialOuter)
    state.autoX = true; try await settle()
    record("horizontal auto restores horizontal bounce", inner: axisBaseline.transfers(false, axes: .vertical),
        outer: initialOuter)
    state.autoX = false; state.noneX = false; try await settle()
    record("horizontal declarations removed", inner: axisBaseline.transfers(false, axes: .vertical), outer: initialOuter)
    state.containY = false; try await settle()
    record("axis declarations removed", inner: axisBaseline, outer: initialOuter)
    let initialTone = inner.indicatorStyle
    let outerTone = outer.indicatorStyle
    let siblingTone = sibling.indicatorStyle
    @MainActor func recordTone(_ label: String, expected: UIScrollView.IndicatorStyle) {
        record(label, inner: axisBaseline, outer: initialOuter)
        checks.append(.init(label: "\(label): native indicator tone", passed: inner.indicatorStyle == expected))
        checks.append(.init(label: "\(label): other indicators unaffected",
            passed: outer.indicatorStyle == outerTone && sibling.indicatorStyle == siblingTone))
    }
    state.indicatorTone = .dark; try await settle()
    recordTone("dark indicator", expected: .black)
    state.laterIndicatorTone = .light; try await settle()
    recordTone("later light indicator", expected: .white)
    state.laterIndicatorTone = .automatic; try await settle()
    recordTone("later automatic indicator", expected: .default)
    state.laterIndicatorTone = nil; try await settle()
    recordTone("earlier dark indicator restored", expected: .black)
    state.indicatorTone = nil; try await settle()
    recordTone("caller indicator restored", expected: initialTone)
    state.indicatorTone = .dark; try await settle()
    inner.indicatorStyle = .white
    state.indicatorTone = nil; try await settle()
    recordTone("new caller indicator preserved", expected: .white)
    state.none = true; try await settle()
    window.isHidden = true; window.rootViewController = nil
    try await settle()
    checks.append(OverscrollNativeCheck(label: "detaching restores the native scroll view", passed: OverscrollNativeFlags(inner) == axisBaseline))
    return checks
}

@Suite(.serialized) @MainActor private struct OverscrollUIKitTests {
    @Test func overscrollUsesScopedNativeViewsAndKeepsInputStateAcrossVariants() async throws {
        for check in try await overscrollNativeChecks() {
            #expect(check.passed, Comment(rawValue: check.label))
        }
    }
}
#endif
