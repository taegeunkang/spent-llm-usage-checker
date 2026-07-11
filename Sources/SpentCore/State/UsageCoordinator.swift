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
public final class UsageCoordinator {
    @Published public private(set) var snapshots: [ProductID: UsageSnapshot]

    private let codexProvider: any UsageProviding
    private let claudeSource: any ClaudeSnapshotReading
    private let now: @Sendable () -> Date
    private let codexTTL: TimeInterval
    private let claudeTTL: TimeInterval
    private var refreshTask: Task<Void, Never>?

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

        refreshTask = Task { [weak self] in
            await self?.refreshAll()

            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 60_000_000_000)
                } catch {
                    return
                }

                guard !Task.isCancelled else {
                    return
                }
                await self?.refreshCodex()
            }
        }
    }

    public func stop() {
        refreshTask?.cancel()
        refreshTask = nil
    }

    public func refreshAll() async {
        await refreshCodex()
        await refreshClaude()
    }

    public func refreshCodex() async {
        let snapshot = await codexProvider.refresh()
        snapshots[.codex] = snapshotByMarkingStaleIfNeeded(
            snapshot,
            product: .codex,
            ttl: codexTTL
        )
    }

    public func refreshClaude() async {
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
