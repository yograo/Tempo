# Tempo regression test report

Initial regression run completed: 2026-12-06. The concurrency follow-up is recorded separately below. Source: working tree on `feature/daily-challenges` (includes the challenge/reporting work). Tests use synthetic data and fake network senders; no test feature requests or challenge events are uploaded to production. The user's installed-phone data is not reset.

## Coverage and results

| Area | Positive cases | Negative / recovery cases | Result |
| --- | --- | --- | --- |
| Core models and persistence | Routine/history round trips, stable IDs, legacy formats, icons, valid schedule bounds | Invalid routines, duplicate IDs, corrupt files, unsupported extreme dates and checkpoints, save failures | 75 tests passed across the core suite |
| Timer | Preparation, exercise/rest transitions, pause/resume, restart, accurate active time | Delayed ticks, skips, background/termination recovery, duplicate completion, corrupt deadlines; 200 deterministic randomized action sequences | Passed |
| Challenge logic | Fixed-calendar enrollment, DST, targets, independent badges, reminder budgets | Missed days, early/skipped workouts, midnight crossing, stop, duplicate credit, offline catalog failures | Passed |
| Reporting | Join/milestone ordering, durable outbox, receipt matching | Lost responses, retries, failed saves/acknowledgments, cancellation, legacy enrollment exclusion | Passed |
| Feature requests | Required email, Unicode validation, matched receipts, draft restore | Invalid email/lengths, pending-field locking, network/storage failures, duplicate send/discard | Core and iPhone UI passed |
| Memory safety | Complete macOS core suite under Address Sanitizer | Same failure/recovery and randomized scenarios | 75 tests passed; no sanitizer errors |
| Backend API and infrastructure | Validation, publishing/step generator, authorization, reporting transactions, packaging, infrastructure | Invalid input, stale writes, duplicate events, missing joins, pagination and access denial | 133 tests passed and CDK synthesis passed |
| iPhone UI | Library, editor, workouts, history, challenges, requests, notifications and rotation | Added validation, discard, unavailable catalog, stop/rejoin, unreadable history cases | 22 unique scenarios passed across the full run and scoped fix reruns; final positive/negative history checks passed |
| iPad UI | Representative complete user flows and rotation | Validation and recovery scenarios | 11 selected scenarios passed; screenshots inspected |

## Fixes made during this pass

- Rejected saved preparation durations outside the supported interval range, impossible checkpoint deadlines/clocks, and extreme finite dates before they reach timer/calendar rendering. Rejected files remain intact.
- Made numeric duration conversion saturate safely rather than trapping when malformed values or accumulated history exceed `Int` limits. Normal countdown rounding and history formatting are unchanged.
- Updated UI navigation helpers to scroll routine cards fully above the fixed Create button. The initial test's saved routine was present but its tap targeted a card below the visible content area. Step rows are checked through their combined accessibility label.
- Fixed challenge progress observation so stopping a challenge removes the Start control immediately, rather than waiting for the next 30-second timeline refresh. The stop/rejoin UI regression covers retained badges and a fresh enrollment.
- Hid the zero-workout summary and first-workout prompt when history cannot be read, so unknown saved history is not presented as empty.
- Added a debug-only corrupt-history fixture, restricted to the isolated UI-test archive, to verify launch and retry behavior without modifying production data.

## UI run accounting

The full iPhone run exercised 22 cases: 21 passed and the new stop/rejoin case exposed the delayed-refresh bug. After fixing observation, all four challenge-focused cases passed, including stop/rejoin. Both final iPhone history checks passed: unreadable-data recovery and background completion/history deduplication. The iPad pass completed all 11 selected cases spanning challenge completion, forms, all six robustness flows, routine persistence, orientation and Live Activity rendering. Counts refer to unique scenarios; reruns are not added as extra coverage.

## Initial-run observations and limitations

- The initial UI run was interrupted after test navigation failures and unrequested simulator rotation appeared while a second simulator was starting. Final runs are sequential. Interrupted/failed runs do not count as passing coverage.
- Filtered SwiftPM discovery was terminated by the machine's signature validation of `swiftpm-xctest-helper`. The standard full-suite command completed successfully, including the Address Sanitizer run; no signing/security checks were disabled.
- Simulator diagnostics recorded `TempoActivity` EXC_GUARD/LIBXPC user-fault reports in Apple's XPC connection handling (`_XPC_MISUSE_FAULT` / `BSProcessHandle`), with no Tempo application frames in the triggered stack. The simulator Lock Screen/Live Activity UI test passed in the initial run. These diagnostics still require explicit qualification; they are not evidence of a clean physical-device notification/audio/haptic run.
- A finite automated test pass cannot prove the absence of every crash. Physical-device silent mode, Focus, notification audio/haptics, long-duration suspension, and every OS/device combination remain outside simulator coverage.

