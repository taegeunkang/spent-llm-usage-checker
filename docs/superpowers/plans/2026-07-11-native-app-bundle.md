# Native App Bundle Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build and run Spent as a native macOS app bundle with an AppIcon instead of a plain SwiftPM executable.

**Architecture:** Add a checked-in Xcode project that compiles the existing source folders into native app and relay targets. The application bundle owns Info.plist, asset catalog, and relay copy phase; the SwiftPM package remains the test harness and command-line development path.

**Tech Stack:** Xcode project format, Swift 6, SwiftUI, AppKit, Asset Catalog, XCTest, Swift Package Manager; macOS 14+.

## Global Constraints

- Preserve the existing SwiftPM targets and their tests.
- Build `Spent.app` without signing for local Debug validation.
- Bundle the relay inside `Contents/MacOS` so no Claude settings behavior changes.
- Use only the supplied Spent logo artwork for AppIcon raster variants.

---

### Task 1: Add app metadata and AppIcon assets

**Files:**
- Create: `Native/SpentApp-Info.plist`
- Create: `Native/Assets.xcassets/AppIcon.appiconset/Contents.json`
- Create: `Native/Assets.xcassets/AppIcon.appiconset/AppIcon-*.png`

- [x] **Step 1: Create a failing bundle validation command**

Run: `test -f build/Debug/Spent.app/Contents/Info.plist`

Expected: FAIL because no application bundle exists.

- [x] **Step 2: Add app metadata and all macOS icon scales**

Set `CFBundleIconName=AppIcon`, `CFBundlePackageType=APPL`, and `LSUIElement=true`. Include 16, 32, 64, 128, 256, 512, and 1024 pixel PNG variants derived from `spent_logo.png`.

### Task 2: Add native Xcode app and relay targets

**Files:**
- Create: `Spent.xcodeproj/project.pbxproj`
- Create: `Native/SpentNativeApp.swift`
- Modify: `Sources/Spent/App/MenuBarContent.swift`
- Modify: `Sources/Spent/App/SpentAppDelegate.swift`

- [x] **Step 1: Add the native entry point and project targets**

The app target compiles all SpentCore files, app files except `SpentApp.swift`, `Native/SpentNativeApp.swift`, and resource assets. The relay target compiles SpentCore files and `SpentRelayMain.swift`.

- [x] **Step 2: Add relay embedding and native bundle resource loading**

Copy the relay product to the app target Executables folder. Use `Bundle.main` for app resources in the native target and `Bundle.module` only in the SwiftPM target.

- [x] **Step 3: Verify native build fails before the project exists, then succeeds**

Run: `xcodebuild -project Spent.xcodeproj -scheme Spent -configuration Debug build CODE_SIGNING_ALLOWED=NO`

Expected: initially unavailable; then `** BUILD SUCCEEDED **` and a `Spent.app` product.

### Task 3: Validate bundle contents and regressions

**Files:**
- Verify: `Spent.xcodeproj`, `Native/`, `Sources/`, `Tests/`

- [x] **Step 1: Validate bundle metadata and embedded files**

Run: `plutil -extract CFBundleIconName raw build/Debug/Spent.app/Contents/Info.plist` and inspect the required relay and resource paths.

Expected: `AppIcon`, `SpentRelay`, `spent_logo.png`, and `Assets.car` exist.

- [x] **Step 2: Run full tests and both build paths**

Run: `swift test && swift build -c release && xcodebuild -project Spent.xcodeproj -scheme Spent -configuration Debug build CODE_SIGNING_ALLOWED=NO`

Expected: all commands succeed.

- [x] **Step 3: Commit the bundle support**

```bash
git add Spent.xcodeproj Native Sources Tests docs/superpowers/specs/2026-07-11-native-app-bundle-design.md docs/superpowers/plans/2026-07-11-native-app-bundle.md
git commit -m "feat: add native Spent app bundle"
```
