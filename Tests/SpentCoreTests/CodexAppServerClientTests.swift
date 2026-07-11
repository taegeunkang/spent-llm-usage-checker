import Foundation
import XCTest
@testable import SpentCore

final class CodexAppServerClientTests: XCTestCase {
    func testCodexProviderMapsPrimaryAndSecondaryWindows() async {
        let transport = FakeCodexTransport(responses: [
            #"{"jsonrpc":"2.0","id":1,"result":{"userAgent":"codex"}}"#,
            #"{"jsonrpc":"2.0","id":2,"result":{"rateLimits":{"primary":{"usedPercent":38,"resetsAt":1784000000,"windowDurationMins":300},"secondary":{"usedPercent":61,"resetsAt":1784100000,"windowDurationMins":10080}}}}"#
        ])

        let snapshot = await CodexUsageProvider(
            cli: fixtureCLI(),
            client: CodexAppServerClient(transport: transport)
        ).refresh()

        XCTAssertEqual(snapshot.state, .ready)
        XCTAssertEqual(snapshot.product, .codex)
        XCTAssertEqual(snapshot.cliVersion, "0.132.0")
        XCTAssertNotNil(snapshot.observedAt)
        XCTAssertEqual(snapshot.windows.map(\.usedPercent), [38, 61])
        XCTAssertEqual(snapshot.windows.map(\.durationMinutes), [300, 10_080])
        XCTAssertEqual(snapshot.windows.map(\.resetsAt), [
            Date(timeIntervalSince1970: 1_784_000_000),
            Date(timeIntervalSince1970: 1_784_100_000)
        ])
    }

    func testCodexProviderRejectsInvalidPercentage() async {
        let client = CodexAppServerClient(transport: FakeCodexTransport(responses: [
            #"{"jsonrpc":"2.0","id":1,"result":{}}"#,
            #"{"jsonrpc":"2.0","id":2,"result":{"rateLimits":{"primary":{"usedPercent":101}}}}"#
        ]))

        let snapshot = await CodexUsageProvider(cli: fixtureCLI(), client: client).refresh()

        XCTAssertEqual(snapshot.state, .invalidResponse)
        XCTAssertTrue(snapshot.windows.isEmpty)
        XCTAssertNil(snapshot.observedAt)
    }

