import Foundation

/// Accessory input reported by UIKit. A Scribble prediction is retained briefly
/// after it ends, matching the platform browser's Pencil inference policy.
struct TWPointerAccessoryState {
    var hasMouse: Bool
    private(set) var expectsPencil: Bool
    private(set) var pencilExpiration: ContinuousClock.Instant?

    init(hasMouse: Bool, expectsPencil: Bool) {
        self.hasMouse = hasMouse
        self.expectsPencil = expectsPencil
    }

    mutating func updatePencilExpectation(_ expected: Bool, now: ContinuousClock.Instant) {
        if expected {
            pencilExpiration = nil
        } else if expectsPencil || pencilExpiration.map({ $0 > now }) == true {
            pencilExpiration = now.advanced(by: .seconds(600))
        }
        expectsPencil = expected
    }

    func hasFinePointer(at now: ContinuousClock.Instant) -> Bool {
        hasMouse || expectsPencil || pencilExpiration.map({ $0 > now }) == true
    }
}

#if os(iOS) && !targetEnvironment(macCatalyst)
    import Combine
    import GameController
    import UIKit

    /// These signals are app-wide. One observer is installed when the first
    /// dynamic pointer variant needs it and remains current for future mounts.
    @MainActor final class TWPointerAccessoryObservation: NSObject, ObservableObject {
        static let shared = TWPointerAccessoryObservation(clock: ContinuousClock())
        private static let pencilKey = NSStringFromSelector(
            #selector(getter: UIScribbleInteraction.isPencilInputExpected))

        @Published private(set) var hasFinePointer: Bool
        private var state: TWPointerAccessoryState
        private let clock: ContinuousClock
        private var expiration: Task<Void, Never>?

        private init(clock: ContinuousClock) {
            self.clock = clock
            let initial = TWPointerAccessoryState(
                hasMouse: !GCMouse.mice().isEmpty, expectsPencil: UIScribbleInteraction.isPencilInputExpected)
            state = initial
            hasFinePointer = initial.hasFinePointer(at: clock.now)
            super.init()

            let scribble: AnyObject = UIScribbleInteraction.self
            scribble.addObserver(self, forKeyPath: Self.pencilKey, options: [.new], context: nil)
            let notifications = NotificationCenter.default
            notifications.addObserver(
                self, selector: #selector(mouseInventoryChanged), name: .GCMouseDidConnect, object: nil)
            notifications.addObserver(
                self, selector: #selector(mouseInventoryChanged), name: .GCMouseDidDisconnect, object: nil)
            notifications.addObserver(
                self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        }

        override nonisolated func observeValue(
            forKeyPath keyPath: String?, of object: Any?,
            change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?
        ) {
            let expected = (change?[.newKey] as? NSNumber)?.boolValue
            DispatchQueue.main.async { [weak self] in
                guard keyPath == Self.pencilKey, let self else { return }
                updatePencilExpectation(expected ?? UIScribbleInteraction.isPencilInputExpected)
            }
        }

        @objc private func mouseInventoryChanged(_ notification: Notification) {
            state.hasMouse = !GCMouse.mice().isEmpty
            publish()
        }

        @objc private func becameActive(_ notification: Notification) {
            state.hasMouse = !GCMouse.mice().isEmpty
            let expected = UIScribbleInteraction.isPencilInputExpected
            if expected != state.expectsPencil {
                updatePencilExpectation(expected)
            } else {
                publish()
            }
        }

        private func updatePencilExpectation(_ expected: Bool) {
            state.updatePencilExpectation(expected, now: clock.now)
            expiration?.cancel()
            if let deadline = state.pencilExpiration, deadline > clock.now {
                expiration = Task { [weak self, clock] in
                    do { try await clock.sleep(until: deadline) } catch { return }
                    guard !Task.isCancelled else { return }
                    self?.publish()
                }
            } else {
                expiration = nil
            }
            publish()
        }

        private func publish() {
            let matches = state.hasFinePointer(at: clock.now)
            if matches != hasFinePointer { hasFinePointer = matches }
        }
    }
#endif
