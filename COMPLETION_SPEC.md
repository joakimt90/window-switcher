# WindowSwitcher v1.0 — FINAL COMPLETION MASTER

Specification: FINAL-001
Scope approved by owner: 30 November 2026
Authority: Project Director and Product Owner

## 0. Assignment and authority

Complete WindowSwitcher as a dependable, independent native macOS window and application switching utility capable of replacing AltTab.

This specification supersedes all previously supplied competitive replacement plans, Gemini amendments and provisional feature-priority classifications.

The existing RP1 + Appearance assignment remains the initial delivery gate.

The owner has approved the final feature scope. Do not reopen product discovery, produce competing roadmaps or ask the owner to reconsider settled decisions.

Inspect existing implementation and preserve verified work. Implement only missing or incomplete requirements.

The director owns consequential product decisions. Codex owns implementation, routine engineering decisions, verification and delivery.

## 1. Absolute project paths

Project root:
`/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher`

Source directory:
`/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Sources/WindowSwitcher`

Tests:
`/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/Tests/WindowSwitcherTests/WindowSwitcherTests.swift`

Build script:
`/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/build.sh`

Build notes:
`/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/BUILD_NOTES.md`

Canonical specification — create or reconcile:
`/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/COMPLETION_SPEC.md`

Canonical completion register:
`/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/COMPLETION_REGISTER.md`

Final user guide:
`/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/USER_GUIDE.md`

Release candidate:
`/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/dist/WindowSwitcher.app`

Production application:
`/Applications/HOMEDEV/WindowSwitcher.app`

Xcode developer directory:
`/Applications/Xcode.app/Contents/Developer`

Relevant existing source files include SettingsStore.swift, SettingsWindow.swift, SwitcherView.swift, SwitcherPanel.swift, Models.swift, AppDelegate.swift, HotkeyManager.swift and ShortcutModels.swift.

Inspect the actual source tree for additional relevant components.

## 2. Governance and implementation discipline

Maintain one active source tree, one production application and one controlled Release candidate.

Before editing:

- Read BUILD_NOTES.md.
- Inspect the worktree and existing implementation.
- Preserve unrelated changes.
- Record the actual macOS version, SDK and signing environment.
- Save this approved specification as COMPLETION_SPEC.md.
- Reconcile COMPLETION_REGISTER.md with existing work.

For every requirement, maintain:

- Requirement ID.
- Status.
- Relevant source paths.
- Dependencies.
- Verification evidence.
- Remaining manual checks.
- Blockers or approved deferrals.

Allowed requirement states:

VERIFIED
IMPLEMENTED_UNVERIFIED
PARTIAL
MISSING
BLOCKED
DEFERRED_BY_OWNER

Do not treat planned functionality as implemented.

Do not duplicate working features.

The parent 10_SYSTEMS Git repository ignores 20_PROJECTS/tools/. Do not initialize a repository, modify ignore rules, commit or push without explicit authorization and a genuine project repository.

No new private macOS API dependencies, security weakening, SIP changes, privileged helpers or unnecessary third-party dependencies.

Preserve existing private gesture dependencies where necessary, document their risks and do not expand them without approval.

Reuse valid evidence. Repeat checks only for changed code, missing evidence, contradiction or failure.

On tooling failure, attempt one materially different diagnostic. If still blocked, report the exact check and continue independent work.

## 3. Delivery gates

Execute in this order:

G01 — RP1 and Appearance acceptance
G02 — Reliable switching foundation
G03 — Presentation, profiles and filters
G04 — Window actions, search and Fast Search
G05 — Optional capture and advanced presentation
G06 — Utility integration and production readiness
G07 — Final acceptance, installation and replacement trial

Maintain a passing baseline between gates.

Report each gate using a compact status dashboard.

No premature production installation.

## 4. G01 — Existing RP1 and Appearance acceptance

### WS-001: RP1 acceptance

ZCode previously reported 15/15 passing tests, a successful Release build, strict signature verification and an unchanged installed executable.

