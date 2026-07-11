# Task 6 report — accessible menu-bar UI and user-directed Claude setup

## Delivered

- Added `UsageDisplayModel`, with template-resource names, Korean accessibility
  labels, and compact provider-state-aware usage text.
- Replaced the placeholder menu with a `MenuBarExtra` label that shows both
  product marks and degrades to the nearest usage window in constrained space.
  The popover retains every window, reset time, and last reported time.
- Added accessible template product-mark rendering, refresh and quit controls,
  and an off-by-default launch-at-login toggle backed by `SMAppService`.
- Added the accessory app delegate. It resolves CLIs, installs an available
  `SpentRelay` next to the app into
  `~/Library/Application Support/Spent/bin/SpentRelay` with mode `0755`, starts
  refreshes, and stops work on termination.
- Added a filesystem watcher for the Claude snapshot directory. It listens for
  write/rename/delete events, recreates the source after rename/delete, and
  debounces Claude-only refreshes for 100 ms.
- Added the `Claude 연동하기` sheet. Its explicit action copies the guide command
  and opens the user’s existing settings path; no production code writes,
  creates, restores, or claims to update `~/.claude/settings.json`.
- Added the required README coverage, including prerequisites, paths, Claude
  first-response and existing-status-line flows, removal instructions, and the
  exact privacy promise.

## Approved marks

The user supplied and authorized these project-local source assets:

- `/Users/mars/Documents/checker/ChatGPT.png`
- `/Users/mars/Documents/checker/Claude.webp`

The requested generative background-extraction attempt was discarded because it
changed the approved mark. Deterministic AppKit raster processing was used on
copies instead:

- `ChatGPT.png`: removed only the solid `#4D7A54` green background, retained
  the black mark, cropped transparent outer padding, and packaged it as
  `Sources/Spent/Resources/codex-mark.pdf`.
- `Claude.webp`: retained its alpha and mark, trimmed only transparent outer
  padding, and packaged it as `Sources/Spent/Resources/claude-mark.pdf`.

Native Quick Look rendered both final PDFs successfully and visually confirmed
the expected black Codex mark and Claude mark without the removed green field.

## TDD evidence

1. Added `UsageDisplayModelTests` before the implementation.
2. Ran `swift test --filter UsageDisplayModelTests`; it failed as expected with
   `cannot find 'UsageDisplayModel' in scope`.
3. Implemented the smallest display model and reran the focused suite: 2 tests,
   0 failures.

## Verification

- `swift test` — passed: 32 tests, 0 failures.
- `swift build` — passed.
- `git diff --check` — passed with no whitespace errors.

## Implementation note

`UsageCoordinator` now explicitly conforms to `ObservableObject`; this is the
minimal interface change that lets SwiftUI observe its existing `@Published`
snapshots. No provider files or processes are accessed from the UI.

## Asset-decision supersession

The user superseded the normalized-PDF decision after the initial commit. The
resource files are now direct, byte-for-byte copies of the renamed authorized
originals, with no crop, recolor, background removal, or conversion:

- `/Users/mars/Documents/checker/gpt.png` → `Sources/Spent/Resources/gpt.png`
  (`08bf1514789a1731d5345f51b68e7fcb3d56716d57fe1c4fc195732f7352e098`)
- `/Users/mars/Documents/checker/claude.webp` →
  `Sources/Spent/Resources/claude.webp`
  (`c819e3bebe7d580eb437d84c7fbf14e6612678b9b8bc37b3aed04649597e7912`)

`UsageDisplayModelTests` was updated first to require the direct resource names
and failed against the previous names, then passed after the model was updated.
The former processed PDFs were removed. SwiftUI applies only resizable display
sizing to these original assets.
