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
    private let timeout: TimeInterval

    public init(timeout: TimeInterval = 10) {
        self.timeout = timeout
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
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                execution.terminateIfRunning()
            }
        }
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

    func terminateIfRunning() {
        lock.lock()
        defer { lock.unlock() }
        guard let process, continuation != nil, process.isRunning else { return }
        process.terminate()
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