Its repair attempts keyboard event-tap creation directly rather than relying exclusively on AXIsProcessTrusted().

Inspect and verify that implementation.

Do not assume the previous diagnosis has been conclusively proven.

Physical acceptance must establish:

- Command+Tab opens WindowSwitcher when Settings is closed and another app is foregrounded.
- Native macOS switcher does not also open.
- Forward and reverse cycling work.
- Modifier release activates the correct target.
- Escape cancels.
- Normal keyboard input resumes.
- Disabling interception restores native switching.
- Both keyboard slots remain configurable.
- Three- and four-finger gestures remain functional.

If primary keyboard acceptance fails, repair that issue before introducing further features.

### WS-002: Appearance baseline

Complete or verify:

- Small, Medium and Large panel sizes.
- Medium reproduces the existing geometry.
- System, Light and Dark panel appearance.
- Settings retains normal macOS appearance.
- Changes apply on next opening and persist across relaunch.
- Grouped and ungrouped layouts remain readable and within the usable screen area.
- Selection remains visible during wrapping and scrolling.

G01 must pass before replacement features proceed.

## 5. G02 — Reliable switching foundation

### WS-010: Shared engine

Use one shared switching engine for keyboard, trackpad, menu bar, CLI and all presentation styles.

Maintain reliable window/application identity, discovery, ordering, filtering, selection and activation.

Do not create separate switching engines for each interaction mode.

### WS-011: Window coverage

Support:

- Multiple windows belonging to the same application.
- Minimized windows and restoration.
- Hidden applications and unhiding.
- Fullscreen windows.
- Multiple displays.
- Cross-Space discovery and switching where reliably supported.
- Running applications without windows.
- Optional standard accessory/utility windows where reliably discoverable.

Do not promise unsupported operating-system capabilities.

### WS-012: Stable identity and ordering

Maintain recently focused ordering.

Handle stale, newly opened, minimized and disappearing windows safely.

Deduplicate native tab entries only where evidence establishes that they represent the same physical window.

Never merge distinct windows solely because their geometry or titles match.

Native tab expansion is explicitly deferred.

### WS-013: Non-focus-stealing lifecycle

Opening the ordinary switcher should preserve the foreground application's focus.

Cancel without activating another window.

Dismiss the overlay before committing activation and target-window raising.

Verify actual target visibility where possible.

Use bounded recovery for focus-succeeded/raise-failed scenarios.

Search and explicit pointer interaction may use appropriate focus handling without compromising cancellation.

### WS-014: Keyboard listener health

Verify event-tap startup, enabled state, recovery after timeout, invalidation, permission changes and sleep/wake.

Avoid duplicate listeners.

Keep callbacks lightweight.

Do not perform slow window discovery or Accessibility queries inside keyboard event callbacks.

### WS-015: Secure Keyboard Entry

Detect Secure Input restrictions through supported, verified APIs.

Provide an actionable menu-bar warning.

Identify the blocking application only where trustworthy information is available.

Do not bypass protected input.

Do not promise that another keyboard shortcut will remain functional.

Keep non-keyboard activation routes available where possible.

### WS-016: Bounded Accessibility operations

Prevent unresponsive applications from blocking the switcher.

Use a 200 ms initial per-operation timeout target where supported, with bounded aggregate discovery latency.

Use safe cached results or omit unavailable data.

Measure actual timing before asserting performance.

### WS-017: Permissions and accessibility

Distinguish actual operational capability from permission status.

Ordinary grouped, icon and title switching must not require Screen Recording.

Respect Reduce Motion, Reduce Transparency and Increase Contrast.

Provide accessible labels, navigation and selection announcements.

Preserve normal international keyboard input and Sticky Keys behaviour.

Verify target macOS permission terminology against the actual operating system.

## 6. G03 — Presentation, profiles and filters

### WS-020: Four presentation styles

Implement all four:

