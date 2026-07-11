# Spent

Spent is a local macOS menu-bar app for displaying the usage-limit windows last
reported by Codex and Claude Code.

## Prerequisites

- macOS 14 or later
- Codex and/or Claude Code installed and signed in through their own CLI
- For Claude usage, a Claude Code status line configured by you after at least
  one Claude API response has supplied rate-limit information

At launch, Spent checks the login-shell `PATH` and common installation locations
for `codex` and `claude`. It does not install, sign in to, or configure either
CLI. Codex is read using its local `app-server` protocol.

## Local data

- Codex: read directly from the locally installed Codex CLI; Spent does not
  keep a separate Codex data file.
- Claude relay snapshot:
  `~/Library/Application Support/Spent/claude-usage-snapshot.json`
- Claude settings you control: `~/.claude/settings.json`
- Installed local relay helper:
  `~/Library/Application Support/Spent/bin/SpentRelay`

The relay writes only the reported usage windows and observation time. Its
snapshot is local and is watched by the app so a new Claude response can update
the menu bar.

Spent packages the supplied `gpt.png` and `claude.webp` product marks unchanged.

## Claude setup and states

If Claude Code is not installed, Spent shows `설치되지 않음`. If it is installed
but has not produced a status-line response yet, Spent shows `Claude에서 첫 요청 후
표시`. When you select `Claude 연동하기`, the sheet copies the relay command and
opens your settings file only after you press its action button. You add the
command yourself; Spent never writes or updates `settings.json`. The UI does not
report setup as complete until the relay writes a valid, non-empty snapshot.

If you already use a custom status line, Spent detects that setting read-only,
retains it, and selects existing-status-line guidance. Update it yourself to
invoke the relay with the same status-line JSON input; Spent never replaces your
command.

## Removal

Quit Spent, remove the launch-at-login setting from the app if enabled, then
delete `~/Library/Application Support/Spent/`. This removes the relay helper and
Claude usage snapshot. Your Claude settings file is yours and is never changed
by Spent, so remove any relay invocation from it manually if you no longer want
to use it.

## Privacy

Spent never reads or sends account tokens, prompts, source code, conversation transcripts, or project paths.
