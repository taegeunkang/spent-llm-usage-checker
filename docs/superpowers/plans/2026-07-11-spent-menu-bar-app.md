# Spent Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax for tracking.

**Goal:** Build Spent, a local-only macOS menu bar app that shows the exact last-reported Claude Code and Codex usage-limit windows without reading or transmitting credentials, prompts, or code.

**Architecture:** A Swift 6 SwiftPM executable hosts a SwiftUI MenuBarExtra app. Product-specific providers normalize values into a shared snapshot: Codex is read via a short-lived app-server JSON-RPC session, while Claude Code writes official status-line limit fields through a bundled relay to a private local snapshot file. A coordinator owns refresh cadence and freshness; UI only renders normalized snapshots.

**Tech Stack:** Swift 6.0, SwiftUI, AppKit, Foundation, XCTest, ServiceManagement; macOS 14+; Swift Package Manager.

## Global Constraints

- Target macOS 14.0 or later with Swift 6 strict concurrency.
- No HTTP requests, remote backend, analytics SDK, or account-login screen.
- Never read, log, persist, or transmit tokens, prompts, code, project paths, transcripts, or arbitrary Claude status-line JSON.
- Display only provider-reported percentages and reset times; never calculate estimated remaining allowance.
- A snapshot older than its provider TTL renders 갱신 필요 instead of a numeric percentage.
- Codex uses app-server JSON-RPC initialize then account/rateLimits/read; reject malformed responses.
- Spent never writes, replaces, restores, or removes ~/.claude/settings.json; Claude relay registration is user-directed through an in-app guide.
- Package reviewed official monochrome template PDF marks named codex-mark.pdf and claude-mark.pdf before release.
- Each task follows test-first development and ends with the stated commit.

---

## Planned File Structure

~~~text
Package.swift
Sources/
  SpentCore/
    Domain/Usage.swift
    Domain/UsageFormatting.swift
    Infrastructure/CommandRunner.swift
    Infrastructure/CLIResolver.swift
    Infrastructure/CodexAppServerClient.swift
    Infrastructure/ClaudeStatusLineConfigurator.swift
    Infrastructure/ClaudeUsageRelay.swift
    Infrastructure/UsageSnapshotFileStore.swift
    State/UsageCoordinator.swift
  Spent/
    App/SpentApp.swift
    App/SpentAppDelegate.swift
    App/MenuBarContent.swift
    App/UsageDisplayModel.swift
    Resources/codex-mark.pdf
    Resources/claude-mark.pdf
  SpentRelay/main.swift
Tests/
  SpentCoreTests/UsageFormattingTests.swift
  SpentCoreTests/CLIResolverTests.swift
  SpentCoreTests/CodexAppServerClientTests.swift
  SpentCoreTests/ClaudeStatusLineConfiguratorTests.swift
  SpentCoreTests/ClaudeUsageRelayTests.swift
  SpentCoreTests/UsageCoordinatorTests.swift
  SpentTests/UsageDisplayModelTests.swift
README.md
docs/validation/2026-07-11-spent-manual-validation.md
~~~

SpentCore owns domain types and providers. SpentRelay imports only SpentCore and handles stdin to local-file transformation. Spent owns the macOS menu UI. Tests import SpentCore except display-model tests, which import Spent.

### Task 1: Bootstrap the package and shared domain

**Files:**
- Create: Package.swift
- Create: Sources/SpentCore/Domain/Usage.swift
- Create: Sources/SpentCore/Domain/UsageFormatting.swift
- Create: Sources/Spent/App/SpentApp.swift
- Create: Sources/SpentRelay/main.swift
- Create: Tests/SpentCoreTests/UsageFormattingTests.swift

**Interfaces:**
- Produces ProductID, UsageWindow, ProviderState, UsageSnapshot, and UsageFormatter.
- UsageSnapshot(product:cliVersion:observedAt:windows:state:) is the only provider-to-UI value.

- [ ] **Step 1: Write the failing formatting tests**

