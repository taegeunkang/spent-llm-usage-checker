import Darwin
import Foundation

public struct Command: Sendable, Equatable {
    public let executableURL: URL
    public let arguments: [String]

    public init(executableURL: URL, arguments: [String]) {
        self.executableURL = executableURL
        self.arguments = arguments
    }
}

public struct CommandOutput: Sendable {
    public let status: Int32
    public let stdout: String
    public let stderr: String

    public init(status: Int32, stdout: String, stderr: String) {
        self.status = status
        self.stdout = stdout
        self.stderr = stderr
    }
}

public protocol CommandRunning: Sendable {
    func run(_ command: Command) async throws -> CommandOutput
}

public struct SystemCommandRunner: CommandRunning {
    private static let defaultTimeout: TimeInterval = 10
    private static let nanosecondsPerSecond: TimeInterval = 1_000_000_000
    private static let maximumTimeout: TimeInterval = TimeInterval(Int64.max) / nanosecondsPerSecond
    private static let terminationGracePeriod: UInt64 = 100_000_000

    private let timeoutNanoseconds: UInt64

    public init(timeout: TimeInterval = 10) {
        timeoutNanoseconds = Self.normalizedNanoseconds(for: timeout)
    }

    public func run(_ command: Command) async throws -> CommandOutput {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            let execution = ProcessExecution(
                process: process,
                continuation: continuation
            )

            process.executableURL = command.executableURL
            process.arguments = command.arguments
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe
            process.terminationHandler = { terminatedProcess in
                execution.complete(
                    CommandOutput(
                        status: terminatedProcess.terminationStatus,
                        stdout: String(data: stdoutPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "",
                        stderr: String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    )
                )
            }

            do {
                try process.run()
            } catch {
                execution.fail(error)
                return
            }

            Task {
                try? await Task.sleep(nanoseconds: timeoutNanoseconds)
                execution.timeout(
                    gracePeriodNanoseconds: Self.terminationGracePeriod
                )
            }
        }
    }

    private static func normalizedNanoseconds(for timeout: TimeInterval) -> UInt64 {
        guard timeout.isFinite, timeout >= 0 else {
            return UInt64(defaultTimeout * nanosecondsPerSecond)
        }

        return UInt64(min(timeout, maximumTimeout) * nanosecondsPerSecond)
    }
}

private final class ProcessExecution: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var continuation: CheckedContinuation<CommandOutput, Error>?

    init(
        process: Process,
        continuation: CheckedContinuation<CommandOutput, Error>
    ) {
        self.process = process
        self.continuation = continuation
    }

    func complete(_ output: CommandOutput) {
        resume(with: .success(output))
    }

    func fail(_ error: Error) {
        resume(with: .failure(error))
    }

    func timeout(gracePeriodNanoseconds: UInt64) {
        lock.lock()
        guard let process, let continuation else {
            lock.unlock()
            return
        }
        self.continuation = nil
        lock.unlock()

        if process.isRunning {
            process.terminate()
            Task {
                try? await Task.sleep(nanoseconds: gracePeriodNanoseconds)
                forceKillIfRunning()
            }
        }

        continuation.resume(
            returning: CommandOutput(
                status: -1,
                stdout: "",
                stderr: "Command timed out."
            )
        )
    }

    private func forceKillIfRunning() {
        lock.lock()
        guard let process, process.isRunning else {
            lock.unlock()
            return
        }
        let processIdentifier = process.processIdentifier
        lock.unlock()

        kill(processIdentifier, SIGKILL)
    }

    private func resume(with result: Result<CommandOutput, Error>) {
        lock.lock()
        let continuation = self.continuation
        self.continuation = nil
        process = nil
        lock.unlock()
        continuation?.resume(with: result)
    }
}
