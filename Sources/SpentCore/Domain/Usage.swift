import Foundation

public enum ProductID: String, Codable, CaseIterable, Sendable {
    case codex
    case claude
}

public struct UsageWindow: Codable, Equatable, Sendable {
    public let durationMinutes: Int?
    public let usedPercent: Int
    public let resetsAt: Date?

    public init(durationMinutes: Int?, usedPercent: Int, resetsAt: Date?) {
        self.durationMinutes = durationMinutes
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
    }
}

public enum ProviderState: Equatable, Sendable {
    case ready
    case missingCLI
    case signedOut
    case awaitingFirstResponse
    case existingStatusLine
    case unsupported
    case invalidResponse
    case stale
}

public struct UsageSnapshot: Equatable, Sendable {
    public let product: ProductID
    public let cliVersion: String?
    public let observedAt: Date?
    public let windows: [UsageWindow]
    public let state: ProviderState

    public init(
        product: ProductID,
        cliVersion: String? = nil,
        observedAt: Date? = nil,
        windows: [UsageWindow] = [],
        state: ProviderState
    ) {
        self.product = product
        self.cliVersion = cliVersion
        self.observedAt = observedAt
        self.windows = windows
        self.state = state
    }
}
