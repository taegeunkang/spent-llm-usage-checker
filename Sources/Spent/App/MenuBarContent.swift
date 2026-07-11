import AppKit
import SwiftUI
import SpentCore

struct MenuBarContent: View {
    @ObservedObject var coordinator: UsageCoordinator
    let guide: ClaudeStatusLineGuide?
    let launchAtLogin: LaunchAtLoginService
    @State private var showingClaudeSetup = false
    @State private var launchAtLoginEnabled: Bool

    init(
        coordinator: UsageCoordinator,
        guide: ClaudeStatusLineGuide?,
        launchAtLogin: LaunchAtLoginService = LaunchAtLoginService()
    ) {
        self.coordinator = coordinator
        self.guide = guide
        self.launchAtLogin = launchAtLogin
        _launchAtLoginEnabled = State(initialValue: launchAtLogin.isEnabled)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(ProductID.allCases, id: \.self) { product in
                productSection(for: snapshot(for: product))
            }

            Divider()

            Toggle(
                "로그인 시 Spent 실행",
                isOn: Binding(
                    get: { launchAtLoginEnabled },
                    set: { enabled in
                        setLaunchAtLogin(enabled)
                    }
                )
            )

            HStack {
                Button("새로고침") {
                    Task { await coordinator.refreshAll() }
                }
                Spacer()
                Button("종료") {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding()
        .frame(minWidth: 300)
        .sheet(isPresented: $showingClaudeSetup) {
            if let guide {
                ClaudeSetupSheet(guide: guide)
            }
        }
    }

    @ViewBuilder
    private func productSection(for snapshot: UsageSnapshot) -> some View {
        let model = UsageDisplayModel(snapshot: snapshot)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ProductMark(model: model, size: 17)
                Text(model.accessibilityLabel)
                    .font(.headline)
                Spacer()
                Text(model.compactText)
                    .monospacedDigit()
            }

            if snapshot.windows.isEmpty {
                Text(statusMessage(for: snapshot.state))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(snapshot.windows.enumerated()), id: \.offset) { _, window in
                    HStack {
                        Text("\(UsageFormatter.windowLabel(minutes: window.durationMinutes)) \(window.usedPercent)%")
                        Spacer()
                        if let resetsAt = window.resetsAt {
                            Text("재설정 \(resetsAt.formatted(.dateTime.hour().minute()))")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline)
                }
            }

            if let observedAt = snapshot.observedAt {
                Text("마지막 보고 \(observedAt.formatted(.dateTime.hour().minute()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if snapshot.product == .claude, snapshot.state == .awaitingFirstResponse || snapshot.state == .existingStatusLine {
                Button("Claude 연동하기") {
                    showingClaudeSetup = true
                }
                .disabled(guide == nil)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func snapshot(for product: ProductID) -> UsageSnapshot {
        coordinator.snapshots[product] ?? UsageSnapshot(
            product: product,
            state: product == .claude ? .awaitingFirstResponse : .missingCLI
        )
    }

    private func statusMessage(for state: ProviderState) -> String {
        switch state {
        case .ready:
            "확인 불가"
        case .missingCLI:
            "설치되지 않음"
        case .signedOut:
            "CLI 로그인 필요"
        case .awaitingFirstResponse:
            "Claude에서 첫 요청 후 표시"
        case .existingStatusLine:
            "기존 status line 유지 — 안내에 따라 relay 추가"
        case .unsupported:
            "이 계정 유형의 제한 정보 없음"
        case .invalidResponse:
            "지원되지 않는 Codex 버전"
        case .stale:
            "갱신 필요"
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try launchAtLogin.setEnabled(enabled)
            launchAtLoginEnabled = launchAtLogin.isEnabled
        } catch {
            launchAtLoginEnabled = launchAtLogin.isEnabled
        }
    }
}

private struct ProductMark: View {
    let model: UsageDisplayModel
    let size: CGFloat

    var body: some View {
        Image(model.iconResourceName, bundle: .module)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityLabel(model.accessibilityLabel)
    }
}

struct MenuBarLabel: View {
    @ObservedObject var coordinator: UsageCoordinator

    var body: some View {
        HStack(spacing: 8) {
            ForEach(ProductID.allCases, id: \.self) { product in
                let snapshot = coordinator.snapshots[product] ?? UsageSnapshot(
                    product: product,
                    state: product == .claude ? .awaitingFirstResponse : .missingCLI
                )
                let model = UsageDisplayModel(snapshot: snapshot)
                HStack(spacing: 3) {
                    ProductMark(model: model, size: 14)
                    ViewThatFits(in: .horizontal) {
                        Text(model.compactText)
                        Text(nearestWindowText(for: snapshot))
                    }
                    .monospacedDigit()
                }
            }
        }
    }

    private func nearestWindowText(for snapshot: UsageSnapshot) -> String {
        guard snapshot.state == .ready, let window = snapshot.windows.first else {
            return UsageFormatter.menuText(for: snapshot)
        }
        return "\(UsageFormatter.windowLabel(minutes: window.durationMinutes)) \(window.usedPercent)%"
    }
}

private struct ClaudeSetupSheet: View {
    let guide: ClaudeStatusLineGuide

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Claude 연동하기")
                .font(.headline)
            Text(guide.instruction(for: .standaloneStatusLine))
                .textSelection(.enabled)
            Text("명령을 직접 설정에 추가하세요. Spent는 설정 파일을 수정하지 않으며, 유효한 relay 스냅샷이 기록될 때까지 연동 완료를 표시하지 않습니다.")
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("명령 복사 및 settings 열기") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(guide.command, forType: .string)
                    NSWorkspace.shared.open(guide.settingsURL)
                }
            }
        }
        .padding()
        .frame(width: 440)
    }
}
