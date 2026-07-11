# Spent release validation — 2026-07-11

## Build record

- App version: unversioned Swift package build; no release version metadata is
  defined in the package.
- Codex CLI version: not collected.
- Claude Code version: not collected.
- Automated result: **PASS** — `swift test && swift build -c release` completed
  successfully. The test suite ran 33 tests with zero failures, and production
  `Spent` and `SpentRelay` executables built successfully.
- Automated evidence: the suite covers invalid Codex percentages, private
  Claude relay snapshot permissions, and unchanged Claude settings bytes for
  the user-directed setup guide.

## Manual provider validation

Manual provider validation was **not run** in this build environment. No
authenticated provider session, provider version, account identifier, exact
usage value, prompt, project path, or local filesystem path was recorded.

| Check | Result | Blocker / evidence |
| --- | --- | --- |
| Codex authenticated reading shows only the two app-server windows, observation time, and reset times | Not run | Requires an existing authenticated Codex ChatGPT login and an interactive Spent launch. |
| Invalid Codex percentage never displays `101%` and instead presents a safe unavailable/unsupported state | Automated pass; manual not run | `CodexAppServerClientTests.testCodexProviderRejectsInvalidPercentage` passed. Interactive rendering still needs a debug-fixture check. |
| Claude with no custom status line writes a private snapshot containing only product, observation time, windows, percentages, and reset times | Not run; static blocker found | The stored relay JSON currently contains observation time and windows only; it does not contain `product`. An isolated-profile request remains required after the schema meets the release requirement. |
| Existing Claude status line remains byte-for-byte unchanged and shows `기존 Claude status line 사용 중 — 연동 안 함` | Not run; static blocker found | The setup guide test confirms that it does not mutate settings, but the current UI text differs from the required release-validation text. A second isolated profile remains required after that text is aligned. |
| Removing relay integration changes only the user-selected relay invocation | Not run | Spent never writes Claude settings; this must be confirmed after a user manually removes their own relay invocation. |
| Light and dark appearances use the supplied unchanged monochrome marks; product names are VoiceOver-readable; absent, stale, and error states have text | Not run | Requires interactive light/dark and VoiceOver inspection. |

## Release disposition

Automated release verification passed, but this is **not manual-provider release
approval**. Resolve the two static blockers and complete the unchecked
interactive checks on isolated, authenticated profiles before approving a public
release. Record only the result and blocker status; do not add account
identifiers, exact usage numbers, prompts, or local paths to this document.
