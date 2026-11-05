import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private final class PreflightDateState: ObservableObject {
    static let anchor = Date(timeIntervalSince1970: 1_793_836_800)
    @Published var date = anchor
    @Published var fontCase = 0
    @Published var dynamicType = DynamicTypeSize.large
    @Published var dark = false
    @Published var clearsInnerFont = false
    var observedNilFonts: [Int: Bool] = [:]
    var resolvedFonts: [Int: NSFont] = [:]
    var font: Font {
        switch fontCase {
        case 0: .system(size: 16, weight: .semibold, design: .monospaced)
        case 1: .system(size: 24, weight: .semibold, design: .monospaced).italic()
        case 2: .system(size: 24, weight: .regular, design: .serif).italic()
        case 3: .system(size: 24, weight: .regular, design: .serif).italic().monospacedDigit()
        default: .body.bold().monospacedDigit()
        }
    }
}

private struct DateReferenceFont<Content: View>: View {
    let content: Content
    let state: PreflightDateState
    let index: Int
    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var context
    var body: some View {
        let resolved = font.map { $0.resolve(in: context).ctFont as NSObject }
        let _ = {
            state.observedNilFonts[index] = font == nil
            state.resolvedFonts[index] = resolved as? NSFont
        }()
        content
    }
}
private struct DateReferenceStyle: DatePickerStyle {
    let state: PreflightDateState
    let index: Int
    func makeBody(configuration: Configuration) -> some View {
        DateReferenceFont(content: DefaultDatePickerStyle().makeBody(configuration: configuration), state: state, index: index)
    }
}
private struct PreflightDateControl: View {
    @ObservedObject var state: PreflightDateState
    let index: Int
    private var picker: some View {
        DatePicker("Date", selection: $state.date,
            in: PreflightDateState.anchor.addingTimeInterval(-31_536_000)...PreflightDateState.anchor.addingTimeInterval(31_536_000),
            displayedComponents: .date)
    }
    @ViewBuilder var body: some View {
        Group {
            switch index {
            case 0: picker.datePickerStyle(DateReferenceStyle(state: state, index: 0))
            case 1: picker.preflight()
            case 2: picker.datePickerStyle(.graphical).datePickerStyle(.automatic)
            case 3: picker.datePickerStyle(.graphical).preflight()
            case 4:
                picker.font(state.clearsInnerFont ? nil : .system(size: 19, weight: .light, design: .rounded).italic().monospacedDigit())
                    .datePickerStyle(DateReferenceStyle(state: state, index: 4)).datePickerStyle(.graphical)
            default:
                picker.font(state.clearsInnerFont ? nil : .system(size: 19, weight: .light, design: .rounded).italic().monospacedDigit())
                    .preflight().datePickerStyle(.graphical)
            }
        }.font(state.font).frame(width: 260, height: 220)
    }
}
private struct PreflightDateScene: View {
    @ObservedObject var state: PreflightDateState
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) { ForEach(0..<3) { PreflightDateControl(state: state, index: $0) } }
            HStack(spacing: 0) { ForEach(3..<6) { PreflightDateControl(state: state, index: $0) } }
        }.frame(width: 780, height: 440)
            .environment(\.locale, Locale(identifier: "en_US_POSIX"))
            .environment(\.timeZone, TimeZone(secondsFromGMT: 0)!)
            .environment(\.dynamicTypeSize, state.dynamicType)
            .environment(\.colorScheme, state.dark ? .dark : .light)
    }
}
@MainActor private func dateControls(_ view: NSView) -> [NSDatePicker] {
    ((view as? NSDatePicker).map { [$0] } ?? []) + view.subviews.flatMap(dateControls)
}
@MainActor private func dateWindow(_ state: PreflightDateState) -> (NSWindow, NSView, NSTextField) {
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 980, height: 460), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let root = NSView(frame: CGRect(x: 0, y: 0, width: 980, height: 460))
    let host = NSHostingView(rootView: PreflightDateScene(state: state))
    host.frame = CGRect(x: 0, y: 0, width: 780, height: 440)
    root.addSubview(host)
    let positive = NSTextField(string: "Native focus positive")
    positive.frame = CGRect(x: 790, y: 10, width: 180, height: 24)
    root.addSubview(positive)
    window.contentView = root
    window.makeKeyAndOrderFront(nil)
    _ = window.makeFirstResponder(positive)
    return (window, root, positive)
}
@MainActor private func setNativeDateReferences(_ controls: [NSDatePicker], state: PreflightDateState) throws {
    for index in [0, 4] {
        controls[index].font = try #require(state.resolvedFonts[index])
        controls[index].isBezeled = false
        controls[index].invalidateIntrinsicContentSize()
    }
}
@MainActor private func samePublicDateFont(_ actual: NSFont, _ expected: NSFont) -> Bool {
    func same(_ key: NSFontDescriptor.AttributeName) -> Bool {
        let a = actual.fontDescriptor.object(forKey: key) as? NSObject
        let b = expected.fontDescriptor.object(forKey: key) as? NSObject
        return a?.isEqual(b) ?? (b == nil)
    }
    return actual.fontName == expected.fontName && actual.pointSize == expected.pointSize &&
        actual.fontDescriptor.symbolicTraits == expected.fontDescriptor.symbolicTraits && same(.traits) && same(.featureSettings)
}
@MainActor private func dateControlPixels(_ picker: NSDatePicker) throws -> (Int, Int, [UInt8]) {
    picker.displayIfNeeded()
    let bitmap = try #require(picker.bitmapImageRepForCachingDisplay(in: picker.bounds))
    picker.cacheDisplay(in: picker.bounds, to: bitmap)
    try #require(bitmap.bitsPerSample == 8 && bitmap.bitsPerPixel == 32 && !bitmap.isPlanar)
    let data = try #require(bitmap.bitmapData)
    var pixels: [UInt8] = []
    for row in 0..<bitmap.pixelsHigh {
        pixels += Array(UnsafeBufferPointer(start: data + row * bitmap.bytesPerRow, count: bitmap.pixelsWide * 4))
    }
    return (bitmap.pixelsWide, bitmap.pixelsHigh, pixels)
}
@MainActor private func requireDatePair(_ controls: [NSDatePicker], state: PreflightDateState, reference: Int, actual: Int, expectedFont override: NSFont? = nil) throws {
    let expectedFont = try #require(override ?? state.resolvedFonts[reference])
    let actualFont = try #require(controls[actual].font)
    try #require(samePublicDateFont(actualFont, expectedFont))
    try #require(!controls[actual].isBezeled)
    try #require(controls[actual].intrinsicContentSize == controls[reference].intrinsicContentSize)
    try #require(NSEdgeInsetsEqual(controls[actual].alignmentRectInsets, controls[reference].alignmentRectInsets))
    let expected = try dateControlPixels(controls[reference])
    let result = try dateControlPixels(controls[actual])
    try #require(expected.0 > 0 && expected.1 > 0 && expected == result)
}

