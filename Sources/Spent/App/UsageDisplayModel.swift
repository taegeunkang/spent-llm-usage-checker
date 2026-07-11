import SpentCore

struct UsageDisplayModel {
    let snapshot: UsageSnapshot

    var iconResourceName: String {
        switch snapshot.product {
        case .codex:
            "codex-mark"
        case .claude:
            "claude-mark"
        }
    }

    var accessibilityLabel: String {
        switch snapshot.product {
        case .codex:
            "Codex 사용량"
        case .claude:
            "Claude Code 사용량"
        }
    }

    var compactText: String {
        UsageFormatter.menuText(for: snapshot)
    }
}