~~~swift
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
~~~

- [ ] **Step 2: Verify failure**

Run: swift test --filter UsageFormattingTests

Expected: FAIL because the package targets and types do not exist.

- [ ] **Step 3: Add the manifest and minimal types**

~~~swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Spent",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Spent", targets: ["Spent"]),
        .executable(name: "SpentRelay", targets: ["SpentRelay"])
    ],
    targets: [
        .target(name: "SpentCore"),
        .executableTarget(name: "Spent", dependencies: ["SpentCore"], resources: [.process("Resources")]),
        .executableTarget(name: "SpentRelay", dependencies: ["SpentCore"]),
        .testTarget(name: "SpentCoreTests", dependencies: ["SpentCore"]),
        .testTarget(name: "SpentTests", dependencies: ["Spent", "SpentCore"])
    ]
)
~~~

~~~swift
import Foundation

public enum ProductID: String, Codable, CaseIterable, Sendable { case codex, claude }
public struct UsageWindow: Codable, Equatable, Sendable {
    public let durationMinutes: Int?
    public let usedPercent: Int
    public let resetsAt: Date?
    public init(durationMinutes: Int?, usedPercent: Int, resetsAt: Date?) {
        self.durationMinutes = durationMinutes
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
    }
}
public enum ProviderState: Equatable, Sendable {
    case ready, missingCLI, signedOut, awaitingFirstResponse, existingStatusLine, unsupported, invalidResponse, stale
}
public struct UsageSnapshot: Equatable, Sendable {
    public let product: ProductID
    public let cliVersion: String?
    public let observedAt: Date?
    public let windows: [UsageWindow]
    public let state: ProviderState
    public init(product: ProductID, cliVersion: String? = nil, observedAt: Date? = nil, windows: [UsageWindow] = [], state: ProviderState) {
        self.product = product; self.cliVersion = cliVersion; self.observedAt = observedAt; self.windows = windows; self.state = state
    }
}
~~~

~~~swift
import Foundation

public enum UsageFormatter {
    public static func windowLabel(minutes: Int?) -> String {
        switch minutes { case 300: "5h"; case 10_080: "7d"; case let value?: "\(value)분"; case nil: "제한" }
    }
    public static func menuText(for snapshot: UsageSnapshot) -> String {
        guard snapshot.state == .ready else { return snapshot.state == .stale ? "갱신 필요" : "—" }
        return snapshot.windows.map { "\(windowLabel(minutes: $0.durationMinutes)) \($0.usedPercent)%" }.joined(separator: " · ")
    }
}
~~~

Create a minimal MenuBarExtra entry point and an empty SpentRelay entry point so the two targets compile.

- [ ] **Step 4: Verify pass and commit**

Run: swift test --filter UsageFormattingTests && swift build

Expected: PASS and both executable targets build.

~~~bash
git add Package.swift Sources Tests
git commit -m "feat: scaffold Spent usage domain"
~~~

### Task 2: Resolve installed CLI executables safely

**Files:**
- Create: Sources/SpentCore/Infrastructure/CommandRunner.swift
- Create: Sources/SpentCore/Infrastructure/CLIResolver.swift
- Create: Tests/SpentCoreTests/CLIResolverTests.swift

**Interfaces:**
- Produces CLIInstallation(product:executableURL:version:) and CLIResolver.resolve() async throws -> [ProductID: CLIInstallation].
- Every command is represented as Command(executableURL:arguments:); callers never concatenate a user path into a shell command.

- [ ] **Step 1: Write failing resolver tests**

