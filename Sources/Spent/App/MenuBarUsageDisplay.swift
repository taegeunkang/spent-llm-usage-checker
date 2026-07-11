#if SWIFT_PACKAGE
import SpentCore
#endif

enum MenuBarUsageSettings {
    static let showCodexUsageKey = "showCodexMenuBarUsage"
    static let showClaudeUsageKey = "showClaudeMenuBarUsage"
}

enum MenuBarUsageDisplay {
    static func entries(
        snapshots: [ProductID: UsageSnapshot],
        selected: [ProductID]
    ) -> [String] {
        ProductID.allCases.compactMap { product in
            guard selected.contains(product),
                  let snapshot = snapshots[product],
                  let remainingPercent = remainingFiveHourPercent(for: snapshot) else {
                return nil
            }
            return "\(productName(for: product)) - \(remainingPercent)%"
        }
    }

    static func isConnected(_ snapshot: UsageSnapshot) -> Bool {
        !snapshot.windows.isEmpty && (snapshot.state == .ready || snapshot.state == .stale)
    }

    private static func remainingFiveHourPercent(for snapshot: UsageSnapshot) -> Int? {
        guard snapshot.state == .ready,
              let fiveHour = snapshot.windows.first(where: { $0.durationMinutes == 300 }) else {
            return nil
        }
        if let sevenDay = snapshot.windows.first(where: { $0.durationMinutes == 10_080 }),
           sevenDay.usedPercent == 100 {
            return 0
        }
        return 100 - fiveHour.usedPercent
    }

    private static func productName(for product: ProductID) -> String {
        switch product {
        case .codex:
            "Codex"
        case .claude:
            "Claude"
        }
    }
}