1. Grouped Windows — default and signature design.
2. Application Icons — native-inspired horizontal icon strip.
3. Compact Titles — vertical list of window titles.
4. Thumbnails — adaptive visual grid.

The thumbnail interface may initially display placeholders pending G05 capture implementation.

Grouped layout must retain:

- Larger application icons.
- Bold uppercase centered application names.
- Smaller individual window rows.
- Clear selection treatment.
- Wrapping and scrolling.

Application Icons shows one entry per eligible application and activates its most recently focused eligible window, or the configured windowless-app action.

Compact Titles uses a consistent icon column, primary title, optional application name and trailing indicators.

All modes must use the shared switching engine.

### WS-021: Adaptive sizing

Provide Small, Medium, Large and Auto.

Auto sizing must:

- Enlarge previews when few windows are present.
- Reduce tile dimensions and increase density as window count increases.
- Consider display usable area and aspect ratios.
- Enforce minimum readable dimensions.
- Scroll rather than shrink indefinitely.
- Preserve selection visibility.
- Avoid distracting layout jumps.

Test representative counts: 1, 3, 6, 12, 25 and 60 windows, using fixtures where necessary.

### WS-022: Panel appearance and placement

Preserve System, Light and Dark.

Support active display, pointer display and primary display placement.

Allow display filtering independently of panel placement.

Keep existing defaults unless migration requires a documented correction.

Do not implement all-display panel mirroring.

### WS-023: Window-state indicators

Provide configurable indicators for:

- Minimized.
- Hidden.
- Fullscreen.
- Off-Space.
- Space ordinal where reliable.

Use shapes, glyphs and accessible labels rather than colour alone.

Unknown states must remain unknown.

### WS-024: Dock unread badges — APPROVED

Provide an optional Dock notification badge on application icons in Grouped and Application Icons modes, with suitable placement in other modes where useful.

Use only reliable, approved system-access mechanisms.

Treat badges as app-provided notification values, which may be numbers or other text.

Do not fabricate unread counts.

Do not request access to application message databases.

Bound badge refresh activity and avoid polling every app unnecessarily.

Missing or stale data must degrade to no badge.

Default Off for migrated configurations.

Include a Show Dock Badges toggle in Switcher settings.

### WS-025: Trigger Profiles

Generalize the existing keyboard slots and gestures into configurable Trigger Profiles.

Support up to nine keyboard profiles.

Each profile includes:

- Name and enabled state.
- Keyboard or existing supported gesture trigger.
- Application scope.
- Space scope.
- Display scope.
- Window-state placement.
- Sort order.
- Activation mode.
- Optional presentation, size, theme and preview overrides.

Inherit global defaults unless explicitly overridden.

Preserve saved shortcut and gesture assignments during migration.

Detect internal duplicate bindings.

Do not silently change existing user shortcuts.

### WS-026: Filters and ordering

Support:

- All applications, current app and other apps.
- Current Space and all Spaces where reliable.
- Current display and all displays.
- MRU, alphabetical and recently created ordering where reliable.
- Space/Dock ordering only where trustworthy data and approved APIs exist.

Independently configure minimized, hidden and windowless entries:

Show Inline
Show at Bottom
Hide

Define deterministic behaviour when multiple states apply.

Preserve ordinary MRU usefulness.

### WS-027: Application rules

Maintain independent app rules:

- Hide from switcher.
- Pause keyboard shortcuts while foregrounded.

A paused app remains switchable unless separately excluded.

Support scoped wildcard title exclusions with validation and overly broad pattern warnings.

### WS-028: Windowless application activation

Distinguish windowless application entries from actual windows.

Provide Activate Only and Reopen options where supported by the target application.

Fallback gracefully when an application does not implement reopen behaviour.

## 7. G04 — Window actions, navigation and search

### WS-030: Native-style action dots — OWNER APPROVED

Add small circular action buttons inspired by macOS traffic-light controls.

For individual window rows or tiles:

- Red with X: Close Window.
- Yellow with minus: Minimize/Restore Window.
- Green with fullscreen glyph: Toggle Fullscreen.