~~~swift
func testResolverPrefersLoginShellResultAndReadsVersions() async throws {
    let runner = FakeCommandRunner(outputs: [
        "/opt/homebrew/bin/codex\n/Users/me/.local/bin/claude\n",
        "codex-cli 0.132.0\n", "2.1.15\n"
    ])
    let resolver = CLIResolver(runner: runner, shellURL: URL(fileURLWithPath: "/bin/zsh"), homeURL: URL(fileURLWithPath: "/Users/me"))
    let resolved = try await resolver.resolve()
    XCTAssertEqual(resolved[.codex]?.executableURL.path, "/opt/homebrew/bin/codex")
    XCTAssertEqual(resolved[.claude]?.version, "2.1.15")
    XCTAssertEqual(runner.commands[0].arguments, ["-lic", "command -v codex; command -v claude"])
}

func testResolverFallsBackToKnownPath() async throws {
    let runner = FakeCommandRunner(outputs: ["\n", "codex-cli 0.132.0\n"])
    let resolver = CLIResolver(runner: runner, shellURL: URL(fileURLWithPath: "/bin/zsh"), homeURL: URL(fileURLWithPath: "/Users/me"), fileExists: { $0.path == "/opt/homebrew/bin/codex" })
    XCTAssertEqual(try await resolver.resolve()[.codex]?.executableURL.path, "/opt/homebrew/bin/codex")
}
~~~

- [ ] **Step 2: Verify failure**

Run: swift test --filter CLIResolverTests

Expected: FAIL because CLIResolver and CommandRunner are absent.

- [ ] **Step 3: Implement command execution and discovery**

~~~swift
public struct Command: Sendable, Equatable {
    public let executableURL: URL
    public let arguments: [String]
}
public struct CommandOutput: Sendable {
    public let status: Int32
    public let stdout: String
    public let stderr: String
}
public protocol CommandRunning: Sendable {
    func run(_ command: Command) async throws -> CommandOutput
}
public struct CLIInstallation: Equatable, Sendable {
    public let product: ProductID
    public let executableURL: URL
    public let version: String
}
~~~

Implement SystemCommandRunner with Process.executableURL and Process.arguments, separate stdout/stderr Pipes, and a timeout. CLIResolver runs only the fixed login-shell command in the test, then probes absolute fallback paths /opt/homebrew/bin/codex, /opt/homebrew/bin/claude, /usr/local/bin/codex, /usr/local/bin/claude, and ~/.local/bin/claude. Each candidate is accepted only when its --version process exits zero with a non-empty first line; use the last whitespace token as version.

- [ ] **Step 4: Verify pass and commit**

Run: swift test --filter CLIResolverTests && swift test

Expected: PASS.

~~~bash
git add Sources/SpentCore/Infrastructure Tests/SpentCoreTests/CLIResolverTests.swift
git commit -m "feat: detect installed Claude and Codex CLIs"
~~~

### Task 3: Read and validate Codex app-server rate limits

**Files:**
- Create: Sources/SpentCore/Infrastructure/CodexAppServerClient.swift
- Create: Tests/SpentCoreTests/CodexAppServerClientTests.swift

**Interfaces:**
- Produces CodexUsageProvider: UsageProviding.
- UsageProviding has product: ProductID and refresh() async -> UsageSnapshot.
- CodexAppServerClient.readRateLimits() async throws -> [UsageWindow].

- [ ] **Step 1: Write failing JSON-RPC tests**

~~~swift
func testCodexProviderMapsPrimaryAndSecondaryWindows() async {
    let transport = FakeCodexTransport(responses: [
        #"{"id":1,"result":{"userAgent":"codex"}}"#,
        #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":38,"resetsAt":1784000000,"windowDurationMins":300},"secondary":{"usedPercent":61,"resetsAt":1784100000,"windowDurationMins":10080}}}}"#
    ])
    let snapshot = await CodexUsageProvider(cli: .fixture(product: .codex), client: CodexAppServerClient(transport: transport)).refresh()
    XCTAssertEqual(snapshot.state, .ready)
    XCTAssertEqual(snapshot.windows.map(\.usedPercent), [38, 61])
    XCTAssertEqual(snapshot.windows.map(\.durationMinutes), [300, 10_080])
}

