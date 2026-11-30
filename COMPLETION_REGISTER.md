# WindowSwitcher completion register

## FINAL-001 gate dashboard — 30 November 2026

The approved contract is `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/COMPLETION_SPEC.md`. Historical A–F entries below remain evidence, but their older priorities and approval assumptions do not override FINAL-001. A source implementation or passing unit test does not establish physical desktop acceptance.

| Gate | State | Current evidence | Required next check |
| --- | --- | --- | --- |
| G01 RP1 and Appearance | IN_PROGRESS | Existing 42-test suite and prior Appearance visual checks; installed v1.3.2-b8 has ad-hoc signing. A new candidate adds Frosted/Semi-transparent/Transparent panel backgrounds with Frosted as the migration-safe default. | Physical Command+Tab, reverse, release, cancel, native fallback, gestures, and persistence with Settings closed; then size/theme/background checks on the candidate. |
| G02 Reliable foundation | IN_PROGRESS | Shared `SwitcherViewModel`, `WindowStore`, `Focuser`, and `HotkeyManager` exist. | Repair the event-tap callback doing window discovery; audit listener recovery, secure input, bounded AX, and focus behavior. |
| G03 Presentation, profiles, filters | IN_PROGRESS | Four presentation modes, profile migration, app filtering, and state indicators exist in source; older register records narrow tests. | Reconcile all FINAL-001 additions and physical checks after G01/G02. |
| G04 Actions, navigation, search | IN_PROGRESS | Context menu actions and substring search exist; older register records narrow tests. | Action dots, Fast Search, fuzzy ranking, additional navigation, and safety checks. |
| G05 Capture and previews | IN_PROGRESS | Session-only ScreenCaptureKit thumbnails exist with eight initial requests and ten-image retention. | Physical capture/permission acceptance, selected-window preview, failure handling, and measurements. |
| G06 Utility and readiness | IN_PROGRESS | Launch at login and a basic menu bar item exist. | Menu window list, JSON CLI, diagnostics, settings portability, lifecycle checks. |
| G07 Final acceptance | NOT STARTED | v1.3.2-b8 is installed from previous authorized work; it is not a FINAL-001 accepted candidate. | Final regression, owner acceptance, controlled promotion, replacement trial, and separate AltTab retirement decision. |

**Current overall state: IN_PROGRESS.** No FINAL-001 requirement is promoted to VERIFIED solely from this reconciliation. The first owner input requested is physical Command+Tab behavior on the installed app. G02 source inspection found that `HotkeyManager.handleEvent` invokes the activation callback synchronously, and `AppDelegate.beginSession` performs `WindowStore.fetchWindows` in that callback; this conflicts with WS-014's light-callback requirement and needs a bounded repair after G01. Physical thumbnail speed remains unverified. The newest installed bundle still needs an operational permission check despite a System Settings row showing on.

### FINAL-001 requirement index

This is the conservative intake classification. `PARTIAL` means existing source covers some of the requirement, with the missing behavior or acceptance named below. `MISSING` means the approved feature is absent. Each source key expands to an absolute path in the map immediately after the table. The older A–F register entries provide prior test names, not blanket acceptance for FINAL-001.

