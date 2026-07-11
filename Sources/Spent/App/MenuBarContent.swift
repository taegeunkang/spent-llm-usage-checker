import AppKit
import SwiftUI
import SpentCore

enum SpentBranding {
    static let logoResourceName = "spent_logo"
    static let menuBarLogoResourceName = "spent_menu_template"
    static let menuBarIconPointSize: CGFloat = 16
}

enum ProductImageLoader {
    static func image(named name: String, extension fileExtension: String) -> NSImage? {
        guard let url = Bundle.module.url(forResource: name, withExtension: fileExtension) else {
            return nil
        }
        return NSImage(contentsOf: url)
    }
}

struct MenuBarContent: View {
    @ObservedObject var coordinator: UsageCoordinator
    let guide: ClaudeStatusLineGuide?
    let launchAtLogin: LaunchAtLoginService
    @State private var showingClaudeSetup = false
    @State private var claudeSetupInstruction: String?
    @State private var showingSettings = false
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
            HStack(spacing: 8) {
                BundledImage(name: SpentBranding.logoResourceName, fileExtension: "png")
                    .scaledToFit()
                    .frame(width: 28, height: 28)
                    .accessibilityLabel("Spent")
                Text("Spent")
                    .font(.headline)
            }

            ForEach(visibleProducts, id: \.self) { product in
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
                Button("설정") {
                    showingSettings = true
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
            if let guide, let claudeSetupInstruction {
                ClaudeSetupSheet(guide: guide, instruction: claudeSetupInstruction)
            }
        }
        .sheet(isPresented: $showingSettings) {
            MenuBarSettingsSheet(coordinator: coordinator)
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

            if model.showsUsageDetails {
                ForEach(Array(snapshot.windows.enumerated()), id: \.offset) { _, window in
                    HStack {
                        Text(
                            "\(UsageFormatter.windowLabel(minutes: window.durationMinutes)) \(UsageFormatter.remainingPercentText(usedPercent: window.usedPercent))"
                        )
                        Spacer()
                        if let resetsAt = window.resetsAt {
                            Text("재설정 \(resetsAt.formatted(.dateTime.hour().minute()))")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline)
                }
            } else {
                Text(model.statusText)
                    .foregroundStyle(.secondary)
            }

            if let observedAt = snapshot.observedAt {
                Text("마지막 보고 \(observedAt.formatted(.dateTime.hour().minute()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if snapshot.product == .claude, snapshot.state == .awaitingFirstResponse || snapshot.state == .existingStatusLine {
                Button("Claude 연동하기") {
                    if let guide {
                        claudeSetupInstruction = model.claudeSetupInstruction(using: guide)
                    }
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

    private var visibleProducts: [ProductID] {
        ProductID.allCases.filter {
            UsageDisplayModel(snapshot: snapshot(for: $0)).isVisibleInMenu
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
        BundledImage(
            name: model.iconResourceName,
            fileExtension: model.iconResourceName == "claude" ? "webp" : "png"
        )
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityLabel(model.accessibilityLabel)
    }
}

private struct BundledImage: View {
    let name: String
    let fileExtension: String

    var body: some View {
        if let image = ProductImageLoader.image(named: name, extension: fileExtension) {
            Image(nsImage: image).resizable()
        } else {
            Image(systemName: "photo").resizable()
        }
    }
}

struct MenuBarLabel: View {
    @ObservedObject var coordinator: UsageCoordinator
    @AppStorage(MenuBarUsageSettings.showCodexUsageKey) private var showCodexUsage = false
    @AppStorage(MenuBarUsageSettings.showClaudeUsageKey) private var showClaudeUsage = false

    var body: some View {
        if showsUsageText {
            if usageEntries.isEmpty {
                SpentMenuBarMark()
            } else {
                HStack(spacing: 8) {
                    ForEach(usageEntries, id: \.self) { entry in
                        Text(entry)
                            .monospacedDigit()
                    }
                }
            }
        } else {
            HStack(spacing: 8) {
                SpentMenuBarMark()

                ForEach(visibleProducts, id: \.self) { product in
                    let snapshot = snapshot(for: product)
                    let model = UsageDisplayModel(snapshot: snapshot)
                    HStack(spacing: 3) {
                        MenuBarProductMark(model: model, size: 14)
                        ViewThatFits(in: .horizontal) {
                            Text(model.compactText)
                            Text(nearestWindowText(for: snapshot))
                        }
                        .monospacedDigit()
                    }
                }
            }
        }
    }

    private var showsUsageText: Bool {
        showCodexUsage || showClaudeUsage
    }

    private var usageEntries: [String] {
        MenuBarUsageDisplay.entries(
            snapshots: coordinator.snapshots,
            selected: selectedProducts
        )
    }

    private var selectedProducts: [ProductID] {
        var products: [ProductID] = []
        if showCodexUsage {
            products.append(.codex)
        }
        if showClaudeUsage {
            products.append(.claude)
        }
        return products
    }

    private func nearestWindowText(for snapshot: UsageSnapshot) -> String {
        guard snapshot.state == .ready, let window = snapshot.windows.first else {
            return UsageFormatter.menuText(for: snapshot)
        }
        return "\(UsageFormatter.windowLabel(minutes: window.durationMinutes)) \(UsageFormatter.remainingPercentText(usedPercent: window.usedPercent))"
    }

    private func snapshot(for product: ProductID) -> UsageSnapshot {
        coordinator.snapshots[product] ?? UsageSnapshot(
            product: product,
            state: product == .claude ? .awaitingFirstResponse : .missingCLI
        )
    }

    private var visibleProducts: [ProductID] {
        ProductID.allCases.filter {
            UsageDisplayModel(snapshot: snapshot(for: $0)).isVisibleInMenu
        }
    }
}

private struct SpentMenuBarMark: View {
    var body: some View {
        BundledImage(name: SpentBranding.menuBarLogoResourceName, fileExtension: "png")
            .scaledToFit()
            .frame(
                width: SpentBranding.menuBarIconPointSize,
                height: SpentBranding.menuBarIconPointSize
            )
            .clipped()
            .fixedSize()
            .accessibilityLabel("Spent")
    }
}

private struct MenuBarProductMark: View {
    let model: UsageDisplayModel
    let size: CGFloat

    var body: some View {
        BundledImage(name: model.menuBarIconResourceName, fileExtension: "png")
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityLabel(model.accessibilityLabel)
    }
}

private struct ClaudeSetupSheet: View {
    let guide: ClaudeStatusLineGuide
    let instruction: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Claude 연동하기")
                .font(.headline)
            Text(instruction)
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

private struct MenuBarSettingsSheet: View {
    @ObservedObject var coordinator: UsageCoordinator
    @AppStorage(MenuBarUsageSettings.showCodexUsageKey) private var showCodexUsage = false
    @AppStorage(MenuBarUsageSettings.showClaudeUsageKey) private var showClaudeUsage = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("설정")
                .font(.headline)

            Form {
                Section("메뉴 바에 사용량 표시") {
                    Toggle("Codex", isOn: $showCodexUsage)
                    Toggle("Claude", isOn: $showClaudeUsage)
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
                Button("완료") {
                    dismiss()
                }
            }
        }
        .padding()
        .frame(width: 340)
    }

    private func snapshot(for product: ProductID) -> UsageSnapshot {
        coordinator.snapshots[product] ?? UsageSnapshot(
            product: product,
            state: product == .claude ? .awaitingFirstResponse : .missingCLI
        )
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