    func testClientSendsInitializeThenRateLimitRequestWithRequiredParameters() async throws {
        let transport = FakeCodexTransport(responses: [
            #"{"jsonrpc":"2.0","id":1,"result":{}}"#,
            #"{"jsonrpc":"2.0","id":2,"result":{"rateLimits":{"primary":{"usedPercent":0}}}}"#
        ])

        _ = try await CodexAppServerClient(transport: transport).readRateLimits()

        let requests = await transport.requests
        XCTAssertEqual(requests.map(\.id), [1, 2])
        XCTAssertEqual(requests.map(\.method), ["initialize", "account/rateLimits/read"])
        XCTAssertEqual(
            requests[0].params,
            Data(#"{"clientInfo":{"name":"Spent","version":"0.1.0"},"capabilities":{"experimentalApi":true}}"#.utf8)
        )
        XCTAssertEqual(requests[1].params, Data("null".utf8))
    }

    func testCodexProviderRejectsMissingRateLimits() async {
        let client = CodexAppServerClient(transport: FakeCodexTransport(responses: [
            #"{"jsonrpc":"2.0","id":1,"result":{}}"#,
            #"{"jsonrpc":"2.0","id":2,"result":{}}"#
        ]))

        let snapshot = await CodexUsageProvider(cli: fixtureCLI(), client: client).refresh()

        XCTAssertEqual(snapshot.state, .invalidResponse)
        XCTAssertTrue(snapshot.windows.isEmpty)
    }

    func testCodexProviderRejectsNonpositiveDurationAndNonintegerReset() async {
        let client = CodexAppServerClient(transport: FakeCodexTransport(responses: [
            #"{"jsonrpc":"2.0","id":1,"result":{}}"#,
            #"{"jsonrpc":"2.0","id":2,"result":{"rateLimits":{"primary":{"usedPercent":38,"windowDurationMins":0},"secondary":{"usedPercent":61,"resetsAt":1784100000.5}}}}"#
        ]))

        let snapshot = await CodexUsageProvider(cli: fixtureCLI(), client: client).refresh()

        XCTAssertEqual(snapshot.state, .invalidResponse)
        XCTAssertTrue(snapshot.windows.isEmpty)
    }

    func testCodexProviderAcceptsCodexCLIResponsesWithoutJSONRPCVersion() async {
        let client = CodexAppServerClient(transport: FakeCodexTransport(responses: [
            #"{"id":1,"result":{}}"#,
            #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":38,"windowDurationMins":300},"secondary":{"usedPercent":61,"windowDurationMins":10080}}}}"#
        ]))

        let snapshot = await CodexUsageProvider(cli: fixtureCLI(), client: client).refresh()

        XCTAssertEqual(snapshot.state, .ready)
        XCTAssertEqual(snapshot.windows.map(\.usedPercent), [38, 61])
    }

    func testCodexProviderRejectsResponseWithWrongJSONRPCVersion() async {
        let client = CodexAppServerClient(transport: FakeCodexTransport(responses: [
            #"{"jsonrpc":"2.0","id":1,"result":{}}"#,
            #"{"jsonrpc":"1.0","id":2,"result":{"rateLimits":{"primary":{"usedPercent":38}}}}"#
        ]))

        let snapshot = await CodexUsageProvider(cli: fixtureCLI(), client: client).refresh()

        XCTAssertEqual(snapshot.state, .invalidResponse)
        XCTAssertTrue(snapshot.windows.isEmpty)
    }

    func testSubprocessTransportAppliesOneFiveSecondDeadlineToTheEntireExchange() async {
        let start = Date(timeIntervalSince1970: 1_000)
        let clock = ControllableCodexClock(now: start)
        let session = ClockAdvancingCodexSession(clock: clock)
        let transport = SubprocessCodexTransport(session: session, clock: clock)

        let snapshot = await CodexUsageProvider(
            cli: fixtureCLI(),
            client: CodexAppServerClient(transport: transport)
        ).refresh()

        XCTAssertEqual(snapshot.state, .invalidResponse)
        XCTAssertTrue(snapshot.windows.isEmpty)
        XCTAssertEqual(session.requestIDs, [1])
        XCTAssertEqual(session.deadlines, [start.addingTimeInterval(5)])
        XCTAssertEqual(session.stopCount, 1)
    }

    private func fixtureCLI() -> CLIInstallation {
        CLIInstallation(
            product: .codex,
            executableURL: URL(fileURLWithPath: "/usr/local/bin/codex"),
            version: "0.132.0"
        )
    }
}

private actor FakeCodexTransport: CodexTransport {
    struct Request: Equatable, Sendable {
        let id: Int
        let method: String
        let params: Data?
    }

    private var responses: [String]
    private(set) var requests: [Request] = []

    init(responses: [String]) {
        self.responses = responses
    }

    func request(id: Int, method: String, params: Data?) async throws -> Data {
        requests.append(Request(id: id, method: method, params: params))
        return Data(responses.removeFirst().utf8)
    }
}

private final class ControllableCodexClock: @unchecked Sendable, CodexAppServerClock {
    private let lock = NSLock()
    private var date: Date

    init(now: Date) {
        date = now
    }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return date
    }

    func advance(by interval: TimeInterval) {
        lock.lock()
        date = date.addingTimeInterval(interval)
        lock.unlock()
    }
}

private final class ClockAdvancingCodexSession: @unchecked Sendable, CodexAppServerSession {
    private let lock = NSLock()
    private let clock: ControllableCodexClock
    private var recordedRequestIDs: [Int] = []
    private var recordedDeadlines: [Date] = []
    private var recordedStopCount = 0

    init(clock: ControllableCodexClock) {
        self.clock = clock
    }

    var requestIDs: [Int] {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequestIDs
    }

    var stopCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return recordedStopCount
    }

    var deadlines: [Date] {
        lock.lock()
        defer { lock.unlock() }
        return recordedDeadlines
    }

    func request(id: Int, method: String, params: Data?, deadline: Date) throws -> Data {
        lock.lock()
        recordedRequestIDs.append(id)
        recordedDeadlines.append(deadline)
        lock.unlock()

        if id == 1 {
            clock.advance(by: 5)
            return Data(#"{"jsonrpc":"2.0","id":1,"result":{}}"#.utf8)
        }
        return Data(#"{"jsonrpc":"2.0","id":2,"result":{"rateLimits":{"primary":{"usedPercent":38}}}}"#.utf8)
    }

    func stop() {
        lock.lock()
        recordedStopCount += 1
        lock.unlock()
    }
}