| ID | State | Source | Dependency, evidence, and remaining check |
| --- | --- | --- | --- |
| WS-001 | PARTIAL | H, A, T | 42 existing tests include routing decisions; physical Command+Tab, gestures, fallback and permission acceptance open. G01 gate. |
| WS-002 | PARTIAL | V, P, S, T | Appearance persistence/layout tests and prior physical checks; candidate includes persisted background modes. Current revision needs full size/theme/background, wrapping and relaunch acceptance. G01. |
| WS-010 | PARTIAL | A, W, M, F | Shared session path exists; verify every new entry route reuses discovery/selection/activation. G02. |
| WS-011 | PARTIAL | W, F, M | Current-Space windows, minimized/hidden/fullscreen/display/windowless paths exist; multi-display and accessory checks open, cross-Space supported path unresolved. G02. |
| WS-012 | PARTIAL | W, M | MRU and stable keys exist; tab deduplication and disappearing-window behavior need evidence. G02. |
| WS-013 | PARTIAL | P, A, F | Non-activating panel and close-before-focus path exist; physical cancel/focus and bounded raise recovery open. G02. |
| WS-014 | PARTIAL | H, A | Tap startup/re-enable code exists; synchronous discovery callback violates light-callback rule. Sleep/wake, invalidation and duplicate-listener checks open. G02. |
| WS-015 | MISSING | H, A | No verified Secure Input detection/warning path found; non-keyboard routes exist. G02. |
| WS-016 | PARTIAL | W, F | AX messaging timeouts of 50–80 ms appear in discovery; aggregate latency and unresponsive-app checks unmeasured. G02. |
| WS-017 | PARTIAL | A, P, V | Permission wording and some labels exist; operational capability, accessibility, adaptations and Norwegian/Sticky Keys checks open. G02. |
| WS-020 | PARTIAL | V, M, S | Four modes exist; full semantics and physical mode acceptance open. G03. |
| WS-021 | PARTIAL | M, V, T | Auto scale uses count tiers; 1/3/6/12/25/60 fixtures, aspect and minimum readability checks open. G03. |
| WS-022 | PARTIAL | W, P, S | Three themes and placement modes exist; placement/filter independence needs multi-display acceptance. G03. |
| WS-023 | PARTIAL | M, V, S | Minimized/hidden/fullscreen indicators exist; off-Space and ordinal remain unknown under supported APIs. G03. |
| WS-024 | MISSING | V, S | Optional reliable Dock badge display and toggle absent. G03. |
| WS-025 | PARTIAL | S, A, T | Profiles, nine-keyboard cap and migration tests exist; all specified overrides and physical isolation need reconciliation. G03. |
| WS-026 | PARTIAL | W, S, M | App/display filters and some placement/order choices exist; independent state triads and trustworthy Space ordering need work. G03. |
| WS-027 | PARTIAL | S, W | App exclusion and keyboard bypass exist; scoped wildcard title rules/warnings absent. G03. |
| WS-028 | PARTIAL | W, F, S | App-only entry activation exists; explicit Activate Only/Reopen option absent. G03. |
| WS-030 | MISSING | V, S | Context menus exist, but action dots and visibility preference absent. G04. |
| WS-031 | PARTIAL | F, A, T | Existing close/minimize/fullscreen/hide/quit paths; raise-all, reveal, dot quit confirmation and physical save-dialog safety open. G04. |
| WS-032 | PARTIAL | V, H, S | Native context actions exist; keyboard-accessible command, rule actions and pause actions absent. G04. |
| WS-033 | PARTIAL | A, M | Bounded close/quit outcome polling exists; explicit next/previous/retain choice and controlled fixture acceptance open. G04. |
| WS-034 | PARTIAL | H, M, V | Tab/arrows/click/Return/Escape exist; Home/End, app skip and number selection absent. G04. |
| WS-035 | MISSING | H, S | Fast-switch delay and no-panel quick release absent. G04. |
| WS-036 | PARTIAL | M, V, H | Substring search and empty-result tests exist; fuzzy ranking/highlighting/typo tolerance absent. G04. |
| WS-037 | MISSING | M, S | Learned query-target shortcuts absent. G04. |
| WS-038 | MISSING | H, S | Modifier-hold Fast Search absent; requires ordinary input/search acceptance first. G04. |
| WS-040 | PARTIAL | C, A, T | Single-request ScreenCaptureKit queue, eight initial candidates and ten-image retention; failure backoff, metrics and service-failure review open. G05. |
| WS-041 | PARTIAL | C, V, M | Async still-image tiles/icons/titles/selection exist; dots and adaptive capture acceptance open. G05. |
| WS-042 | MISSING | C, V, S | Independent selected-window preview Off/Auto/On Demand absent. G05. |
| WS-043 | PARTIAL | C, V | Permission and capture-error icon fallback exists; protected/minimized/fullscreen/Stage Manager and distortion checks open. G05. |
| WS-050 | MISSING | A, W | Menu bar has Settings/status/Quit but no grouped window-selection menu. G06. |
| WS-051 | MISSING | A, W, F | No JSON CLI or secured local IPC. G06. |
| WS-052 | MISSING | S | Existing settings migration/persistence; versioned import/export and confirmed reset absent. G06. |
| WS-053 | PARTIAL | A, H, C | Basic permission/status display exists; integrated diagnostics and local failure reporting absent. G06. |
| WS-054 | PARTIAL | A, H, W | Launch-at-login and shutdown paths exist; wake/display/denial recovery and resource measurements open. G06. |
| WS-060 | MISSING | ALL | Final requirement acceptance waits on G01–G06 and owner physical checks. G07. |
| WS-061 | MISSING | ALL | Prior HOMEDEV installs are historical; FINAL-001 candidate promotion waits on acceptance. G07. |
| WS-062 | MISSING | ALL | Three-day exclusive trial not started. G07. |
| WS-063 | MISSING | ALL | AltTab retirement requires passed trial and separate owner authorization. G07. |

