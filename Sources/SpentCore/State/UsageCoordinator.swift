import Combine
import Foundation

public protocol ClaudeSnapshotReading: Sendable {
    func load() throws -> UsageSnapshot?
}

extension UsageSnapshotFileStore: ClaudeSnapshotReading {
    public func load() throws -> UsageSnapshot? {
        try loadClaudeSnapshot()
    }
}

@MainActor
public final class UsageCoordinator: ObservableObject {
    @Published public private(set) var snapshots: [ProductID: UsageSnapshot]

    private let codexProvider: any UsageProviding
    private let claudeSource: any ClaudeSnapshotReading
    private let now: @Sendable () -> Date
    private let codexTTL: TimeInterval
    private let claudeTTL: TimeInterval
    private var refreshTask: Task<Void, Never>?
    private var codexRefreshGeneration: UInt64 = 0
    private var scheduledRefreshGeneration: UInt64 = 0

    public init(
        codexProvider: any UsageProviding,
        claudeSource: any ClaudeSnapshotReading,
        initialSnapshots: [ProductID: UsageSnapshot] = [:],
        now: @escaping @Sendable () -> Date = Date.init,
        codexTTL: TimeInterval = 60,
        claudeTTL: TimeInterval = 600
    ) {
        self.codexProvider = codexProvider
        self.claudeSource = claudeSource
        snapshots = initialSnapshots
        self.now = now
        self.codexTTL = codexTTL
        self.claudeTTL = claudeTTL
    }

    public func start() {
        guard refreshTask == nil else {
            return
        }

        scheduledRefreshGeneration &+= 1
        let generation = scheduledRefreshGeneration
        refreshTask = Task { [weak self] in
            await self?.refreshAll(scheduledRefreshGeneration: generation)

            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 60_000_000_000)
                } catch {
                    return
                }

                guard !Task.isCancelled else {
                    return
                }
                await self?.refreshCodex(scheduledRefreshGeneration: generation)
            }
        }
    }

    public func stop() {
        refreshTask?.cancel()
        refreshTask = nil
        scheduledRefreshGeneration &+= 1
    }

    public func refreshAll() async {
        await refreshAll(scheduledRefreshGeneration: nil)
    }

    public func refreshCodex() async {
        await refreshCodex(scheduledRefreshGeneration: nil)
    }

    public func refreshClaude() async {
        refreshClaude(scheduledRefreshGeneration: nil)
    }

    private func refreshAll(scheduledRefreshGeneration: UInt64?) async {
        await refreshCodex(scheduledRefreshGeneration: scheduledRefreshGeneration)
        guard isCurrentScheduledRefresh(scheduledRefreshGeneration) else {
            return
        }
        refreshClaude(scheduledRefreshGeneration: scheduledRefreshGeneration)
    }

    private func refreshCodex(scheduledRefreshGeneration: UInt64?) async {
        codexRefreshGeneration &+= 1
        let generation = codexRefreshGeneration
        let snapshot = await codexProvider.refresh()
        guard generation == codexRefreshGeneration,
              isCurrentScheduledRefresh(scheduledRefreshGeneration) else {
            return
        }
        snapshots[.codex] = snapshotByMarkingStaleIfNeeded(
            snapshot,
            product: .codex,
            ttl: codexTTL
        )
    }

    private func refreshClaude(scheduledRefreshGeneration: UInt64?) {
        guard isCurrentScheduledRefresh(scheduledRefreshGeneration) else {
            return
        }

        do {
            guard let snapshot = try claudeSource.load() else {
                preserveSetupStateOrAwaitFirstResponse()
                return
            }

            snapshots[.claude] = snapshotByMarkingStaleIfNeeded(
                snapshot,
                product: .claude,
                ttl: claudeTTL
            )
        } catch {
            // Keep the last known Claude snapshot until a relay snapshot can be read again.
        }
    }

    private func isCurrentScheduledRefresh(_ generation: UInt64?) -> Bool {
        generation.map { $0 == scheduledRefreshGeneration } ?? true
    }

    private func preserveSetupStateOrAwaitFirstResponse() {
        guard let current = snapshots[.claude],
              current.state == .awaitingFirstResponse || current.state == .existingStatusLine else {
            snapshots[.claude] = UsageSnapshot(product: .claude, state: .awaitingFirstResponse)
            return
        }
        snapshots[.claude] = current
    }

    private func snapshotByMarkingStaleIfNeeded(
        _ snapshot: UsageSnapshot,
        product: ProductID,
        ttl: TimeInterval
    ) -> UsageSnapshot {
        let state: ProviderState
        if snapshot.state == .ready,
           let observedAt = snapshot.observedAt,
           now().timeIntervalSince(observedAt) > ttl {
            state = .stale
        } else {
            state = snapshot.state
        }

        return UsageSnapshot(
            product: product,
            cliVersion: snapshot.cliVersion,
            observedAt: snapshot.observedAt,
            windows: snapshot.windows,
            state: state
        )
    }
}
