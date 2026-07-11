import Darwin
import Foundation
import XCTest
@testable import SpentCore

final class CommandRunnerTests: XCTestCase {
    func testRunnerCompletesWhenCommandIgnoresTermination() async throws {
        let pidFile = URL(fileURLWithPath: NSTemporaryDirectory())
            .appending(path: "spent-command-runner-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: pidFile) }

        let runner = SystemCommandRunner(timeout: 0.05)
        let recorder = CompletionRecorder()
        let task = Task {
            _ = try? await runner.run(
                Command(
                    executableURL: URL(fileURLWithPath: "/bin/sh"),
                    arguments: ["-c", "trap '' TERM; echo $$ > '\(pidFile.path)'; while :; do :; done"]
                )
            )
            await recorder.recordCompletion()
        }

        try await waitForFile(at: pidFile)
        try await Task.sleep(for: .seconds(1))
        let completedBeforeCleanup = await recorder.hasCompleted

        let processIdentifier = (try? String(contentsOf: pidFile))
            .flatMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if !completedBeforeCleanup, let processIdentifier {
            kill(processIdentifier, SIGKILL)
        }
        _ = await task.result

        XCTAssertTrue(completedBeforeCleanup)
    }

    func testRunnerNormalizesInvalidTimeoutValues() async throws {
        let command = Command(executableURL: URL(fileURLWithPath: "/usr/bin/true"), arguments: [])

        for timeout in [-1, .nan, .infinity, .greatestFiniteMagnitude] {
            let output = try await SystemCommandRunner(timeout: timeout).run(command)
            XCTAssertEqual(output.status, 0, "timeout: \(timeout)")
        }
    }

    private func waitForFile(at url: URL) async throws {
        for _ in 0 ..< 100 {
            if FileManager.default.fileExists(atPath: url.path) {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Command did not write its process identifier")
    }
}

private actor CompletionRecorder {
    private(set) var hasCompleted = false

    func recordCompletion() {
        hasCompleted = true
    }
}