## Commands

```sh
swift test --disable-swift-testing
swift test --disable-swift-testing --sanitize=address --scratch-path /tmp/tempo-regression-core-asan
# From backend/
npm run check
# Run UI destinations sequentially; -ui-testing is supplied by the tests.
xcodebuild -project Tempo.xcodeproj -scheme Tempo \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO -parallel-testing-enabled NO \
  -collect-test-diagnostics never test
```

## Visual evidence

- [iPhone unreadable-history recovery](design/regression-iphone-history-recovery.png)
- [Stopped challenge with retained badges](design/regression-stopped-challenge.png)
- [iPad workout in landscape](design/regression-ipad-landscape.png) (capture rotated for reading; original retained in the result bundle)
- [iPad unreadable-history recovery](design/regression-ipad-history-recovery.png)

## Initial regression pass state

All planned automated checks passed after the fixes: 75 core tests (also 75 under Address Sanitizer), 133 backend tests/synthesis, 22 unique iPhone UI scenarios across the full run and scoped reruns, and 11 selected iPad scenarios. The last two iPhone history checks passed on the final UI. Inspected screenshots cover stopped badges, recovery messages and iPad landscape controls.

No new main `Tempo` crash report was found during the pass, and no sanitizer error was observed. The `TempoActivity` reports matched the simulator LIBXPC fault pattern described above; Live Activity rendering checks passed on both tested simulators. This does not establish physical-device notification/Focus/audio/haptic behavior or guarantee that every possible crash has been eliminated.

The final development build (1.1, build 2) was signed, installed over the existing physical-iPhone app without uninstall/reset, launched after the owner unlocked the phone, and observed in the phone's running process list. It uses normal production settings, not UI-test flags. This was a startup smoke check; the complete automated suite ran on simulators. Git changes remain local; no App Store release or backend deployment was performed during this test pass.


## Concurrency follow-up (2026-12-06)

Moved app-managed file reads, JSON work and atomic saves for routines, history, feature-request drafts and challenge cache to background workers. Main-actor transaction queues preserve save order across awaits, including challenge acknowledgments. Startup waits for local data; routine/challenge changes publish success after durable saves. Background transitions drain pending writes within finite iOS execution time. Tone/session work, speech file writing/cleanup, and Live Activity framework calls now run separately from UI state. Complete Swift concurrency checking is enabled in the project generator.

Added seven focused core tests for slow I/O without UI blocking, transaction ordering/cancellation/flush, recovery after storage failure, autosave-before-send, discard ordering, upload cancellation during persistence, and new events arriving during an empty outbox read. All **82 core tests passed**, and all **82 passed under Thread Sanitizer with no reported races**. The device build passed complete concurrency checking without concurrency warnings. The earlier 75-test Address Sanitizer result above predates this refactor.

The first UI run exposed a route replacement during asynchronous challenge enrollment: publishing the enrollment changed the catalog destination before the preview could navigate to progress and prompt for reminders. The route now resolves its initial destination once, preserving the preview until its save completes. A fourth failure exposed an early-exit race: relying on the presentation binding to stop the workout let immediate termination restore the old paused checkpoint. Ending now stops and queues the final record immediately, awaits the disk queue without blocking UI, and then dismisses. The regression waits for the routine screen to be hittable before terminating, so it verifies a completed end action instead of interrupting its save. The initial iPhone run passed 18 of 22 scenarios and failed the four cases affected by those two issues. All eight targeted cases then passed under Thread Sanitizer. A final run passed both the stronger early-exit/relaunch check and a new consecutive-workout regression under Thread Sanitizer. This yields **23 distinct passing iPhone scenarios**, **nine distinct scenarios under Thread Sanitizer**, and no reported sanitizer races. The final tests verify that two successive workouts retain audio availability and save exactly two records. Tone commands serialize across player instances because AVAudioSession is shared by the process.

One attempt to start the final test runner was refused by the simulator with a `Busy` preflight error before any tests executed. Restarting only the test simulator, without erasing data, resolved it; the user's separate verification simulator was left running. The initial full run also logged an internal XCTest QoS warning. These harness diagnostics are separate from sanitizer data-race reports.

Inspected screenshots: [reminder after an asynchronous join](design/threading-challenge-reminder.png) and [early-ended history restored after relaunch](design/threading-workout-history.png).

```sh
swift test --disable-swift-testing --sanitize=thread --scratch-path /tmp/tempo-threading-tsan
```

Thread Sanitizer covered the portable core and the targeted native simulator scenarios; this does not establish that every Apple framework or physical-device path is race-free. The earlier iPad and backend checks were not repeated for this app-only refactor. No backend code or deployment is required for this concurrency change.

