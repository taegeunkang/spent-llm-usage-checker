import AppKit
import XCTest
@testable import Spent
@testable import SpentCore

final class UsageDisplayModelTests: XCTestCase {
    @MainActor
    func testSettingsWindowTemporarilyUsesRegularActivationPolicy() {
        let application = NSApplication.shared
        let initialPolicy = application.activationPolicy()
        defer {
            application.setActivationPolicy(initialPolicy)
        }

        let delegate = SpentAppDelegate()
        delegate.showSettingsInDock()
        XCTAssertEqual(application.activationPolicy(), .regular)

        delegate.returnToMenuBarOnly()
        XCTAssertEqual(application.activationPolicy(), .accessory)
    }

    @MainActor
    func testAppDelegateUsesBundledSpentLogoForDockIcon() {
        let application = NSApplication.shared
        let previousIcon = application.applicationIconImage
        defer {
            application.applicationIconImage = previousIcon
        }

        let delegate = SpentAppDelegate()
        delegate.applySpentApplicationIcon()

        let expectedIcon = try! XCTUnwrap(
            ProductImageLoader.image(named: SpentBranding.logoResourceName, extension: "png")
        )
        let applicationIcon = try! XCTUnwrap(application.applicationIconImage)
        XCTAssertEqual(applicationIcon.size, expectedIcon.size)
    }

    @MainActor
    func testSettingsWindowUsesSpentLogoAsDockTileContent() throws {
        let application = NSApplication.shared
        let initialPolicy = application.activationPolicy()
        let previousContentView = application.dockTile.contentView
        defer {
            application.dockTile.contentView = previousContentView
            application.setActivationPolicy(initialPolicy)
        }

        let delegate = SpentAppDelegate()
        delegate.showSettingsInDock()

        let dockImageView = try XCTUnwrap(application.dockTile.contentView as? NSImageView)
        let expectedIcon = try XCTUnwrap(
            ProductImageLoader.image(named: SpentBranding.logoResourceName, extension: "png")
        )
        XCTAssertEqual(dockImageView.image?.size, expectedIcon.size)

        delegate.returnToMenuBarOnly()
        XCTAssertNil(application.dockTile.contentView)
    }

    func testSettingsWindowSizeShowsBothConnectionRowsWithoutScrolling() {
        XCTAssertEqual(SpentSettingsWindow.width, 400)
        XCTAssertEqual(SpentSettingsWindow.height, 420)
    }

    func testSpentBrandingUsesBundledLogoResource() {
        XCTAssertEqual(SpentBranding.logoResourceName, "spent_logo")
        XCTAssertEqual(SpentBranding.menuBarLogoResourceName, "spent_menu_template")
        XCTAssertEqual(SpentBranding.menuBarIconPointSize, 16)
    }

    func testLaunchAtLoginSettingsUsesRequestedKoreanCopy() {
        XCTAssertEqual(LaunchAtLoginPresentation.sectionTitle, "앱 실행")
        XCTAssertEqual(LaunchAtLoginPresentation.toggleLabel, "로그인 시 자동 실행")
        XCTAssertNotEqual(LaunchAtLoginPresentation.toggleLabel, "로그인 시 Spent 실행")
    }

    func testProductMarksLoadFromBundledImageFiles() {
        XCTAssertNotNil(ProductImageLoader.image(named: "gpt", extension: "png"))
        XCTAssertNotNil(ProductImageLoader.image(named: "claude", extension: "webp"))
    }

    func testReadyCodexUsesMarkAndBothRemainingWindows() {
        let snapshot = UsageSnapshot(
            product: .codex,
            observedAt: .now,
            windows: [
                UsageWindow(durationMinutes: 300, usedPercent: 38, resetsAt: nil),
                UsageWindow(durationMinutes: 10_080, usedPercent: 61, resetsAt: nil)
            ],
            state: .ready
        )

        let model = UsageDisplayModel(snapshot: snapshot)

        XCTAssertEqual(model.iconResourceName, "gpt")
        XCTAssertEqual(model.menuBarIconResourceName, "gpt_menu_template")
        XCTAssertEqual(model.accessibilityLabel, "Codex 남은 사용량")
        XCTAssertEqual(model.compactText, "5h 62% 남음 · 7d 39% 남음")
        XCTAssertTrue(model.isVisibleInMenu)
    }

    func testCodexWithoutReportedUsageIsNotVisible() {
        let model = UsageDisplayModel(
            snapshot: UsageSnapshot(product: .codex, state: .unsupported)
        )

        XCTAssertFalse(model.isVisibleInMenu)
    }

    func testStaleClaudeOmitsOldPercentage() {
        let model = UsageDisplayModel(
            snapshot: UsageSnapshot(
                product: .claude,
                observedAt: .now,
                windows: [
                    UsageWindow(
                        durationMinutes: 300,
                        usedPercent: 22,
                        resetsAt: Date(timeIntervalSince1970: 1_784_000_000)
                    )
                ],
                state: .stale
            )
        )

        XCTAssertEqual(model.compactText, "갱신 필요")
        XCTAssertEqual(model.iconResourceName, "claude")
        XCTAssertEqual(model.menuBarIconResourceName, "claude_menu_template")
        XCTAssertFalse(model.showsUsageDetails)
        XCTAssertEqual(model.statusText, "갱신 필요")
    }

    func testExistingClaudeStatusLineUsesExistingCustomStatusLineGuidance() {
        let guide = ClaudeStatusLineGuide(
            relayURL: URL(fileURLWithPath: "/tmp/SpentRelay"),
            settingsURL: URL(fileURLWithPath: "/tmp/settings.json")
        )
        let model = UsageDisplayModel(
            snapshot: UsageSnapshot(product: .claude, state: .existingStatusLine)
        )

        XCTAssertEqual(
            model.claudeSetupInstruction(using: guide),
            "Keep your existing Claude status line. Update it yourself to also run '/tmp/SpentRelay' with the same status-line JSON input in /tmp/settings.json."
        )
    }

    func testExistingClaudeStatusLineUsesRequiredSafetyCopy() {
        let model = UsageDisplayModel(
            snapshot: UsageSnapshot(product: .claude, state: .existingStatusLine)
        )

        XCTAssertEqual(model.statusText, "기존 Claude status line 사용 중 — 연동 안 함")
    }

    func testClaudeWithoutSubscriptionSnapshotIsNotVisible() {
        let model = UsageDisplayModel(
            snapshot: UsageSnapshot(product: .claude, state: .awaitingFirstResponse)
        )

        XCTAssertFalse(model.isVisibleInMenu)
    }

    func testClaudeWithReportedUsageIsVisible() {
        let model = UsageDisplayModel(
            snapshot: UsageSnapshot(
                product: .claude,
                windows: [UsageWindow(durationMinutes: 300, usedPercent: 22, resetsAt: nil)],
                state: .ready
            )
        )

        XCTAssertEqual(model.accessibilityLabel, "Claude 남은 사용량")
        XCTAssertTrue(model.isVisibleInMenu)
    }
}
