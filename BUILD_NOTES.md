# WindowSwitcher — Build Notes

## FINAL-001 intake (30 November 2026)

- Canonical approved contract copied without rewriting to `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/COMPLETION_SPEC.md`. The active gate dashboard is in `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/COMPLETION_REGISTER.md`; earlier A–F evidence remains historical until reconciled against FINAL-001.
- Environment inspected: macOS 27.2.1 (26B131), Xcode 27.2 (27B52), macOS SDK 27.2, Apple Swift 6.4.2, Apple Silicon arm64, installed app ad-hoc signed with identifier `com.joakimthomter.WindowSwitcher` and no Team ID. The project has its own Git repository; `main` matched `origin/main` and the worktree was clean before intake. The copied specification and supplied attachment have the same SHA-256 `1fc4bd4617caf65ea9a158876ffca2ac385db918cb9e520723abebb863f6c66b`.
- G01 physical Command+Tab behavior was requested from the owner. Existing unit results are 42/42 on v1.3.2-b8; no test was rerun because only documentation changed. G02 audit found synchronous window discovery in the event-tap callback; record as WS-014 work rather than claiming a measured input fault. No new Release was built or installed for this documentation intake.

## How to Build and Run

### Requirements
- macOS 15 (Sequoia) or later
- Apple Silicon (`arm64`)
- Xcode / Swift 6 toolchain (no third-party dependencies)

### Build & Package `.app` Bundle
```bash
/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/build.sh
```

This compiles the Release binary for `arm64`, packages the menu bar app with `AppIcon.icns`, and verifies its ad-hoc signature. A successful build replaces the previous project-local bundle.

### Install and Run

Quit any running WindowSwitcher copy before installing. The install command checks the packaged app and copies it to `/Applications/HOMEDEV/WindowSwitcher.app`. It stops if that path already exists. Preserve any existing installation before replacing it.

```bash
/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/build.sh --install
/usr/bin/open /Applications/HOMEDEV/WindowSwitcher.app
```

Turn on WindowSwitcher in **System Settings → Privacy & Security → Device Control and Data Access** on the tested macOS 27.2.1 Mac. Earlier macOS releases call the pane **Accessibility**. Apple restored that pane name in macOS 27.3 beta 2. Select the HOMEDEV copy, then quit and relaunch WindowSwitcher. Quit AltTab before testing the default Option+Tab shortcut.

### Run Unit Tests
```bash
swift test --package-path /Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher
```

### Rebuild the App Icon

The supplied SVG, 1024 px PNG master, and complete `AppIcon.iconset` live in `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Resources/brand`. The build packages the `AppIcon.icns` compiled from those ten supplied PNGs. The provisional icon files in the parent Resources directory are retained as the previous design.

Compile a candidate ICNS into a fresh directory with the macOS `iconutil`.

```bash
resources=/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Resources/brand
candidate=$(mktemp -d /tmp/window-switcher-icon.XXXXXX)
/usr/bin/iconutil -c icns "$resources/AppIcon.iconset" -o "$candidate/AppIcon.icns"
```

### Independent Verification

- **Original build, 29 November 2026:** `swift test` passed 7 of 7 tests in a fresh copy of the project. The original `build.sh` built the arm64 Release app in that copy, the packaged Info.plist passed `plutil -lint`, and the app passed `codesign --verify --deep --strict`.
- **Icon packaging:** The edited script passed `bash -n`. The source Info.plist passed `plutil -lint`. All ten iconset PNGs have the required dimensions, and `iconutil` rebuilt and decoded `AppIcon.icns`. The isolated arm64 Release candidate at `/tmp/window-switcher-icon-build.CTmOxd/dist/WindowSwitcher.app` contains the matching icon and icon key and passed strict signature verification. The installer rejected the original iconless bundle before writing anything to HOMEDEV.
- **HOMEDEV install:** Joakim approved the icon provisionally, pending separate brand assets. The installer used the isolated candidate and preserved the original project-local bundle. The installed `/Applications/HOMEDEV/WindowSwitcher.app` has the matching icon and passed strict signature verification. The icon appeared in the macOS app picker for HOMEDEV. First launch displayed the Accessibility onboarding window and stayed running. AltTab was stopped before installation.
- **Live acceptance:** The denied-Accessibility onboarding check passed on first launch. The app's instructions call the pane Accessibility, while this Mac shows Device Control and Data Access. Toggling the existing WindowSwitcher row off and back on did not clear the installed app's prompt after relaunch. The exact HOMEDEV bundle was selected in the System Settings app picker for Joakim to approve. The remaining desktop checks await a working grant and joint testing. One display was online. Verify that Tab, arrows, and Enter work in a different app after closing the panel before continuing with the wider checklist.
- **Branded HOMEDEV update:** All eight Swift tests passed, including the pane-name test across earlier macOS, 27.2.1, and 27.3. The arm64 Release candidate at `/tmp/window-switcher-brand-build.S16ymy/dist/WindowSwitcher.app` passed strict signature verification. The installed HOMEDEV copy passed the same check and matched the candidate's icon. The revised dialog displayed Device Control and Data Access in full, its Open System Settings button opened that pane, and the pane displayed the new icon. The previous installed app is archived at `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/window-switcher-before-brand-20261129-044435.tar.gz`.
- **Branded build access check:** The WindowSwitcher row initially showed as enabled while Check Again and a clean relaunch both left the permission prompt visible. After Joakim removed the existing row and added the exact HOMEDEV bundle again, the prompt closed and the macOS privacy service returned Accessibility Allowed for the running HOMEDEV process. The cause of the initial mismatch remains unverified.
- **Branded update verification artifacts:** Codex retained the verified build and unit-test products at `/tmp/window-switcher-brand-build.S16ymy` (241 MB), the isolated dialog preview at `/tmp/window-switcher-brand-preview.t9lVxv` (1.5 MB), and the rollback staging copy at `/tmp/window-switcher-install.9h2qF2` (1.3 MB). The verified archive in HOMEDEV is 352 KB.

