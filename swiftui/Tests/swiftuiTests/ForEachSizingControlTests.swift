import SwiftUI
import Testing
import Combine
@testable import swiftui

#if os(macOS)
import AppKit

private struct ForEachControlItem { var key: String; var label: Int }
private enum ForEachControlWidth {
    case fixed(CGFloat), fraction(Double), viewport(Double), themed
    var options: TWSizeOptions {
        switch self {
        case .fixed(let value): TWSizeOptions(width: .points(value))
        case .fraction(let value): TWSizeOptions(widthFraction: value)
        case .viewport(let value): TWSizeOptions(width: .viewport(fraction: value, horizontal: true))
        case .themed: TWSizeOptions(width: .theme(TW.ThemeLength("row", fallback: 100)))
        }
    }
}
@MainActor private final class ForEachControlModel: ObservableObject {
    @Published var items = [ForEachControlItem(key: "first", label: 1)]
    @Published var width: CGFloat = 200
    @Published var sourceWidth = ForEachControlWidth.fixed(100)
    @Published var themeWidth: Double = 100
    @Published var viewport: CGFloat = 200
    @Published var showsConditionalSibling = false
    let counts = ForEachSizingCounts()
    var identities: [String: [UUID]] = [:]
    var sizes: [String: CGSize] = [:]
    var texts: [String: String] = [:]
}
private struct ForEachLocalControl: View {
    let item: ForEachControlItem
    let model: ForEachControlModel
    @State private var text: String
    @State private var identity = UUID()
    init(_ item: ForEachControlItem, _ model: ForEachControlModel) {
        self.item = item; self.model = model
        _text = State(initialValue: "Field \(item.label)")
        model.counts.initialized += 1
    }
    var body: some View {
        let _ = { model.counts.bodies += 1 }()
        TextField("Field \(item.label)", text: $text).textFieldStyle(.plain)
            .onAppear { model.identities[item.key, default: []].append(identity) }
            .onChange(of: text, initial: true) { _, value in model.texts[item.key] = value }
    }
}
private struct ForEachControlScene: View {
    @ObservedObject var model: ForEachControlModel
    let projected: Bool
    var grid = false
    var conditionalSiblings = false
    var body: some View {
        let rows = ForEach(model.items, id: \.key) { item in
            let _ = { model.counts.builder += 1 }()
            TWPreferredSize(content: ForEachLocalControl(item, model), options: model.sourceWidth.options).h(10)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { model.sizes[item.key] = $0 }
        }
        Group {
            if conditionalSiblings {
                if grid {
                    let extra = 1 + (model.showsConditionalSibling ? 1 : 0)
                    let tracks = Array(repeating: TW.GridTrack.points(0), count: extra) + Array(repeating: .fr(1), count: model.items.count)
                    let layout = TWGridLayout(columns: tracks, rows: [.points(40)])
                    if projected {
                        layout {
                            if model.showsConditionalSibling { Color.clear.frame(width: 0, height: 0) }
                            if #available(macOS 26, *) { Color.clear.frame(width: 0, height: 0) }
                            rows
                        }
                    } else {
                        AnyLayout(layout) {
                            if model.showsConditionalSibling { Color.clear.frame(width: 0, height: 0) }
                            if #available(macOS 26, *) { Color.clear.frame(width: 0, height: 0) }
                            rows
                        }
                    }
                } else if projected {
                    TWFlex(items: .start) {
                        if model.showsConditionalSibling { Color.clear.frame(width: 0, height: 0) }
                        if #available(macOS 26, *) { Color.clear.frame(width: 0, height: 0) }
                        rows
                    }
                } else {
                    ForEachSizingBaseline {
                        if model.showsConditionalSibling { Color.clear.frame(width: 0, height: 0) }
                        if #available(macOS 26, *) { Color.clear.frame(width: 0, height: 0) }
                        rows
                    }
                }
            } else if grid {
                let layout = TWGridLayout(columns: Array(repeating: .fr(1), count: max(1, model.items.count)), rows: [.points(40)])
                if projected { layout { rows } }
                else { AnyLayout(layout) { rows } }
            }
            else if projected { TWFlex(items: .start) { rows } }
            else { ForEachSizingBaseline { rows } }
        }.frame(width: model.width, height: 40).frame(width: model.viewport, height: 80)
            .queryViewport().theme(lengths: ["row": model.themeWidth])
    }
}
@MainActor private func forEachControls(_ view: NSView) -> [NSTextField] {
    (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(forEachControls)
}
@MainActor private func forEachControlProof(projected: Bool, grid: Bool = false, conditionalSiblings: Bool = false) async throws -> [[Int]] {
    let model = ForEachControlModel()
    let host = NSHostingView(rootView: ForEachControlScene(model: model, projected: projected, grid: grid, conditionalSiblings: conditionalSiblings))
    let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 500, height: 180), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = host
    defer { window.close() }
    NSApplication.shared.activate(); window.makeKeyAndOrderFront(nil)
    func settle() async throws {
        try await Task.sleep(for: .milliseconds(30))
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
        host.layoutSubtreeIfNeeded()
    }
    try await settle()
    // App activation is asynchronous. Keep the native-positive assertion, while
    // allowing its own key-window request a bounded opportunity to complete.
    for _ in 0..<20 {
        if window.isKeyWindow { break }
        try await Task.sleep(for: .milliseconds(50))
    }
    if !window.isKeyWindow {
        print("ForEach native-positive window: active=\(NSApplication.shared.isActive), policy=\(NSApplication.shared.activationPolicy().rawValue), visible=\(window.isVisible), canBecomeKey=\(window.canBecomeKey)")
    }
    try #require(NSApplication.shared.isRunning && window.isKeyWindow)
    let field = try #require(forEachControls(host).first { $0.placeholderString == "Field 1" })
    let identity = try #require(model.identities["first"]?.first)
    try #require(window.makeFirstResponder(field))
    let editor = try #require(field.currentEditor() as? NSTextView)
    editor.setSelectedRange(NSRange(location: 1, length: 2))
    editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
    let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
    try #require(marked.location != NSNotFound && marked.length > 0)
    func inputRetained() throws {
        try #require(window.firstResponder === editor && field.currentEditor() === editor)
        try #require(editor.markedRange() == marked && editor.selectedRange() == selected && editor.string == text)
        try #require(forEachControls(host).first { $0.placeholderString == "Field 1" } === field)
        try #require(model.identities["first"]?.allSatisfy { $0 == identity } == true)
    }
    try inputRetained()
    var snapshots = [model.counts.value]
    if conditionalSiblings {
        for shown in [true, false, true, false] {
            model.showsConditionalSibling = shown
            try await settle()
            try inputRetained()
            try #require(forEachControls(host).count == 1)
            snapshots.append(model.counts.value)
        }
    }
    var live = ["first": field]
    let phases: [([ForEachControlItem], CGFloat)] = [
        ([ForEachControlItem(key: "first", label: 1), ForEachControlItem(key: "second", label: 2)], 160),
        ([ForEachControlItem(key: "second", label: 2), ForEachControlItem(key: "first", label: 1)], 160),
        ([ForEachControlItem(key: "second", label: 2), ForEachControlItem(key: "first", label: 1), ForEachControlItem(key: "third", label: 3)], 240),
        ([ForEachControlItem(key: "first", label: 1), ForEachControlItem(key: "third", label: 3)], 120),
        ([ForEachControlItem(key: "first", label: 1), ForEachControlItem(key: "replacement", label: 3)], 120),
        ([ForEachControlItem(key: "first", label: 1)], 80)]
    for (items, width) in phases {
        model.items = items; model.width = width
        try await settle(); try inputRetained()
        try #require(forEachControls(host).count == items.count)
        var next: [String: NSTextField] = [:], positions: [CGFloat] = []
        for item in items {
            let current = try #require(forEachControls(host).first { $0.placeholderString == "Field \(item.label)" })
            if let previous = live[item.key] { try #require(current === previous) }
            if projected { try #require(model.sizes[item.key]?.width == (grid ? 100 : min(100, width / CGFloat(items.count)))) }
            next[item.key] = current; positions.append(current.convert(current.bounds, to: host).minX)
        }
        for (before, after) in zip(positions, positions.dropFirst()) { try #require(before < after) }
        live = next; snapshots.append(model.counts.value)
    }
    let modes: [(ForEachControlWidth, CGFloat, Double, CGFloat, CGFloat)] = [
        (.fixed(60), 160, 100, 200, 60), (.themed, 160, 50, 200, 50), (.themed, 160, 70, 200, 70),
        (.fraction(0.5), 200, 70, 200, 100), (.fraction(0.25), 200, 70, 200, 50),
        (.viewport(0.5), 160, 70, 120, 60), (.viewport(0.5), 160, 70, 240, 120),
        (.viewport(0.5), 80, 70, 240, 80), (.viewport(0.5), 180, 70, 240, 120)]
    for (mode, parentWidth, theme, viewport, expected) in modes {
        model.sourceWidth = mode; model.width = parentWidth; model.themeWidth = theme; model.viewport = viewport
        try await settle(); try inputRetained()
        if projected { try #require(model.sizes["first"]?.width == (grid && parentWidth == 80 ? 120 : expected), "grid=\(grid), conditionalSiblings=\(conditionalSiblings), parentWidth=\(parentWidth), sourceWidth=\(mode)") }
        snapshots.append(model.counts.value)
        if conditionalSiblings, case .fraction = mode {
            for shown in [true, false] {
                model.showsConditionalSibling = shown
                try await settle()
                try inputRetained()
                if projected {
                    try #require(model.sizes["first"]?.width == expected,
                        "Fraction-active prefix must leave the original selected row area unchanged; grid=\(grid), shown=\(shown)")
                }
                snapshots.append(model.counts.value)
            }
        }
    }
    editor.insertText("XX", replacementRange: NSRange(location: NSNotFound, length: 0))
    try await settle()
    try #require(editor.string == "FXXld 1" && model.texts["first"] == "FXXld 1")
    model.items = [ForEachControlItem(key: "newFirst", label: 1)]
    try await settle()
    let replacement = try #require(forEachControls(host).first { $0.placeholderString == "Field 1" })
    let replacementIdentity = try #require(model.identities["newFirst"]?.first)
    try #require(replacement !== field && replacementIdentity != identity)
    try #require(model.texts["newFirst"] == "Field 1" && field.currentEditor() == nil)
    snapshots.append(model.counts.value)
    return snapshots
}
extension NativeControlTests {
    @Test func scopedLayoutBuilderConditionalSiblingsPreserveOriginalNativeInputAndProducerIdentity() async throws {
        try await withNativeApplication(testName: "scopedLayoutBuilderConditionalSiblingsPreserveOriginalNativeInputAndProducerIdentity") {
            for grid in [false, true] {
                let baseline = try await forEachControlProof(projected: false, grid: grid, conditionalSiblings: true)
                let projected = try await forEachControlProof(projected: true, grid: grid, conditionalSiblings: true)
                try #require(projected == baseline, "Conditional/availability siblings must retain native producer counts and keyed input state")
            }
        }
    }
    @Test func gridObservedForEachSizingKeepsTheNativeInputLifecycleAndKeyedLocalState() async throws {
        try await withNativeApplication(testName: "gridObservedForEachSizingKeepsTheNativeInputLifecycleAndKeyedLocalState") {
            let baseline = try await forEachControlProof(projected: false, grid: true)
            let projected = try await forEachControlProof(projected: true, grid: true)
            try #require(projected == baseline, "Native Grid builder, initializer and body counts must match at every phase")
        }
    }
    @Test func observedForEachSizingKeepsTheNativeInputLifecycleAndKeyedLocalState() async throws {
        try await withNativeApplication(testName: "observedForEachSizingKeepsTheNativeInputLifecycleAndKeyedLocalState") {
            let baseline = try await forEachControlProof(projected: false)
            let projected = try await forEachControlProof(projected: true)
            try #require(projected == baseline, "Native builder, initializer and body counts must match at every phase")
        }
    }
}
#endif
