import SwiftUI

#if SWIFT_PACKAGE
import SpentCore
#endif

enum SpentSettingsWindow {
    static let id = "spent-settings"
    static let width: CGFloat = 400
    static let height: CGFloat = 420
}

struct SpentSettingsWindowContent: View {
    @ObservedObject var coordinator: UsageCoordinator
    let launchAtLogin: LaunchAtLoginService
    @AppStorage(MenuBarUsageSettings.showCodexUsageKey) private var showCodexUsage = false
    @AppStorage(MenuBarUsageSettings.showClaudeUsageKey) private var showClaudeUsage = false
    @Environment(\.dismiss) private var dismiss
    @State private var launchAtLoginEnabled: Bool

    init(
        coordinator: UsageCoordinator,
        launchAtLogin: LaunchAtLoginService = LaunchAtLoginService()
    ) {
        self.coordinator = coordinator
        self.launchAtLogin = launchAtLogin
        _launchAtLoginEnabled = State(initialValue: launchAtLogin.isEnabled)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("설정")
                .font(.headline)

            Form {
                Section("메뉴 바에 사용량 표시") {
                    Toggle("Codex", isOn: $showCodexUsage)
                    Toggle("Claude", isOn: $showClaudeUsage)
                }

                Section(LaunchAtLoginPresentation.sectionTitle) {
                    Toggle(
                        LaunchAtLoginPresentation.toggleLabel,
                        isOn: Binding(
                            get: { launchAtLoginEnabled },
                            set: { enabled in
                                setLaunchAtLogin(enabled)
                            }
                        )
                    )
                }

                Section("연동 상태") {
                    ConnectionStatusRow(
                        product: .codex,
                        snapshot: snapshot(for: .codex)
                    )
                    ConnectionStatusRow(
                        product: .claude,
                        snapshot: snapshot(for: .claude)
                    )
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("닫기") {
                    dismiss()
                }
            }
        }
        .padding()
        .frame(minWidth: SpentSettingsWindow.width, minHeight: SpentSettingsWindow.height)
    }

    private func snapshot(for product: ProductID) -> UsageSnapshot {
        coordinator.snapshots[product] ?? UsageSnapshot(
            product: product,
            state: product == .claude ? .awaitingFirstResponse : .missingCLI
        )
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

private struct ConnectionStatusRow: View {
    let product: ProductID
    let snapshot: UsageSnapshot

    var body: some View {
        let connected = MenuBarUsageDisplay.isConnected(snapshot)
        HStack {
            Text(product == .codex ? "Codex" : "Claude")
            Spacer()
            Image(systemName: connected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(connected ? .green : .secondary)
            Text(connected ? "연동됨" : "연동 안 됨")
                .foregroundStyle(.secondary)
        }
    }
}
