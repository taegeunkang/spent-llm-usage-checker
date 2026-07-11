import AppKit
import Darwin
import Foundation

#if SWIFT_PACKAGE
import SpentCore
#endif

@MainActor
final class SpentAppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let coordinator: UsageCoordinator
    let launchAtLogin = LaunchAtLoginService()
    @Published private(set) var guide: ClaudeStatusLineGuide?

    private let snapshotStore: UsageSnapshotFileStore
    private let codexProvider: DeferredCodexUsageProvider
    private var watcher: ClaudeUsageFileWatcher?

    override init() {
        let snapshotStore = UsageSnapshotFileStore()
        let codexProvider = DeferredCodexUsageProvider()
        self.snapshotStore = snapshotStore
        self.codexProvider = codexProvider
        coordinator = UsageCoordinator(
            codexProvider: codexProvider,
            claudeSource: snapshotStore,
            initialSnapshots: [
                .claude: UsageSnapshot(product: .claude, state: .missingCLI)
            ]
        )
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if SWIFT_PACKAGE
        applySpentApplicationIcon()
        #endif
        NSApp.setActivationPolicy(.accessory)

        try? FileManager.default.createDirectory(
            at: snapshotStore.url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        if let relayURL = installRelayIfAvailable() {
            guide = ClaudeStatusLineGuide(relayURL: relayURL)
        }

        watcher = ClaudeUsageFileWatcher(snapshotURL: snapshotStore.url) { [weak coordinator] in
            Task { await coordinator?.refreshClaude() }
        }
        watcher?.start()

        Task { [weak self] in
            guard let self else { return }
            let installations = (try? await CLIResolver().resolve()) ?? [:]
            codexProvider.set(installations[.codex])
            coordinator.setClaudeNoSnapshotState(
                ClaudeStatusLineGuide.detectedState(
                    claudeCLIAvailable: installations[.claude] != nil
                )
            )
            await coordinator.refreshAll()
            coordinator.start()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        watcher?.stop()
        coordinator.stop()
    }

    func showSettingsInDock() {
        NSApp.setActivationPolicy(.regular)
        #if SWIFT_PACKAGE
        applySpentApplicationIcon()
        applySpentDockTileIcon()
        #endif
        NSApp.activate(ignoringOtherApps: true)
    }

    func returnToMenuBarOnly() {
        #if SWIFT_PACKAGE
        NSApp.dockTile.contentView = nil
        NSApp.dockTile.display()
        #endif
        NSApp.setActivationPolicy(.accessory)
    }

    func applySpentApplicationIcon() {
        guard let icon = spentApplicationIcon() else {
            return
        }
        NSApp.applicationIconImage = icon
    }

    private func applySpentDockTileIcon() {
        guard let icon = spentApplicationIcon() else {
            return
        }
        let imageView = NSImageView(
            frame: NSRect(x: 0, y: 0, width: 128, height: 128)
        )
        imageView.image = icon
        imageView.imageAlignment = .alignCenter
        imageView.imageScaling = .scaleProportionallyUpOrDown
        NSApp.dockTile.contentView = imageView
        NSApp.dockTile.display()
    }

    private func spentApplicationIcon() -> NSImage? {
        ProductImageLoader.image(
            named: SpentBranding.logoResourceName,
            extension: "png"
        )
    }

    private func installRelayIfAvailable() -> URL? {
        let destination = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/Spent/bin", directoryHint: .isDirectory)
            .appending(path: "SpentRelay")

        if FileManager.default.fileExists(atPath: destination.path) {
            return destination
        }

        let executableDirectory = URL(fileURLWithPath: CommandLine.arguments[0])
            .deletingLastPathComponent()
        let candidates = [
            Bundle.main.url(forResource: "SpentRelay", withExtension: nil),
            executableDirectory.appending(path: "SpentRelay")
        ].compactMap { $0 }
        guard let source = candidates.first(where: {
            FileManager.default.isExecutableFile(atPath: $0.path)
        }) else {
            return nil
        }

        do {
            try FileManager.default.createDirectory(
                at: destination.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try FileManager.default.copyItem(at: source, to: destination)
            guard chmod(destination.path, 0o755) == 0 else {
                try? FileManager.default.removeItem(at: destination)
                return nil
            }
            return destination
        } catch {
            return nil
        }
    }
}

private final class DeferredCodexUsageProvider: @unchecked Sendable, UsageProviding {
    let product: ProductID = .codex
    private let lock = NSLock()
    private var installation: CLIInstallation?

    func set(_ installation: CLIInstallation?) {
        lock.lock()
        self.installation = installation
        lock.unlock()
    }

    func refresh() async -> UsageSnapshot {
        let installation = currentInstallation()

        guard let installation else {
            return UsageSnapshot(product: .codex, state: .missingCLI)
        }
        return await CodexUsageProvider(cli: installation).refresh()
    }

    private func currentInstallation() -> CLIInstallation? {
        lock.lock()
        let installation = self.installation
        lock.unlock()
        return installation
    }
}
