#if os(macOS)
import AppKit
import Testing

private let nativeApplicationChildEnvironment = "TAILWIND_NATIVE_APPLICATION_CHILD"

@MainActor private final class NativeFixtureApplicationDelegate: NSObject, NSApplicationDelegate {
    let testName: String
    let check: @MainActor @Sendable () async throws -> Void
    init(testName: String, check: @escaping @MainActor @Sendable () async throws -> Void) {
        self.testName = testName
        self.check = check
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                try await check()
                FileHandle.standardOutput.write(Data(("NATIVE_APPLICATION_PASS:" + testName + "\n").utf8))
                Darwin.exit(0)
            } catch {
                FileHandle.standardError.write(Data(("Native application fixture failed: \(error)\n").utf8))
                Darwin.exit(1)
            }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@MainActor private func runNativeFixtureApplication(testName: String,
    check: @escaping @MainActor @Sendable () async throws -> Void) {
    let application = NSApplication.shared
    let delegate = NativeFixtureApplicationDelegate(testName: testName, check: check)
    application.delegate = delegate
    guard application.setActivationPolicy(.accessory) else { Darwin.exit(3) }
    withExtendedLifetime(delegate) { application.run() }
    Darwin.exit(4)
}

private struct NativeApplicationChildResult: Sendable {
    let status: Int32
    let output: String
}

// Every mandatory check in the child closure must throw on failure (try #require).
// A child's nonthrowing #expect does not prevent its process from exiting successfully.
@MainActor func withNativeApplication(testName: String,
    check: @escaping @MainActor @Sendable () async throws -> Void) async throws {
    if ProcessInfo.processInfo.environment[nativeApplicationChildEnvironment] == testName {
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 15) {
            FileHandle.standardError.write(Data("Native application fixture watchdog expired\n".utf8))
            Darwin.exit(2)
        }
        // Schedule after this task suspends. A main-queue block would prevent the
        // nested NSApp.run lifecycle from servicing MainActor tasks.
        let loop = CFRunLoopGetMain()
        CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue) {
            MainActor.assumeIsolated { runNativeFixtureApplication(testName: testName, check: check) }
        }
        CFRunLoopWakeUp(loop)
        try await Task.sleep(for: .seconds(20))
        try #require(false, "Native child application returned without an explicit result")
        return
    }
    if NSApplication.shared.isRunning {
        try await check()
        return
    }
    // Keep the same SwiftPM test executable, runtime, and test bundle, adding only
    // the normal AppKit lifecycle required for lazy native accessibility trees.
    let executable = try #require(Bundle.main.executableURL)
    let bundleArgument = try #require(CommandLine.arguments.firstIndex(of: "--test-bundle-path"))
    let bundle = CommandLine.arguments[bundleArgument + 1]
    let environment = ProcessInfo.processInfo.environment.merging([nativeApplicationChildEnvironment: testName]) { _, child in child }
    let result = try await Task.detached {
        let process = Process()
        process.executableURL = executable
        process.arguments = ["--test-bundle-path", bundle, "--testing-library", "swift-testing", "--filter", testName]
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        try? output.fileHandleForWriting.close()
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        return NativeApplicationChildResult(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }.value
    try #require(result.status == 0, "\(result.output)")
    try #require(result.output.contains("NATIVE_APPLICATION_PASS:" + testName), "\(result.output)")
}
#endif
