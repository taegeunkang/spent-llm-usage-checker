# Popover and Settings Cleanup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show each remaining-usage value once in the menu-bar popover and move launch-at-login into the dedicated settings window.

**Architecture:** Keep `MenuBarContent` responsible only for product usage and popover actions. Keep `LaunchAtLoginService` as the macOS registration boundary, and bind it from `SpentSettingsWindowContent` using the popover’s existing error-recovery behavior.

**Tech Stack:** Swift 6, SwiftUI, AppKit, ServiceManagement, XCTest.

## Global Constraints

- Target macOS 14 or later.
- Do not change how `LaunchAtLoginService` registers or unregisters `SMAppService.mainApp`.
- Use the exact settings label `로그인 시 자동 실행`.
- Do not display `UsageDisplayModel.compactText` in a product-section heading when detailed usage rows are visible.

---

### Task 1: Add testable launch-at-login settings copy

**Files:**
- Modify: `Sources/Spent/App/LaunchAtLoginService.swift`
- Modify: `Tests/SpentTests/UsageDisplayModelTests.swift`

**Interfaces:**
- Produces: `LaunchAtLoginPresentation.sectionTitle: String`
- Produces: `LaunchAtLoginPresentation.toggleLabel: String`

- [ ] **Step 1: Write the failing test**

```swift
func testLaunchAtLoginSettingsUsesRequestedKoreanCopy() {
    XCTAssertEqual(LaunchAtLoginPresentation.sectionTitle, "앱 실행")
    XCTAssertEqual(LaunchAtLoginPresentation.toggleLabel, "로그인 시 자동 실행")
    XCTAssertNotEqual(LaunchAtLoginPresentation.toggleLabel, "로그인 시 Spent 실행")
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter UsageDisplayModelTests/testLaunchAtLoginSettingsUsesRequestedKoreanCopy`

Expected: compilation failure because `LaunchAtLoginPresentation` does not exist.

- [ ] **Step 3: Write the minimal implementation**

```swift
enum LaunchAtLoginPresentation {
    static let sectionTitle = "앱 실행"
    static let toggleLabel = "로그인 시 자동 실행"
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter UsageDisplayModelTests/testLaunchAtLoginSettingsUsesRequestedKoreanCopy`

Expected: PASS.

- [ ] **Step 5: Commit**

Run: `git add Sources/Spent/App/LaunchAtLoginService.swift Tests/SpentTests/UsageDisplayModelTests.swift && git commit -m "test: cover launch at login settings copy"`

### Task 2: Simplify the popover and relocate the control

**Files:**
- Modify: `Sources/Spent/App/MenuBarContent.swift:28-135`
- Modify: `Sources/Spent/App/SpentSettingsWindow.swift:12-65`

**Interfaces:**
- Consumes: `LaunchAtLoginPresentation.sectionTitle`
- Consumes: `LaunchAtLoginPresentation.toggleLabel`
- Consumes: `LaunchAtLoginService.isEnabled` and `LaunchAtLoginService.setEnabled(_:)`

- [ ] **Step 1: Remove popover-only launch-at-login state and the duplicate heading text**

Replace the product heading with:

```swift
HStack(spacing: 6) {
    ProductMark(model: model, size: 17)
    Text(model.accessibilityLabel)
        .font(.headline)
    Spacer()
}
```

Remove `launchAtLogin`, `launchAtLoginEnabled`, the `launchAtLogin` initializer parameter, `setLaunchAtLogin(_:)`, and the popover login toggle.

- [ ] **Step 2: Add settings-window state and the new form section**

Add the service and state to `SpentSettingsWindowContent`:

```swift
let launchAtLogin: LaunchAtLoginService
@State private var launchAtLoginEnabled: Bool

init(coordinator: UsageCoordinator, launchAtLogin: LaunchAtLoginService = LaunchAtLoginService()) {
    self.coordinator = coordinator
    self.launchAtLogin = launchAtLogin
    _launchAtLoginEnabled = State(initialValue: launchAtLogin.isEnabled)
}
```

Add this grouped-form section after `메뉴 바에 사용량 표시`:

```swift
Section(LaunchAtLoginPresentation.sectionTitle) {
    Toggle(
        LaunchAtLoginPresentation.toggleLabel,
        isOn: Binding(
            get: { launchAtLoginEnabled },
            set: setLaunchAtLogin
        )
    )
}
```

Implement `setLaunchAtLogin(_:)` so it calls `launchAtLogin.setEnabled(_:)` and restores `launchAtLogin.isEnabled` if that throws.

- [ ] **Step 3: Run focused tests to verify behavior**

Run: `swift test --filter UsageDisplayModelTests`

Expected: PASS, including the launch-at-login copy test and existing settings-window tests.

- [ ] **Step 4: Commit**

Run: `git add Sources/Spent/App/MenuBarContent.swift Sources/Spent/App/SpentSettingsWindow.swift Sources/Spent/App/LaunchAtLoginService.swift Tests/SpentTests/UsageDisplayModelTests.swift && git commit -m "feat: move launch at login to settings"`

### Task 3: Verify native app integration

**Files:**
- Verify only: `Spent.xcodeproj`

**Interfaces:**
- Consumes: the existing `Spent` Xcode scheme and native app target.

- [ ] **Step 1: Run the complete package suite**

Run: `swift test`

Expected: all tests pass with zero failures.

- [ ] **Step 2: Build the release package**

Run: `swift build -c release`

Expected: `Build complete!`.

- [ ] **Step 3: Build the Xcode app bundle**

Run: `xcodebuild -project Spent.xcodeproj -scheme Spent -configuration Debug -derivedDataPath /tmp/spent-native-build build CODE_SIGNING_ALLOWED=NO`

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Inspect the UI manually**

Run the `Spent` scheme in Xcode and confirm:

```text
Popover: Codex 남은 사용량
          5h NN% 남음
          7d NN% 남음

Settings > 앱 실행: 로그인 시 자동 실행 [toggle]
```

- [ ] **Step 5: Check working tree**

Run: `git status --short`

Expected: only user-owned Xcode workspace metadata and existing local assets remain uncommitted; do not commit them.
