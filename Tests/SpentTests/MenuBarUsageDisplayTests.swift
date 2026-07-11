import XCTest
@testable import Spent
@testable import SpentCore

final class MenuBarUsageDisplayTests: XCTestCase {
    func testSelectedProductUsesFiveHourRemainingPercentage() {
        let snapshots: [ProductID: UsageSnapshot] = [
            .codex: snapshot(
                product: .codex,
                fiveHourUsed: 10,
                sevenDayUsed: 20
            ),
            .claude: snapshot(
                product: .claude,
                fiveHourUsed: 30,
                sevenDayUsed: 40
            )
        ]

        XCTAssertEqual(
            MenuBarUsageDisplay.entries(
                snapshots: snapshots,
                selected: [.codex]
            ),
            ["Codex - 90%"]
        )
    }

    func testSevenDayZeroRemainingOverridesFiveHourValue() {
        let snapshots: [ProductID: UsageSnapshot] = [
            .codex: snapshot(
                product: .codex,
                fiveHourUsed: 10,
                sevenDayUsed: 100
            )
        ]

        XCTAssertEqual(
            MenuBarUsageDisplay.entries(
                snapshots: snapshots,
                selected: [.codex]
            ),
            ["Codex - 0%"]
        )
    }

    func testOmitsSelectedProductWithoutFiveHourSnapshot() {
        XCTAssertEqual(
            MenuBarUsageDisplay.entries(
                snapshots: [.codex: UsageSnapshot(product: .codex, state: .missingCLI)],
                selected: [.codex]
            ),
            []
        )
    }

    func testConnectionRequiresReportedUsageSnapshot() {
        XCTAssertTrue(MenuBarUsageDisplay.isConnected(
            snapshot(product: .claude, fiveHourUsed: 22, sevenDayUsed: 47)
        ))
        XCTAssertFalse(MenuBarUsageDisplay.isConnected(
            UsageSnapshot(product: .claude, state: .awaitingFirstResponse)
        ))
    }

    private func snapshot(
        product: ProductID,
        fiveHourUsed: Int,
        sevenDayUsed: Int
    ) -> UsageSnapshot {
        UsageSnapshot(
            product: product,
            windows: [
                UsageWindow(durationMinutes: 300, usedPercent: fiveHourUsed, resetsAt: nil),
                UsageWindow(durationMinutes: 10_080, usedPercent: sevenDayUsed, resetsAt: nil)
            ],
            state: .ready
        )
    }
}