extension NativeControlTests {
    @Test func preflightDatePickerUsesTheResolvedNativeFontAndKeepsNativeStylesAndCells() async throws {
        try await withNativeApplication(testName: "preflightDatePickerUsesTheResolvedNativeFontAndKeepsNativeStylesAndCells") {
            let state = PreflightDateState()
            let (window, root, _) = dateWindow(state)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(180))
            let controls = dateControls(root)
            try #require(controls.count == 6)
            let cells = controls.map(\.cell)
            let nativeDefaultFont = try #require(controls[4].font)
            try #require(cells.allSatisfy { $0 != nil })
            let scenarios: [(Int, DynamicTypeSize, Bool)] = [
                (0, .large, false), (1, .large, false), (2, .large, true), (3, .large, false),
                (4, .large, false), (4, .accessibility3, true), (0, .large, false)
            ]
            for (index, scenario) in scenarios.enumerated() {
                state.fontCase = scenario.0; state.dynamicType = scenario.1; state.dark = scenario.2
                state.date = state.date.addingTimeInterval(86_400)
                try await Task.sleep(for: .milliseconds(100))
                try setNativeDateReferences(controls, state: state)
                root.layoutSubtreeIfNeeded(); root.displayIfNeeded()
                try requireDatePair(controls, state: state, reference: 0, actual: 1)
                try requireDatePair(controls, state: state, reference: 4, actual: 5)
                try #require(controls[2].datePickerStyle == .clockAndCalendar && controls[3].datePickerStyle == .clockAndCalendar)
                try #require(controls[2].font == controls[3].font && controls[2].isBezeled == controls[3].isBezeled)
                let current = dateControls(root)
                for (offset, control) in controls.enumerated() {
                    try #require(current.contains { $0 === control } && control.cell === cells[offset])
                    try #require(control.dateValue == state.date)
                }
                if index == 0 {
                    let before = try dateControlPixels(controls[0])
                    state.date = state.date.addingTimeInterval(86_400)
                    try await Task.sleep(for: .milliseconds(100))
                    try setNativeDateReferences(controls, state: state)
                    root.layoutSubtreeIfNeeded()
                    let after = try dateControlPixels(controls[0])
                    try #require(before.2 != after.2, "The native date glyphs must actually change")
                    try requireDatePair(controls, state: state, reference: 0, actual: 1)
                }
            }
            for cleared in [true, false, true] {
                state.clearsInnerFont = cleared
                try await Task.sleep(for: .milliseconds(100))
                try #require(state.observedNilFonts[4] == cleared)
                controls[4].font = cleared ? nativeDefaultFont : try #require(state.resolvedFonts[4])
                controls[4].isBezeled = false
                controls[4].invalidateIntrinsicContentSize()
                root.layoutSubtreeIfNeeded(); root.displayIfNeeded()
                try requireDatePair(controls, state: state, reference: 4, actual: 5,
                    expectedFont: cleared ? nativeDefaultFont : state.resolvedFonts[4])
                try #require(controls[5].cell === cells[5] && !controls[5].isBezeled)
            }
            let callerFont = NSFont.systemFont(ofSize: 31, weight: .bold)
            controls[5].font = callerFont
            controls[5].invalidateIntrinsicContentSize()
            root.layoutSubtreeIfNeeded(); root.displayIfNeeded()
            try await Task.sleep(for: .milliseconds(60))
            try #require(controls[5].font == callerFont && !controls[5].isBezeled,
                "A nil font no longer owns an independently changed AppKit font")
        }
    }

    @Test func preflightDatePickerKeepsOriginalFocusKeyboardEditingAndDateBinding() async throws {
        try await withNativeApplication(testName: "preflightDatePickerKeepsOriginalFocusKeyboardEditingAndDateBinding") {
            let state = PreflightDateState()
            let (window, root, positive) = dateWindow(state)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(180))
            let controls = dateControls(root)
            try #require(controls.count == 6)
            let cells = controls.map(\.cell)
            var outcomes: [[Date]] = []
            for index in [0, 1] {
                _ = window.makeFirstResponder(positive)
                state.fontCase = 0; state.date = PreflightDateState.anchor
                try await Task.sleep(for: .milliseconds(100))
                try setNativeDateReferences(controls, state: state)
                root.layoutSubtreeIfNeeded()
                let picker = controls[index]
                try #require(picker.acceptsFirstResponder && window.makeFirstResponder(picker))
                let responder = try #require(window.firstResponder)
                var dates: [Date] = []
                for fontCase in [0, 1] {
                    state.fontCase = fontCase
                    try await Task.sleep(for: .milliseconds(100))
                    try setNativeDateReferences(controls, state: state)
                    root.layoutSubtreeIfNeeded()
                    try #require(window.firstResponder === responder && picker.cell === cells[index])
                    let character = String(UnicodeScalar(NSUpArrowFunctionKey)!)
                    let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero,
                        modifierFlags: [.function, .numericPad], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, characters: character,
                        charactersIgnoringModifiers: character, isARepeat: false, keyCode: 126))
                    window.sendEvent(event)
                    try await Task.sleep(for: .milliseconds(80))
                    try #require(picker.dateValue == state.date)
                    dates.append(state.date)
                }
                try #require(dates[0] != PreflightDateState.anchor && dates[1] != dates[0], "The native keyboard must actually edit the date")
                outcomes.append(dates)
            }
            try #require(outcomes[0] == outcomes[1], "Preflight keeps the original native date-editing behavior")
        }
    }
}
#endif