For application group headers and application-icon entries:

- Separate red circle with power glyph: Quit Application.

Quit must not be confused with Close Window.

Placement:

- Window-level controls occupy an upper or leading corner of the target row/tile.
- Application-level Quit occupies a corner of the app header/icon entry.
- Keep titles and icons unobstructed.
- Prevent hover-induced layout movement.

Use approximately 10–12 pt visible dots with larger usable hit areas adjusted for each presentation size.

The exact dimensions may be refined for readability and interaction accuracy.

Provide a Window Actions visibility preference:

- On Hover or Keyboard Focus — default.
- Always Show.
- Hidden.

Provide tooltips and accessibility labels.

Show unsupported operations as unavailable.

A control click must not propagate as normal window activation.

### WS-031: Safe window operations

Support:

- Close window.
- Minimize/restore.
- Enter/exit fullscreen.
- Hide/unhide application.
- Gracefully quit application.
- Raise all windows.
- Reveal application in Finder.

Never force-quit an application.

Never suppress unsaved-document prompts.

Use a lightweight confirmation for application-wide Quit through the dot control, identifying the target application.

Allow user-configurable session-only action shortcuts.

Do not perform destructive operations through key autorepeat.

Use controlled test documents and fixtures rather than closing real user work.

### WS-032: Contextual action menu

Provide a keyboard-accessible contextual action popover or native context menu.

Suggested shortcut: Command+K, configurable.

Include applicable window and application actions, exclusion rules and shortcut-pause actions.

Keep less common actions out of the main presentation.

Hide Others is an optional explicit contextual action; never an implicit switching side effect.

### WS-033: Batch window actions

Keep the panel open following close/minimize operations where safe.

Support predictable post-action selection:

- Next — default.
- Previous.
- Retain, when target remains available.

If the selected target disappears, choose an eligible adjacent target.

If an unsaved-document dialog prevents completion, surface it and stop the action sequence appropriately.

Do not leave stale targets actionable.

### WS-034: Navigation

Support:

- Forward and reverse cycling.
- Direct Shift-reverse invocation.
- Spatial arrows.
- Home/End.
- App-group skipping.
- Mouse hover selection where enabled.
- Click and Return activation.
- Escape cancellation.
- Numbered selection for eligible results 1–9.

Show optional numbered badges.

Number selection must follow visible result ordering.

Do not consume ordinary number or letter input in search mode.

Test the actual Norwegian keyboard layout.

### WS-035: Fast-switch delay

Provide a configurable 0–500 ms panel delay for modifier-release keyboard switching.

Preserve existing immediate-display behaviour for migrated settings.

Offer 150 ms as a suggested preset.

A tap-and-release before the threshold switches to the intended MRU target without displaying the panel.

Holding beyond the threshold opens it.

Cancellation clears pending display timers.

Support Keep Open mode independently per trigger.

### WS-036: Fuzzy window search

Provide local search across app names and window titles.

Use deterministic ranking:

- Prefix and substring matching.
- Non-consecutive character matching.
- Acronym and word-start weighting.
- Consecutive match weighting.
- Optional typo tolerance for queries of at least three characters.

Highlight matched text.

Keep equivalent rankings stable.

Handle empty results and stale targets safely.

No LLMs, embeddings, external search or indexing infrastructure.

### WS-037: Learned search shortcuts — APPROVED

Optionally learn which target the user selects for a short query.

Use validated target identity and bounded local history.

Do not rely on persistent ephemeral window IDs.

Provide enable/disable and Reset Learned Shortcuts controls.

Prune stale records and avoid unnecessary document-title retention.

Never upload queries or history.

### WS-038: Modifier-hold Fast Search — APPROVED

Implement after ordinary keyboard switching and explicit search pass acceptance.

Provide an opt-in independent trigger.

Right Option is the suggested initial modifier.

Interaction:

1. Hold the configured modifier.
2. Type one or more search characters.
3. Display matching windows.
4. Release the modifier to activate the selected result.
5. Escape cancels.

