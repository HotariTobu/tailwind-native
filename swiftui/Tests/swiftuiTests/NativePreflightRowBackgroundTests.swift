#if os(iOS)
import Testing
import UIKit
@testable import swiftui

@MainActor struct NativePreflightRowBackgroundTests {
    @Test func nestedOwnersRestoreOnlyAfterTheLastOwnerLeaves() throws {
        let cell = UITableViewCell()
        let original = UIColor { $0.userInterfaceStyle == .dark ? .black : .white }
        let selected = UIView()
        cell.backgroundColor = original
        cell.selectedBackgroundView = selected
        let first = TWNativePreflightRowBackground.Owner()
        let second = TWNativePreflightRowBackground.Owner()
        first.refresh(cell)
        second.refresh(cell)
        #expect(cell.backgroundColor == UIColor.clear)
        first.release()
        #expect(cell.backgroundColor == UIColor.clear)
        second.release()
        #expect(cell.backgroundColor == original)
        #expect(cell.backgroundColor?.resolvedColor(with: .init(userInterfaceStyle: .dark)) == UIColor.black)
        #expect(cell.backgroundColor?.resolvedColor(with: .init(userInterfaceStyle: .light)) == UIColor.white)
        #expect(cell.selectedBackgroundView === selected)
    }

    @Test func movesRestoreTheOldCellWithoutChangingSelection() {
        let first = UITableViewCell()
        let second = UITableViewCell()
        first.backgroundColor = .red
        second.backgroundColor = .green
        first.setSelected(true, animated: false)
        let owner = TWNativePreflightRowBackground.Owner()
        owner.refresh(first)
        owner.refresh(second)
        #expect(first.backgroundColor == UIColor.red)
        #expect(first.isSelected)
        #expect(second.backgroundColor == UIColor.clear)
        owner.release()
        #expect(second.backgroundColor == UIColor.green)
    }

    @Test func callerBackgroundChangesAreNeverRestoredOrOverwritten() {
        let cell = UITableViewCell()
        cell.backgroundColor = .white
        let owner = TWNativePreflightRowBackground.Owner()
        owner.refresh(cell)
        cell.backgroundColor = .red
        owner.refresh(cell)
        owner.refresh(cell)
        #expect(cell.backgroundColor == UIColor.red)
        owner.release()
        #expect(cell.backgroundColor == UIColor.red)
    }

    @Test func configuredAndCustomBackgroundCellsAreUntouched() {
        let configured = UITableViewCell()
        var configuration = UIBackgroundConfiguration.listPlainCell()
        configuration.backgroundColor = .green
        configured.backgroundConfiguration = configuration
        let custom = UITableViewCell()
        let background = UIView()
        background.backgroundColor = .red
        custom.backgroundView = background
        let first = TWNativePreflightRowBackground.Owner()
        let second = TWNativePreflightRowBackground.Owner()
        first.refresh(configured)
        second.refresh(custom)
        #expect(configured.backgroundConfiguration?.backgroundColor == UIColor.green)
        #expect(custom.backgroundView === background)
        first.release()
        second.release()
        #expect(configured.backgroundConfiguration?.backgroundColor == UIColor.green)
        #expect(custom.backgroundView === background)
    }

    @Test func addingCallerConfigurationWhileOwnedPreservesIt() {
        let cell = UITableViewCell()
        cell.backgroundColor = .white
        let owner = TWNativePreflightRowBackground.Owner()
        owner.refresh(cell)
        var configuration = UIBackgroundConfiguration.listPlainCell()
        configuration.backgroundColor = .green
        cell.backgroundConfiguration = configuration
        owner.refresh(cell)
        #expect(cell.backgroundConfiguration?.backgroundColor == UIColor.green)
        cell.backgroundConfiguration = nil
        cell.backgroundColor = .white
        owner.refresh(cell)
        #expect(cell.backgroundColor == UIColor.clear)
        owner.release()
        #expect(cell.backgroundColor == UIColor.white)
    }

    @Test func leavingAnExternallyColoredCellDoesNotBlockItsLaterReuse() {
        let first = UITableViewCell()
        let second = UITableViewCell()
        first.backgroundColor = .white
        second.backgroundColor = .green
        let owner = TWNativePreflightRowBackground.Owner()
        owner.refresh(first)
        first.backgroundColor = .red
        owner.refresh(first)
        #expect(first.backgroundColor == UIColor.red)
        owner.refresh(second)
        owner.refresh(first)
        #expect(second.backgroundColor == UIColor.green)
        #expect(first.backgroundColor == UIColor.clear)
        owner.release()
        #expect(first.backgroundColor == UIColor.red)
    }
}
#endif