Native sanitizer runs use `xcodebuild ... -enableThreadSanitizer YES -parallel-testing-enabled NO` with targeted test selectors. Result bundles for this pass: `/tmp/tempo-threading-iphone.xcresult` (initial full run), `/tmp/tempo-threading-native-tsan.xcresult` (eight passing cases), and `/tmp/tempo-threading-final-tsan-retry.xcresult` (two final passing cases). The signed device build uses the existing team and has sanitizer instrumentation disabled. Installation and launch are verified separately below.

The updated development app (1.1, build 2) was installed over the existing physical-iPhone installation without uninstalling or resetting data. It launched successfully with normal production settings and no UI-test flags; Tempo was then confirmed in the device's running process list. Git changes remain local, and no backend deployment or App Store release was performed for this concurrency pass.


## Compact layout follow-up (2026-12-06)

Reduced decorative headings and secondary text, page/card padding, section gaps and form spacing. Routine cards changed from approximately 221 points to 103.7 points high on the iPhone 17 Pro fixture (about 53% shorter). Three routine cards and both starter catalog cards now fit without scrolling. The 30-day grid uses smaller, consistently aligned cells, with Dynamic Type sizing. Cards use adaptive columns on wide screens and a single column at accessibility sizes. Metrics also stack at accessibility sizes. Main countdown sizing is preserved, Pause/Resume remains 60 points with headline text, and other primary buttons remain at least 52 points high. The darker secondary text color has calculated contrast of 6.19:1 on paper, 5.27:1 on lime, and 4.52:1 on mint.

The first two layout checks and eight targeted iPhone scenarios passed, covering library/catalog density, large text, joins and badges, the request form, history, editor, completion and rotation. Subsequent final-device results are recorded below. This is a UI-only pass: core/backend tests and sanitizer suites were not rerun. Earlier results above apply to their respective passes.

Final density results: **eight distinct targeted iPhone scenarios passed across the full selected run and scoped refinements; five selected iPad scenarios passed**. The stricter calendar visibility assertion initially found the last progress row extending 1.3 points under Start; reducing progress-section gaps corrected it, and the final iPhone and iPad checks passed. Final large-text/history and visual-tour checks also passed on the iPhone after the last layout refinements. Existing model, persistence and network behavior was preserved.

Inspected final captures include [three routine cards](design/compact-library-multiple.png), [all 30 progress days](design/compact-challenge-progress.png), [routine lineup](design/compact-routine.png), [editor](design/compact-editor.png), [request form](design/compact-feature-form.png), [iPad columns](design/compact-ipad-library.png), and [large-text history](design/compact-large-text-history.png). Largest accessibility text was verified with the per-launch `UIPreferredContentSizeCategoryName` override, not by shrinking or capping the user's font setting.

Result bundles: `/tmp/tempo-density-iphone.xcresult` (eight selected checks), `/tmp/tempo-density-progress-final.xcresult` (calendar visibility fix), `/tmp/tempo-density-ipad.xcresult` (five checks), and `/tmp/tempo-density-acceptance.xcresult` (final large-text/history and visual-tour checks). Other intermediate runs provided screenshots and checked incremental refinements; duplicate runs are not counted as additional scenarios.

The final signed development build (1.1, build 2) was installed over the existing physical-iPhone app with data preserved. The initial launch required unlocking; after the owner unlocked it, normal production launch succeeded and Tempo was confirmed in the running process list. No UI-test flags were passed to the phone.

The separate Tempo Challenge Verification simulator was updated and the app launched with preserved test routines/history/draft and fake reporting. The traditional Simulator.app path is absent in the installed Xcode 27.1; Xcode's DeviceHub opened successfully and its process was confirmed, but its visible simulator window could not be inspected through System Events. No simulator was erased. Git changes remain local; no backend deployment or App Store release was performed for this layout pass. `git diff --check` passed.

## Exercise icons follow-up (2026-12-06)

Added 12 original vector exercise icons alongside the 12 existing activity symbols. The picker groups Core, Legs, Full body and Activities, supports search and empty results, and scales with Dynamic Type. Its final standard-iPhone layout fits the 12 new exercises in three rows. Bundled template assets are shared by the app and Live Activity extension; the dashboard uses identical SVGs. System symbols remain a fallback. Existing routine/history identifiers, saved challenge snapshots and progress are preserved. The optional Live Activity asset name permits decoding activities created by the previous build. Newly created starter routines/catalog defaults use specific exercise icons; existing stored definitions are not rewritten.