Holding the modifier without typing must not open the panel.

Do not leak search characters into the foreground application.

Preserve Left Option international symbols and normal shortcuts.

Verify left/right modifier distinction and actual keyboard behaviour.

Do not intercept protected input.

If safe implementation cannot be established, report the requirement as BLOCKED and retain conventional search. Do not silently mark Fast Search complete or defer it without owner approval.

## 8. G05 — Thumbnails and selected-window previews

Owner has approved these features.

Actual macOS Screen Recording permission remains a user-controlled grant. Do not request it automatically during ordinary application startup.

### WS-040: Capture subsystem

Use supported ScreenCaptureKit or other approved public capture APIs verified against the actual SDK.

Requirements:

- Maximum two concurrent capture requests initially.
- Bounded capture queue.
- Prioritize visible thumbnails and selected targets.
- Small appropriately sized image buffers.
- Cancel or invalidate stale work.
- Reject late results from dismissed sessions.
- Bound retries and use backoff after repeated failures.
- Release unnecessary session-owned image buffers.
- Zero capture work when capture-dependent features are disabled.

Do not copy an incumbent's capture implementation blindly.

Review reported AltTab WindowServer and screenshot-service failure modes before finalizing the capture path.

### WS-041: Thumbnail rendering

Produce adaptive visual previews with:

- Window image.
- App icon.
- Window title.
- Status indicators.
- Selected-window treatment.
- Window action dots.

Use responsive layout as specified in WS-021.

Capture asynchronously; never block initial panel presentation waiting for all images.

### WS-042: Selected-window preview

Provide:

Off
Automatic after delay
On Demand

Suggested on-demand keys: Space or P, subject to shortcut configuration.

Fetch higher-resolution imagery only for the selected target.

Support previews independently of Thumbnail presentation.

Describe snapshots accurately rather than claiming live streaming.

### WS-043: Graceful capture fallback

Handle:

- Screen Recording denied or revoked.
- Protected window contents.
- Minimized and fullscreen windows.
- Stage Manager.
- Capture-service failure.
- Disappearing targets.

Use clean icon/title placeholders or valid session images.

Do not display known distorted captures.

Avoid repeated permission prompts.

Grouped, Icons and Titles must remain operational without Screen Recording.

Keep images local and do not persist screenshots by default.

## 9. G06 — Utility integration

### WS-050: Menu-bar window selection — APPROVED

Provide an optional grouped window-selection menu.

Populate it from the shared engine.

Refresh on demand without blocking menu opening.

Clicking an entry activates the intended window.

This serves as an alternative to keyboard or gesture activation.

Preserve Settings, pause/resume, permission status, diagnostics and Quit.

### WS-051: JSON CLI — APPROVED

Provide documented terminal commands supporting:

- List eligible windows in JSON.
- Detailed window information.
- Focus a validated window.
- Focus a recent eligible target.
- Open a configured Trigger Profile.
- Report service status.

Use the running application's shared engine.

Prefer secured user-local IPC.

Validate peer identity, requests and target IDs.

Return meaningful exit codes and structured failure messages.

No unauthenticated network endpoints.

No unauthorized shell modifications or symlink installation.

Document the actual CLI path and examples.

### WS-052: Settings portability

Provide versioned JSON import/export.

Include profiles, filters, app rules, appearance and relevant settings.

Validate imports completely before applying.

Malformed files must leave the existing configuration intact.

Provide confirmed reset to documented defaults.

### WS-053: Operational diagnostics

Provide concise diagnostics for:

- Keyboard event-tap health.
- Gesture-service health.
- Permission capability.
- Window discovery.
- Activation failures.
- Capture health.
- CLI service.

Keep logs local.

Do not log raw keystrokes, captured images or unnecessary document contents.

### WS-054: Lifecycle and efficiency

Preserve or implement:

- Native launch-at-login support.
- Clean shutdown.
- Sleep/wake recovery.
- Display-change recovery.
- Permission-denial recovery.
- Bounded background activity.
- Offline operation.

