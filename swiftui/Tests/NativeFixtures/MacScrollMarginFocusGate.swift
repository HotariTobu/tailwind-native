// Run --native first, then --baseline-b-offset=<reported native B offset>.
// --mount-held checks initial-true association, reattachment and pending focus handoff.
// --native-autoreveal adds an original caller ScrollViewReader focus-to-view action in both modes.
// FocusedValues inheritance is observed, never used as authority for a reveal request.
#if os(macOS)
import AppKit
import SwiftUI
import Observation
import Synchronization
import Darwin
import swiftui

private struct MarginGateFocusKey: FocusedValueKey { typealias Value = UUID }
private extension FocusedValues {
    var marginGateTarget: UUID? {
        get { self[MarginGateFocusKey.self] }
        set { self[MarginGateFocusKey.self] = newValue }
    }
}
private final class MarginGateTargetTrace: Sendable {
    private let entries = Mutex<[String]>([])
    func append(_ entry: String) { entries.withLock { $0.append(entry) } }
    func snapshot() -> [String] { entries.withLock { $0 } }
}
private struct MarginGateTargetBehavior: ScrollTargetBehavior {
    let trace: MarginGateTargetTrace
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        trace.append("target=\(target.rect) original=\(context.originalTarget.rect) velocity=\(context.velocity)")
    }
}
private struct MarginGateTargetProbe: ViewModifier {
    let enabled: Bool
    let trace: MarginGateTargetTrace
    func body(content: Content) -> some View {
        if enabled { content.scrollTargetBehavior(MarginGateTargetBehavior(trace: trace)) }
        else { content }
    }
}
private struct FocusCommand: Equatable { let generation = UUID(); let target: Int? }
@MainActor @Observable private final class MarginGateState {
    var command = FocusCommand(target: nil)
    var first = "日本語入力"
    var second = "second field"
    var parentID = UUID()
    var directID = UUID()
    var showFirst = true
    var showFocusMarker = false
    var cancelOnAppear = false
    @ObservationIgnored var pendingMarkerAppeared = false
    @ObservationIgnored var originalBinding: FocusState<Int?>.Binding?
    @ObservationIgnored var focused: Int?
    @ObservationIgnored var published: UUID?
    @ObservationIgnored var phase = ScrollPhase.idle
    @ObservationIgnored var nativeAnimationsSettled = 0
    @ObservationIgnored var childPhases: [ScrollPhase] = []
    @ObservationIgnored var firstOffsets: [CGFloat] = []
    let scope = TW.ScrollMarginFocusScope()
    let targetTrace = MarginGateTargetTrace()
    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored weak var firstOracle: NSView?
    @ObservationIgnored weak var secondOracle: NSView?
    @ObservationIgnored var stage = "mount"
    @ObservationIgnored var events: [String] = []
    func record(_ event: String) {
        let offset = firstOracle?.enclosingScrollView?.contentView.bounds.origin ?? .zero
        let entry = "stage=\(stage) event=\(event) offset=\(offset) focus=\(String(describing: focused)) phase=\(phase)"
        events.append(entry); print(entry)
    }
}
private final class MarginGateOracleView: NSView {
    var capture: (@MainActor (NSView) -> Void)?
    override var isFlipped: Bool { true }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); capture?(self) }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
}
private struct MarginGateOracle: NSViewRepresentable {
    let capture: @MainActor (NSView) -> Void
    func makeNSView(context: Context) -> NSView {
        let view = MarginGateOracleView(); view.capture = capture; capture(view); return view
    }
    func updateNSView(_ view: NSView, context: Context) { capture(view) }
}
private struct MarginGateScene: View {
    let source: MarginGateState
    let nativeOnly: Bool
    let heldMount: Bool
    let nativeAutoreveal: Bool
    @FocusState private var focus: Int?
    @FocusedValue(\.marginGateTarget) private var publication: UUID?
    @ViewBuilder private var first: some View {
        let field = TextField("A", text: Binding(get: { source.first }, set: { source.first = $0 }))
            .textFieldStyle(.plain).frame(width: 80, height: 40).focused($focus, equals: 0)
        if nativeOnly { field }
        else if heldMount {
            field.overlay {
                if source.showFocusMarker {
                    Color.clear.scrollMargin(TW.scrollMargin(bottom: 3), focused: $focus, equals: 0, in: source.scope)
                        .allowsHitTesting(false).accessibilityHidden(true)
                        .onAppear {
                            if source.cancelOnAppear {
                                source.pendingMarkerAppeared = true
                                // This is the original caller-owned binding, not a second focus modifier.
                                source.originalBinding?.wrappedValue = 1
                                source.showFocusMarker = false
                                source.record("new mounted target hands original focus to B and disappears")
                            }
                        }
                }
            }
        } else { field.scrollMargin(TW.scrollMargin(bottom: 3), focused: $focus, equals: 0, in: source.scope) }
    }
    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 200)
                if source.showFirst {
                    first.background(MarginGateOracle { source.firstOracle = $0 })
                        .focusedValue(\.marginGateTarget, source.directID).id(0)
                        .onScrollPhaseChange { _, phase in source.childPhases.append(phase) }
                } else { Color.clear.frame(width: 80, height: 40) }
                Color.clear.frame(height: 200)
                TextField("B", text: Binding(get: { source.second }, set: { source.second = $0 }))
                    .textFieldStyle(.plain).frame(width: 80, height: 40).focused($focus, equals: 1)
                    .background(MarginGateOracle { source.secondOracle = $0 }).id(1)
                Color.clear.frame(height: 200)
            }.focusedValue(\.marginGateTarget, source.parentID)
        }.scrollMarginFocusScope(source.scope)
            .modifier(MarginGateTargetProbe(enabled: CommandLine.arguments.contains("--target-hook"), trace: source.targetTrace))
            .frame(width: 100, height: 100)
            .background(MarginGateOracle { source.window = $0.window })
            .onAppear { source.originalBinding = $focus }
            .onDisappear { source.originalBinding = nil }
            .onChange(of: source.command) { _, command in focus = command.target }
            .onChange(of: focus) { _, value in
                source.focused = value; source.record("originalFocusState")
                if nativeAutoreveal, let value {
                    withAnimation(.linear(duration: 0.1), completionCriteria: .removed) {
                        proxy.scrollTo(value, anchor: .bottom)
                    } completion: {
                        source.record("original caller ScrollViewReader animation completed")
                    }
                }
            }
            .onChange(of: publication, initial: true) { _, value in
                source.published = value; source.record("focusedValue=\(String(describing: value))")
            }
            .onScrollPhaseChange { old, value in
                source.phase = value
                if old == .animating && value == .idle { source.nativeAnimationsSettled += 1 }
                source.record("nativePhase")
            }
            .onScrollGeometryChange(for: CGPoint.self, of: { $0.contentOffset }) { _, point in
                if source.stage == "focus A" { source.firstOffsets.append(point.y) }
                source.record("nativeGeometry")
            }
            .task { await runMarginGate(source, nativeOnly: nativeOnly, heldMount: heldMount, nativeAutoreveal: nativeAutoreveal) }
        }
    }
}
private func baselineBOffset() -> Double? {
    let prefix = "--baseline-b-offset="
    guard let argument = CommandLine.arguments.first(where: { $0.hasPrefix(prefix) }),
          let offset = Double(argument.dropFirst(prefix.count)), offset.isFinite else { return nil }
    return offset
}
private enum MarginGateFailure: Error { case failed(String) }
@MainActor private func require(_ condition: Bool, _ message: String) throws {
    if !condition { throw MarginGateFailure.failed(message) }
}
@MainActor private func unwrap<T>(_ value: T?, _ message: String) throws -> T {
    guard let value else { throw MarginGateFailure.failed(message) }; return value
}
@MainActor private func ready(_ source: MarginGateState, _ condition: () -> Bool) async throws {
    var stable = 0
    var previous: CGPoint?
    for _ in 0..<100 {
        source.window?.contentView?.layoutSubtreeIfNeeded()
        let point = source.firstOracle?.enclosingScrollView?.contentView.bounds.origin
        if condition() && source.phase == .idle && previous == point { stable += 1 } else { stable = 0 }
        if stable == 3 { return }
        previous = point
        try await Task.sleep(for: .milliseconds(16))
    }
    throw MarginGateFailure.failed("bounded native readiness: \(source.stage)")
}
@MainActor private func nativeField(_ source: MarginGateState, placeholder: String) throws -> (NSTextField, NSTextView) {
    let window = try unwrap(source.window, "owned native window")
    let editor = try unwrap(window.firstResponder as? NSTextView, "actual native field editor")
    let field = try unwrap(editor.delegate as? NSTextField, "public field-editor delegate control")
    try require(field.placeholderString == placeholder && field.currentEditor() === editor, "original native \(placeholder) focus identity")
    return (field, editor)
}
@MainActor private func runMarginGate(_ source: MarginGateState, nativeOnly: Bool, heldMount: Bool, nativeAutoreveal: Bool) async {
    do {
        NSApp.activate(ignoringOtherApps: true)
        try await ready(source) { source.window?.isKeyWindow == true && source.firstOracle?.enclosingScrollView != nil }
        let scroll = try unwrap(source.firstOracle?.enclosingScrollView, "original native scroll")
        let document = try unwrap(scroll.documentView, "original native document")
        let firstOracle = try unwrap(source.firstOracle, "direct target oracle")
        source.stage = "focus A"
        source.command = FocusCommand(target: nil)
        try await ready(source) { source.focused == nil }
        scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView)
        let settledBeforeA = source.nativeAnimationsSettled
        source.command = FocusCommand(target: 0)
        try await ready(source) {
            source.focused == 0 && source.published == source.directID
                && (!nativeAutoreveal || source.nativeAnimationsSettled > settledBeforeA)
        }
        let (first, editor) = try nativeField(source, placeholder: "A")
        let target = firstOracle.convert(firstOracle.bounds, to: document)
        source.record("A native baseline/candidate settled")
        if nativeAutoreveal {
            try require(scroll.contentView.bounds.maxY == target.maxY,
                "original native ScrollViewReader must positively reveal A at its own bottom anchor")
            try require(!source.firstOffsets.isEmpty && source.firstOffsets.allSatisfy {
                $0 + scroll.contentView.bounds.height <= target.maxY
            }, "focus margin must not write past the original caller destination while it animates")
        }
        if heldMount && !nativeOnly {
            source.stage = "initial true association mounts while original A holds focus"
            source.showFocusMarker = true
            try await ready(source) {
                source.focused == 0 && source.published == source.directID
                    && scroll.contentView.bounds.maxY == target.maxY + 12
            }
            try require(first.currentEditor() === editor && source.window?.firstResponder === editor,
                "new focus-associated target must retain original A native editor")
        }
        if !nativeOnly && !nativeAutoreveal {
            try require(scroll.contentView.bounds.maxY == target.maxY + 12, "associated direct margin settled exactly")
        }
        let firstOffset = scroll.contentView.bounds.minY
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: editor.selectedRange())
        try require(editor.hasMarkedText(), "original native CJK marked text")
        let text = editor.string, selected = editor.selectedRange(), marked = editor.markedRange()
        source.stage = "publisher rebind while A remains focused"
        source.directID = UUID(); source.parentID = UUID()
        try await ready(source) { source.focused == 0 && source.published == source.directID }
        try require(first.currentEditor() === editor && source.window?.firstResponder === editor, "same native field editor after UUID changes")
        try require(editor.string == text && editor.selectedRange() == selected && editor.markedRange() == marked && editor.hasMarkedText(), "CJK/selection preserved")
        try require(scroll.contentView.bounds.minY == firstOffset, "metadata rebind must not produce another reveal")
        editor.unmarkText()
        source.stage = "focus B without a direct margin"
        let settledBeforeB = source.nativeAnimationsSettled
        if heldMount && !nativeOnly {
            source.showFocusMarker = false
            try await ready(source) { source.focused == 0 && source.published == source.directID }
            scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView)
            source.cancelOnAppear = true
            source.showFocusMarker = true
        } else {
            source.command = FocusCommand(target: nil)
            try await ready(source) { source.focused == nil }
            scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView)
            source.command = FocusCommand(target: 1)
        }
        try await ready(source) {
            source.focused == 1 && source.published == source.parentID
                && (!nativeAutoreveal || source.nativeAnimationsSettled > settledBeforeB)
        }
        if heldMount && !nativeOnly {
            try require(source.pendingMarkerAppeared && !source.showFocusMarker, "new target actually mounted, requested B and was removed")
        }
        let (second, secondEditor) = try nativeField(source, placeholder: "B")
        let secondOffset = scroll.contentView.bounds.minY
        if nativeAutoreveal {
            let secondOracle = try unwrap(source.secondOracle, "native B target oracle")
            try require(scroll.contentView.bounds.maxY == secondOracle.convert(secondOracle.bounds, to: document).maxY,
                "original native ScrollViewReader must positively reveal B at its own bottom anchor")
        }
        try require(source.published == source.parentID, "unstyled child inherits raw parent FocusedValue; it is not a direct-target signal")
        if !nativeOnly {
            let expected = try unwrap(baselineBOffset(), "run --native first, supply --baseline-b-offset=<offset>")
            try require(secondOffset == CGFloat(expected), "unstyled B must exactly match original native baseline, without parent margin")
        }
        let secondSelection = secondEditor.selectedRange(), secondText = secondEditor.string
        source.stage = "remove old direct target while B remains focused"
        source.showFirst = false; source.parentID = UUID()
        try await ready(source) { source.focused == 1 && source.published == source.parentID }
        try require(second.currentEditor() === secondEditor && source.window?.firstResponder === secondEditor, "removing A cannot replace B focus")
        try require(secondEditor.selectedRange() == secondSelection && secondEditor.string == secondText, "original B selection/text retained")
        try require(scroll.contentView.bounds.minY == secondOffset, "retired direct target cannot move B viewport")
        print("PHASE PROBE child=\(source.childPhases) settled=\(source.nativeAnimationsSettled)")
        print("TARGET BEHAVIOR PROBE calls=\(source.targetTrace.snapshot())")
        print("PASS \(nativeOnly ? "NATIVE" : "ASSOCIATED") focus gate Aoffset=\(firstOffset) Boffset=\(secondOffset) parentUUIDinherited=true heldMount=\(heldMount) nativeAutoreveal=\(nativeAutoreveal)")
        fflush(stdout); exit(0)
    } catch { print("FAIL \(error)"); fflush(stdout); exit(1) }
}
@MainActor private final class MarginGateApplicationDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        print("BOOT owned application launched windows=\(NSApp.windows.count)")
        for window in NSApp.windows {
            print("BOOT owned window visible=\(window.isVisible) miniaturized=\(window.isMiniaturized) key=\(window.isKeyWindow) frame=\(window.frame)")
        }
    }
}
@main private struct MacScrollMarginFocusGate: App {
    @NSApplicationDelegateAdaptor(MarginGateApplicationDelegate.self) private var delegate
    @State private var source = MarginGateState()
    init() {
        setbuf(stdout, nil)
        print("BOOT owned fixture init baselineB=\(String(describing: baselineBOffset()))")
        DispatchQueue.global().asyncAfter(deadline: .now() + 20) { print("FAIL watchdog"); exit(2) }
    }
    var body: some Scene {
        WindowGroup {
            MarginGateScene(source: source, nativeOnly: CommandLine.arguments.contains("--native"),
                heldMount: CommandLine.arguments.contains("--mount-held"),
                nativeAutoreveal: CommandLine.arguments.contains("--native-autoreveal"))
        }.defaultSize(width: 300, height: 180)
            .defaultLaunchBehavior(.presented)
            .restorationBehavior(.disabled)
    }
}
#endif
