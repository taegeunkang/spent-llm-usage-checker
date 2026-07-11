import SpentCore

struct UsageDisplayModel {
    let snapshot: UsageSnapshot

    var iconResourceName: String {
        switch snapshot.product {
        case .codex:
            "gpt"
        case .claude:
            "claude"
        }
    }

    var menuBarIconResourceName: String {
        switch snapshot.product {
        case .codex:
            "gpt_menu_template"
        case .claude:
            "claude_menu_template"
        }
    }

    var accessibilityLabel: String {
        switch snapshot.product {
        case .codex:
            "Codex 남은 사용량"
        case .claude:
            "Claude 남은 사용량"
        }
    }

    var compactText: String {
        UsageFormatter.menuText(for: snapshot)
    }

    var showsUsageDetails: Bool {
        snapshot.state == .ready && !snapshot.windows.isEmpty
    }

    var isVisibleInMenu: Bool {
        guard snapshot.product == .claude else {
            return true
        }
        return !snapshot.windows.isEmpty && (snapshot.state == .ready || snapshot.state == .stale)
    }

    var statusText: String {
        switch snapshot.state {
        case .ready:
            "확인 불가"
        case .missingCLI:
            "설치되지 않음"
        case .signedOut:
            "CLI 로그인 필요"
        case .awaitingFirstResponse:
            "Claude에서 첫 요청 후 표시"
        case .existingStatusLine:
            "기존 Claude status line 사용 중 — 연동 안 함"
        case .unsupported:
            "이 계정 유형의 제한 정보 없음"
        case .invalidResponse:
            "지원되지 않는 Codex 버전"
        case .stale:
            "갱신 필요"
        }
    }

    func claudeSetupInstruction(using guide: ClaudeStatusLineGuide) -> String {
        let variant: ClaudeStatusLineGuide.Variant = snapshot.state == .existingStatusLine
            ? .existingCustomStatusLine
            : .standaloneStatusLine
        return guide.instruction(for: variant)
    }
}