**83 core tests passed**, including all-icon routine/step round trips, exercise-icon history/challenge decoding and the existing unknown-catalog-icon fallback. **137 backend tests and CDK synthesis passed** after adding route coverage; runtime dependency audit found zero vulnerabilities. The backend tests cover all supported icon IDs, unchanged schedules, matching native/web artwork, allowlisted SVG responses, rejected asset paths and the website integration for the public icon route.

**Five distinct iPhone UI scenarios passed**, covering custom and existing icon persistence, workouts/history, challenge completion/offline relaunch, compact layout and large-text/search behavior. A follow-up added Live Activity rendering to the custom-icon scenario; it passed. **Both exercise-icon scenarios passed on iPad and again on the final four-column iPhone picker.** Inspected captures include [picker](design/exercise-icon-picker.png), [workout](design/exercise-icon-workout-portrait.png), [Live Activity](design/exercise-icon-live-activity.png), [large text](design/exercise-icon-large-text.png), [iPad picker](design/exercise-icon-ipad-picker.png) and the [complete artwork sheet](design/exercise-icons.png). Native tests used ordinary simulator builds; sanitizer suites were not repeated for this change. XCTest emitted an internal QoS warning during a simulator launch, distinct from an application race or crash report.

Safari 27.2 checks used the local synthetic dashboard. All 12 artwork choices loaded and updated selection/preview without changing the 30-day schedule. Invalid duration input was rejected; saving, refresh and publishing preserved the chosen icon, incremented the synthetic revision, and retained the final ten-day plateau. The [rendered dashboard grid](design/exercise-icons-dashboard-grid.png) was inspected. Safari required enabling Remote Automation and restarting its single synthetic-preview window; WebDriver keyboard activation was used because its mouse-click command did not deliver the button action. No owner credentials or real requests were used in browser testing.

Both production stacks were updated. Initial live checks caught a missing API Gateway path for the SVGs; the follow-up added `GET /icons/{icon}` to the website integration and a regression assertion. The deployment adds only that route and its scoped website-Lambda invocation permission beyond the three Lambda code updates; no data tables or runtime data permissions changed. All 12 deployed SVGs returned 200 and matched local artwork byte-for-byte. Unknown SVGs returned 404 and anonymous challenge administration returned 401. Safari also rendered the deployed plank SVG. Production challenge definitions were not republished as part of verification.

Results: `/tmp/tempo-exercise-icons-iphone.xcresult`, `/tmp/tempo-exercise-icons-live.xcresult`, `/tmp/tempo-exercise-icons-ipad.xcresult`, `/tmp/tempo-exercise-icons-final.xcresult`; backend check `/tmp/tempo-icons-backend-route.log`; Safari checks `/tmp/tempo-icons-safari-results.json`. Duplicate scenario runs are not counted as extra coverage.

The final signed app was installed over the existing physical-iPhone app with data preserved. After the final picker-spacing refinement, installation succeeded; launch initially required unlocking. The subsequent normal launch succeeded and Tempo was confirmed in the phone's running process list, with no UI-test flags. The separate verification simulator was updated and launched with preserved test data and fake reporting. Git changes remain local; there was no App Store release.

## Matching exercise and activity icon styles (2026-12-06)

Redrew the twelve custom exercises as filled silhouettes with tapered torsos, heavier rounded limbs and consistent head proportions. Removed decorative floor lines, retaining the wall for wall sit. Each vector now has bounds fitted to its pose; the shared app/widget renderer gives horizontal figures up to 1.5 times the nominal width without stretching them. This addresses the small, thin appearance beside the existing activity symbols. Icon identifiers, saved selections and challenge definitions are unchanged.

Both exercise-icon UI scenarios passed on iPhone and iPad, covering persistence, workout rotation, history, Live Activity artwork, search and accessibility text. A final head-proportion refinement was followed by another passing iPhone workout/Live Activity/history scenario. Inspected the [final picker beside activity symbols](design/exercise-icons-matched-picker.png), [workout](design/exercise-icons-matched-workout-portrait.png), [large text](design/exercise-icons-matched-large-text.png), [iPad](design/exercise-icons-matched-ipad.png) and [Safari grid](design/exercise-icons-matched-dashboard-final.png). Large-text and iPad captures precede the last head-only artwork refinement. All 137 backend checks and synthesis passed. Core and sanitizer suites were not repeated for this artwork/renderer change.

The dashboard deployment changed only the website Lambda asset bundle. All twelve live SVGs matched the final local files, and Safari rendered the final deployed wall-sit SVG. The final signed app installed over the existing phone app, launched normally and appeared in its running process list. The verification simulator was updated with preserved test data and fake reporting. No Git push or App Store release was performed.

