import Foundation

public protocol CodexTransport: Sendable {
    func request(id: Int, method: String, params: Data?) async throws -> Data
}

public protocol UsageProviding: Sendable {
    var product: ProductID { get }
    func refresh() async -> UsageSnapshot
}

public struct CodexAppServerClient: Sendable {
    private let transport: any CodexTransport

    public init(transport: any CodexTransport) {
        self.transport = transport
    }

    public func readRateLimits() async throws -> [UsageWindow] {
        let initializeData = try await transport.request(
            id: 1,
            method: "initialize",
            params: Self.initializeParameters
        )
        try validateInitializationResponse(initializeData)

        let rateLimitData = try await transport.request(
            id: 2,
            method: "account/rateLimits/read",
            params: Data("null".utf8)
        )
        return try decodeRateLimits(rateLimitData)
    }

    private static let initializeParameters = Data(
        #"{"clientInfo":{"name":"Spent","version":"0.1.0"},"capabilities":{"experimentalApi":true}}"#.utf8
    )

    private func validateInitializationResponse(_ data: Data) throws {
        let response = try JSONDecoder().decode(JSONRPCResponse<InitializationResult>.self, from: data)
        guard response.id == 1, response.error == nil, response.result != nil else {
            throw CodexProtocolError.invalidResponse
        }
    }

    private func decodeRateLimits(_ data: Data) throws -> [UsageWindow] {
        let response = try JSONDecoder().decode(JSONRPCResponse<RateLimitResult>.self, from: data)
        guard response.id == 2, response.error == nil, let rateLimits = response.result?.rateLimits else {
            throw CodexProtocolError.invalidResponse
        }

        let payloads = [rateLimits.primary, rateLimits.secondary].compactMap { $0 }
        guard !payloads.isEmpty else {
            throw CodexProtocolError.invalidResponse
        }

        return try payloads.map { payload in
            guard let usedPercent = payload.usedPercent, (0 ... 100).contains(usedPercent) else {
                throw CodexProtocolError.invalidResponse
            }
            guard payload.windowDurationMins.map({ $0 > 0 }) ?? true else {
                throw CodexProtocolError.invalidResponse
            }

            return UsageWindow(
                durationMinutes: payload.windowDurationMins,
                usedPercent: usedPercent,
                resetsAt: payload.resetsAt.map { Date(timeIntervalSince1970: TimeInterval($0)) }
            )
        }
    }
}

public struct CodexUsageProvider: UsageProviding {
    public let product: ProductID = .codex

    private let cli: CLIInstallation
    private let client: CodexAppServerClient

    public init(cli: CLIInstallation, client: CodexAppServerClient) {
        self.cli = cli
        self.client = client
    }

    public init(cli: CLIInstallation) {
        self.init(
            cli: cli,
            client: CodexAppServerClient(transport: SubprocessCodexTransport(cli: cli))
        )
    }

    public func refresh() async -> UsageSnapshot {
        do {
            let windows = try await client.readRateLimits()
            return UsageSnapshot(
                product: product,
                cliVersion: cli.version,
                observedAt: .now,
                windows: windows,
                state: .ready
            )
        } catch {
            return UsageSnapshot(product: product, cliVersion: cli.version, state: .invalidResponse)
        }
    }
}

public final class SubprocessCodexTransport: @unchecked Sendable, CodexTransport {
    private let session: CodexAppServerSession

    public init(cli: CLIInstallation, timeout: TimeInterval = 5) {
        session = CodexAppServerSession(
            executableURL: cli.executableURL,
            timeout: timeout
        )
    }

    public func request(id: Int, method: String, params: Data?) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try self.session.request(id: id, method: method, params: params)
        }.value
    }
}

private enum CodexProtocolError: Error {
    case invalidResponse
    case timedOut
}

private struct JSONRPCResponse<Result: Decodable>: Decodable {
    let id: Int
    let result: Result?
    let error: JSONRPCError?
}

private struct JSONRPCError: Decodable {
    let code: Int?
}

private struct InitializationResult: Decodable {}

private struct RateLimitResult: Decodable {
    let rateLimits: RateLimits?
}

