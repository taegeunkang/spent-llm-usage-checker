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
}
