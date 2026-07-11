import Foundation
import XCTest
@testable import SpentCore

final class CodexAppServerClientTests: XCTestCase {
    func testCodexProviderMapsPrimaryAndSecondaryWindows() async {
        let transport = FakeCodexTransport(responses: [
            #"{"id":1,"result":{"userAgent":"codex"}}"#,
            #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":38,"resetsAt":1784000000,"windowDurationMins":300},"secondary":{"usedPercent":61,"resetsAt":1784100000,"windowDurationMins":10080}}}}"#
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
            #"{"id":1,"result":{}}"#,
            #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":101}}}}"#
        ]))

        let snapshot = await CodexUsageProvider(cli: fixtureCLI(), client: client).refresh()

        XCTAssertEqual(snapshot.state, .invalidResponse)
        XCTAssertTrue(snapshot.windows.isEmpty)
        XCTAssertNil(snapshot.observedAt)
    }

    func testClientSendsInitializeThenRateLimitRequestWithRequiredParameters() async throws {
        let transport = FakeCodexTransport(responses: [
            #"{"id":1,"result":{}}"#,
            #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":0}}}}"#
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
            #"{"id":1,"result":{}}"#,
            #"{"id":2,"result":{}}"#
        ]))

        let snapshot = await CodexUsageProvider(cli: fixtureCLI(), client: client).refresh()

        XCTAssertEqual(snapshot.state, .invalidResponse)
        XCTAssertTrue(snapshot.windows.isEmpty)
    }

    func testCodexProviderRejectsNonpositiveDurationAndNonintegerReset() async {
        let client = CodexAppServerClient(transport: FakeCodexTransport(responses: [
            #"{"id":1,"result":{}}"#,
            #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":38,"windowDurationMins":0},"secondary":{"usedPercent":61,"resetsAt":1784100000.5}}}}"#
        ]))

        let snapshot = await CodexUsageProvider(cli: fixtureCLI(), client: client).refresh()

        XCTAssertEqual(snapshot.state, .invalidResponse)
        XCTAssertTrue(snapshot.windows.isEmpty)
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