Results: `/tmp/tempo-icon-style-iphone.xcresult`, `/tmp/tempo-icon-style-ipad.xcresult`, `/tmp/tempo-icon-style-final.xcresult`, `/tmp/tempo-icon-style-backend-final.log`, and `/tmp/tempo-icon-style-live-result.json`.

## Expanded exercise library (2026-12-06)

Added 36 original exercise drawings, bringing the library to **60 choices: 48 exercise illustrations and 12 activity symbols**. Categories cover Core, Legs, Upper body, Cardio & full body, Mobility & yoga, and Activities. Native and dashboard pickers support category filters and common search terms such as abs, dumbbell, rower and pull-up. Existing icon IDs remain stable. The two Python icon sources generate native metadata/assets, server metadata, dashboard artwork, preview sheets and the [complete library guide](EXERCISE_ICONS.md). New artwork is bundled for offline use in the app and Live Activity.

**84 core tests passed**, covering all-icon persistence and challenge/history decoding, category membership, aliases and punctuation-insensitive search. **138 backend tests and CDK synthesis passed**; the runtime dependency audit found zero vulnerabilities. These checks cover the expanded allowlist, matching generated assets and the public sprite route. Sanitizer suites were not repeated for this library change.

**Three distinct iPhone UI scenarios and two selected iPad scenarios passed.** Coverage includes category/alias selection, persistence after relaunch, workout/history/Live Activity artwork, rotation, largest accessibility text and empty search results. Visual inspection found that the native menu-style Picker clipped its category label at the largest text size. A wrapping Menu label fixed it; the final iPhone category/persistence and largest-text scenarios both passed after that fix. Duplicate runs are not counted as additional scenarios. The final signed app installed over the existing physical-iPhone app, launched normally without UI-test flags and appeared in the running process list. This was a startup smoke check, not a physical-device repetition of the simulator suite. The separate Tempo Challenge Verification simulator was updated and launched with preserved test routines/history/draft and fake reporting; no device was erased.

Safari checks used only the local synthetic dashboard. All 48 drawings loaded, category/alias filters and empty states worked, and Enter in search did not submit the challenge form. Saving, refreshing and publishing preserved the chosen icon. An initial external-SVG sprite implementation caused Safari to fetch the sprite repeatedly as filters rebuilt the DOM. The editor now fetches it once per page, validates its bounded SVG definitions and uses local fragment references. The final complete browse/save/refresh/publish workflow passed with **exactly one artwork request**. No production challenge definitions were edited in browser testing.

Inspected captures include the [complete exercise sheet](design/exercise-icons.png), [category picker](design/exercise-library-mobility.png), [keyword search](design/exercise-library-dumbbell-search.png), [saved routine](design/exercise-library-saved-routine.png), [final largest-text layout](design/exercise-library-large-text.png), [iPad picker](design/exercise-library-ipad-mobility.png), and [final Safari browser](design/exercise-library-dashboard-final.png).

Results: `/tmp/tempo-library-core.log`, `/tmp/tempo-library-backend-release.log`, `/tmp/tempo-library-audit.log`, `/tmp/tempo-icon-library-iphone.xcresult`, `/tmp/tempo-icon-library-ipad.xcresult`, `/tmp/tempo-icon-library-final.xcresult`, and `/tmp/tempo-library-safari-results.json`.

The production dashboard was deployed with the expanded library, admin validation and public sprite route. The final deployment changed only the website Lambda bundle for the in-memory sprite fix; its reviewed diff contained no data-table or IAM changes. CloudFormation reached `UPDATE_COMPLETE`. Live `challenges.js` and `exercise-icons.svg` matched the final local files byte-for-byte, unknown icon paths returned 404, and anonymous challenge administration returned 401. Representative new individual icon routes had also passed live checks after the first deployment. Results: `/tmp/tempo-library-release-results.json` and `/tmp/tempo-library-live-results.json`. Git changes remain local; no App Store release or Git merge was performed.

## Automatic exercise icon selection (2026-12-06)

New exercise steps select a matching icon as their names change. Matching uses complete titles and curated exercise-name aliases, ignoring case, punctuation and common singular/plural differences. Examples include Push-ups, Wall seating and Rower. Partial names, equipment-only terms and muscle keywords do not guess an exercise. An unrecognized name resets an automatic suggestion to the default Strength icon. Explicitly selecting any icon, even the current suggestion, preserves that choice through subsequent name changes. Existing steps retain their icons when renamed, and rest intervals are unaffected. No saved-data migration or network request is involved.

All **87 core tests passed**, including every icon title, representative aliases/plurals and rejected ambiguous/partial terms. **Two new iPhone UI scenarios passed** across the initial run and a scoped rerun, covering live name changes, unknown-name fallback, manual overrides, cancellation, rest intervals, saved/relaunched suggestions and existing-step preservation. The initial edit-after-relaunch check exposed that the plain exercise-row button did not respond to taps in its empty center. Adding a rectangular content shape made the full row tappable; the unchanged test then passed. No broader iPad, backend or sanitizer suites were repeated for this app-only change.

