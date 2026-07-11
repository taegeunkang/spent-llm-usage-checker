import Foundation

public enum ClaudeUsageRelayError: Error, Equatable {
    case inputTooLarge
    case invalidInput
}

public struct ClaudeUsageRelay {
    public static let maximumInputBytes = 65_536

    private let store: UsageSnapshotFileStore
    private let now: () -> Date

    public init(store: UsageSnapshotFileStore, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.now = now
    }

    public func consume(_ data: Data) throws {
        guard data.count <= Self.maximumInputBytes else {
            throw ClaudeUsageRelayError.inputTooLarge
        }

        guard let input = try? JSONDecoder().decode(ClaudeStatusLineInput.self, from: data) else {
            throw ClaudeUsageRelayError.invalidInput
        }

        let windows = try [
            mappedWindow(input.rate_limits?.five_hour, durationMinutes: 300),
            mappedWindow(input.rate_limits?.seven_day, durationMinutes: 10_080)
        ].compactMap { $0 }
        guard !windows.isEmpty else {
            throw ClaudeUsageRelayError.invalidInput
        }
        try store.saveClaudeSnapshot(observedAt: now(), windows: windows)
    }

    private func mappedWindow(
        _ input: ClaudeStatusLineInput.RateLimits.Window?,
        durationMinutes: Int
    ) throws -> StoredClaudeWindow? {
        guard let usedPercentage = input?.used_percentage else {
            return nil
        }
        guard usedPercentage.isFinite, (0 ... 100).contains(usedPercentage) else {
            throw ClaudeUsageRelayError.invalidInput
        }

        return StoredClaudeWindow(
            durationMinutes: durationMinutes,
            usedPercent: Int(usedPercentage.rounded(.toNearestOrAwayFromZero)),
            resetsAt: input?.resets_at
        )
    }
}

private struct ClaudeStatusLineInput: Decodable {
    struct RateLimits: Decodable {
        struct Window: Decodable {
            let used_percentage: Double?
            let resets_at: Int64?
        }

        let five_hour: Window?
        let seven_day: Window?
    }

    let rate_limits: RateLimits?
}
