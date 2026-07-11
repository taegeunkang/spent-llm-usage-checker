# Remaining Usage and Provider Visibility Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show provider-reported remaining allowance for Codex and Claude, and hide Claude until a valid Claude subscription snapshot is available.

**Architecture:** Keep `UsageWindow.usedPercent` as the provider-normalized input; the formatter derives a display-only remaining percentage as `100 - usedPercent`. The SwiftUI menu and popover render Codex whenever it is detected, while Claude is rendered only when its snapshot has valid usage windows (`ready` or `stale`). This avoids reading credentials or treating CLI installation as a paid-subscription signal.

**Tech Stack:** Swift 6, SwiftUI, XCTest, Swift Package Manager; macOS 14+.

## Global Constraints

- Keep the user-facing product names `Codex` and `Claude`.
- Never read, persist, or transmit account credentials, tokens, prompts, code, or raw Claude status-line JSON.
- Use only provider-reported percentage values; remaining allowance is the direct complement of a reported used percentage, not an estimated quota.
- Do not show a Claude section merely because the `claude` CLI is installed.

---

### Task 1: Define remaining-usage formatting

**Files:**
- Modify: `Tests/SpentCoreTests/UsageFormattingTests.swift`
- Modify: `Sources/SpentCore/Domain/UsageFormatting.swift`

**Interfaces:**
- Produces `UsageFormatter.remainingPercentText(usedPercent:) -> String`.
- Existing `UsageFormatter.menuText(for:)` shows `남음` values for ready snapshots.

- [x] **Step 1: Write failing tests**

```swift
func testReadySnapshotMenuTextUsesRemainingPercentages() {
    let snapshot = UsageSnapshot(
        product: .codex,
        windows: [UsageWindow(durationMinutes: 300, usedPercent: 7, resetsAt: nil)],
        state: .ready
    )
    XCTAssertEqual(UsageFormatter.menuText(for: snapshot), "5h 93% 남음")
}
```

- [x] **Step 2: Verify test fails**

Run: `swift test --filter UsageFormattingTests/testReadySnapshotMenuTextUsesRemainingPercentages`

Expected: FAIL because the existing formatter renders `5h 7%`.

- [x] **Step 3: Implement the minimal formatter change**

```swift
public static func remainingPercentText(usedPercent: Int) -> String {
    "\(100 - usedPercent)% 남음"
}
```

Use this function when rendering all ready-window percentages.

- [x] **Step 4: Verify pass**

Run: `swift test --filter UsageFormattingTests`

Expected: PASS.

### Task 2: Render Claude only after an eligible snapshot exists

**Files:**
- Modify: `Tests/SpentTests/UsageDisplayModelTests.swift`
- Modify: `Sources/Spent/App/MenuBarContent.swift`

**Interfaces:**
- `MenuBarContent` renders Claude only when its snapshot has non-empty reported windows and is `ready` or `stale`.
- Codex rendering remains unchanged for available/error states.

- [x] **Step 1: Write failing display tests**

```swift
func testUnlinkedClaudeSnapshotIsNotVisible() {
    let snapshot = UsageSnapshot(product: .claude, state: .awaitingFirstResponse)
    XCTAssertFalse(UsageDisplayModel(snapshot: snapshot).isVisibleInMenu)
}

func testReportedClaudeSnapshotIsVisible() {
    let snapshot = UsageSnapshot(
        product: .claude,
        windows: [UsageWindow(durationMinutes: 300, usedPercent: 7, resetsAt: nil)],
        state: .ready
    )
    XCTAssertTrue(UsageDisplayModel(snapshot: snapshot).isVisibleInMenu)
}
```

- [x] **Step 2: Verify tests fail**

Run: `swift test --filter UsageDisplayModelTests/testUnlinkedClaudeSnapshotIsNotVisible && swift test --filter UsageDisplayModelTests/testReportedClaudeSnapshotIsVisible`

Expected: FAIL because the visibility API does not exist.

- [x] **Step 3: Implement the visibility rule and apply it to both views**

```swift
var isVisibleInMenu: Bool {
    snapshot.product != .claude || (
        !snapshot.windows.isEmpty && (snapshot.state == .ready || snapshot.state == .stale)
    )
}
```

Filter the `ForEach(ProductID.allCases)` collections in both the popover and menu-bar label using this property.

- [x] **Step 4: Verify pass**

Run: `swift test --filter UsageDisplayModelTests`

Expected: PASS.

### Task 3: Full verification and commit

**Files:**
- Verify: `Package.swift`, `Sources/`, `Tests/`

- [x] **Step 1: Run full automated verification**

Run: `swift test && swift build -c release && xcodebuild -scheme Spent -destination 'platform=macOS' -configuration Debug build`

Expected: all tests pass; SwiftPM and Xcode builds succeed.

- [x] **Step 2: Check staged diff and commit**

Run: `git diff --check && git status --short`

Commit only source, tests, and this implementation plan:

```bash
git add Sources Tests docs/superpowers/plans/2026-07-11-remaining-usage-visibility.md
git commit -m "feat: show remaining usage"
```
