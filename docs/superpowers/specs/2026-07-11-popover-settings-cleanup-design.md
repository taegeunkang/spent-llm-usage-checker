# Popover and Settings Cleanup Design

## Goal

Remove duplicate usage text from the menu-bar popover and place the login-launch control in the dedicated settings window.

## Popover

- Keep the product icon and `Codex 남은 사용량` or `Claude 남은 사용량` heading.
- Remove the compact `5h … · 7d …` text from the heading’s trailing edge.
- Keep the detailed five-hour and seven-day rows, reset times, last report time, refresh button, settings button, and quit button.
- Remove the login-launch toggle from the popover.

## Settings Window

- Add an `앱 실행` section below the existing menu-bar display section.
- Put the existing launch-at-login binding in this section.
- Label the control `로그인 시 자동 실행`.
- Continue using `LaunchAtLoginService`, so enabling and disabling still registers or unregisters the native app with macOS.

## Validation

- Add a focused test for the settings launch-at-login binding label/configuration where practical.
- Build the Swift package and the native Xcode app target.
- Manually verify that the popover has one remaining-usage display per window and that the new settings toggle changes launch-at-login state.
