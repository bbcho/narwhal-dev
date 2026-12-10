import Foundation
@testable import NarwhalAppRuntime

/// A reporter whose log file is unlinked as soon as the sink has opened it. Writes still go to
/// the open handle, so the code under test behaves as in production, but the test run leaves
/// no log files behind in the temporary directory.
func unlinkedTestReporter(_ name: String) -> StartupReporter {
    let path = FileManager.default.temporaryDirectory
        .appendingPathComponent("narwhal-\(name)-\(UUID().uuidString).log")
        .path
    let reporter = StartupReporter(logPath: path)
    reporter.flush()
    try? FileManager.default.removeItem(atPath: path)
    return reporter
}