Inspected screenshots: [Wall seating selects Wall sit](design/automatic-wall-sit-icon.png), [manual icon retained after renaming](design/automatic-icon-manual-override.png), and [existing step retains its saved icon](design/automatic-icon-existing-selection.png). Results: `/tmp/tempo-auto-icons-core.log`, `/tmp/tempo-auto-icons-iphone.xcresult` (initial run), and `/tmp/tempo-auto-icons-final.xcresult` (passing scoped rerun).

The signed final build installed over the physical-iPhone app with existing data preserved; one intermediate installation attempt failed, and the retry succeeded. Normal launch then succeeded without UI-test flags, and Tempo appeared in the phone's running process list. The separate Tempo Challenge Verification simulator was updated and launched with preserved test data and fake reporting. No backend deployment, Git push/merge or App Store release was needed for this change.

## Backend deployment audit (2026-12-06)

Rebuilt the current backend and compared both production stacks with CDK. The dashboard had no pending changes; the public Challenges Lambda still had a code-bundle difference from the expanded shared icon metadata. Deployed that code-only update to `TempoFeatureRequests-prod` using the existing Ohio environment. No table, permission or other resource changes were required. Both production stacks reached `UPDATE_COMPLETE`, and a final two-stack diff reported **zero differences**. The public catalog returned HTTP 200 with its two published plans. Live dashboard JavaScript and the icon sprite also matched current source. The automatic exercise-name selection feature itself remains app-only.

Evidence: `/tmp/tempo-backend-current-diff.log`, `/tmp/tempo-backend-current-deploy.log`, `/tmp/tempo-backend-current-final-diff.log`, and `/tmp/tempo-backend-current-verified.json`. No production challenge definitions or customer records were changed during this audit.

## Challenge preview copy (2026-12-06)

Removed the paragraph beginning “To improve challenges, Tempo…” from the challenge preview at the user's request, and removed the existing UI test's requirement for that text. Updated reporting documentation to identify Workout settings as the disclosure location.

The existing iPhone join/completion/day-one-badge/offline-relaunch scenario passed (`/tmp/tempo-challenge-copy.xcresult`). Inspected the [updated synthetic preview](design/challenge-preview-clean.png): all 30 targets and the Add button remain visible. Core/backend/sanitizer suites were not repeated for this text-only change. The signed app installed and launched on the physical iPhone with data preserved; the verification simulator was updated and launched with preserved test data. This follow-up remains on `fix/challenge-preview-copy`; no backend deployment or Git merge was performed.

## Inactivity reminder (2026-12-07)

Added an opt-in **After 3 days away** switch in Workout settings. It schedules one local notification 72 hours after the latest opening of Tempo; startup/foreground resets the deadline, returning clears a delivered nudge, and disabling cancels the request. It does not repeat while the user stays away. The preference/date are optional fields in the existing archive, with ordered background persistence and legacy decoding. No activity timestamp is uploaded. Notification allocation reserves workout completion before the inactivity and daily challenge reminders.

All **92 core tests passed**, including the 72-hour boundary, reset/disable/expiry behavior, archive round trips and corrupt-file preservation, and mixed reminder/long-workout notification limits. **Three distinct iPhone scenarios passed** across the selected run and scoped reruns: challenge join/completion/badge/offline recovery, inactivity delivery after app termination followed by opt-out cancellation, and workout alerts/Live Activity. The inactivity test uses a 20-second delay guarded by DEBUG and `-ui-testing`; the real 72-hour interval is verified by deterministic core tests, not by waiting three days. Initial native failures were corrected by targeting the actual switch control and scrolling the longer settings form. A later termination check exposed deletion of the existing inactivity request during a replacement race; preserving it until replacement and resetting specifically on opening resolved that failure. The final inactivity scenario passed after the fix.

Inspected the [final settings screen](design/inactivity-reminder-settings.png). Results: `/tmp/tempo-inactivity-core.log`, `/tmp/tempo-inactivity-iphone.xcresult` (initial selected run), `/tmp/tempo-inactivity-retry.xcresult` (two passing scenarios), `/tmp/tempo-inactivity-final.xcresult` (termination-race failure), and `/tmp/tempo-inactivity-acceptance.xcresult` (final pass). Broader iPad/backend/sanitizer suites were not repeated. Simulator delivery does not establish physical-device Focus, sound or haptic behavior.

