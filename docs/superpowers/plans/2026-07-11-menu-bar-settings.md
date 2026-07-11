# Menu Bar Settings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add persistent menu-bar usage selections, a settings sheet, 30-second refreshes, and provider connection indicators.

**Architecture:** A testable `MenuBarUsageDisplay` value type decides the plain-text menu-bar entries from selected products and normalized snapshots. SwiftUI stores the two user selections with `@AppStorage`, renders a sheet from the popover, and feeds the selection to `MenuBarLabel` without changing provider data collection.

**Tech Stack:** Swift 6, SwiftUI, Foundation, XCTest, Swift Package Manager; macOS 14+.

## Global Constraints

- Persist only the two local display preferences; never read or write credentials or Claude settings.
- Text mode uses 5-hour remaining percentage, except a reported 0% 7-day remainder forces 0%.
- When selected entries are unavailable, preserve a clickable Spent logo fallback.
- Keep default menu-bar behavior when neither text-mode checkbox is selected.

---

### Task 1: Add refresh and menu-display domain rules

**Files:**
- Create: `Sources/Spent/App/MenuBarUsageDisplay.swift`
- Modify: `Sources/SpentCore/State/UsageCoordinator.swift`
- Create: `Tests/SpentTests/MenuBarUsageDisplayTests.swift`
- Modify: `Tests/SpentCoreTests/UsageCoordinatorTests.swift`

**Interfaces:**
- Produces `MenuBarUsageDisplay.entries(snapshots:selected:) -> [String]` and `MenuBarUsageDisplay.isConnected(_:) -> Bool`.
- Produces `UsageCoordinator.defaultRefreshInterval == 30`.

- [x] **Step 1: Write failing tests**

```swift
XCTAssertEqual(
    MenuBarUsageDisplay.entries(snapshots: snapshots, selected: [.codex]),
    ["Codex - 93%"]
)
XCTAssertEqual(
    MenuBarUsageDisplay.entries(snapshots: snapshots, selected: [.codex]),
    ["Codex - 0%"]
)
XCTAssertEqual(UsageCoordinator.defaultRefreshInterval, 30)
```

- [x] **Step 2: Verify the tests fail**

Run: `swift test --filter MenuBarUsageDisplayTests && swift test --filter UsageCoordinatorTests/testDefaultRefreshIntervalIsThirtySeconds`

Expected: FAIL because the display type and default interval do not exist.

- [x] **Step 3: Implement the smallest domain API**

```swift
static func entries(snapshots: [ProductID: UsageSnapshot], selected: Set<ProductID>) -> [String]
static func isConnected(_ snapshot: UsageSnapshot) -> Bool
static let defaultRefreshInterval: TimeInterval = 30
```

- [x] **Step 4: Verify the focused tests pass**

Run: `swift test --filter MenuBarUsageDisplayTests && swift test --filter UsageCoordinatorTests/testDefaultRefreshIntervalIsThirtySeconds`

Expected: PASS.

### Task 2: Add the settings sheet and text-only menu-bar mode

**Files:**
- Modify: `Sources/Spent/App/MenuBarContent.swift`
- Modify: `Sources/Spent/App/SpentApp.swift`
- Modify: `Tests/SpentTests/UsageDisplayModelTests.swift`

**Interfaces:**
- `MenuBarLabel` accepts `showCodexUsage: Bool` and `showClaudeUsage: Bool`.
- `MenuBarSettingsSheet` owns `@AppStorage` settings and receives `UsageCoordinator` for connection status.

- [x] **Step 1: Write failing UI-model tests**

```swift
XCTAssertTrue(MenuBarUsageDisplay.isConnected(readySnapshot))
XCTAssertFalse(MenuBarUsageDisplay.isConnected(missingSnapshot))
```

- [x] **Step 2: Verify the tests fail**

Run: `swift test --filter UsageDisplayModelTests`

Expected: FAIL before the menu-display API is wired into the app target.

- [x] **Step 3: Implement the settings and label wiring**

Use `@AppStorage("showCodexMenuBarUsage")` and `@AppStorage("showClaudeMenuBarUsage")` with default `false`. Add a `설정` button to `MenuBarContent`, a sheet with the two toggles and two connection rows, and a text-only branch in `MenuBarLabel`. If text mode has no entries, show only the Spent menu template image.

- [x] **Step 4: Verify tests and build pass**

Run: `swift test && swift build -c release && xcodebuild -scheme Spent -destination 'platform=macOS' -configuration Debug build`

Expected: all tests pass; both builds succeed.

### Task 3: Review and commit

**Files:**
- Verify: `Sources/`, `Tests/`, `docs/superpowers/specs/2026-07-11-menu-bar-settings-design.md`, `docs/superpowers/plans/2026-07-11-menu-bar-settings.md`

- [x] **Step 1: Check formatting and scope**

Run: `git diff --check && git status --short`

Expected: no whitespace errors and no user-provided root assets staged.

- [x] **Step 2: Commit verified changes**

```bash
git add Sources Tests docs/superpowers/specs/2026-07-11-menu-bar-settings-design.md docs/superpowers/plans/2026-07-11-menu-bar-settings.md
git commit -m "feat: add menu bar usage settings"
```
