import SwiftUI
import Testing
import Observation
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor @Test func sizingEmptyNativeContentKeepsEmptyViewLayoutAndSpacing() throws {
    #expect(ImageRenderer(content: EmptyView().frame(width: 100, height: 60)).cgImage == nil)
    #expect(ImageRenderer(content: EmptyView().w(25).h(15)).cgImage == nil)
    let native = HStack(spacing: 8) {
        Color.red.frame(width: 10, height: 10)
        EmptyView().frame(width: 100, height: 60)
        Color.green.frame(width: 10, height: 10)
    }
    let sized = HStack(spacing: 8) {
        Color.red.frame(width: 10, height: 10)
        EmptyView().w(25).h(15)
        Color.green.frame(width: 10, height: 10)
    }
    let nativeImage = try #require(ImageRenderer(content: native).cgImage)
    let sizedImage = try #require(ImageRenderer(content: sized).cgImage)
    #expect(nativeImage.width == 28 && nativeImage.height == 10)
    #expect(sizedImage.width == nativeImage.width && sizedImage.height == nativeImage.height)
}

@MainActor @Test func sizingAnEmptyNativeConditionalDoesNotCreateAGapOrViewportBox() throws {
    let visible = false
    let source = Group { if visible { Color.red } }
    let native = HStack(spacing: 8) {
        Color.red.frame(width: 10, height: 10)
        source.frame(width: 100, height: 60)
        Color.green.frame(width: 10, height: 10)
    }
    let sized = HStack(spacing: 8) {
        Color.red.frame(width: 10, height: 10)
        source.wViewport(0.5).hViewport(0.5)
        Color.green.frame(width: 10, height: 10)
    }
    let nativeImage = try #require(ImageRenderer(content: native).cgImage)
    let sizedImage = try #require(ImageRenderer(content: sized).cgImage)
    #expect(nativeImage.width == 28 && nativeImage.height == 10)
    #expect(sizedImage.width == nativeImage.width && sizedImage.height == nativeImage.height)
}

@MainActor @Observable private final class EmptySizingTransitionState {
    var visible = false
    var text = "Kept"
    var width: CGFloat = 100
    var identities: [UUID] = []
}
private struct EmptySizingLocalField: View {
    let state: EmptySizingTransitionState
    @State private var text = "Native local state"
    @State private var identity = UUID()
    var body: some View {
        TextField("Conditional field", text: $text).textFieldStyle(.plain)
            .onAppear { state.identities.append(identity) }
    }
}
private struct EmptySizingTransitionScene: View {
    let state: EmptySizingTransitionState
    let native: Bool
    var body: some View {
        HStack(spacing: 8) {
            TextField("Stable sibling", text: Bindable(state).text).textFieldStyle(.plain)
                .frame(width: 10, height: 10)
            if native {
                Group { if state.visible { EmptySizingLocalField(state: state) } }.frame(width: state.width, height: 60)
            } else {
                Group { if state.visible { EmptySizingLocalField(state: state) } }.w(Double(state.width / 4)).h(15)
            }
            Color.green.frame(width: 10, height: 10)
        }
    }
}
@MainActor private func emptySizingFields(_ view: NSView) -> [NSTextField] {
    (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(emptySizingFields)
}
@MainActor @Test func emptySizingTransitionsFollowNativeSpacingAndKeepSiblingIdentity() async throws {
    let nativeState = EmptySizingTransitionState(), sizedState = EmptySizingTransitionState()
    let native = NSHostingView(rootView: EmptySizingTransitionScene(state: nativeState, native: true))
    let sized = NSHostingView(rootView: EmptySizingTransitionScene(state: sizedState, native: false))
    native.layoutSubtreeIfNeeded(); sized.layoutSubtreeIfNeeded()
    let nativeField = try #require(emptySizingFields(native).first)
    let sizedField = try #require(emptySizingFields(sized).first)
    var previousVisible = false
    var nativeIdentity: UUID?, sizedIdentity: UUID?
    for (visible, width) in [(false, 100.0), (true, 100.0), (true, 80.0), (false, 80.0), (true, 80.0), (false, 60.0)] {
        nativeState.visible = visible; sizedState.visible = visible
        nativeState.width = width; sizedState.width = width
        nativeState.text = "Kept \(width)"; sizedState.text = nativeState.text
        let expected = CGSize(width: visible ? width + 36 : 28, height: visible ? 60 : 10)
        for _ in 0..<40 {
            native.layoutSubtreeIfNeeded(); sized.layoutSubtreeIfNeeded()
            if native.fittingSize == expected && sized.fittingSize == expected { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(native.fittingSize == expected)
        #expect(sized.fittingSize == native.fittingSize)
        #expect(emptySizingFields(native).first === nativeField)
        #expect(emptySizingFields(sized).first === sizedField)
        #expect(sizedField.stringValue == nativeField.stringValue)
        #expect(emptySizingFields(native).count == (visible ? 2 : 1))
        #expect(emptySizingFields(sized).count == emptySizingFields(native).count)
        #expect(sizedState.identities.count == nativeState.identities.count)
        if visible {
            let currentNative = try #require(nativeState.identities.last)
            let currentSized = try #require(sizedState.identities.last)
            if previousVisible {
                #expect(currentNative == nativeIdentity)
                #expect(currentSized == sizedIdentity)
            } else if nativeIdentity != nil {
                #expect(currentNative != nativeIdentity)
                #expect(currentSized != sizedIdentity)
            }
            nativeIdentity = currentNative; sizedIdentity = currentSized
        }
        previousVisible = visible
    }
}
#endif