The final signed build installed and launched on the physical iPhone without test flags, preserving data. The verification simulator was updated with preserved test data and the normal 72-hour delay. The feature defaults off on existing installations. Changes remain local on `feature/inactivity-reminder`, including the preceding challenge-copy removal; no backend deployment or Git merge was performed.

## Next-exercise announcements during rest (2026-12-17)

Rest-start speech now appends the next exercise name, for example “Rest. 30 seconds. Up next: Squats.” Foreground speech, notification speech preparation, and notification text share the same routine-aware cue. Consecutive rests look ahead to the next exercise; trailing rests omit the preview. Preview names retain the 80-character bound, and notification limits do not truncate the routine used for lookahead.

All **96 core tests passed**, including four new cases covering different exercises after otherwise identical rests, leading/consecutive/trailing rests, long names, and lookahead beyond the notification limit. Existing deadline assertions also check the scheduled cue text. **Three targeted iPhone simulator scenarios passed**: natural exercise/rest/completion transitions, spoken-cue preferences and early-ended history, and Lock Screen alerts/Live Activity. The simulator generated all three new starter-routine rest audio files successfully, with durations of 4.14–4.76 seconds. This verifies generated audio and simulator integration; physical-device playback remains unverified.

Results: `/tmp/tempo-rest-cue-core.log`, `/tmp/tempo-rest-cue-ui.log`, and `/tmp/tempo-rest-cue-ui.xcresult`. No UI layout or backend changes were made. The change remains local on `feature/rest-next-exercise-cue` and has not been published or merged.

The updated version 1.1/build 2 was subsequently signed, installed over Wi-Fi on the existing physical iPhone, and launched normally without test flags. Both app and extension signatures and provisioning coverage were verified. Post-installation checks confirmed saved routines, workout history, challenge enrollments, and challenge progress are present. Physical-device playback still requires a workout check. The build is in `/tmp/tempo-rest-cue-device-build`. Initial signing failures came from incorrectly using the development certificate's display-name identifier as its team ID; reading the certificate's `OU` and matching provisioning profile resolved the error without changing signing identities.

## App Store preparation and public website (2026-12-17)

Prepared **1.1 (3)** as a free app with no purchases/subscriptions: app and extension privacy manifests, export declarations, a metadata/privacy/review handoff, ten synthetic App Store screenshots, and an unsigned Release archive. Workout Settings now uses short explanations, offers offline privacy/support, warns about actionable notification configuration, and provides **Share challenge activity**, optional and off by default. Consent applies only to new joins; disabling cancels the sender and durably clears unsent events while preserving history/progress. Legacy outboxes are not uploaded when opting in.

**102 core tests passed in Debug and optimized Release.** **35 distinct iPhone regression/release scenarios passed** across the full run (33/35 initially) and a final six-case rerun. The two original failures were corrected tests: scroll Stop Challenge fully above the fixed Start button, and stop expecting a Settings status label removed by the minimal-copy change. An earlier targeted large-text support test led to moving Contact near the top; the final scenario passed. **Seven selected iPad scenarios passed**, including the four release cases, challenge join/completion/offline relaunch, accessibility navigation and rotation. All ten store PNGs and iPhone/iPad Settings/support captures were inspected. One additional iPhone scenario recorded the real app for the website preview. Tests use synthetic fixtures and fake network senders, never real feature requests or production activity.

The final unsigned archive `/tmp/Tempo-release-ready-1.1-3.xcarchive` passes the local checker: matching app/extension versions, bundled privacy manifests, export flags, opaque icon, screenshot dimensions and no debug fixture markers. The signed development build installed over Wi-Fi; on-device metadata confirmed 1.1 (3). Private before/after comparisons verified routines, history, challenge snapshots/progress, reminder preferences and the outbox were preserved, with sharing off. Remote launch timed out, but the user opened the app and confirmed normal launch. The user also confirmed locked-phone speech on the preceding 1.1 (2) build. These do not establish TestFlight/App Store signing behavior or the complete physical audio/Focus matrix.

