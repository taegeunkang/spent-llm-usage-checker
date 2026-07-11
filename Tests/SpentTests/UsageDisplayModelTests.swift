import XCTest
@testable import Spent
@testable import SpentCore

final class UsageDisplayModelTests: XCTestCase {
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
        XCTAssertEqual(model.accessibilityLabel, "Codex 사용량")
        XCTAssertEqual(model.compactText, "5h 38% · 7d 61%")
    }

    func testStaleClaudeOmitsOldPercentage() {
        let model = UsageDisplayModel(
            snapshot: UsageSnapshot(
                product: .claude,
                observedAt: .now,
                windows: [UsageWindow(durationMinutes: 300, usedPercent: 22, resetsAt: nil)],
                state: .stale
            )
        )

        XCTAssertEqual(model.compactText, "갱신 필요")
        XCTAssertEqual(model.iconResourceName, "claude")
    }
}
