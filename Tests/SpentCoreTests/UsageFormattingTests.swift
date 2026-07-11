import XCTest
@testable import SpentCore

final class UsageFormattingTests: XCTestCase {
    func testLabelsKnownAndUnknownWindowDurations() {
        XCTAssertEqual(UsageFormatter.windowLabel(minutes: 300), "5h")
        XCTAssertEqual(UsageFormatter.windowLabel(minutes: 10_080), "7d")
        XCTAssertEqual(UsageFormatter.windowLabel(minutes: 90), "90분")
        XCTAssertEqual(UsageFormatter.windowLabel(minutes: nil), "제한")
    }

    func testStaleSnapshotHasNoPercentageText() {
        let snapshot = UsageSnapshot(
            product: .codex, cliVersion: "0.132.0", observedAt: .now,
            windows: [UsageWindow(durationMinutes: 300, usedPercent: 38, resetsAt: nil)],
            state: .stale
        )
        XCTAssertEqual(UsageFormatter.menuText(for: snapshot), "갱신 필요")
    }

    func testReadySnapshotDisplaysRemainingPercentages() {
        let snapshot = UsageSnapshot(
            product: .codex,
            windows: [
                UsageWindow(durationMinutes: 300, usedPercent: 7, resetsAt: nil),
                UsageWindow(durationMinutes: 10_080, usedPercent: 100, resetsAt: nil)
            ],
            state: .ready
        )

        XCTAssertEqual(UsageFormatter.menuText(for: snapshot), "5h 93% 남음 · 7d 0% 남음")
        XCTAssertEqual(UsageFormatter.remainingPercentText(usedPercent: 38), "62% 남음")
    }
}