Source keys: H = `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/HotkeyManager.swift`; A = `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/AppDelegate.swift`; W = `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/WindowStore.swift`; F = `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/Focuser.swift`; M = `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/SwitcherViewModel.swift` and `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/Models.swift`; V = `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/SwitcherView.swift`; P = `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/SwitcherPanel.swift`; S = `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/SettingsStore.swift` and `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/SettingsWindow.swift`; C = `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/ThumbnailCapture.swift`; T = `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Tests/WindowSwitcherTests/WindowSwitcherTests.swift`; ALL = project source, tests, build, bundle and owner acceptance records. No new test or measurement is implied by a source key.

FINAL-001 §11's excluded features are **DEFERRED_BY_OWNER / outside v1 scope**. This includes native tab expansion, hybrid drill-down, simultaneous panel mirroring, Hot Corners, browser or editor tab indexing, tiling, saved workspaces, private-API Space moves, edge sidebar, Mission Control clone, automatic idle quitting, per-app global shortcuts, reserved number slots, custom theme designer, external AI services and licensing infrastructure. None counts as missing v1 functionality. The practical final guide at `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/USER_GUIDE.md` remains a G06/G07 deliverable, not yet created.

Baseline recorded 29 November 2026. Priorities and requirement IDs follow the completion programme. Source and automated evidence can establish implementation. Runtime verification needs the exact candidate and applicable desktop or hardware checks.

## Entry gate

- **Current installed candidate.** `/Applications/HOMEDEV/WindowSwitcher.app` v1.3.2 (build 8), executable SHA-256 `26b49c2d4aa874f93aa0a3f63fc5b7c8599d8c43f0d88668f365ddba15859c0d`, installed 30 November 2026 00:49 from `main` `182c612`. It clarifies the Apps page; thumbnail capture behaviour from v1.3.1 is unchanged. The 42-test suite, Release build, strict signature/plist checks and outgoing-diff secret scan passed. Installed and candidate executables match; the app launched as PID 1574. The prior v1.3.1-b7 bundle is archived at `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/20261130-004910_WindowSwitcher-before-apps-guidance.tar.gz` for rollback. The installed Apps page was visually inspected: both list explanations and empty states are visible without clipping. The window-control permission prompt remains; physical thumbnail timing/quality checks remain open.
- **Rollback.** The v1.1.0-b2 build (Batches A+B+C), executable SHA-256 `5e70a625252aa4184324441cab9a7cc77b3cb86f6ff9da1b9179635986daaa22`, is archived at `/Applications/HOMEDEV/.HOMEDEV_BACKUPS/20261129-175113_WindowSwitcher-before-actions-search.tar.gz` (720 KiB). The earlier Appearance build (`f80ad1ea…`) remains archived at `20261129-164705_WindowSwitcher-before-abc.tar.gz`.
- **RP1 live acceptance open.** User reported adding the candidate to Device Control and Data Access. With the candidate alone, confirm physical ⌘Tab intercepts the native switcher, cycles forward and backward, confirms on modifier release when configured, cancels, and releases input. Check native fallback with the slot disabled, both saved slots, both gestures and both layouts. Saved test setup was ⌘Tab, slot 2 empty, three fingers, grouped, Keep panel open.
- **Appearance Release candidate installed.** Small/Medium/Large and System/Light/Dark are saved through SettingsStore. Medium keeps the original dimensions. The switcher panel receives the theme; Settings keeps the macOS theme. Tests cover persistence, invalid-value fallback and size-dependent wrapping. Native visual checks passed on the installed app for Large/System, Small/Dark, Medium/Light and Large/Dark: distinct centered bold app headers, larger header icons, separate window rows, visible selection and no cropped controls. Long window titles ellipsized. All six choices responded in Settings; the original Large/System selection was restored. The nine size/theme pairings were not all exercised. Physical RP1 keyboard input remains open by owner direction.

