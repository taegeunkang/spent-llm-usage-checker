import Foundation
import XCTest
@testable import SpentCore

final class CLIResolverTests: XCTestCase {
    func testResolverPrefersLoginShellResultAndReadsVersions() async throws {
        let runner = FakeCommandRunner(outputs: [
            "/opt/homebrew/bin/codex\n/Users/me/.local/bin/claude\n",
            "codex-cli 0.132.0\n",
            "2.1.15\n"
        ])
        let resolver = CLIResolver(
            runner: runner,
            shellURL: URL(fileURLWithPath: "/bin/zsh"),
            homeURL: URL(fileURLWithPath: "/Users/me")
        )

        let resolved = try await resolver.resolve()

        XCTAssertEqual(resolved[.codex]?.executableURL.path, "/opt/homebrew/bin/codex")
        XCTAssertEqual(resolved[.claude]?.version, "2.1.15")
        XCTAssertEqual(runner.commands[0].arguments, ["-lic", "command -v codex; command -v claude"])
    }

    func testResolverFallsBackToKnownPath() async throws {
        let runner = FakeCommandRunner(outputs: ["\n", "codex-cli 0.132.0\n"])
        let resolver = CLIResolver(
            runner: runner,
            shellURL: URL(fileURLWithPath: "/bin/zsh"),
            homeURL: URL(fileURLWithPath: "/Users/me"),
            fileExists: { $0.path == "/opt/homebrew/bin/codex" }
        )

        let resolved = try await resolver.resolve()

        XCTAssertEqual(resolved[.codex]?.executableURL.path, "/opt/homebrew/bin/codex")
    }

    func testResolverRejectsCandidateWithUnusableVersionOutput() async throws {
        let runner = FakeCommandRunner(outputs: [
            "/opt/homebrew/bin/codex\n\n",
            "\n"
        ])
        let resolver = CLIResolver(
            runner: runner,
            shellURL: URL(fileURLWithPath: "/bin/zsh"),
            homeURL: URL(fileURLWithPath: "/Users/me"),
            fileExists: { _ in false }
        )

        let resolved = try await resolver.resolve()

        XCTAssertNil(resolved[.codex])
    }
}

private final class FakeCommandRunner: CommandRunning, @unchecked Sendable {
    private var remainingOutputs: [String]
    private(set) var commands: [Command] = []

    init(outputs: [String]) {
        remainingOutputs = outputs
    }

    func run(_ command: Command) async throws -> CommandOutput {
        commands.append(command)
        return CommandOutput(status: 0, stdout: remainingOutputs.removeFirst(), stderr: "")
    }
}
