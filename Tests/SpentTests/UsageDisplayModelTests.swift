import XCTest
@testable import Spent
@testable import SpentCore

final class UsageDisplayModelTests: XCTestCase {
    func testSpentBrandingUsesBundledLogoResource() {
        XCTAssertEqual(SpentBranding.logoResourceName, "spent_logo")
        XCTAssertEqual(SpentBranding.menuBarLogoResourceName, "spent_menu_template")
        XCTAssertEqual(SpentBranding.menuBarIconPointSize, 16)
    }

    func testProductMarksLoadFromBundledImageFiles() {
        XCTAssertNotNil(ProductImageLoader.image(named: "gpt", extension: "png"))
        XCTAssertNotNil(ProductImageLoader.image(named: "claude", extension: "webp"))
    }

    func testReadyCodexUsesMarkAndBothWindows() {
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
        XCTAssertEqual(model.accessibilityLabel, "Codex 사용량")
        XCTAssertEqual(model.compactText, "5h 38% · 7d 61%")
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
}