## Source map

- **Discovery** — `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/WindowStore.swift` and `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/Models.swift`.
- **Activation** — `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/Focuser.swift`.
- **Session** — `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/AppDelegate.swift`, `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/HotkeyManager.swift` and `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/TrackpadGestureManager.swift`.
- **Panel** — `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/SwitcherView.swift`, `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/SwitcherViewModel.swift` and `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/SwitcherPanel.swift`.
- **Settings** — `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/SettingsStore.swift` and `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher/SettingsWindow.swift`.
- **Tests and historical evidence** — `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Tests/WindowSwitcherTests/WindowSwitcherTests.swift` and `/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/BUILD_NOTES.md`.

## A · Coverage and reliability

| ID | Priority | Status | Evidence and required acceptance |
| --- | --- | --- | --- |
| A01 | P0 | IMPLEMENTED, UNVERIFIED | Discovery emits individual window keys and Activation focuses the selected element. Automated: same-app multi-window navigation covered by `testFlatAndGroupedNavigationPreserved` and `testAllSortOrdersGroupedAndFlat`. Physical: select each of two windows from one app. |
| A02 | P0 | IMPLEMENTED, UNVERIFIED | Discovery observes focus (AXObserver) and ranks by MRU. Automated: last-used ordering covered by `testAllSortOrdersGroupedAndFlat` and `testLayoutWrappingAndRowNavigation`. Physical: quick switch back to the last eligible window, including within one app. |
| A03 | P0 | IMPLEMENTED, UNVERIFIED | Discovery includes minimized windows when enabled and `Focuser` clears minimized before raising. Automated: minimize state modeled in `WindowItem` and placement covered by `testMinimizedPlacementMovesSuspendedWindowsToEnd`. Physical: restore and focus a minimized window. |
| A04 | P0 | IMPLEMENTED, UNVERIFIED | `WindowItem.isHidden` is set from `NSRunningApplication.isHidden` during discovery and `Focuser.focus` unhides the owning app before raising. Automated: model flags covered by `testWindowStateFlagsDefaultToFalseAndCarryThrough`. Physical: discover a hidden app's window, activate, verify unhide and exact focus. |
| A05 | P0 | BLOCKED | Feasibility recorded 29 Nov 2026: AX enumeration is current-Space (+minimized) only; the sole public per-window Space key `kCGWindowWorkspace` is deprecated "No longer supported" (10.8); live probe on this machine shows `CGWindowListOptionAll` lists 200 off-screen layer-0 windows with no Space identity and no AX elements. No supported discovery API exists. Feasible alternative for owner decision: activation-level jump (`NSRunningApplication.activate()` switches to the target app's active Space, app-level, no exact window choice) — must never be labelled "all Spaces". No new private APIs without approval. |
| A06 | P0 | IMPLEMENTED, UNVERIFIED | Discovery maps bounds to display; scope filter covered by `testActiveDisplayScopeFiltering`; active/pointer/primary placement helpers added (`activeDisplayScreen`, `pointerDisplayScreen`, `primaryDisplayScreen`). Physical: two connected displays required. |
| A07 | P0 | IMPLEMENTED, UNVERIFIED | Discovery reads the standard AX `AXFullScreen` window attribute into `WindowItem.isFullScreen`; unknown state stays false. Full-screen windows on the current Space list and focus normally; full-screen Spaces on other Spaces are an A05 limitation. Physical: enter, switch, exit full-screen. |
| A08 | P1 | IMPLEMENTED, UNVERIFIED | `SwitcherCoverage.appOnlyEntries` builds distinct app-level entries (`isAppOnly`, windowID 0, no AX element) for eligible regular apps with no discoverable windows; `fetchWindows(includeWindowlessApps:)` emits them when enabled; `Focuser` activates the app for app-only entries. Automated: `testWindowlessAppOnlyEntriesAreDistinctAndDeduplicated`. Physical: enable the setting, verify distinct entry and app activation. |
| A09 | P2 | MISSING | No individual tab model in Discovery. Establish supported apps and verify each tab can be targeted if approved. |
| A10 | P0 | IMPLEMENTED, UNVERIFIED | Session loads a snapshot, Discovery prunes recent keys on refresh, and selection now sanitizes: `SwitcherViewModel.sanitizeSelection()` drops dead keys and `selectedWindow` falls back to the most recent valid window instead of nil. Automated: `testStaleSelectionFallsBackAndSanitizes`. Physical: close/open a selected window mid-session. |

## B · Presentation

| ID | Priority | Status | Evidence and required acceptance |
| --- | --- | --- | --- |
| B01 | P0 | IMPLEMENTED, UNVERIFIED | Grouped layout preserved unchanged (headers, wrapping, scrolling); automated wrapping/navigation coverage in `testLayoutWrappingAndRowNavigation`. Physical: repeat keyboard and pointer checks with crowded groups on candidate. |
| B02 | P0 | IMPLEMENTED, UNVERIFIED | New Application Icons mode: horizontal icon strip, one icon per eligible app, selected icon emphasized with the app name beneath, activation of the app's most recently focused eligible window. Automated: `testIconsModeNavigationAcrossApps`. Native ⌘Tab remains available when unclaimed (passthrough, `testUnclaimedShortcutPassesThroughToNative`). Physical: visual + activation checks. |
| B03 | P1 | IMPLEMENTED, UNVERIFIED | New compact Titles list: leading app icon, single-line truncated title, clear selection, scrolling and auto-scroll to selection. Automated: `testTitlesModeUsesCompactListNavigation`. Physical: crowded-list visual check. |
| B04 | P1 | IMPLEMENTED, UNVERIFIED | Thumbnails is a separate presentation mode with wider wrapped tiles, title/state text and app-icon fallback. Captures still previews on demand when the panel opens; no continuous video or background capture. `testThumbnailModeKeepsGridNavigationAndFitsWiderTiles` covers layout/navigation. Physical: grant Screen Recording and check current, minimized, protected, and windowless cases; protected content may return a black image rather than a capture error. |
| B05 | P1 | IMPLEMENTED, UNVERIFIED | Auto added to Small/Medium/Large; scale adapts to window count (≤6→1.15, ≤18→1.0, else 0.85) and the panel stays clamped to the usable display by existing bounds logic. Automated: `testAutoPanelSizeAdaptsToWindowCount`, `testPanelSizeChangesWrapping`. Physical: low/high window-count bounds check. |
| B06 | P1 | IMPLEMENTED, UNVERIFIED | Optional compact indicators for minimized, hidden and full-screen, gated by `showStateIndicators` (default on); Space numbers are omitted entirely because macOS exposes no reliable per-window Space via supported APIs (A05). Automated: flags covered by A-batch tests. Physical: visual check with suspended windows present. |
| B07 | P1 | IMPLEMENTED, UNVERIFIED | `DisplayPlacement` (active/pointer/primary) drives panel host display via `WindowStore` helpers; defaults to active display (previous behaviour). Physical: two connected displays required. |
| B08 | P1 | IMPLEMENTED, UNVERIFIED | `TitleDisplay` (window title / app name / both) applied to Titles rows and Window Grid tiles; grouped rows keep window titles with full-title tooltips (`.help`) and full text in accessibility labels. Physical: verify options render and full titles are reachable. |
| B09 | P2 | MISSING | Additional styling and animation controls not established in Panel. Verify each separately if approved. |

## C · Profiles and input

| ID | Priority | Status | Evidence and required acceptance |
| --- | --- | --- | --- |
| C01 | P0 | IMPLEMENTED, UNVERIFIED | Both keyboard slots and the gesture choice survive profile migration verbatim (`testTriggerProfileMigrationPreservesSavedBehavior`). Physical: both saved slots and both gestures with Settings closed. |
| C02 | P1 | IMPLEMENTED, UNVERIFIED | `TriggerProfile` (trigger, enabled, app/window filters, Space & display scope, state inclusion, presentation/size/theme/release/hover overrides; nil = global defaults). Settings without stored profiles synthesize profiles from the saved slots/gesture (`resolvedTriggerProfiles`); `resolveSessionSettings` is pure and covered by `testProfileOverridesApplyToSessionSettings`. Physical: overrides stay inside their own sessions. |
| C03 | P1 | IMPLEMENTED, UNVERIFIED | Expandable Controls list; add/remove keyboard profiles capped at nine (`TriggerProfileValidator.maxKeyboardProfiles`); duplicate enabled combos, shift-variant overlaps, duplicate gestures and the >9 overflow are rejected with visible errors, never silently reassigned (`testTriggerProfileValidatorRejectsConflicts`). Physical: add/remove and conflict UI. |
| C04 | P0 | IMPLEMENTED, UNVERIFIED | `AppScope` (all/current/other vs frontmost pid) applied per profile through `WindowFilter` (`testAppScopeFilteringAllCurrentOther`). Physical: distinct profiles switch between scopes. |
| C05 | P0 | BLOCKED | Shares A05 Discovery dependency. Space scope is limited to the current Space (+minimized) by the platform; see A05 feasibility record. |
| C06 | P1 | IMPLEMENTED, UNVERIFIED | Per-profile `displayScope` applied at discovery plus all/current-display scopes (`testActiveDisplayScopeFiltering` retained). Physical: live multi-display results. |
| C07 | P1 | IMPLEMENTED, UNVERIFIED | Per-profile inclusion of minimized/hidden/full-screen/windowless entries and suspended move-to-end ordering (`testMinimizedPlacementMovesSuspendedWindowsToEnd`, filter coverage in A/B tests). Physical: verify each state per profile. |
| C08 | P0 | VERIFIED | Settings persistence and Discovery exclusion pass `testIgnoreListFilteringAndPersistence`. Retained through the profile migration. |
| C09 | P1 | IMPLEMENTED, UNVERIFIED | `foregroundTriggerExceptions` (bundle IDs) suppress WindowSwitcher interception so shortcuts stay native (e.g. VMs); suppression is a HotkeyManager pass-through decision (`testForegroundExceptionSuppressesTriggerPassthrough`). Apps page exposes add/remove from running apps. Physical: VM or remote session. |
| C10 | P0 | IMPLEMENTED, UNVERIFIED | RP1 routing tests pass (forward/reverse, release commit, Escape, state reset). Physical input remains open by owner direction (deprioritized ⌘Tab troubleshooting). |
| C11 | P0 | IMPLEMENTED, UNVERIFIED | Tests cover grouped/flat navigation and wrapping; all four presentation modes navigate (B-batch tests). Physical: arrows, Return and click across wrapped rows. |
| C12 | P1 | IMPLEMENTED, UNVERIFIED | Keep-panel-open exists globally and as a per-profile `releaseBehaviorOverride` applied to the live session. Physical: explicit activation/cancel per profile. |
| C13 | P1 | IMPLEMENTED, UNVERIFIED | `hoverSelectionEnabled` global toggle plus per-profile override; hover selection no-ops when disabled (`selectByHover` gate). Physical: both choices with pointer movement and click. |
| C14 | P2 | MISSING | No Vim, cursor-follow-focus or haptic settings established. Test each if approved. |

## D · Actions and search

| ID | Priority | Status | Evidence and required acceptance |
| --- | --- | --- | --- |
| D01 | P1 | IMPLEMENTED, UNVERIFIED | `Focuser.perform(.close)` presses the AX close button of the selected window; unavailable in row context menus and via the W key when search is off. Automated: bindings covered by `testSessionActionKeysFireOnlyWhenSearchDisabled`. Physical: close the exact window, selection recovery, unsaved-document dialogs. |
| D02 | P1 | IMPLEMENTED, UNVERIFIED | `Focuser.perform(.minimizeRestore)` toggles `kAXMinimizedAttribute` on the selected window (context menu + M key with search off). Physical: minimize/restore without targeting the wrong window. |
| D03 | P1 | IMPLEMENTED, UNVERIFIED | `Focuser.perform(.toggleFullScreen)` toggles the standard AX `AXFullScreen` attribute; apps without the attribute return `.unsupported` and the menu item disables instead of pretending. Physical: enter/exit full screen. |
| D04 | P1 | IMPLEMENTED, UNVERIFIED | `Focuser.perform(.quitApp)` uses graceful `NSRunningApplication.terminate()`; force-quit is never used, so save dialogs survive. Physical: quit of the selected app. |
| D05 | P1 | IMPLEMENTED, UNVERIFIED | `Focuser.perform(.hideUnhide)` toggles app hide/unhide via `NSRunningApplication`; app-only entries supported. Physical: selected app targeting and selection recovery. |
| D06 | P1 | IMPLEMENTED, UNVERIFIED | Search: typed characters are captured by the event tap (panel never takes key focus), matched case-insensitively over title + app name (`testSearchFilteringAndSelectionFollowsVisibleSet`), arrows/Return/Tab navigate results, Escape clears then cancels, Backspace deletes, selection follows the visible set. Documented conflict rule: **typed characters go to search; action keys (W/M/F/Q/H) fire only while search is off** — destructive actions can never be triggered by typing (`testSearchInsertBackspaceAndModifierGuard`, `testSessionActionKeysFireOnlyWhenSearchDisabled`). Search bar is a read-only display of the live query. Physical: search across eligible windows, empty results, no action firing during typing. |

### Review corrections (v1.2.1, 29 November 2026)

Five findings from the review of the installed v1.2.0-b3 Batch D release were fixed; all 41 tests pass:

1. **Search navigation (D06).** Grouped and grid navigation now walk the visible, search-filtered set (`testNavigateGroupedAndGridUseSearchFilteredResults`); navigating with zero results is a no-op (`testNavigateWithEmptySearchResultsIsNoOp`). Return can never activate an item absent from displayed results.
2. **Action-key configuration (D01–D05).** Settings → Shortcuts gained a "Search & window actions" section: search on/off toggle plus per-action key recorders with None (unbind), duplicate keycodes rejected in validation (`testActionBindingValidatorFlagsDuplicateKeycodes`) and in the UI, and the typed-characters-never-fire-actions rule documented in the section footer.
3. **Context menus (D01–D05).** `actionContextMenu` (which attached a nested context menu to the whole panel) is replaced by `actionMenuItems` — the action buttons sit directly in each row's existing context menu across all four presentation modes, and each item is disabled unless `Focuser.supports(_:on:)` confirms real capability (AX close-button/minimized/full-screen attribute presence for window actions; live process for app actions; `testSupportsRejectsAppOnlyAndDeadTargets`).
4. **Profile isolation after actions (C02).** Session assembly is shared by open and refresh via the pure `SessionFilter.apply` helper: the active profile's effective settings and app scope are re-applied after close/minimize/hide/quit/full-screen, so an action can never make excluded windows reappear (`testSessionFilterReappliesProfileScopeAfterAction`).
5. **Outcome and selection recovery (D01–D05).** `Focuser.perform` results are checked. The v1.2.1 optimistic removal is superseded by the v1.2.2 correction below: close/quit requests are verified against later discovery snapshots before selection changes. Failed/unsupported actions show a transient message without refreshing the session. Graceful `terminate()` keeps save dialogs; force-quit is never used.

### Action refresh correction (v1.2.2, 29 November 2026)

- **Session scope.** The frontmost app PID and active display ID are captured when a session opens and reused on action refresh. Current-app and other-app profiles cannot change scope when an action changes macOS focus. The profile-scope test covers both cases with a changed live frontmost PID.
- **Close/quit completion.** AX close and graceful terminate acknowledge requests, not their final effect. The selected item remains until a delayed discovery snapshot confirms it disappeared. Three bounded checks (0.2, then 0.7, then 1.6 seconds) update selection or close an empty panel only after disappearance; a save dialog or slow app leaves the item visible and ends with a waiting message. Checks are cancelled when the session closes or a new session starts. A later completion beyond the final check requires reopening the switcher to see the new state. Physical action and save-dialog acceptance remain open.

## E · Previews

| ID | Priority | Status | Evidence and required acceptance |
| --- | --- | --- | --- |
| E01 | P1 | IMPLEMENTED, UNVERIFIED | Owner approved thumbnails on 29 Nov 2026. `ThumbnailCapture` uses ScreenCaptureKit one-shot capture only during a Thumbnails session. Initial work is limited to eight images with selected-window priority; later selections queue on demand. No fixed pause remains. At most ten decoded previews are retained; every window remains navigable with app-icon fallback. Physical speed, grant, denial, protected content, and icon/title fallback checks remain open. |
| E02 | P1 | MISSING | Full-size selected-window preview is a separate feature, not part of the approved thumbnail batch. Verify preview without activation, placeholder behavior and responsiveness if selected next. |
| E03 | P2 | BLOCKED | Requires owner approval for capture and optional background work. If approved, verify memory and refresh bounds and idle shutdown. |

## F · Utility and release quality

| ID | Priority | Status | Evidence and required acceptance |
| --- | --- | --- | --- |
| F01 | P0 | IMPLEMENTED, UNVERIFIED | Settings uses `SMAppService.mainApp`. Verify on/off registration and login behavior on installed Release. |
| F02 | P0 | PARTIAL | Session menu includes status, settings, permission setup and quit. Add and verify pause/resume with native input restored while paused. |
| F03 | P0 | PARTIAL | Session labels tap availability as permission granted while Discovery separately checks AX trust. Verify independently reported tap, accessibility and gesture readiness. |
| F04 | P1 | PARTIAL | Some controls and the status icon have labels. Verify VoiceOver order, names, announcements and keyboard-only operation. |
| F05 | P1 | MISSING | No explicit Reduce Motion/Transparency adaptation established in Panel. Verify with each macOS setting enabled. |
| F06 | P0 | PARTIAL | Session permission retry timer and background gesture stream exist. Measure idle/active CPU and RSS, listener count and wake recovery. |
| F07 | P0 | VERIFIED | Package targets are local. Source architecture has no account, licensing service or network dependency. Include offline switching in final desktop trial. |
| F08 | P1 | MISSING | Settings has defaults and migration, without a confirmation/reset flow. Verify cancel, default restoration and relaunch persistence. |
| F09 | P1 | PARTIAL | Session has permission status and gesture availability. Verify usable local diagnostics across keyboard, gesture, discovery and any enabled capture. |
| F10 | P1 | MISSING | Package exposes only WindowSwitcher. Verify JSON list, focus by validated live-session identity, stale IDs, error exits and reuse of Discovery/Activation. |
| F11 | P2 | MISSING | Additional locales and platforms are outside the current target. Verify any approved locale/platform independently. |

## Handoff order

1. **Accept Appearance.** Verify both layouts with sparse and crowded windows at every size and theme. Confirm panel bounds, text, selected-row visibility, Settings theme isolation and relaunch persistence. Record physical RP1 input separately on the Release checklist.
2. **Coverage.** Use Batch A to verify existing discovery/focus and repair confirmed defects. Handle A05/C05 together, with a feasibility result and owner decision if the approved API boundary prevents required Space coverage.
3. **Presentation, Profiles, Actions.** Deliver B excluding capture, then C, then D. Keep one engine, preserve current bindings on migration and verify each batch separately. Keep search input separate from action bindings.
4. **Previews, Utility and Replacement.** B04/E01 thumbnail capture is approved and implemented pending physical permission checks. E02 selected-window preview and E03 background capture remain separate decisions. Complete F, measure resource use, and record Release/rollback/permission evidence. Start the owner-approved AltTab trial only after the replacement checks are satisfied.