No network dependency for switching.

No licensing or account infrastructure.

## 10. Canonical Settings design

Keep the existing four-page Settings navigation.

Switcher:
- Presentation styles with compact visual previews.
- Size and theme.
- Window action dot visibility.
- Status and Dock badges.
- Panel placement.
- Selected-window preview.
- Search and learned shortcuts.

Controls:
- Trigger Profiles.
- Keyboard recorder.
- Trackpad gestures.
- Fast Search.
- Fast-switch delay.
- Activation behaviour.
- Per-profile overrides.
- Navigation and window actions.

Apps:
- Application inclusion and exclusion.
- Shortcut bypass.
- Window-title rules.
- Window-state placement defaults.
- Application scope.
- Windowless entries.

General:
- Launch at login.
- Menu-bar selection.
- Required and optional permissions.
- Diagnostics.
- JSON settings import/export.
- CLI integration.
- Reset settings.

Use progressive disclosure for advanced controls.

Avoid duplicate independent settings. Profile overrides must explicitly inherit or override the corresponding global default.

## 11. Frozen exclusions

The following must not enter v1 implementation:

- Native tab expansion.
- Hybrid icon-to-window spring-loaded drill-down.
- All-display simultaneous panel mirroring.
- Hot Corner triggers.
- Browser tab indexing.
- IDE/editor/design-tool tab indexing.
- Window tiling and snapping.
- Saved workspace layout management.
- Moving windows between Spaces through private APIs.
- Persistent edge sidebar.
- Fullscreen Mission Control clone.
- Automatic quitting of idle applications.
- Dedicated global shortcut for every application.
- Persistent reserved number slots.
- Custom theme designer.
- External AI services.
- Commercial licensing infrastructure.

Record these as DEFERRED_BY_OWNER or outside product scope.

Do not count them as missing v1 functionality.

No additional feature expansion without explicit owner approval.

## 12. Verification and performance

After each delivery gate:

- Review changed files.
- Run affected automated regression tests.
- Verify new functionality.
- Preserve previously working behaviour.
- Update COMPLETION_REGISTER.md.
- Report unresolved checks.

Use fixtures for destructive window actions and large-window-count tests.

Test relevant native apps, browsers and Electron applications.

Verify:

- Correct application and window targeting.
- Minimized and hidden windows.
- Fullscreen and multi-Space operation.
- Display changes.
- Keyboard cycling and direct reverse invocation.
- Trackpad gestures.
- All four presentation modes.
- Hover and keyboard action controls.
- Fast Search and ordinary keyboard input.
- Settings persistence and migration.
- Permission denial/recovery.
- Screen capture cancellation and resource bounds.
- Repeated switching sessions.
- Sleep/wake.
- CLI input validation.

Record actual measurements for:

- Switcher presentation latency.
- Discovery latency.
- Activation success rate and observed failure count.
- Idle CPU.
- Active CPU.
- Memory before and after repeated sessions.
- Capture concurrency.
- Capture queue size.
- System responsiveness during capture.

Establish repeatable baseline measurements and record test conditions.

Do not substitute speculative latency or reliability targets for real measurements.

No unresolved critical input, wrong-window activation, data-loss or capture-stability issue is acceptable for production promotion.

## 13. Release verification commands

Run from the project root:

`cd "/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher"`

Run the Swift test suite with the complete Xcode toolchain:

`DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" swift test --package-path "/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher"`

Inspect and execute the safe non-installing build.sh mechanism:

`DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" ./build.sh`

Do not run this command if inspection reveals that it would overwrite the protected HOMEDEV application. Use an established safe build mechanism or report the blocker.

Verify the actual candidate:

`codesign --verify --deep --strict "/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/dist/WindowSwitcher.app"`

Inspect signing details:

`codesign -dv --verbose=4 "/Users/joakimthomter/Desktop/10_SYSTEMS/20_PROJECTS/tools/window-switcher/dist/WindowSwitcher.app"`

