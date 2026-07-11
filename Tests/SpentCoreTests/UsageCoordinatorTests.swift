import Foundation
import XCTest
@testable import SpentCore

@MainActor
final class UsageCoordinatorTests: XCTestCase {
    func testCoordinatorKeepsClaudeWhenCodexFails() async {
        let codex = FakeUsageProvider(
            product: .codex,
            snapshot: UsageSnapshot(product: .codex, state: .invalidResponse)
        )
        let claude = FakeClaudeSnapshotSource(
            snapshot: UsageSnapshot(
                product: .claude,
                observedAt: .now,
                windows: [UsageWindow(durationMinutes: 300, usedPercent: 22, resetsAt: nil)],
                state: .ready
            )
        )
        let coordinator = UsageCoordinator(
            codexProvider: codex,
            claudeSource: claude,
            now: Date.init,
            codexTTL: 60,
            claudeTTL: 600
        )

        await coordinator.refreshAll()

        XCTAssertEqual(coordinator.snapshots[.codex]?.state, .invalidResponse)
        XCTAssertEqual(coordinator.snapshots[.claude]?.state, .ready)
    }

    func testCoordinatorMarksExpiredClaudeSnapshotStale() async {
        let source = FakeClaudeSnapshotSource(
            snapshot: UsageSnapshot(
                product: .claude,
                observedAt: Date(timeIntervalSince1970: 0),
                state: .ready
            )
        )
        let coordinator = UsageCoordinator(
            codexProvider: FakeUsageProvider.missing,
            claudeSource: source,
            now: { Date(timeIntervalSince1970: 601) },
            codexTTL: 60,
            claudeTTL: 600
        )

        await coordinator.refreshClaude()

        XCTAssertEqual(coordinator.snapshots[.claude]?.state, .stale)
    }

    func testCoordinatorKeepsAwaitingFirstResponseWhenRelayHasNoSnapshot() async {
        let coordinator = UsageCoordinator(
            codexProvider: FakeUsageProvider.missing,
            claudeSource: FakeClaudeSnapshotSource(snapshot: nil),
            initialSnapshots: [
                .claude: UsageSnapshot(product: .claude, state: .awaitingFirstResponse)
            ]
        )

        await coordinator.refreshClaude()

        XCTAssertEqual(coordinator.snapshots[.claude]?.state, .awaitingFirstResponse)
    }

    func testCoordinatorReplacesAwaitingFirstResponseWhenRelaySnapshotArrives() async {
        let coordinator = UsageCoordinator(
            codexProvider: FakeUsageProvider.missing,
            claudeSource: FakeClaudeSnapshotSource(
                snapshot: UsageSnapshot(
                    product: .claude,
                    observedAt: .now,
                    windows: [UsageWindow(durationMinutes: 300, usedPercent: 22, resetsAt: nil)],
                    state: .ready
                )
            ),
            initialSnapshots: [
                .claude: UsageSnapshot(product: .claude, state: .awaitingFirstResponse)
            ]
        )

        await coordinator.refreshClaude()

        XCTAssertEqual(coordinator.snapshots[.claude]?.state, .ready)
    }

    func testCoordinatorKeepsExistingStatusLineWhenRelayHasNoSnapshot() async {
        let coordinator = UsageCoordinator(
            codexProvider: FakeUsageProvider.missing,
            claudeSource: FakeClaudeSnapshotSource(snapshot: nil),
            initialSnapshots: [
                .claude: UsageSnapshot(product: .claude, state: .existingStatusLine)
            ]
        )

        await coordinator.refreshClaude()

        XCTAssertEqual(coordinator.snapshots[.claude]?.state, .existingStatusLine)
    }

    func testCoordinatorPreservesClaudeSnapshotWhenRelayReadFails() async {
        let readyClaude = UsageSnapshot(
            product: .claude,
            observedAt: .now,
            windows: [UsageWindow(durationMinutes: 300, usedPercent: 22, resetsAt: nil)],
            state: .ready
        )
        let coordinator = UsageCoordinator(
            codexProvider: FakeUsageProvider.missing,
            claudeSource: FakeClaudeSnapshotSource(error: SourceError.failed),
            initialSnapshots: [.claude: readyClaude]
        )

        await coordinator.refreshClaude()

        XCTAssertEqual(coordinator.snapshots[.claude], readyClaude)
    }

    func testCoordinatorMarksExpiredCodexSnapshotStale() async {
        let codex = FakeUsageProvider(
            product: .codex,
            snapshot: UsageSnapshot(
                product: .codex,
                observedAt: Date(timeIntervalSince1970: 0),
                state: .ready
            )
        )
        let coordinator = UsageCoordinator(
            codexProvider: codex,
            claudeSource: FakeClaudeSnapshotSource(snapshot: nil),
            now: { Date(timeIntervalSince1970: 61) },
            codexTTL: 60
        )

        await coordinator.refreshCodex()

        XCTAssertEqual(coordinator.snapshots[.codex]?.state, .stale)
    }
}

private struct FakeUsageProvider: UsageProviding {
    let product: ProductID
    let snapshot: UsageSnapshot

    func refresh() async -> UsageSnapshot {
        snapshot
    }

    static let missing = Self(
        product: .codex,
        snapshot: UsageSnapshot(product: .codex, state: .missingCLI)
    )
}

private struct FakeClaudeSnapshotSource: ClaudeSnapshotReading {
    let snapshot: UsageSnapshot?
    let error: Error?

    init(snapshot: UsageSnapshot?) {
        self.snapshot = snapshot
        error = nil
    }

    init(error: Error) {
        snapshot = nil
        self.error = error
    }

    func load() throws -> UsageSnapshot? {
        if let error {
            throw error
        }
        return snapshot
    }
}

private enum SourceError: Error {
    case failed
}