## Settings & Storage

- **Single source of truth:** `UserDefaults` (`SettingsStore`).
- **One-time migration:** On first launch, if a legacy Phase 1 `~/Library/Application Support/WindowSwitcher/settings.json` exists, its values (`groupByApp`, `maxStackRows`, `showMinimized`, `scope`) are migrated once into `UserDefaults`. After migration, `settings.json` is never read or written again.
- **Settings Window (source candidate):** Open from the menu bar item (`Settings…`) or `⌘,`. The resizable sidebar has **Switcher**, **Controls**, **Apps**, and **General**. Settings use the existing store and apply immediately.
  - **Switcher:** Group windows by app, max rows per stack, show minimized windows, display scope, sort order, and how the panel behaves when modifier keys are released.
  - **Controls:** Two configurable keyboard slots using `{ trigger, action }` (`ShortcutBinding`). Slot 1 defaults to `⌥Tab`; Slot 2 defaults to disabled. The shortcut menu exposes a `⌘Tab` preset. The validator rejects modifier-less combos and duplicates across slots, including bindings that overlap with Shift for reverse cycling. Trackpad gestures can be disabled or set to a three- or four-finger vertical swipe.
  - **Apps:** Ignore list stored by bundle identifier. Supports adding from running apps or choosing any `.app` bundle from `/Applications`.
  - **General:** Launch at login (`SMAppService.mainApp`).

### Controls and Settings milestone

- **Settings candidate:** Eight Swift tests passed. The isolated arm64 Release and strict signature checks passed. Opening Settings via `⌘,` showed the sidebar and Switcher controls on macOS 27.2.1. The remaining page navigation run was interrupted when the computer-control session reset. The HOMEDEV copy has the previous Settings layout.
- **Command+Tab probe:** The signed, disposable probe was copied to `/Applications/HOMEDEV/WindowSwitcherInputProbe.app` after macOS did not add the `/tmp` copy to Device Control and Data Access. The HOMEDEV probe gained access. Its HID tap remained enabled with the key-down/key-up mask, but two 15-second runs counted zero `⌘Tab` or `⌘⇧Tab` events. The user has not confirmed whether physical presses occurred during the capture window. A read-only symbolic-hotkey query showed macOS shortcut IDs 1 and 2 disabled on this Mac.
- **Trackpad feasibility:** The live AltTab Settings offered separate three- and four-finger vertical gestures. The running AltTab process had an enabled HID gesture listener. WindowSwitcher still needs to verify gesture delivery, matching by finger count and axis, and normal scrolling and pointing before enabling the gesture control.
- **Retained verification files:** Codex owns the source and test products at `/tmp/window-switcher-settings-build.VtSkVz` (243 MB), the isolated Settings preview at `/tmp/window-switcher-settings-preview.XQdopw` (1.5 MB), and the disposable input probe directory at `/tmp/window-switcher-command-tab.XKuHgd` (104 KB).
- **Controls candidate, 29 November 2026:** The source now supports three- or four-finger vertical gesture selection, a dedicated gesture recognizer, a listen-only HID gesture tap, and a `⌘Tab` preset in Controls. Nine Swift tests passed. The isolated arm64 Release at `/tmp/window-switcher-milestone-build.j589IN/dist/WindowSwitcher.app` passed strict signature and Info.plist checks. Its binary hash matches the HOMEDEV installation. The previous HOMEDEV app is archived at `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/window-switcher-before-controls-20261129-061204.tar.gz` and retained as a bundle at `/tmp/window-switcher-milestone-build.j589IN/previous-HOMEDEV-WindowSwitcher.app`. The new signature caused a permission prompt on first launch. The current app needs a fresh Device Control and Data Access grant before live keyboard and gesture acceptance. During removal of the stale WindowSwitcher row, System Settings also removed a selected Admiralty row. Restore `/Applications/HOMEDEV/Admiralty.app` access before completion.
- **Background swipe candidate, 29 November 2026:** System Settings showed the installed WindowSwitcher enabled. Admiralty was still absent and its Add action needed Touch ID. Joakim reported that the installed gesture only worked with WindowSwitcher Settings open. The new candidate uses raw contacts from Apple's private MultitouchSupport framework and keeps recognition separate for each device. Missing framework symbols or a device that cannot start leave the keyboard available and show an unavailable message in Controls. A process with no windows received 38 contact frames from the built-in trackpad on macOS 27.2.1. The recognizer tests and the signed arm64 Release build passed. The native header preview showed uppercase app headings and separate window rows. Physical three- and four-finger activation, keyboard switching, and external trackpads still need live acceptance. The new candidate is staged at `/tmp/window-switcher-background-build.5k33Sm/dist/WindowSwitcher.app`.
- **Background swipe HOMEDEV install:** After Joakim reported that the UI and gesture were unchanged, the installed binary was confirmed to be the older build. The new signed Release was installed at `/Applications/HOMEDEV/WindowSwitcher.app`. Its SHA-256 matches the isolated candidate (`412df1ae1a76ed42b06108ebd2dfa947e795d0450d7d46b42a4e9ce18ee85817`). The replaced bundle is archived at `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/window-switcher-before-background-swipe-20261129.tar.gz` and also retained at `/tmp/window-switcher-background-build.5k33Sm/previous-installed-WindowSwitcher.app`. The new app prompted for Device Control and Data Access again. The stale WindowSwitcher row was removed with only that row selected, and the current bundle was added. Admiralty remained enabled. The running app logged `Background trackpad capture started: true` at 10:22:39. Live physical swipe and UI acceptance remain pending.
- **Live acceptance after install:** The running app logged four three-finger vertical swipes and one four-finger vertical swipe. Joakim confirmed that a swipe opens WindowSwitcher with Settings closed and that the new grouped header design is visible. The ⌘Tab shortcut still needs a physical key check.