func testCodexProviderRejectsInvalidPercentage() async {
    let client = CodexAppServerClient(transport: FakeCodexTransport(responses: [#"{"id":1,"result":{}}"#, #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":101}}}}"#]))
    let snapshot = await CodexUsageProvider(cli: .fixture(product: .codex), client: client).refresh()
    XCTAssertEqual(snapshot.state, .invalidResponse)
    XCTAssertTrue(snapshot.windows.isEmpty)
}
~~~

- [ ] **Step 2: Verify failure**

Run: swift test --filter CodexAppServerClientTests

Expected: FAIL because the Codex client and provider are absent.

- [ ] **Step 3: Implement JSON-RPC client and validation**

~~~swift
public protocol CodexTransport: Sendable {
    func request(id: Int, method: String, params: Data?) async throws -> Data
}
public protocol UsageProviding: Sendable {
    var product: ProductID { get }
    func refresh() async -> UsageSnapshot
}
public struct CodexAppServerClient: Sendable {
    public init(transport: any CodexTransport)
    public func readRateLimits() async throws -> [UsageWindow]
}
public struct CodexUsageProvider: UsageProviding {
    public let product: ProductID = .codex
    public func refresh() async -> UsageSnapshot
}
~~~

The client sends initialize first with this exact params JSON, followed by account/rateLimits/read with a JSON null params value.

~~~json
{"clientInfo":{"name":"Spent","version":"0.1.0"},"capabilities":{"experimentalApi":true}}
~~~

SubprocessCodexTransport starts the discovered CLI with argument app-server, exchanges newline-delimited JSON-RPC, ignores notifications without the requested id, and stops the process on reply or five-second timeout. Decode result.rateLimits.primary and secondary. A present usedPercent must be in 0...100; present duration must be positive; present resetsAt must be Unix seconds. Any protocol error, timeout, missing rateLimits, or invalid field returns state invalidResponse with no numeric windows.

- [ ] **Step 4: Verify pass and commit**

Run: swift test --filter CodexAppServerClientTests && swift test

Expected: PASS.

~~~bash
git add Sources/SpentCore/Infrastructure/CodexAppServerClient.swift Tests/SpentCoreTests/CodexAppServerClientTests.swift
git commit -m "feat: read Codex usage limits through app server"
~~~

### Task 4: Add the user-directed Claude status-line relay

**Files:**
- Create: Sources/SpentCore/Infrastructure/UsageSnapshotFileStore.swift
- Create: Sources/SpentCore/Infrastructure/ClaudeStatusLineConfigurator.swift
- Create: Sources/SpentCore/Infrastructure/ClaudeUsageRelay.swift
- Modify: Sources/SpentRelay/main.swift
- Create: Tests/SpentCoreTests/ClaudeStatusLineConfiguratorTests.swift
- Create: Tests/SpentCoreTests/ClaudeUsageRelayTests.swift

**Interfaces:**
- Produces ClaudeStatusLineGuide(relayURL:settingsURL:) with a copyable command and settings-file URL; it never mutates settings.
- Produces ClaudeUsageRelay.consume(_:) throws and UsageSnapshotFileStore.loadClaudeSnapshot() throws -> UsageSnapshot?.

- [ ] **Step 1: Write failing safety tests**

~~~swift
func testConfiguratorDoesNotReplaceExistingStatusLine() throws {
    let settings = try TemporaryJSONFile(contents: #"{"statusLine":{"command":"/usr/local/bin/custom-status"}}"#)
    let result = try ClaudeStatusLineConfigurator(settingsURL: settings.url).installIfNeeded(relayURL: URL(fileURLWithPath: "/Users/me/Library/Application Support/Spent/bin/SpentRelay"))
    XCTAssertEqual(result, .existingStatusLine)
    XCTAssertEqual(try String(contentsOf: settings.url), #"{"statusLine":{"command":"/usr/local/bin/custom-status"}}"#)
}

func testRelayWritesOnlyLimitsAndObservedAt() throws {
    let store = UsageSnapshotFileStore(url: temporaryURL())
    let input = #"{"cwd":"/secret/project","transcript_path":"/secret/chat","rate_limits":{"five_hour":{"used_percentage":22,"resets_at":1784000000},"seven_day":{"used_percentage":47,"resets_at":1784100000}}}"#.data(using: .utf8)!
    try ClaudeUsageRelay(store: store, now: { Date(timeIntervalSince1970: 1700000000) }).consume(input)
    let text = try String(contentsOf: store.url)
    XCTAssertFalse(text.contains("secret"))
    XCTAssertEqual(try store.loadClaudeSnapshot()?.windows.map(\.usedPercent), [22, 47])
}
~~~

- [ ] **Step 2: Verify failure**

Run: swift test --filter ClaudeStatusLine

Expected: FAIL because the configurator, relay, and file store are absent.

- [ ] **Step 3: Implement config ownership, sanitization, and atomic storage**

ClaudeStatusLineGuide never writes ~/.claude/settings.json. It exposes the settings URL, a POSIX-single-quoted relay command, and guide variants for a standalone status line or an existing custom status line. The app opens the file and copies the selected command only after an explicit user action.

Decode only this nested shape; all other incoming fields are discarded.

~~~swift
private struct ClaudeStatusLineInput: Decodable {
    struct RateLimits: Decodable {
        struct Window: Decodable { let used_percentage: Double?; let resets_at: Int64? }
        let five_hour: Window?
        let seven_day: Window?
    }
    let rate_limits: RateLimits?
}
~~~

Reject input over 65,536 bytes and values that are non-finite or outside 0...100. Round valid percentages with toNearestOrAwayFromZero, map to 300 and 10,080 minutes, and write a Codable snapshot to a temporary sibling file then replace the target. Apply POSIX mode 0o600. SpentRelay reads stdin once, calls consume, writes nothing to stdout, and returns nonzero for invalid input.

- [ ] **Step 4: Verify pass and commit**

Run: swift test --filter ClaudeStatusLineConfiguratorTests && swift test --filter ClaudeUsageRelayTests && swift test

Expected: PASS.

~~~bash
git add Sources/SpentCore/Infrastructure Sources/SpentRelay Tests/SpentCoreTests/Claude*
git commit -m "feat: relay Claude status line usage locally"
~~~

### Task 5: Coordinate refreshes, freshness, and partial provider failures

**Files:**
- Create: Sources/SpentCore/State/UsageCoordinator.swift
- Create: Tests/SpentCoreTests/UsageCoordinatorTests.swift

**Interfaces:**
- Produces @MainActor UsageCoordinator with published snapshots: [ProductID: UsageSnapshot], start(), stop(), refreshAll(), refreshCodex(), and refreshClaude().
- Consumes UsageProviding and ClaudeSnapshotReading.

- [ ] **Step 1: Write failing coordinator tests**

~~~swift
@MainActor func testCoordinatorKeepsClaudeWhenCodexFails() async {
    let codex = FakeUsageProvider(product: .codex, snapshot: UsageSnapshot(product: .codex, state: .invalidResponse))
    let claude = FakeClaudeSnapshotSource(snapshot: UsageSnapshot(product: .claude, observedAt: .now, windows: [UsageWindow(durationMinutes: 300, usedPercent: 22, resetsAt: nil)], state: .ready))
    let coordinator = UsageCoordinator(codexProvider: codex, claudeSource: claude, now: Date.init, codexTTL: 60, claudeTTL: 600)
    await coordinator.refreshAll()
    XCTAssertEqual(coordinator.snapshots[.codex]?.state, .invalidResponse)
    XCTAssertEqual(coordinator.snapshots[.claude]?.state, .ready)
}

@MainActor func testCoordinatorMarksExpiredClaudeSnapshotStale() async {
    let source = FakeClaudeSnapshotSource(snapshot: UsageSnapshot(product: .claude, observedAt: Date(timeIntervalSince1970: 0), state: .ready))
    let coordinator = UsageCoordinator(codexProvider: .missing, claudeSource: source, now: { Date(timeIntervalSince1970: 601) }, codexTTL: 60, claudeTTL: 600)
    await coordinator.refreshClaude()
    XCTAssertEqual(coordinator.snapshots[.claude]?.state, .stale)
}
~~~

- [ ] **Step 2: Verify failure**

Run: swift test --filter UsageCoordinatorTests

Expected: FAIL because UsageCoordinator is absent.

- [ ] **Step 3: Implement isolated refresh state**

Define ClaudeSnapshotReading with load() throws -> UsageSnapshot?. refreshAll invokes refreshCodex then refreshClaude without allowing a failed product to overwrite the other. refreshClaude preserves existingStatusLine and awaitingFirstResponse from setup; otherwise it loads the private snapshot and switches ready to stale when now minus observedAt exceeds claudeTTL. start creates one cancellable task sleeping 60 seconds between Codex refreshes. stop cancels it. A filesystem watcher may call only refreshClaude.

- [ ] **Step 4: Verify pass and commit**

Run: swift test --filter UsageCoordinatorTests && swift test

Expected: PASS.

~~~bash
git add Sources/SpentCore/State/UsageCoordinator.swift Tests/SpentCoreTests/UsageCoordinatorTests.swift
git commit -m "feat: coordinate provider freshness"
~~~

### Task 6: Build the accessible menu-bar UI and user-directed integration

**Files:**
- Create: Sources/Spent/App/SpentAppDelegate.swift
- Create: Sources/Spent/App/MenuBarContent.swift
- Create: Sources/Spent/App/UsageDisplayModel.swift
- Create: Sources/Spent/App/ClaudeUsageFileWatcher.swift
- Create: Sources/Spent/App/LaunchAtLoginService.swift
- Modify: Sources/Spent/App/SpentApp.swift
- Create: Sources/Spent/Resources/codex-mark.pdf
- Create: Sources/Spent/Resources/claude-mark.pdf
- Create: Tests/SpentTests/UsageDisplayModelTests.swift
- Create: README.md

**Interfaces:**
- Produces UsageDisplayModel(snapshot:), MenuBarContent, a debounced ClaudeUsageFileWatcher, and LaunchAtLoginService.
- The UI consumes UsageCoordinator only; it never reads provider files or processes directly.

- [ ] **Step 1: Write failing display tests**

~~~swift
import XCTest
@testable import Spent
@testable import SpentCore

final class UsageDisplayModelTests: XCTestCase {
    func testReadyCodexUsesMarkAndBothWindows() {
        let snapshot = UsageSnapshot(product: .codex, observedAt: .now, windows: [UsageWindow(durationMinutes: 300, usedPercent: 38, resetsAt: nil), UsageWindow(durationMinutes: 10080, usedPercent: 61, resetsAt: nil)], state: .ready)
        let model = UsageDisplayModel(snapshot: snapshot)
        XCTAssertEqual(model.iconResourceName, "codex-mark")
        XCTAssertEqual(model.accessibilityLabel, "Codex 사용량")
        XCTAssertEqual(model.compactText, "5h 38% · 7d 61%")
    }

    func testStaleClaudeOmitsOldPercentage() {
        let model = UsageDisplayModel(snapshot: UsageSnapshot(product: .claude, observedAt: .now, windows: [UsageWindow(durationMinutes: 300, usedPercent: 22, resetsAt: nil)], state: .stale))
        XCTAssertEqual(model.compactText, "갱신 필요")
    }
}
~~~

- [ ] **Step 2: Verify failure**

Run: swift test --filter UsageDisplayModelTests

Expected: FAIL because UsageDisplayModel is absent.

- [ ] **Step 3: Implement display, setup, and service behavior**

UsageDisplayModel maps codex to codex-mark and Codex 사용량, and claude to claude-mark and Claude Code 사용량. MenuBarContent renders both template images, compact text, reset time using Date.FormatStyle.dateTime.hour().minute(), last observation time, a 새로고침 button, and 종료 button. Attach accessibilityLabel to every product mark. When width is constrained, preserve each mark plus nearest window; retain all windows in the popover.

SpentAppDelegate calls NSApp.setActivationPolicy(.accessory). First launch resolves CLIs, copies signed SpentRelay to ~/Library/Application Support/Spent/bin/SpentRelay with mode 0o755, but never writes Claude settings. When no Claude snapshot exists, map state to awaitingFirstResponse and show Claude 연동하기. Its sheet copies the guide command and opens the settings file; it does not claim completion until the relay writes a valid snapshot. A DispatchSource filesystem watcher watches write, rename, and delete, recreates itself after rename/delete, debounces for 100 milliseconds, then calls coordinator.refreshClaude. Wrap SMAppService.mainApp.register and unregister behind LaunchAtLoginService; expose an off-by-default 로그인 시 Spent 실행 toggle.

Place reviewed official monochrome PDF marks at the two resource paths. If release approval for either mark is unavailable, stop the release instead of substituting an unapproved mark.

- [ ] **Step 4: Write README and verify**

README must document prerequisites, automatic detection, each provider data path, Claude’s first-response and existing-status-line states, removal behavior, and this exact privacy promise: Spent never reads or sends account tokens, prompts, source code, conversation transcripts, or project paths.

Run: swift test && swift build

Expected: PASS.

- [ ] **Step 5: Commit**

~~~bash
git add Sources/Spent Tests/SpentTests README.md
git commit -m "feat: show Spent usage in the menu bar"
~~~

### Task 7: Validate real providers and release safety

**Files:**
- Create: docs/validation/2026-07-11-spent-manual-validation.md
- Modify: README.md

**Interfaces:**
- No new runtime interface; creates reproducible release evidence.

- [ ] **Step 1: Run final automated verification**

Run: swift test && swift build -c release

Expected: all tests PASS and release executables build.

- [ ] **Step 2: Validate Codex**

On a machine with an existing Codex ChatGPT login, launch Spent and confirm the app reports only the two app-server rate-limit windows, observation time, and reset times. In a debug fixture with usedPercent 101, confirm the UI reads 지원되지 않는 Codex 버전 or 확인 불가, never 101%.

- [ ] **Step 3: Validate Claude safety**

On a profile with no custom Claude status line, launch Spent, complete one Claude request, and confirm the snapshot is mode 600 and contains only product, observation time, windows, percentages, and reset times. On another profile with an existing status line, confirm ~/.claude/settings.json is byte-for-byte unchanged and UI says 기존 Claude status line 사용 중 — 연동 안 함. On removal, confirm only Spent’s matching status line is removed.

- [ ] **Step 4: Validate UI and record evidence**

In light and dark appearance, check both marks are monochrome template images, product names are VoiceOver-readable, and every absent/stale/error state has text. Record app version, Claude/Codex versions, pass/fail result, and blockers in the validation document. Do not record identifiers, exact usage numbers, prompts, or paths.

- [ ] **Step 5: Commit**

~~~bash
git add README.md docs/validation/2026-07-11-spent-manual-validation.md
git commit -m "docs: record Spent release validation"
~~~

## Plan Self-Review

- Spec coverage: Tasks 1–2 establish native app and safe discovery; Task 3 implements exact Codex readings; Task 4 uses only official Claude status-line data and preserves existing configuration; Task 5 covers freshness and isolated failures; Task 6 covers approved product marks, accessibility, setup, watcher, startup toggle, and privacy; Task 7 covers real-provider, removal, and UI validation.
- Placeholder scan: no deferred implementation marker remains. Approved brand marks are an explicit release gate, not a license to substitute an unreviewed asset.
- Type consistency: providers emit UsageSnapshot; UsageWindow consistently contains durationMinutes, usedPercent, and resetsAt; UsageCoordinator keys snapshots by ProductID; UI starts from UsageDisplayModel(snapshot:).
