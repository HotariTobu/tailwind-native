import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private final class OwnedCarrierCounter: ObservableObject {
    @Published var phase = 0
    @Published var text = "carrier source"
    var bodies = 0
}
private struct OwnedCarrierProducer: View {
    @ObservedObject var state: OwnedCarrierCounter
    var body: some View {
        let _ = state.bodies += 1
        TextField("phase \(state.phase)", text: $state.text).textFieldStyle(.plain)
    }
}
private struct OwnedCarrierCounterScene: View {
    @ObservedObject var state: OwnedCarrierCounter
    let utility: Bool
    @ViewBuilder var body: some View {
        if utility {
            OwnedCarrierProducer(state: state).frame(width: 160, height: 28)
                .p(4).grow().gridItem().fieldSizing(.fixed).caret(.red).ps(0)
        } else {
            OwnedCarrierProducer(state: state).frame(width: 160, height: 28)
                .padding(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16))
                .grow().gridItem().fieldSizing(.fixed).caret(.red)
        }
    }
}

@MainActor struct OwnedCarrierSourceCaptureTests {
    @Test func nativeSourceCaptureBodyCountsMatchIndependentSameGraphTwins() async throws {
        let states = (0..<4).map { _ in OwnedCarrierCounter() }
        let hosts = states.enumerated().map { index, state in
            NSHostingView(rootView: OwnedCarrierCounterScene(state: state, utility: index < 2))
        }
        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        func settle() async throws {
            for host in hosts { _ = host.fittingSize; host.layoutSubtreeIfNeeded() }
            try await Task.sleep(for: .milliseconds(80))
            for host in hosts { host.layoutSubtreeIfNeeded() }
        }
        try await settle()
        let originals = try hosts.map { host in
            let field = fields(host).first { $0.isEditable }
            return try #require(field)
        }
        for phase in 1...6 {
            let before = states.map(\.bodies)
            for state in states { state.phase = phase }
            try await settle()
            let deltas = zip(states, before).map { $0.0.bodies - $0.1 }
            print("OWNED_CARRIER_BODY_PHASE", phase, "utility twins", deltas[0], deltas[1], "native twins", deltas[2], deltas[3])
            #expect(deltas[0] == deltas[1])
            #expect(deltas[2] == deltas[3])
            for index in hosts.indices {
                let found = fields(hosts[index]).first { $0.isEditable }
                let field = try #require(found)
                #expect(field === originals[index])
                #expect(field.placeholderString == "phase \(phase)")
                #expect(field.stringValue == states[index].text)
            }
        }
    }
}
#endif