The [public website](https://yvofsdc4wb.execute-api.us-east-2.amazonaws.com/tempo/index.html) is deployed on the existing dashboard API. It includes app details, screenshots, privacy/support and Coming to the App Store until a real listing exists. The owner dashboard stays at `/`; all admin authorization remains unchanged. The contact is configured privately through a NoEcho parameter and is public only through the intended contact link. The initial reviewed deployment added six public routes and invoke permissions, with no data-table or Cognito replacements. Existing physical resource IDs were preserved, and both stacks reached UPDATE_COMPLETE. No production challenge definitions or customer records were written.

At the user's request, the hero now plays a silent 30.625-second recording of the actual synthetic app, including screen transitions, countdown and pause/resume. It has Play/Pause, reduced-motion/data-saving poster behavior and bounded MP4 byte ranges for Safari. Content-hash query versions avoid stale assets. The follow-up deployment changes only the website Lambda code. **146 backend tests/synthesis passed**, with zero runtime audit vulnerabilities. **54 read-only live checks passed** after the final deployment, including correct static/binary assets, media ranges, configured contact, owner feature flags, anonymous admin rejection and the unchanged two-plan public catalog. The user confirmed the deployed animation works in their browser.

The permitted remote screenshot fallback verified the initial desktop layout. Its updated screenshot rendered the still fallback, so automated animated-playback/interactive browser coverage is limited; the user's playback confirmation is recorded separately. Native screenshots and the actual recorded video frames were inspected. See [release/VALIDATION.md](release/VALIDATION.md) for paths, screenshot evidence, exact run accounting and remaining manual checks. Personal Apple Developer enrollment, distribution signing/upload, App Store Connect metadata entry, TestFlight and App Review remain future steps. Sanitizers were not repeated. At the end of this validation, Git integration remained a separate step; no App Store publication occurred.


## CueFit branding (2026-12-17)

The public name is now CueFit, with App Store listing CueFit: Workout Timer and candidate version 1.1 (4). The rename updates app and extension display text, notifications, offline information, website/dashboard copy and release metadata. Existing bundle identifiers, saved-data paths, notification IDs, URL scheme, AWS resource identities and published website paths are preserved.

102 core tests passed. Four distinct iPhone UI scenarios and two iPad scenarios passed, covering Settings/privacy/support, accessibility text, screenshot exports and a new real-app preview recording. The iPhone screenshot scenario was rerun after the final workout wordmark change. Ten store captures were re-exported and inspected. The final backend passes 146 tests and synthesis. The unsigned Release archive passes the local release checker, including display-name and stable-bundle-ID validation. See [release validation](release/VALIDATION.md) for exact result bundles and the initial post-test simulator diagnostics limitation.

After the user requested installation, CueFit 1.1 (4) was signed with the existing development identity, installed over Wi-Fi and launched normally without test flags. On-device metadata and the running process list confirmed the update. Private before/after copies verified byte-for-byte preservation of routines and the full history/challenge archive immediately after installation. App Store distribution and name reservation remain pending personal developer enrollment.

The reviewed website-only Lambda update is deployed. Both production stacks are UPDATE_COMPLETE, with all 101 existing physical resources preserved. All 57 read-only live site/API checks passed. The deployed [homepage](design/cuefit-public-site.png) and [owner sign-in shell](design/cuefit-owner-sign-in.png) were visually inspected; static captures do not re-establish autoplay/mobile-browser interaction. No production records were opened or written.

## Routine catalog verification (2026-12-27)

The owner-managed routine catalog adds isolated public/admin handlers and a dashboard editor, plus native browsing and independent local copies. Review fixes preserve disabled step controls across busy-state changes, guard reorder bounds, and align Swift/backend text validation using `Tests/Fixtures/routine-text.json`, including emoji sequences with zero-width joiners.

- `swift test --disable-swift-testing`: **109 tests passed**.
- `npm run check`: **156 backend tests passed**, including CDK synthesis. `npm audit --omit=dev` found **zero vulnerabilities**.
- iPhone 17 Pro: **four scenarios passed** (`RoutineCatalogUITests` and `CompactLayoutUITests`), covering browse/add/duplicate-copy messaging, offline failure, compact library/challenge layout, and accessibility navigation.
- iPad Pro 13-inch (M5): **two scenarios passed** (`RoutineCatalogUITests`), covering browse/add and offline failure. Simulator suites ran sequentially; iPhone and iPad screenshots were inspected.
- A focused DOM harness verified the routine editor with 1, 3, and 60 steps: boundary controls remain disabled before/after saving, valid moves preserve steps, and the one-step removal and 60-step addition limits remain enforced. This was a local harness, not a browser authentication/publishing test.
- `git diff --check` passed.

Local logs: `/tmp/cuefit-reverify-core.log`, `/tmp/cuefit-reverify-backend.log`, `/tmp/cuefit-reverify-audit.log`, `/tmp/cuefit-reverify-iphone.log`, and `/tmp/cuefit-reverify-ipad.log`. UI result bundles: `build/Logs/Test/Test-Tempo-2026.12.27_18-19-33--0800.xcresult` (iPhone) and `build/Logs/Test/Test-Tempo-2026.12.27_18-20-57--0800.xcresult` (iPad). These generated files are local and are not committed.

This pass used synthetic fixtures and fake network senders. Production deployment, live API behavior, browser sign-in/publishing, physical-device installation, release archives, and sanitizer suites were not exercised by this verification. The existing physical installation and AWS stacks are separate from Git integration.