private struct RateLimits: Decodable {
    let primary: RateLimitWindow?
    let secondary: RateLimitWindow?
}

private struct RateLimitWindow: Decodable {
    let usedPercent: Int?
    let resetsAt: Int?
    let windowDurationMins: Int?
}

private final class CodexAppServerSession: @unchecked Sendable {
    private let executableURL: URL
    private let timeout: TimeInterval
    private let operationLock = NSLock()
    private let stateLock = NSLock()
    private var process: Process?
    private var input: FileHandle?
    private var output: FileHandle?

    init(executableURL: URL, timeout: TimeInterval) {
        self.executableURL = executableURL
        self.timeout = timeout.isFinite && timeout > 0 ? timeout : 5
    }

    deinit {
        stop()
    }

    func request(id: Int, method: String, params: Data?) throws -> Data {
        operationLock.lock()
        defer { operationLock.unlock() }

        let handles = try startIfNeeded()
        let requestData = try requestData(id: id, method: method, params: params)
        handles.input.write(requestData)

        let timeoutState = TimeoutState()
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInitiated))
        timer.schedule(deadline: .now() + timeout)
        timer.setEventHandler { [weak self] in
            timeoutState.markTimedOut()
            self?.stop()
        }
        timer.resume()
        defer { timer.cancel() }

        do {
            var buffer = Data()
            while true {
                let chunk = handles.output.availableData
                if chunk.isEmpty {
                    throw timeoutState.didTimeOut ? CodexProtocolError.timedOut : CodexProtocolError.invalidResponse
                }
                buffer.append(chunk)

                while let newline = buffer.firstIndex(of: 0x0A) {
                    let line = Data(buffer[..<newline])
                    buffer.removeSubrange(...newline)
                    guard !line.isEmpty else { continue }

                    guard let message = try JSONSerialization.jsonObject(with: line) as? [String: Any] else {
                        throw CodexProtocolError.invalidResponse
                    }
                    guard let responseID = message["id"] as? Int else { continue }
                    guard responseID == id else { continue }
                    guard message["error"] == nil, message["result"] != nil else {
                        throw CodexProtocolError.invalidResponse
                    }

                    if method == "account/rateLimits/read" {
                        stop()
                    }
                    return line
                }
            }
        } catch {
            stop()
            throw error
        }
    }

    private func startIfNeeded() throws -> (input: FileHandle, output: FileHandle) {
        stateLock.lock()
        defer { stateLock.unlock() }

        if let process, process.isRunning, let input, let output {
            return (input, output)
        }

        let process = Process()
        let inputPipe = Pipe()
        let outputPipe = Pipe()
        process.executableURL = executableURL
        process.arguments = ["app-server"]
        process.standardInput = inputPipe
        process.standardOutput = outputPipe
        process.standardError = Pipe()
        try process.run()

        self.process = process
        input = inputPipe.fileHandleForWriting
        output = outputPipe.fileHandleForReading
        return (inputPipe.fileHandleForWriting, outputPipe.fileHandleForReading)
    }

    private func requestData(id: Int, method: String, params: Data?) throws -> Data {
        let parameterValue: Any
        if let params {
            parameterValue = try JSONSerialization.jsonObject(with: params, options: [.fragmentsAllowed])
        } else {
            parameterValue = NSNull()
        }

        let request: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "method": method,
            "params": parameterValue
        ]
        var data = try JSONSerialization.data(withJSONObject: request)
        data.append(0x0A)
        return data
    }

    private func stop() {
        stateLock.lock()
        let process = self.process
        let input = self.input
        let output = self.output
        self.process = nil
        self.input = nil
        self.output = nil
        stateLock.unlock()

        input?.closeFile()
        output?.closeFile()
        if process?.isRunning == true {
            process?.terminate()
        }
    }
}

private final class TimeoutState: @unchecked Sendable {
    private let lock = NSLock()
    private var timedOut = false

    var didTimeOut: Bool {
        lock.lock()
        defer { lock.unlock() }
        return timedOut
    }

    func markTimedOut() {
        lock.lock()
        timedOut = true
        lock.unlock()
    }
}