## RP1 — Keyboard Activation Repair (29 November 2026)

### Appearance candidate (29 November 2026)

- Settings save Small, Medium and Large panel sizes and System, Light and Dark panel appearances. Older saved settings default to Medium and System. Unknown saved values recover to those defaults.
- Shared panel dimensions and wrapping use size factors 0.85, 1.00 and 1.15. Medium retains existing dimensions. The appearance setting applies to the switcher panel while the Settings window follows macOS.
- The full Swift test suite passed 17/17 tests, including new persistence, invalid-value and wrapping checks.
- The non-installing build produced an arm64 Release candidate at /Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/dist/WindowSwitcher.app. Strict code-signature verification and Info.plist validation passed. Signature is ad-hoc with no Team ID. Candidate executable SHA-256 is f80ad1eabcd5e7a93ffbe52cec406d4b0a2c2154f245729959b3267bbf21e71c.
- The candidate is installed at /Applications/HOMEDEV/WindowSwitcher.app with matching executable hash and a verified signature. The previous bundle is preserved at /Applications/HOMEDEV/.HOMEDEV_BACKUPS/20261129-151154_WindowSwitcher-before-appearance.tar.gz. System Settings showed WindowSwitcher access on and the installed app running. Native visual checks passed for Large/System, Small/Dark, Medium/Light and Large/Dark. The app headers remained distinct and centered, selection visible, and controls uncropped; long window titles ellipsized. All six choices responded in Settings, then Large/System was restored. The nine pairings were not all checked. Physical RP1 shortcut acceptance remains open. The source snapshot is backed up in the private GitHub repository at commit 6974aac, tagged v1.0.0-b1.

- **Status:** PASS for automated verification (tests, Release build, signature). Physical ⌘Tab interception still requires manual acceptance.
- **Observed failure:** With Shortcut 1 = ⌘Tab (Shortcut 2 disabled), a physical ⌘Tab opened the native macOS switcher instead of WindowSwitcher. Trackpad activation worked.
- **Root cause:** The app's keyboard engine is sound but its **runtime activation was gated on `AXIsProcessTrusted()`**. On this Mac (macOS 27.2.1) that read can remain stale/ineffective for a running process after a grant (documented in the November entries above and measured in community testing), so `HotkeyManager.start()` was never reached; the session keyboard event tap was never created; ⌘Tab fell through to the native switcher. The gesture recognizer uses the private MultitouchSupport framework, which needs no permission, so gestures kept working.
- **Evidence:** (1) A probe replicating the app's exact tap (`.cgSessionEventTap`, `.headInsertEventTap`, `.defaultTap` active) on this machine received a synthesized ⌘Tab keyDown (`type=10`, key 48, Command flag) and returning `nil` removed that keyDown from a downstream tail tap — proving the suppression mechanism works here; `AXIsProcessTrusted()`/`CGPreflightListenEventAccess`/`CGPreflightPostEventAccess` all returned true in this session. (2) Community measurement on macOS 27.2: permission-check functions return stale values until restart, while `CGEvent.tapCreate` reflects readiness immediately — the reliable signal is actually creating the tap. (3) Earlier installs here repeatedly left the permission prompt visible while the System Settings row showed enabled.
- **Correction (existing architecture, no new subsystem):**
  - `AppDelegate.activatePrivilegedSubsystems()`: permission state now reports from the **alive event tap** (`hotkeyManager.isRunning`) instead of `AXIsProcessTrusted() && tapStarted`.
  - `AppDelegate.startBackgroundPermissionCheck()`: each 1.5 s tick **attempts `hotkeyManager.start()` directly** (idempotent; `CGEvent.tapCreate` returns nil until the grant is effective). The tap self-heals the moment a grant lands, without trusting the stale AX bool and without relaunch.
  - `HotkeyManager`: routing extracted into internal pure decisions (`keyDownDecision`, `keyUpDecision`, `flagsChangedReleasesSession`, `applySessionState`) so the keyboard lifecycle is unit-testable; tap plumbing, event masks, matching, and swallow semantics unchanged. `NavigationDirection` now `Equatable`.
