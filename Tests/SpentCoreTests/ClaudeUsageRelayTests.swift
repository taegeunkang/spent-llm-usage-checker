import Darwin
import Foundation
import XCTest
@testable import SpentCore

final class ClaudeUsageRelayTests: XCTestCase {
    func testRelayWritesProductLimitsAndObservedAtWithoutInputMetadata() throws {
        let store = UsageSnapshotFileStore(url: temporaryURL())
        let input = #"{"cwd":"/secret/project","transcript_path":"/secret/chat","rate_limits":{"five_hour":{"used_percentage":22,"resets_at":1784000000},"seven_day":{"used_percentage":47,"resets_at":1784100000}}}"#.data(using: .utf8)!

        try ClaudeUsageRelay(store: store, now: { Date(timeIntervalSince1970: 1_700_000_000) }).consume(input)

        let text = try String(contentsOf: store.url)
        XCTAssertFalse(text.contains("secret"))
        XCTAssertEqual(try store.loadClaudeSnapshot()?.windows.map(\.usedPercent), [22, 47])
        XCTAssertEqual(try store.loadClaudeSnapshot()?.windows.map(\.durationMinutes), [300, 10_080])
        XCTAssertEqual(try store.loadClaudeSnapshot()?.observedAt, Date(timeIntervalSince1970: 1_700_000_000))
        let stored = try JSONSerialization.jsonObject(with: Data(contentsOf: store.url)) as? [String: Any]
        XCTAssertEqual(stored?["product"] as? String, "claude")
        XCTAssertEqual(stored.map { Set($0.keys) }, ["observedAt", "product", "windows"])
    }

    func testRelayRoundsPercentagesAwayFromZeroAndSetsPrivatePermissions() throws {
        let store = UsageSnapshotFileStore(url: temporaryURL())
        let input = #"{"rate_limits":{"five_hour":{"used_percentage":22.5},"seven_day":{"used_percentage":46.5}}}"#.data(using: .utf8)!

        try ClaudeUsageRelay(store: store).consume(input)

        XCTAssertEqual(try store.loadClaudeSnapshot()?.windows.map(\.usedPercent), [23, 47])
        var metadata = stat()
        XCTAssertEqual(stat(store.url.path, &metadata), 0)
        XCTAssertEqual(metadata.st_mode & 0o777, 0o600)
    }

    func testRelayRejectsInvalidOrEmptyRateLimitsWithoutWritingInput() throws {
        let store = UsageSnapshotFileStore(url: temporaryURL())
        let input = #"{"cwd":"/secret/project","rate_limits":{"five_hour":{"used_percentage":101}}}"#.data(using: .utf8)!

        XCTAssertThrowsError(try ClaudeUsageRelay(store: store).consume(input))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.url.path))

        let emptyStore = UsageSnapshotFileStore(url: temporaryURL())
        XCTAssertThrowsError(try ClaudeUsageRelay(store: emptyStore).consume(Data(#"{"rate_limits":{}}"#.utf8)))
        XCTAssertFalse(FileManager.default.fileExists(atPath: emptyStore.url.path))

        let preexistingEmptyStore = UsageSnapshotFileStore(url: temporaryURL())
        try FileManager.default.createDirectory(
            at: preexistingEmptyStore.url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(#"{"product":"claude","observedAt":0,"windows":[]}"#.utf8)
            .write(to: preexistingEmptyStore.url)
        XCTAssertNil(try preexistingEmptyStore.loadClaudeSnapshot())
    }

    func testRelayRejectsInputLargerThan64KiB() throws {
        let store = UsageSnapshotFileStore(url: temporaryURL())
        let input = Data(repeating: 65, count: 65_537)

        XCTAssertThrowsError(try ClaudeUsageRelay(store: store).consume(input))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.url.path))
    }

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
            .appending(path: "claude-snapshot.json")
    }
}
