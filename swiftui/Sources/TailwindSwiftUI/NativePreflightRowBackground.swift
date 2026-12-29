#if os(iOS)
    import SwiftUI
    import UIKit
    import ObjectiveC

    // A row-scoped reader: applying Preflight to the List itself does not visit its rows.
    struct TWNativePreflightRowBackground: UIViewRepresentable {
        func makeCoordinator() -> Owner { Owner() }

        func makeUIView(context: Context) -> Reader {
            let reader = Reader()
            reader.isUserInteractionEnabled = false
            reader.isAccessibilityElement = false
            reader.owner = context.coordinator
            return reader
        }

        func updateUIView(_ reader: Reader, context: Context) { reader.scheduleRefresh() }

        static func dismantleUIView(_ reader: Reader, coordinator: Owner) {
            reader.owner = nil
            coordinator.release()
        }

        final class Reader: UIView {
            weak var owner: Owner?
            private var refreshScheduled = false

            override func didMoveToSuperview() {
                super.didMoveToSuperview()
                scheduleRefresh()
            }
            override func didMoveToWindow() {
                super.didMoveToWindow()
                if window == nil { owner?.release() } else { scheduleRefresh() }
            }
            override func layoutSubviews() {
                super.layoutSubviews()
                scheduleRefresh()
            }

            func scheduleRefresh() {
                guard !refreshScheduled else { return }
                refreshScheduled = true
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.refreshScheduled = false
                    guard self.window != nil else { return }
                    var ancestor = self.superview
                    while let view = ancestor {
                        if let cell = view as? UITableViewCell {
                            self.owner?.refresh(cell)
                            return
                        }
                        ancestor = view.superview
                    }
                    self.owner?.release()
                }
            }
        }

        @MainActor final class Owner {
            private var lease: Lease?
            private weak var blockedCell: UITableViewCell?

            func refresh(_ cell: UITableViewCell) {
                if lease?.cell !== cell { release() }
                if blockedCell !== cell { blockedCell = nil }
                guard Lease.isLegacy(cell) else {
                    blockedCell = nil
                    release()
                    return
                }
                if let lease {
                    if !lease.isCurrent {
                        blockedCell = cell
                        release()
                    }
                    return
                }
                guard blockedCell !== cell, Lease.isLegacy(cell) else { return }
                let lease = Lease.shared(for: cell)
                guard lease.isCurrent else {
                    blockedCell = cell
                    return
                }
                lease.owners.add(self)
                self.lease = lease
            }

            func release() {
                guard let lease else { return }
                self.lease = nil
                lease.owners.remove(self)
                lease.restoreIfUnused()
            }
        }

        @MainActor final class Lease {
            private static var associationKey: UInt8 = 0
            weak var cell: UITableViewCell?
            let owners = NSHashTable<Owner>.weakObjects()
            private let originalColor: UIColor?
            private var installed = true

            static func isLegacy(_ cell: UITableViewCell) -> Bool {
                cell.backgroundConfiguration == nil && cell.backgroundView == nil
            }

            var isCurrent: Bool {
                guard installed, let cell else { return false }
                return Self.isLegacy(cell) && cell.backgroundColor == UIColor.clear
            }

            static func shared(for cell: UITableViewCell) -> Lease {
                if let existing = objc_getAssociatedObject(cell, &associationKey) as? Lease {
                    return existing
                }
                let lease = Lease(cell)
                objc_setAssociatedObject(cell, &associationKey, lease, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                return lease
            }

            private init(_ cell: UITableViewCell) {
                self.cell = cell
                originalColor = cell.backgroundColor
                cell.backgroundColor = .clear
            }

            func restoreIfUnused() {
                guard owners.allObjects.isEmpty, let cell else { return }
                if isCurrent { cell.backgroundColor = originalColor }
                installed = false
                if objc_getAssociatedObject(cell, &Self.associationKey) as? Lease === self {
                    objc_setAssociatedObject(cell, &Self.associationKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                }
            }
        }
    }
#endif
