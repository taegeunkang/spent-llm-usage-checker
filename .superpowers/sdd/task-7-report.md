# Task 7 report — release validation and documentation

## Delivered

- Committed `846786e docs: record Spent release validation`.
- Updated `README.md` to state that Spent packages the supplied `gpt.png` and
  `claude.webp` marks unchanged.
- Added `docs/validation/2026-07-11-spent-manual-validation.md` with the
  automated evidence, manual-validation matrix, privacy-safe recording rules,
  and release disposition.

## Verification

- `swift test && swift build -c release` passed on 2026-07-11.
- 33 automated tests passed with zero failures.
- Production `Spent` and `SpentRelay` executables built successfully.

## Manual validation status

No authenticated provider sessions or interactive appearance/VoiceOver checks
were run. The validation record deliberately contains no account identifiers,
exact usage values, prompts, project paths, or local paths.

Two static release blockers were recorded for follow-up:

1. The Claude relay's stored JSON lacks the required `product` field.
2. The existing-Claude-status UI copy differs from the required safety text.

The parent agent was notified; this task did not change runtime code.

## Release blocker remediation

- The Claude relay now persists `product: "claude"` with its observation time
  and windows. The regression test asserts the stored JSON contains exactly
  `product`, `observedAt`, and `windows`, and no status-line input metadata.
- The existing-status UI now reads exactly `기존 Claude status line 사용 중 — 연동 안 함`.
  The existing guide tests continue to prove user-directed setup leaves
  `settings.json` byte-for-byte unchanged.
- TDD evidence: both new regression tests failed before the production changes
  and passed afterward.
- Final verification on 2026-07-11: `swift test && swift build -c release`
  passed, with 34 XCTest tests and both production executables built.