- **Changed files:** `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/HotkeyManager.swift`, `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/AppDelegate.swift`, `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Tests/WindowSwitcherTests/WindowSwitcherTests.swift`.
- **Tests:** 15/15 pass (`swift test --package-path …` with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`; the CLI toolchain breaks SwiftUI macros). Six new focused tests: ⌘Tab forward + ⇧ reverse matching, default ⌥Tab matching, unclaimed-shortcut passthrough (native fallback preserved), navigation keys while active, modifier-release commit + state reset, Escape cancellation without a stale commit.
- **Build:** `./build.sh` (non-installing) produced the signed Release candidate. Candidate verified: `codesign --verify --deep --strict` → OK, ad-hoc (`Signature=adhoc`, `TeamIdentifier=not set`, identifier `com.joakimthomter.WindowSwitcher`), `plutil -lint` OK.
- **Candidate:** `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/dist/WindowSwitcher.app` (binary SHA-256 `ad9a17b859c4f568f8ee6fb88aa2e32341630fc753fceb2b72f35b274d8628e5`).
- **HOMEDEV untouched:** installed binary SHA-256 before and after `= 412df1ae1a76ed42b06108ebd2dfa947e795d0450d7d46b42a4e9ce18ee85817`. No rollback archive created (Codex owns that after manual acceptance).
- **Permission risks / manual acceptance:** The candidate must be granted **Device Control and Data Access** (Accessibility) for the active tap to start; the app now retries tap creation every 1.5 s so a grant does not require relaunch. For independent testing, quit the HOMEDEV copy first so two instances never both claim ⌘Tab; the candidate and HOMEDEV share bundle id `com.joakimthomter.WindowSwitcher`, so run only one instance at a time and verify the candidate's own row is enabled after first launch. If physical ⌘Tab still opens the native switcher *with the menu bar showing "Device Control and Data Access: Granted"*, the next step is requesting Input Monitoring (`CGRequestListenEventAccess`) as well — macOS point releases have differed on key-tap requirements (AltTab requests both).
- **Deferred to manual acceptance (K01–K11):** ⌘Tab with Settings closed + another app foreground; native switcher absent; repeated Tab cycling; ⇧Tab reverse; Command-release commit; Escape cancel; input resume; disabling/removing the ⌘Tab slot restores native switching; both slots persist across relaunch; three- and four-finger gestures still work; grouped and ungrouped layouts unchanged.

Background swipe verification files retained by Codex:

| Path | Size | Use |
| --- | --- | --- |
| `/tmp/window-switcher-background-build.5k33Sm` | 136 MiB | Staged signed Release and its build products |
| `/tmp/window-switcher-contacts.3ktocp` | 168 KiB | Contact capture probe and diagnostics, including the failed initial probe |
| `/tmp/window-switcher-header-preview.tyAOV1` | 165 MiB | Native fixture preview and build products, including an invalid initial offscreen render |
| `/tmp/window-switcher-gesture-tests` | 189 MiB | Reused Swift test build products |

## Panel Behaviour & Layout

- Non-activating `NSPanel` with `FirstMouseHostingView` so the very first click on any tile registers immediately without activating the panel.
- Grouped cards use a larger app icon and a bold, centered uppercase app name. Window rows retain their smaller icons and left-aligned titles, with focus highlighted on the selected window.
- Maximum width is capped to the active display's `visibleFrame.width - 48 pt` (24 pt margin on each side); content wraps into multiple rows in reading order with no horizontal clipping.
- Maximum height is capped to `visibleFrame.height - 48 pt` with vertical scrolling beyond that.
- In "Keep panel open" mode, releasing modifiers leaves the panel open; `Tab`, `Shift+Tab`, arrow keys, and the configured shortcut continue to navigate, `Enter` or clicking a tile commits, and `Esc` or clicking outside closes without changing focus.

## Required Permissions & Why

1. **Accessibility (`AXIsProcessTrusted`) — Required**
   - Enumerate open and minimized windows across running regular applications (`kAXWindowsAttribute`, `kAXMinimizedAttribute`, `kAXTitleAttribute`, `kAXPositionAttribute`, `kAXSizeAttribute`).
   - Observe per-app focused-window changes (`AXObserver` with `kAXFocusedWindowChangedNotification`) for MRU ordering.
   - Un-minimize, raise (`kAXRaiseAction`), and focus (`kAXMainAttribute`, `kAXFocusedAttribute`) the selected window.
   - Create the session-level `CGEventTap` (`.cgSessionEventTap`, `.defaultTap`) to intercept configured shortcuts (and navigation/confirm/cancel keys while the panel is visible).

2. **Input Monitoring**
   - Not requested separately; a session-level `CGEventTap` with `.defaultTap` for keyboard events is covered by Accessibility permission on macOS 15.

3. **Screen Recording**
   - **Not requested** (thumbnails / ScreenCaptureKit remain out of scope).

## Private APIs Used

All private Accessibility SPI usage is isolated in `Sources/WindowSwitcher/PrivateAXBridge.swift` (unchanged from Phase 1):

- **`_AXUIElementGetWindow`**
  - Signature: `@_silgen_name("_AXUIElementGetWindow") private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: inout CGWindowID) -> AXError`
  - Purpose: Maps an `AXUIElement` window reference to its underlying `CGWindowID` so windows can be uniquely identified across refreshes and MRU updates.

## Known Issues / Scope Limits

- **Current Space only:** `kAXWindowsAttribute` returns windows on the current Space (plus minimized windows). Cross-Space window listing/switching is out of scope.
- **No thumbnails / overview grid:** Deferred to later phases.
- **Login Item registration:** `SMAppService.mainApp` requires running from a signed `.app` bundle (such as `dist/WindowSwitcher.app`); running a bare `.build/` executable directly cannot register as a Login Item.

## Batch A — Coverage and reliability (29 November 2026)

- **Implemented.** `WindowItem` now carries `isHidden` (from `NSRunningApplication.isHidden`), `isFullScreen` (standard AX `AXFullScreen` attribute; unknown stays false) and `isAppOnly`. `Focuser` unhides the owning app before raising, un-minimizes before focusing, and activates the app for app-only entries. `SwitcherCoverage.appOnlyEntries` builds distinct app-level entries for eligible regular apps without discoverable windows; `fetchWindows(includeWindowlessApps:)` emits them behind the new `showWindowlessApps` setting (default off). `WindowFilter` gained per-profile app scope (all/current/other vs frontmost pid) and `WindowSorter.applyMinimizedPlacement` implements move-to-end for suspended windows. `SwitcherViewModel.selectedWindow` no longer returns nil on a stale key and `sanitizeSelection()` drops dead keys on refresh. Display placement helpers: `activeDisplayScreen`, `pointerDisplayScreen`, `primaryDisplayScreen`.
- **A05 feasibility (owner decision pending).** AX enumeration is current-Space (+minimized) only; the only public per-window Space key `kCGWindowWorkspace` is deprecated "No longer supported" (10.8); a live probe on this machine (macOS 27.2.1) found 228 layer-0 CG windows of which 28 onscreen and 200 off-screen, with no supported Space identity and no AX elements for off-Space windows. Cross-Space discovery therefore has no supported API. Feasible alternative: activation-level jump via `NSRunningApplication.activate()` (app-level, no exact window choice); never label it "all Spaces". C05 remains blocked with A05. No new private APIs introduced.
- **Tests.** 22/22 pass (`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`). New: `testWindowStateFlagsDefaultToFalseAndCarryThrough`, `testAppScopeFilteringAllCurrentOther`, `testWindowlessAppOnlyEntriesAreDistinctAndDeduplicated`, `testMinimizedPlacementMovesSuspendedWindowsToEnd`, `testStaleSelectionFallsBackAndSanitizes`.
- **Unverified (needs hardware/physical checks):** unhide + exact focus of hidden-app windows (A04), minimized restore (A03), two-display placement (A06), full-screen enter/switch/exit (A07), app-only entry activation with the setting enabled (A08), mid-session window close (A10), two-Space coverage (A05, blocked).

## Batch B — Presentation (29 November 2026)

- **Implemented.** `PresentationMode` (Grouped Windows default / Window Grid / Application Icons / Titles) with truthful migration: saved settings without the new field map from the stored grouped/ungrouped layout (decoder falls back to the decoded `groupByApp`, not the default). Icons mode renders a horizontal app-icon strip — one icon per eligible app, selected icon emphasized with the app name beneath, activation of the app's most recently focused window; Tab/arrows walk apps, Up/Down step within the app stack. Titles mode renders a compact single-column list (leading icon, truncated text per the new `TitleDisplay` option, auto-scroll, full title via tooltip and accessibility label). `SwitcherPanelSize` gained `.auto` (scale 1.15/1.0/0.85 by window count) feeding the existing bounds-clamped layout. Truthful state indicators (minimized/hidden/full-screen) behind `showStateIndicators`; Space numbers are never shown (no supported API, see A05). `DisplayPlacement` (active/pointer/primary) selects the host display. Settings Switcher page: presentation picker replaces the group toggle (stored `groupByApp` stays in sync for compatibility), plus placement, row-text, indicators and windowless-apps controls. Small/Medium/Large and System/Light/Dark behaviour unchanged; Settings keeps the macOS theme.
- **Tests.** 26/26 pass. New: `testPresentationModeMigratesFromSavedGroupByApp`, `testAutoPanelSizeAdaptsToWindowCount`, `testIconsModeNavigationAcrossApps`, `testTitlesModeUsesCompactListNavigation`. Two initial test-expectation errors (wrap arithmetic) and one real decoder bug (migration read the default instead of the decoded flag) were fixed before green.
- **Not implemented by design:** B04 thumbnails (capture permission gate, no placeholder setting), B09 styling extras (P2).
- **Unverified (physical):** icons/titles visual + activation checks, auto-size bounds at low/high counts, indicator rendering, two-display placement, title options in all four modes.

## Batch C — Trigger Profiles, filtering and input (29 November 2026)

- **Implemented.** `TriggerProfile` (keyboard combo or gesture trigger, enabled state, app scope, display scope, per-profile minimized/hidden/full-screen/windowless inclusion, suspended move-to-end, presentation/size/theme/release-behaviour/hover overrides; `nil` override = global default). Settings saved before profiles synthesize them from the two slots and the gesture choice on read (`resolvedTriggerProfiles`), preserving saved behaviour; the first Controls edit materializes them. Sessions are profile-driven: `beginSession(with:backward:)` resolves effective settings purely (`TriggerProfile.resolveSessionSettings`), filters through `WindowFilter` (app scope vs frontmost pid, display scope, state inclusion) and applies overrides to presentation, size, theme, release behaviour and hover for that session only. Hotkey bindings now come from enabled keyboard profiles; duplicate or ambiguous enabled bindings are rejected in Settings (visible error, no silent reassignment); up to nine keyboard profiles in an expandable list. Foreground trigger exceptions (`foregroundTriggerExceptions`) suppress interception via a HotkeyManager pass-through decision. The global gesture picker keeps the gesture profile in sync. C10/C11 routing and navigation preserved; existing tests untouched and passing.
- **Tests.** 31/31 pass. New: `testTriggerProfileMigrationPreservesSavedBehavior`, `testTriggerProfileValidatorRejectsConflicts`, `testProfileOverridesApplyToSessionSettings`, `testForegroundExceptionSuppressesTriggerPassthrough`, `testSettingsRoundTripTriggerProfiles`. One test fixture bug (⌘⌥Z collides with generated ⌘⌥A–⌘⌥I) fixed before green.
- **Blocked:** C05 Space scope — see A05 feasibility record (no supported per-window Space API; owner decision pending).
- **Unverified (physical):** profile-to-session behaviour with real triggers, override isolation between sessions, add/remove UI up to nine, conflict rejection in the UI, VM/remote foreground exception, Keep-Open and hover choices per profile.

## Release v1.1.0 (build 2) — install record (29 November 2026 16:47)

- **Delivered.** Batches A+B+C on `main` (commits `866cc45`, `252a937`, `080b396`, release `df59200`), full suite 31/31, Release build via the project's non-installing script, strict ad-hoc verification, clean outgoing-diff secret scan. Installed to `/Applications/HOMEDEV/WindowSwitcher.app` (executable SHA-256 `5e70a625252aa4184324441cab9a7cc77b3cb86f6ff9da1b9179635986daaa22`); quit → archive → ditto → strict verify → relaunch; the app is running after install. Annotated tag `v1.1.0-b2` pushed.
- **Rollback.** The previous Appearance build (executable SHA-256 `f80ad1ea…`) is archived at `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/20261129-164705_WindowSwitcher-before-abc.tar.gz` (576 KiB). Restore: quit WindowSwitcher, remove the installed bundle, extract the archive into `/Applications/HOMEDEV/`, relaunch.
- **Known limitations.** Space scope stays current-Space (+minimized) only — A05/C05 blocked (no supported per-window Space API; `kCGWindowWorkspace` deprecated since 10.8). No thumbnails (B04/E01 capture permission gate; no placeholder setting). A09/B09/C14 are P2, recorded not implemented. Physical ⌘Tab acceptance and the register's physical checks remain open (owner direction: features prioritized over ⌘Tab troubleshooting).
- **Mimosa.** The pre-commit hook reported partial-scan notices on each commit; the follow-up deep static audit **completed with 0 findings** (scan `scan-2026-11-29T15-45-46.583Z-33159487de31`, seal `sha256:25f5c78b…`, static-only boundary).

## Batch D — Window actions and search (29 November 2026)

- **Implemented.** `WindowAction` (close / minimize-restore / toggle-full-screen / quit / hide-unhide) executed by `Focuser.perform` with supported AX and AppKit operations: close presses the AX close button; minimize and full screen toggle the standard AX attributes and report `.unsupported` when the app does not expose them (menu items disable rather than pretend); quit uses graceful `terminate()` so save dialogs survive; hide/unhide works for app-only entries too. Actions are available on every row/tile context menu and, when search is disabled, via session-only keys W/M/F/Q/H (configurable in `sessionActionKeys`). Search (D06): the panel never takes key focus — typed characters are captured by the existing event tap into a live query (read-only search bar shows it), matching is case-insensitive substring over title and app name, arrows/Tab/Return navigate and activate results, Backspace deletes, and Escape clears the query first and cancels only on a second press. Selection always follows the visible (filtered) set. Session state resets per session; profile isolation unaffected.
- **Documented conflict rule (D06).** With search enabled, plain typed characters ALWAYS go to the search query; window action keys fire only while search is off, and destructive actions can therefore never be triggered by typing. Search input with command/option/control held passes through untouched.
- **Tests.** 35/35 pass. New: `testWindowActionDefaultBindingsAndLabels`, `testSessionActionKeysFireOnlyWhenSearchDisabled`, `testSearchInsertBackspaceAndModifierGuard`, `testSearchFilteringAndSelectionFollowsVisibleSet`.
- **Cleanup.** With owner approval the diagnostic probes (`/tmp/ws-rp1-probe`, 180 KiB) and SwiftPM build products (`.build`, 1.0 GiB) were deleted; both are reproducible from source.
- **Unverified (physical):** close/minimize/full-screen/quit/hide targeting on real windows, unsaved-document dialogs, selection recovery after close, search across crowded sets, empty-result behaviour, hover/context-menu interaction.

## Release v1.2.0 (build 3) — install record (29 November 2026 17:51)

- **Delivered.** Batches A+B+C+D on `main` (`866cc45`, `252a937`, `080b396`, `7d3eec5`, release plist bump), full suite 35/35, Release build, strict ad-hoc verification, clean secret scan. Installed to `/Applications/HOMEDEV/WindowSwitcher.app` (executable SHA-256 `0509607e5a2d16bfa95b008fadb2f6d19a3213bc8211bc2eb6da1195e315deb8`); quit → archive → ditto → strict verify → relaunch; running after install. Annotated tag: `v1.2.0-b3`.
- **Rollback.** The v1.1.0-b2 build (executable SHA-256 `5e70a625…`) is archived at `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/20261129-175113_WindowSwitcher-before-actions-search.tar.gz` (720 KiB). Restore: quit WindowSwitcher, remove the installed bundle, extract into `/Applications/HOMEDEV/`, relaunch.
- **Tests.** 41/41 pass (`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`) — 35 prior + 6 new. Release build, strict ad-hoc verification and a clean outgoing-diff secret scan all green.

## Release v1.2.1 (build 4) — install record (29 November 2026 19:06)

- **Delivered.** Batch D review corrections on `main` (`091bc6d`), full suite 41/41, Release build, strict ad-hoc verification, clean secret scan, Mimosa deep scan **0 findings** (scan `scan-2026-11-29T18-05-44.227Z-6f4673e5ad38`, seal `sha256:671332f7…`). Installed to `/Applications/HOMEDEV/WindowSwitcher.app` v1.2.1 (build 4), executable SHA-256 `3dd9a89d4448c5923844db40d1ac8edd1d42b85cec3bc88373e8e5d24a71ab78`; quit → archive → ditto → strict verify → relaunch; running (PID 23338) after install. Annotated tag `v1.2.1-b4` pushed.
- **Rollback.** The v1.2.0-b3 build (executable SHA-256 `0509607e…`) is archived at `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/20261129-190637_WindowSwitcher-before-d-fix.tar.gz` (771 KiB). Restore: quit WindowSwitcher, remove the installed bundle, extract into `/Applications/HOMEDEV/`, relaunch.
- **Unverified (physical, open):** search narrowing + arrow/Tab/Return on the installed app, Settings "Search & window actions" section interaction, context-menu action buttons across all presentation modes, action outcome messages for unsupported/failed actions, profile-isolated refresh after real close/quit. Native inspection of menus timed out during the pre-fix review; physical acceptance remains open by owner direction.

## Batch D review corrections (v1.2.1, 29 November 2026)

- **Finding 1 — search navigation.** `SwitcherViewModel.navigate`'s grouped/grid case passed the full `windows` array to the navigation helpers, so arrows/Tab could move selection onto windows hidden by an active search query. Every navigation path now uses `searchFilteredWindows` (`testNavigateGroupedAndGridUseSearchFilteredResults`); empty-result navigation is a no-op (`testNavigateWithEmptySearchResultsIsNoOp`).
- **Finding 2 — action-key configuration.** `searchEnabled` defaulted on, which made W/M/F/Q/H pure search text with no Settings control anywhere. Added `WindowActionBindingValidator` (duplicate keycodes among actions are ambiguous and flagged) and a "Search & window actions" section in Settings → Shortcuts: search toggle, per-action key recorder buttons with "None" (unbind), duplicate rejection both at validation and at record time, footer documenting the typed-characters-never-fire-actions rule.
- **Finding 3 — nested context menus.** `actionContextMenu(for:)` was a bare `contextMenu { … }` — it attached a second menu to the whole `SwitcherView` rather than the row, so each row's context menu contained a nested menu. Replaced by `@ViewBuilder actionMenuItems(for:)` whose buttons are placed directly in the row's own context menu (all four presentation modes incl. app-only columns), with each item gated by the new `Focuser.supports(_:on:)` — real AX attribute presence (close button / minimized / full-screen) for window actions and a live `NSRunningApplication` for app actions, not merely `axElement != nil` (`testSupportsRejectsAppOnlyAndDeadTargets`).
- **Finding 4 — profile isolation after actions.** `performWindowAction` refreshed the session with global settings, which could make windows excluded by the active profile's scope/filters reappear. Session assembly is now shared: pure `SessionFilter.apply(profile:global:discovered:activeDisplayID:frontmostPID:)` is used by both `beginSession` and the action refresh, re-applying the active profile's effective settings and app scope every time (`testSessionFilterReappliesProfileScopeAfterAction`).
- **Finding 5 — outcome and selection recovery.** `Focuser.perform`'s result is now handled truthfully: `.performed` refreshes (optimistic `removeWindow` + `sanitizeSelection` for async close/quit; panel closes if nothing remains visible), `.failed`/`.unsupported` show a transient truthful message in the search bar and leave the session untouched. Save dialogs survive (graceful `terminate()`), force-quit is never used.
- **Tests.** 41/41 pass (`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`) — 35 prior + 6 new. Release build, strict ad-hoc verification and a clean outgoing-diff secret scan all green.

## Action refresh correction (v1.2.2, 29 November 2026)

- **Scope.** A session now retains the frontmost app PID and active display ID captured at opening; action refreshes reuse them instead of allowing macOS focus changes to redefine Current app / Other apps scope.
- **Completion.** Close and quit no longer remove an item on request acknowledgement. Three delayed, session-bound discovery checks confirm disappearance before selection recovery or empty-panel dismissal. Save dialogs keep their target visible; a still-pending request reports that it is waiting for the application. Late completion after the bounded checks is visible on the next session.
- **Verification.** `swift test` passed 40/40 after removing the obsolete optimistic-removal test; the affected profile-scope test passed again after its final extension. Release packaging passed, with strict codesign and plist checks, matching candidate/installed hashes and zero sensitive-pattern matches in the outgoing diff. Physical action and save-dialog acceptance remain open.

## Release v1.2.2 (build 5) — install record (29 November 2026 20:37)

- **Delivered.** Source correction `9d7381d` was pushed on `main` before installation. The v1.2.2 Release candidate was installed to `/Applications/HOMEDEV/WindowSwitcher.app`; installed and candidate executable SHA-256 both equal `c17ab5a5a33e6f896a6ec983403fb786e2f2e511eefb6034d4b6690b08d56e64`. The installed app passed strict codesign verification and launched as PID 40643.
- **Rollback.** The v1.2.1-b4 bundle (executable SHA-256 `3dd9a89d…`) is archived and content-verified at `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/20261129-2037_WindowSwitcher-before-action-confirm.tar.gz` (771 KiB; archive SHA-256 `b60d566bbb0039794aabedc4bd8e8931c257a15624b8faccef7c9bb2e450a3e2`). The exact former bundle also remains at `/tmp/window-switcher-replaced-20261129-2037.app` pending cleanup approval after the automatic command review rejected direct removal.
- **Open.** Physical confirmation of close/quit with ordinary and unsaved windows, profile scope after app focus changes, and delayed completion remains pending. The retry window ends after approximately 2.5 seconds; later completion appears on the next switcher session.
- **Permission check.** After relaunch, the app displayed its permission window while System Settings → Privacy & Security → Device Control and Data Access showed WindowSwitcher.app switched on. Computer-control inspection of the app timed out twice (`timeoutReached`) after Check Again, so the new build's usable grant is unverified. The HOMEDEV bundle path and installed hash were verified independently; physical checks wait for the app's permission dialog to clear.

## Thumbnail presentation (v1.3.0 candidate, 29 November 2026)

- **Scope.** A separate Thumbnails presentation mode uses the existing flat-grid navigation and wider tiles. Saved presentation values and the default Grouped Windows mode are unchanged. The mode shows app icons until a preview arrives, and retains icons for windowless or uncapturable items. Protected content may appear black even if capture succeeds.
- **Capture.** ScreenCaptureKit enumerates shareable windows once per session and captures bounded 320×200 still images, one at a time with 100 ms spacing. Capture starts only after the Thumbnails panel opens, stops on close, holds images only in memory, and never runs for the other presentation modes. Permission denial is a visible icon fallback. Settings → Switcher exposes a Screen Recording request and link to the macOS pane.
- **Boundary.** This batch does not add full-size selected previews, continuous capture, or background refresh. Physical permission, live thumbnail quality, minimized/protected fallback, and session resource checks remain to be verified on the installed Release.

## Release v1.3.0 (build 6) — install record (29 November 2026 21:31)

- **Delivered.** Source `77bc2c3` was pushed to `main` before installation. The signed Release candidate and installed `/Applications/HOMEDEV/WindowSwitcher.app` executable both hash to `4de9a0a3db15df1667b2a31993a71fc17e2eb923b02145fad1520695cd93b2dc`. The installed app passed strict codesign verification and launched as PID 55586. `swift test` passed 41/41, the new thumbnail geometry/navigation test passed, and the outgoing staged diff had zero sensitive-pattern matches.
- **Rollback.** The v1.2.2-b5 bundle is content-verified in `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/20261129-2131_WindowSwitcher-before-thumbnails.tar.gz` (776 KiB; archive SHA-256 `11ba570ea78e95edfa213e0567d2546f14fa0b89ef0a6a0d6554f491d19f730c`). The exact former app bundle also remains at `/tmp/window-switcher-replaced-20261129-2131.app` (2.7 MB), pending cleanup approval.
- **Installed UI check.** Computer Use opened WindowSwitcher Settings and observed the Thumbnails section, Request access button, Screen Recording settings button, and current state Not granted. The user was simultaneously changing Settings tabs, so no presentation setting was changed during inspection. The app's window-control permission prompt is still present; grant and physical thumbnail checks are pending.

## Thumbnail capture responsiveness (v1.3.1 candidate, 29 November 2026)

- **Capture budget.** The selected window is first, followed by at most seven more initial candidates. Selection of another window queues its still preview ahead of remaining work. The prior fixed 100 ms pause after every capture is removed. All windows remain navigable with app-icon fallback; no window is hidden by the image budget.
- **Memory budget.** At most ten decoded previews remain in a session. Older previews return to the app-icon fallback. Capture remains one request at a time, only while the Thumbnails panel is open.
- **Verification.** The candidate selection test covers the eight-request initial budget and selected-window priority. Physical speed, protected-window behaviour and permission grants still need checking on the installed bundle.

## Release v1.3.1 (build 7) — install record (29 November 2026 22:55)

- **Delivered.** Source commit `78ff516` was pushed to `main` before installation. `swift test` passed 42/42; `./build.sh` produced the signed Release app. Installed and candidate executables both hash to `1e090c9a3e5530a5fb49a6667fc10c4e20690708b960cb8fb7f072c52f28c878`. Strict codesign and plist checks passed. The installed app launched as PID 71684.
- **Rollback.** The v1.3.0-b6 bundle is content-verified at `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/20261129-225453_WindowSwitcher-before-thumbnail-budget.tar.gz` (800 KiB; archive SHA-256 `2379d5604b37d739191ac4f1a0adf60221c7ccaa44a46ab5dd3f557406806c9a`; contained executable SHA-256 `4de9a0a3db15df1667b2a31993a71fc17e2eb923b02145fad1520695cd93b2dc`). The exact former bundle remains at `/tmp/window-switcher-replaced-20261129-225453.app` (2.8 MiB), pending exact cleanup approval.
- **Permission state.** Before replacement, System Settings showed Screen & System Audio Recording and Device Control and Data Access on for WindowSwitcher, and the installed v1.3.0 Settings page said Screen Recording Granted. After replacement, v1.3.1 displayed its window-control permission prompt while the old Device Control row still showed on. The row is selected for the owner to remove; re-adding the exact HOMEDEV bundle and physical preview-speed checks remain open.

## Apps Settings guidance (v1.3.2 candidate, 30 November 2026)

- The Apps page now separates the meaning of its two lists in plain language: hidden apps never appear, while keyboard shortcut exceptions can still appear but handle their own shortcuts while active. Both empty states explain the default behaviour and when to add an app.
- No filtering, shortcut, picker, or persistence behaviour changed. The installed Settings window layout was checked after installation.

## Release v1.3.2 (build 8) — install record (30 November 2026 00:49)

- **Delivered.** Source commit `182c612` was pushed to `main` before installation. `swift test` passed 42/42; `./build.sh` produced the signed Release app. Installed and candidate executables both hash to `26b49c2d4aa874f93aa0a3f63fc5b7c8599d8c43f0d88668f365ddba15859c0d`. Strict codesign and plist checks passed. The installed app launched as PID 1574.
- **Visual check.** Computer Use opened Settings → Apps in the installed app. The heading, explanations, two Add menus, and empty-state messages were visible at the normal window size without clipping. No app was added or removed during inspection.
- **Rollback.** The prior v1.3.1-b7 bundle is content-verified at `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/20261130-004910_WindowSwitcher-before-apps-guidance.tar.gz` (808 KiB; archive SHA-256 `acef87caf46062f7d1beb8868b0691f6b6159fa87ad228bdb65ee7d953750638`; contained executable SHA-256 `1e090c9a3e5530a5fb49a6667fc10c4e20690708b960cb8fb7f072c52f28c878`). The exact former app remains at `/tmp/window-switcher-replaced-20261130-004910.app` (2.8 MiB), pending exact cleanup approval.
- **Permissions.** The newly installed app still shows its window-control onboarding. Re-adding the exact HOMEDEV bundle in Device Control and Data Access and testing thumbnail speed remain open.

## FINAL-001 G01 appearance candidate — 30 November 2026

- **Panel background.** Settings → Switcher → Appearance now offers Frosted (the existing default), Semi-transparent, and Transparent. Transparent removes only the outer panel surface; search and window tiles retain readable surfaces over busy windows. The choice is independent of System/Light/Dark and persists in the existing settings payload. Older payloads and unknown values fall back to Frosted.
- **Verification boundary.** The candidate passed 42/42 Swift tests, a Release build, and strict ad-hoc signature verification. Physical appearance, contrast, Command+Tab and gesture checks remain open; the installed HOMEDEV app has not been replaced with this candidate.
