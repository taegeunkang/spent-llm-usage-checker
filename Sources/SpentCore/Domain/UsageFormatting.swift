import Foundation

public enum UsageFormatter {
    public static func remainingPercentText(usedPercent: Int) -> String {
        "\(100 - usedPercent)% 남음"
    }

    public static func windowLabel(minutes: Int?) -> String {
        switch minutes {
        case 300:
            "5h"
        case 10_080:
            "7d"
        case let value?:
            "\(value)분"
        case nil:
            "제한"
        }
    }

    public static func menuText(for snapshot: UsageSnapshot) -> String {
        guard snapshot.state == .ready else {
            return snapshot.state == .stale ? "갱신 필요" : "—"
        }

        return snapshot.windows
            .map {
                "\(windowLabel(minutes: $0.durationMinutes)) \(remainingPercentText(usedPercent: $0.usedPercent))"
            }
            .joined(separator: " · ")
    }
}