If the output path differs, use and report the actual path.

Distinguish ad-hoc signing, Developer ID signing and notarization.

Do not assume signing credentials are available.

## 14. G07 — Production acceptance and closure

### WS-060: Final candidate acceptance

Every approved required capability must be VERIFIED or explicitly deferred by the owner.

Report every remaining blocked or unverified check.

Assist the owner with physical input, permission and manual visual acceptance.

Do not report simulated keyboard events as proof of physical interception.

Before promotion, verify the final candidate signature and complete the regression suite.

### WS-061: Approved HOMEDEV promotion

Only after explicit owner approval:

1. Create a verified rollback archive of the installed HOMEDEV bundle.
2. Record archive path and integrity evidence.
3. Quit conflicting application instances.
4. Install the accepted candidate at `/Applications/HOMEDEV/WindowSwitcher.app`.
5. Verify the installed signature.
6. Launch the installed application.
7. Repeat critical keyboard, gesture, settings and permission checks.
8. Restore the rollback application if a critical regression occurs.

Do not claim complete bundle preservation based only on an executable hash.

### WS-062: AltTab replacement trial

Keep AltTab installed.

With approval, quit it and disable its launch-at-login setting.

Use WindowSwitcher as the exclusive third-party switcher for a minimum three-day normal-use trial.

Record actual reliability problems and missing required workflows.

Repair genuine defects within the frozen scope.

Do not use the trial to introduce unrelated new features.

### WS-063: AltTab retirement

Only after the replacement trial passes and the owner separately authorizes retirement:

- Remove AltTab using an appropriate macOS removal method.
- Preserve its settings unless their removal is specifically approved.
- Verify WindowSwitcher remains operational.
- Confirm final HOMEDEV build and rollback availability.

## 15. Closure deliverables

Complete and reconcile:

- COMPLETION_SPEC.md — this frozen product contract.
- COMPLETION_REGISTER.md — requirement-level evidence.
- BUILD_NOTES.md — actual implementation and release history.
- USER_GUIDE.md — practical shortcuts, settings, profiles, actions, search and CLI examples.

Return a final dashboard containing:

- Requirements verified/total.
- Implemented but unverified requirements.
- Approved deferrals.
- Critical blockers.
- Automated test results.
- Manual acceptance status.
- Performance measurements.
- Candidate path.
- Installed application path.
- Signing result.
- Rollback archive path.
- Permission status.
- Replacement trial result.
- AltTab retirement status.
- Deviations from the approved specification.

Use one of these overall delivery states:

IN_PROGRESS
BLOCKED
READY_FOR_MANUAL_ACCEPTANCE
READY_FOR_HOMEDEV_PROMOTION
READY_FOR_REPLACEMENT_TRIAL
READY_TO_RETIRE_ALTTAB
COMPLETE

The final COMPLETE state requires accepted installation, successful replacement trial and owner-approved closure.

## 16. Research references

Use these only for targeted technical verification, not renewed competitive discovery:

https://alt-tab.app/
https://alt-tab.app/features
https://github.com/lwouis/alt-tab-macos/issues/5786
https://github.com/lwouis/alt-tab-macos/issues/5861
https://github.com/lwouis/alt-tab-macos/issues/4192
https://github.com/lwouis/alt-tab-macos/issues/5519
https://contexts.co/
https://contexts.co/whats-new/
https://manytricks.com/witch/help/actions.html
https://manytricks.com/witch/help/appear.html
https://manual.raycast.com/navigation

Implement independently. Do not copy competitor branding, source code or proprietary assets.

## 17. Final execution instruction

This is the frozen v1 specification.

Implement, verify and complete the agreed requirements.

Do not redesign the product, add speculative functionality, create additional applications or reopen the approved feature scope.

If a genuine technical blocker prevents completion, document the evidence and request only the consequential decision needed to resolve that blocker.

The objective is WindowSwitcher v1.0 COMPLETE, not perpetual development.