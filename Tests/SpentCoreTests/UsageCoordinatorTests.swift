import Foundation
import XCTest
@testable import SpentCore

@MainActor
final class UsageCoordinatorTests: XCTestCase {
    func testDefaultRefreshIntervalIsThirtySeconds() {
        XCTAssertEqual(UsageCoordinator.defaultRefreshInterval, 30)
    }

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

    func testPeriodicRefreshMarksClaudeStaleWhenRelaySnapshotStopsArriving() async throws {
        let source = FirstSnapshotThenNilClaudeSource(
            snapshot: UsageSnapshot(
                product: .claude,
                observedAt: Date(timeIntervalSince1970: 0),
                state: .ready
            )
        )
        let now = AdvancingDateProvider(dates: [
            Date(timeIntervalSince1970: 0),
            Date(timeIntervalSince1970: 601)
        ])
        let coordinator = UsageCoordinator(
            codexProvider: FakeUsageProvider.missing,
            claudeSource: source,
            now: now.current,
            codexTTL: 60,
            claudeTTL: 600,
            refreshInterval: 0.01
        )

        coordinator.start()
        try await Task.sleep(for: .milliseconds(30))
        coordinator.stop()

        XCTAssertEqual(coordinator.snapshots[.claude]?.state, .stale)
    }

    func testCoordinatorUsesConfiguredNoSnapshotState() async {
        let coordinator = UsageCoordinator(
            codexProvider: FakeUsageProvider.missing,
            claudeSource: FakeClaudeSnapshotSource(snapshot: nil),
            initialSnapshots: [
                .claude: UsageSnapshot(product: .claude, state: .awaitingFirstResponse)
            ]
        )

        await coordinator.refreshClaude()

        XCTAssertEqual(coordinator.snapshots[.claude]?.state, .awaitingFirstResponse)

        coordinator.setClaudeNoSnapshotState(.missingCLI)
        await coordinator.refreshClaude()

        XCTAssertEqual(coordinator.snapshots[.claude]?.state, .missingCLI)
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

    func testCoordinatorMarksExpiredClaudeSnapshotStaleWhenRelayReadFails() async {
        let readyClaude = UsageSnapshot(
            product: .claude,
            observedAt: Date(timeIntervalSince1970: 0),
            windows: [UsageWindow(durationMinutes: 300, usedPercent: 22, resetsAt: nil)],
            state: .ready
        )
        let coordinator = UsageCoordinator(
            codexProvider: FakeUsageProvider.missing,
            claudeSource: FakeClaudeSnapshotSource(error: SourceError.failed),
            initialSnapshots: [.claude: readyClaude],
            now: { Date(timeIntervalSince1970: 601) },
            claudeTTL: 600
        )

        await coordinator.refreshClaude()

        XCTAssertEqual(coordinator.snapshots[.claude]?.state, .stale)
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

    func testStopPreventsStartedRefreshFromPublishingAfterward() async {
        let controller = DelayedRefreshController()
        let coordinator = UsageCoordinator(
            codexProvider: DelayedUsageProvider(controller: controller),
            claudeSource: FakeClaudeSnapshotSource(snapshot: nil)
        )

        coordinator.start()
        await controller.waitForRefresh(number: 1)

        coordinator.stop()
        await controller.resolve(
            refresh: 1,
            with: UsageSnapshot(product: .codex, state: .invalidResponse)
        )
        await Task.yield()

        XCTAssertNil(coordinator.snapshots[.codex])
    }

    func testNewerStartedRefreshWinsWhenCompletionsAreReversed() async {
        let controller = DelayedRefreshController()
        let coordinator = UsageCoordinator(
            codexProvider: DelayedUsageProvider(controller: controller),
            claudeSource: FakeClaudeSnapshotSource(snapshot: nil)
        )

        let firstRefresh = Task {
            await coordinator.refreshCodex()
        }
        await controller.waitForRefresh(number: 1)

        let secondRefresh = Task {
            await coordinator.refreshCodex()
        }
        await controller.waitForRefresh(number: 2)

        let newer = UsageSnapshot(
            product: .codex,
            windows: [UsageWindow(durationMinutes: 300, usedPercent: 80, resetsAt: nil)],
            state: .ready
        )
        let older = UsageSnapshot(
            product: .codex,
            windows: [UsageWindow(durationMinutes: 300, usedPercent: 10, resetsAt: nil)],
            state: .ready
        )
        await controller.resolve(refresh: 2, with: newer)
        await secondRefresh.value
        await controller.resolve(refresh: 1, with: older)
        await firstRefresh.value

        XCTAssertEqual(coordinator.snapshots[.codex], newer)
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

private final class FirstSnapshotThenNilClaudeSource: @unchecked Sendable, ClaudeSnapshotReading {
    private let lock = NSLock()
    private var snapshot: UsageSnapshot?

    init(snapshot: UsageSnapshot) {
        self.snapshot = snapshot
    }

    func load() throws -> UsageSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        defer { snapshot = nil }
        return snapshot
    }
}

private final class AdvancingDateProvider: @unchecked Sendable {
    private let lock = NSLock()
    private var dates: [Date]

    init(dates: [Date]) {
        self.dates = dates
    }

    func current() -> Date {
        lock.lock()
        defer { lock.unlock() }
        if dates.count > 1 {
            return dates.removeFirst()
        }
        return dates[0]
    }
}

private struct DelayedUsageProvider: UsageProviding {
    let product: ProductID = .codex
    let controller: DelayedRefreshController

    func refresh() async -> UsageSnapshot {
        await controller.nextSnapshot()
    }
}

private actor DelayedRefreshController {
    private var startedRefreshes = 0
    private var pendingSnapshots: [Int: CheckedContinuation<UsageSnapshot, Never>] = [:]
    private var startWaiters: [(number: Int, continuation: CheckedContinuation<Void, Never>)] = []

    func nextSnapshot() async -> UsageSnapshot {
        startedRefreshes += 1
        let refresh = startedRefreshes
        resumeStartWaiters()

        return await withCheckedContinuation { continuation in
            pendingSnapshots[refresh] = continuation
        }
    }

    func waitForRefresh(number: Int) async {
        guard startedRefreshes < number else {
            return
        }

        await withCheckedContinuation { continuation in
            startWaiters.append((number, continuation))
        }
    }

    func resolve(refresh: Int, with snapshot: UsageSnapshot) {
        pendingSnapshots.removeValue(forKey: refresh)?.resume(returning: snapshot)
    }

    private func resumeStartWaiters() {
        let readyWaiters = startWaiters.filter { $0.number <= startedRefreshes }
        startWaiters.removeAll { $0.number <= startedRefreshes }
        readyWaiters.forEach { $0.continuation.resume() }
    }
}
