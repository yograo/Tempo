# CueFit: guide for coding agents

Last reviewed: 2026-12-17. This file covers the iOS app and its deployed feature-request backend. Keep it current when changing architecture, API contracts, or deployment procedures. Use the checked-out source and live stack outputs to verify details that may have changed.

## Brand and identity

The public app name is **CueFit**, with listing **CueFit: Workout Timer**, starting with version **1.1 (4)**. Tempo is the legacy/internal name. Keep existing bundle IDs, `Tempo/` data paths, preferences, notification identifiers, URL schemes, Xcode targets, AWS stack/resource identities, Cognito groups and published `/tempo/` URLs unchanged. The rename is presentation-only and must preserve saved data, existing sign-in and links. Shared help/privacy text comes from `release/app-information.json`; update sources and regenerate rather than editing generated Swift.

## Start here

- Repository: https://github.com/yograo/Tempo. Use `main` as the baseline for new work.
- Read [README.md](README.md) for app behavior and [backend/README.md](backend/README.md) for the complete API contract and AWS setup.
- Check `git status --short --branch` and `git worktree list` before editing. Development used separate app and backend worktrees; an old feature branch may contain only one part of the project. Preserve unrelated local changes.
- On the original development machine, `gh` defaults to a different GitHub host. Use `GH_HOST=github.com gh ...` for this repository.
- A GitHub merge, an AWS deployment, and an app installation are separate operations. Verify and report each one's actual state. Merging a PR does not deploy AWS or install the app.
- Do not put credentials, provisioning profiles, private keys, device identifiers, customer requests, or real email addresses in commits or logs. Read credentials through the existing local tools, never by printing credential files.

## Product behavior to preserve

Tempo is a native SwiftUI exercise timer for iPhone and iPad, targeting iOS 17+. Workouts, routines, and history work offline without an account. Feature requests use the network. The app currently has no third-party Swift dependencies.

- Routines contain exercise and rest intervals, support activity icons, and persist locally. New steps reuse the previous duration for their kind. Canceling an edit must not change those defaults.
- A workout starts with six seconds of preparation. Restart includes preparation again. The first exercise keeps its full duration.
- The workout screen supports portrait and both landscape orientations, following device rotation without restarting or pausing the timer. Portrait stacks the timer and controls; landscape places them side by side. Returning to the library restores portrait. The timer keeps the screen awake while active.
- Spoken cues are on by default, can be disabled in Workout settings, and fall back to tones. Rest-start cues include the next exercise name, looking past consecutive rests and omitting the preview after the final exercise. Foreground speech and generated notification speech use the same routine-aware cue. Muting also silences scheduled workout alerts.
- The timer continues across backgrounding and locking by reconciling deadlines when execution resumes. Do not replace this with decrementing a counter every second or silent audio to keep the process alive.
- History records finished and early-ended workouts, actual active workout time, and skipped intervals. Active time includes rest but excludes preparation, pauses, and skipped time. Completion is recorded once, including recovery after termination.
- **Help shape CueFit** is the first section in **Workout settings**, above Audio. It opens **Request a feature**.
- The request form requires a title, details, and a reply email. Email was explicitly requested as mandatory; do not make it optional without a new product decision.
- Email is used for replies about the request. Ownership is not verified. Sending email is currently manual; there is no newsletter, SES integration, or automatic notification service.

### Compact UI layout

Exercise icons use `ExerciseIconView`/`StepIconView` in the app and shared `ExerciseGlyph` in the Live Activity; do not render an exercise with `Image(systemName: icon.symbol)` alone, which loses the custom asset. `symbol` remains a system-symbol fallback. Original vectors live in `scripts/generate_exercise_icons.py`, generating `Shared/ExerciseIcons.xcassets` for both targets and matching dashboard SVGs/backend metadata. Regenerate with the project generator after edits and inspect the preview sheet. Live Activity `iconAssetName` is optional for compatibility with earlier activities. Keep existing saved IDs and icon raw values stable. The 60-icon picker (48 exercise illustrations plus 12 activity symbols) supports category filters, aliases, punctuation-insensitive search and Dynamic Type. `Tempo/Core/ExerciseIcon.swift`, backend icon metadata, shared sprite and `EXERCISE_ICONS.md` are generated from the two Python icon sources; update the sources instead of hand-editing generated definitions. New custom artwork requires an app release; publishing challenges with already bundled icons does not.

Match custom exercise artwork to the activity symbols: detached round heads, tapered solid torsos, rounded arms and heavier legs. Avoid generic floor lines; retain the wall for wall sits. Each SVG has bounds fitted to its pose. `ExerciseGlyph` uses those proportions to give horizontal poses up to 1.5 times the nominal width at the same height; do not force every exercise into a small square or stretch its proportions. Compare the exercise and activity sections in an actual picker screenshot after changes.

`ExerciseIcon+Suggestions.swift` matches complete exercise names, common plurals and curated name aliases for new exercise steps. Keep this stricter than picker search: muscle/equipment terms and partial names must not choose arbitrary icons. `StepEditorView` follows name changes only for a new exercise until the user explicitly selects an icon (including reselecting the suggestion). Unknown names reset an automatic choice to the default Strength icon. Existing steps and rest intervals are unchanged; no automatic-selection metadata is persisted.

The expanded-library pass verified 84 core tests, 138 backend tests/synthesis, three distinct iPhone scenarios and two selected iPad scenarios, including persistence, Live Activity artwork and accessibility text. Safari checks used synthetic preview data. The dashboard must route `GET /icons/{icon}` and `GET /exercise-icons.svg` to its website Lambda; the handler allowlists generated artwork paths. The editor fetches the sprite once per page, validates its bounded SVG definitions and keeps them in memory. Preserve local fragment references: Safari can refetch external SVG references on every filter change under `no-store`. A handler-only test does not verify that API Gateway exposes a new asset path. See `TEST_REPORT.md` for deployment and verification outcomes.

Use the shared `TempoTheme.pageInset` and `sectionSpacing` (16 points) and semantic `pageTitle` typography. Challenge progress uses 12-point section gaps to fit the calendar above Start. Routine cards use compact icon/title rows and a duration/progress row. Catalog, routine and history cards use adaptive columns on wider screens and a single column for accessibility text sizes. Avoid large forced-line-break introductory headings and unnecessary card padding.

Primary buttons have a 52-point minimum height; workout Pause/Resume keeps 60 points and headline text. Preserve at least 44-point interactive targets. Keep the main countdown large. Secondary text uses semantic caption/footnote styles and a darker muted color for contrast on paper, lime and mint. Day cells and badge columns scale with Dynamic Type; calendar status icons have consistent heights so done/missed/upcoming cells align. Summary metrics stack vertically at accessibility sizes.

`CompactLayoutUITests` checks three routine cards, both starter catalog entries and all 30 preview days without scrolling on the standard iPhone test viewport, plus navigation and primary actions at the largest accessibility text size. The milestone test also checks all 30 progress days above the Start button. These are synthetic 30-day fixtures, not a guarantee that arbitrarily long titles/plans or large-text layouts fit without scrolling. Inspect iPhone and iPad screenshots when changing density. The density pass verified eight distinct targeted iPhone scenarios and five iPad scenarios, with final screenshot inspection; see `TEST_REPORT.md` for run accounting.

### Lock Screen limitations

The Live Activity shows the overall workout countdown, not a potentially stale interval. Pause and skip controls remain in the app. At zero, reopening Tempo finalizes the display and saves history.

Local notifications provide interval and completion alerts while the app is suspended. Users enable them before starting a workout. Notification sounds obey silent mode, Focus, and notification settings; foreground cues use media volume. Notifications are not precision alarms. For long routines, schedule up to 63 interval alerts plus completion and refresh when the app reopens. Challenge reminders share the 64-slot limit: up to 30 reminders leave 33 interval alerts plus completion. Keep all scheduling on the serial `WorkoutAlerts` queue and always preserve the completion slot. Live Activities have an eight-hour system limit. Simulator checks do not establish physical-device notification audio or haptic behavior.

## Source map

| Location | Responsibility |
| --- | --- |
| `Tempo/Core/Challenge*.swift`, `Tempo/App/ChallengeCatalogStore.swift`, `Tempo/UI/Challenge*.swift` | Remote catalog, fixed-calendar enrollments, milestones, reminders, and challenge UI |
| `backend/src/challenge*.ts`, `backend/dashboard/challenges.js`, `backend/CHALLENGES.md` | Public catalog, separate catalog storage, owner editor and publishing contract |
| `Tempo/Core/RoutineCatalog*.swift`, `Tempo/App/RoutineCatalogStore.swift`, `Tempo/UI/RoutineCatalogView.swift`, `backend/src/routine*.ts`, `backend/dashboard/routines.js`, `backend/ROUTINES.md` | Owner-published routine catalog: public read, owner editor, browse and copy into the library |
| `Tempo/Core/BackgroundIO.swift` | Background file worker and ordered asynchronous transactions |
| `Tempo/Core/InactivityReminder.swift` | Optional 72-hour inactivity reminder state and shared notification-slot allocation |
| `Tempo/Core/Routine.swift`, `RoutineFileStore.swift` | Routine models, validation, atomic JSON persistence |
| `Tempo/Core/WorkoutTimeline.swift`, `WorkoutCues.swift` | Deterministic timer, deadline reconciliation, cue scheduling |
| `Tempo/Core/WorkoutHistory.swift` | History records, active checkpoint, deduplication, persistence |
| `Tempo/App/RoutineStore.swift`, `WorkoutStore.swift` | Observable stores and workout lifecycle |
| `Tempo/Timer/` | Controller, local alerts, Live Activity orchestration |
| `Tempo/Audio/` | Tone playback, foreground speech, generated speech files for alerts |
| `Shared/TempoActivityAttributes.swift`, `TempoActivity/` | Shared ActivityKit data and widget extension |
| `Tempo/Core/FeatureRequest*.swift` | Request validation, HTTP client, durable composer, draft storage |
| `Tempo/App/FeatureRequestSetup.swift` | Production wiring and debug-only UI-test sender |
| `Tempo/UI/` | SwiftUI screens and shared styling in `Theme.swift` |
| `scripts/generate_project.py` | Xcode project, app icon, and WAV generation |
| `scripts/generate_exercise_icons.py`, `scripts/exercise_icon_library.py` | Original exercise vectors and catalog; generates `ExerciseIcon.swift`, shared assets, backend metadata, SVGs and library guide |
| `Tests/TempoCoreTests/`, `TempoUITests/` | Core and simulator UI tests |
| `backend/src/submit.ts`, `storage.ts`, `handler.ts` | Server validation, conditional DynamoDB writes, Lambda wiring |
| `backend/lib/feedback-stack.ts` | CDK API, Lambda, table, runtime permissions, alarm |
| `backend/dashboard/`, `backend/src/site-handler.ts` | Owner website, PKCE sign-in, local-only synthetic preview |
| `backend/src/admin*.ts`, `backend/lib/dashboard-stack.ts` | Authenticated admin API and isolated dashboard/auth stack |
| `backend/lib/deployment-access.ts` | Scoped deployer policy and customized CDK bootstrap |
| `backend/scripts/` | WASM bundling, access-file generation, live smoke test |
| `.github/workflows/backend.yml` | Backend CI: install, checks, runtime dependency audit |

### Local data and request retry behavior

Production routines are in Application Support at `Tempo/routines.json`. History and the active workout checkpoint share `Tempo/history.json`. Preserve existing formats and identifiers when migrating data. Never silently replace an unreadable save with empty data.

The request draft is `Tempo/feature-request-draft.json`. It is excluded from backup and uses iOS file protection. Before the first network call, the composer saves the exact payload and a random UUID v4. While a submission is pending or uncertain, fields stay locked and retries reuse that saved payload and ID, even after relaunch or an app update. A matching `202` receipt clears the draft. Discard removes the local copy and does not retract anything already received by the backend.

If saving the pending payload fails, do not send. If the saved draft cannot be decoded, preserve it until the user explicitly discards it. Do not regenerate an ID for an uncertain retry, edit a pending payload in place, or show success without checking the receipt's ID and status.

### Concurrency and disk I/O

Observable stores and workout/UI controls are `@MainActor`. `BackgroundIO` performs file reads, validation/JSON encoding and atomic writes on a private serial dispatch queue. `PersistenceQueue` serializes whole read/modify/save transactions across `await` points; actors alone do not prevent reentrancy. Do not replace either with main-thread disk calls, unstructured detached saves, semaphores, or `DispatchQueue.sync` on the UI thread.

Startup awaits routines, history and the request draft before showing interactive screens. Routine edits and challenge enrollment/reminder/stop changes commit their visible state only after a successful write. Workout checkpoints and finishes queue in order, retaining failed saves in memory for Retry. Closing a workout stops it explicitly and awaits queued history writes before dismissing; do not defer the final record to the presentation binding's animation callback. Outbox reads and acknowledgments use the same transaction queue; a network call requires a durable event, and acknowledgments cannot overwrite newer workouts. Request autosaves precede pending-payload saves and discard, preserving immutable retries.

App backgrounding requests finite iOS background time to drain pending persistence and alert changes; it does not keep the timer running indefinitely or guarantee a save after force termination. Tone playback/session state belongs to a separate actor. Speech synthesis control stays on the main actor; copied speech buffers, cache files and timeout cleanup use file queues. Live Activity operations serialize cleanup/update/end; a private session exclusively owns the non-Sendable ActivityKit handle and accepts Sendable content snapshots. Network clients use asynchronous URLSession calls and non-main async methods.

Shared build settings enable complete Swift concurrency checking. Keep mutable UI state on the main actor and use `Sendable` value snapshots for background work. Tests in `BackgroundIOTests` cover main-actor responsiveness during blocked storage, save ordering/cancellation, discard and save-before-send; `ChallengeActivityTests` includes cancellation during asynchronous persistence and an event arriving during an empty queue read.

## Daily challenges

See [backend/CHALLENGES.md](backend/CHALLENGES.md) for the catalog and publishing workflow. `GET /v1/challenges` is a separate public handler with `GetItem` restricted to the `published` document in a separate protected catalog table. The owner dashboard supports drafts, schedule previews, publishing and unpublishing after its initial rollout; additional plans need no code change, deployment, or app update. Both production stacks deployed successfully on 2026-12-06. The public catalog and production dashboard configuration were verified, along with anonymous/invalid-token rejection and IAM-invoked deployed draft/publish/conflict/unpublish checks. The synthetic challenge was removed; the two starter plans remain published. Existing resource identities, catalog deletion protection, and point-in-time recovery were verified. Browser sign-in/publishing remains a manual acceptance check. Pass `dashboardTable`, `challengeTable`, and `metricsTable` on dashboard deployments; obtain all three from actual API stack outputs. Catalog writes atomically update `owner` and `published` documents with a revision condition. The challenge-admin role has `GetItem` for `owner` and `PutItem` for `owner`/`published`, no request-table access. Public reads cannot access drafts. Preserve all existing data tables, request permissions, and the owner Cognito pool.

The dashboard supports `stepSeconds` for targets in configurable increments, spread across the ramp while reserving the maximum for the final plateau. New drafts default to 5 seconds; omitted steps default to 1 for legacy compatibility. Preview and publication share one generator. See `backend/CHALLENGES.md` for the formula and capped/short-plan cases.

The user chose a **fixed calendar**. Missed days stay incomplete and progression continues. Initial wall-sit and plank plans start at 10 seconds and reach 60 seconds only on days 21–30. Badges independently reward completing calendar days 1, 10, 20, and 30; they are not streak or workout-count rewards.

Joined definitions are immutable snapshots stored with progress in `Tempo/history.json`, alongside ordinary history. Their timezone is pinned at joining. Full, unskipped workouts must start and finish on the scheduled day. Recovery uses the actual finish deadline. Completion is idempotent, history deletion preserves badges, and stopping preserves progress. Never reset or silently replace unreadable challenge/history data.

After joining, offer an opt-in daily reminder with a time picker. Schedule one aggregate reminder per day, for up to 30 upcoming days, never beyond the challenge end. Refresh on foregrounding, completing, joining, stopping, or changing preferences. Reminders and workout alerts must share the notification budget. UI tests use a debug-only synthetic catalog and isolated history; `-preserve-routines` also preserves challenge progress, and `-challenge-catalog-offline` simulates catalog failure.

### Routine catalog

See [backend/ROUTINES.md](backend/ROUTINES.md). `GET /v1/routines` and the dashboard Routines tab reuse the challenge catalog table under separate keys (`routines-owner`, `routines-published`) with their own scoped Lambdas; do not widen the challenge roles. The app copies a published routine into local `routines.json` as an independent routine (`catalogID`/`catalogRevision` are optional so older saves decode) and never overwrites an existing one. Local verification on 2026-12-27 passed 156 backend tests/synthesis, 109 core tests, four targeted iPhone scenarios and two iPad scenarios, with screenshot inspection and zero runtime audit vulnerabilities. The review fixes preserve dashboard step-control boundaries and align app/backend Unicode validation through a shared fixture. AWS deployment and normal physical-device installation remain pending; Git integration does not perform either. Browser use of the Routines tab is unverified beyond the synthetic preview API and a DOM harness. See [TEST_REPORT.md](TEST_REPORT.md) for run accounting. The public privacy text mentions only the "challenge catalog"; review `release/app-information.json` before shipping.

### Inactivity reminders

Workout settings offers a separate opt-in reminder after 72 hours without opening Tempo. It defaults off and requests notification permission when enabled. Store the preference and last activity date in the optional `WorkoutArchive.inactivityReminder` field; older archives decode with it absent. Startup and foreground transitions reset the deadline. Schedule one nonrepeating local notification with stable ID `tempo-inactivity`; a return clears any delivered nudge and replaces the deadline, while disabling cancels it. Never repeat an expired deadline without another visit. Recency is local and is not uploaded.

All notifications use the existing serial `WorkoutAlerts` queue and `WorkoutNotificationBudget`. Reserve workout completion first, then one inactivity slot and challenge reminders. With 30 daily reminders plus inactivity, 32 interval alerts plus completion fit. Replace the stable inactivity request without first deleting it while rebuilding workout alerts, so interruption during a save does not lose the nudge. `-inactivity-reminder-fast` shortens the delay to 20 seconds only in DEBUG with `-ui-testing`; never pass it to a normal phone launch.

### Challenge activity reporting

See [backend/REPORTING.md](backend/REPORTING.md). **Share challenge activity** in Workout settings is optional and defaults off, including archives without the new `challengeReportingEnabled` field. After opt-in, new enrollments atomically enqueue a join in the history archive; newly earned configured badge days enqueue milestones alongside progress. Turning sharing off cancels sending immediately and durably clears unsent events while preserving records, progress, and badges. Enabling/re-enabling never backfills or resumes earlier enrollments. Only future joins get `reportsActivity = true`. Pending events in a pre-consent archive are not sent; enabling clears that old queue. The durable queue sends only after a successful save, accepts only a matching receipt, and persists acknowledgment. Foreground retries reuse the same payload; backgrounding cancels sending. UI tests always inject a fake sender. Preserve the outbox during ordinary history/progress edits; clear it only for the explicit consent transitions above. Never send tests to production.

`POST /v1/challenge-events` atomically inserts a dedup record and updates counters in separate protected event/metric tables. Milestones require a matching join/declared badge day. The writer has bounded write/check permissions with `ReturnValues = NONE`. Reports use an independent Scan-only aggregate role behind the existing owner JWT/group gate; no raw enrollment IDs are returned. Counts are client-reported enrollments, not unique people or verified exercise. Do not add name/email/device IDs or log event content. Workout settings discloses reporting; the challenge preview omits that paragraph at the user's request.

Reporting and step time deployed successfully to both production stacks on 2026-12-06. Verification: 67 core tests, 133 backend tests, three challenge simulator tests, runtime audit, and 26 live API/handler checks passed. Existing resource identities were preserved and synthetic data was removed. Safari UI/login remains manual; IAM-invoked checks are not browser authentication. The verification simulator is updated in UI-test mode (fake reporting), while no app-store release or Git merge has occurred.

Keep **all three** dashboard contexts (`dashboardTable`, `challengeTable`, `metricsTable`) on deployments after rollout, obtaining names from actual public stack outputs. Omitting a context disables/removes its feature. Events have no TTL because delayed retries must remain deduplicated. Only new app installations/updates can emit activity; deploying AWS alone does not update phones.

## Building and checking the app

### App Store preparation

See [release/README.md](release/README.md) for listing copy, privacy inventory, review notes, physical acceptance checks, and release validation. Candidate **CueFit 1.1 (4)** is free with no purchases or subscriptions. Personal distribution signing/App Store Connect/TestFlight/review remain separate from the existing organization-signed development install. Never infer the signing team from the certificate display-name suffix.

`release/app-information.json` is the canonical privacy/support content. `scripts/generate_app_information.py` generates `Tempo/Core/AppInformation.swift` and an optional static site. Native Settings has minimal copy with offline Privacy/Help screens and an explicit activity-sharing toggle. Keep **Help shape CueFit** first. Notification warnings appear only for actionable system settings (quiet delivery, disabled Sounds/Lock Screen, Scheduled Summary); Silent Mode and Focus cannot be read directly by the app.

Both targets bundle `PrivacyInfo.xcprivacy`. The app declares its own UserDefaults (`CA92.1`) and timer elapsed-time APIs (`35F9.1`); the widget declares no independent collection/access. Keep declarations aligned with source and the inventory in `release/PRIVACY.md`. Shared generator settings set the matching version/build and `ITSAppUsesNonExemptEncryption = NO` for the current system HTTPS/hash usage. `scripts/check_release.py --archive PATH` checks packaging but is not Apple validation.

Store screenshots use `-ui-testing -app-store-fixture` only in DEBUG, isolated storage, and fake network senders. Never pass those flags to a normal phone. `scripts/export_store_screenshots.py` exports the five named full-resolution captures and their hash/dimension manifest. Real support contact configuration and generated contact-bearing HTML stay under Git-ignored `release/private/` and `release/site/`; use reserved example addresses for shared visual previews and never put real addresses into logs or commits. Publishing the site and entering its HTTPS URLs in App Store Connect are explicit release steps.

### Local builds and tests

Use Xcode with a current iOS SDK and Swift 6 tooling for the package tests. The latest verified development build is **CueFit 1.1 (4)**, installed and launched on the physical iPhone over Wi-Fi. Change shared build settings in the generator so the app and extension stay consistent.

```sh
# Run from the repository root.
swift test --disable-swift-testing

# Regenerate after adding/removing Swift files or changing generated project settings.
python3 scripts/generate_project.py

xcrun simctl list devices available
xcodebuild -project Tempo.xcodeproj -scheme Tempo \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build

# Target the affected tests; choose an available simulator on this machine.
xcodebuild -project Tempo.xcodeproj -scheme Tempo \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO \
  -only-testing:TempoUITests/FeatureRequestUITests test
```

The generator uses only Python's standard library. Generated Xcode project files and resources are committed. Inspect the diff after generation; avoid unrelated resource changes.

UI tests use `-ui-testing`, isolated routine/history files, and a debug-only fake request sender. They must not upload requests to the live API. `-preserve-routines` preserves test routines/history and `-preserve-feature-request` preserves the test draft across relaunch. `-feature-request-fail-once` simulates an uncertain submission. Never pass test-reset flags when launching the user's normal phone installation.

For UI edits, inspect actual simulator screenshots, not just compilation results. Tests attach screenshots to the `.xcresult` bundle; export with `xcrun xcresulttool export attachments --path <result> --output-path <directory>`. Keep useful design captures under `design/`. The details input is a multiline `TextField`. Use accessibility identifiers and dismiss the keyboard between fields when UI-test taps would otherwise hit the keyboard.

Last verified app concurrency pass: **82 core tests**, also under Thread Sanitizer, and **23 unique iPhone UI scenarios** across the initial run and targeted fix reruns. **Nine UI scenarios** ran under Thread Sanitizer without reported races. Earlier baseline checks covered **75 core tests under Address Sanitizer**, **133 backend tests/synthesis**, and **11 representative iPad UI scenarios**; those broader checks were not repeated for the threading refactor. Positive and negative checks cover routines, timers, history, challenges, requests, validation, offline recovery, stop/rejoin, corrupt saves, consecutive workouts and orientation. See [TEST_REPORT.md](TEST_REPORT.md) for exact run accounting and simulator diagnostics. Physical notification audio, Focus and haptics remain manual checks.

### Regression tests and corrupt data

See [TEST_REPORT.md](TEST_REPORT.md) for the current broad regression pass and limitations. `RobustnessTests` covers extreme saved values, invalid catalog responses and deterministic timer action sequences; `RobustnessUITests` covers validation, discard, offline catalog recovery, stop/rejoin and unreadable history. The `-corrupt-history-fixture` flag is debug-only, requires `-ui-testing`, and writes only the isolated test archive. Never use it on the user's normal installation. Read challenge enrollment/error state in `ChallengeProgressView.body` outside `TimelineView` so observable changes update controls immediately; periodic calendar refresh alone is insufficient. An unreadable history must not display a zero-workout summary or an empty-history prompt. Duration display must clamp out-of-range floating-point values before conversion to `Int`. Preserve files rejected for invalid dates, preparation ranges or impossible saved deadlines.

Run simulator UI suites sequentially on this machine. Scroll routine cards completely above the fixed Create button before tapping; accessibility existence alone does not imply a visible target. If filtered SwiftPM discovery is terminated by signature validation, use the documented full-suite command; do not disable signing checks.

### Installing on a physical device

List devices and use the currently attached device ID rather than copying an old one:

```sh
xcrun devicectl list devices
security find-identity -v -p codesigning

# Set TEMPO_DEVICE_ID and TEMPO_TEAM_ID from the intended device and signing team.
xcodebuild -project Tempo.xcodeproj -scheme Tempo -configuration Debug \
  -destination "platform=iOS,id=$TEMPO_DEVICE_ID" \
  -derivedDataPath /tmp/tempo-device-build DEVELOPMENT_TEAM="$TEMPO_TEAM_ID" build

xcrun devicectl device install app --device "$TEMPO_DEVICE_ID" \
  /tmp/tempo-device-build/Build/Products/Debug-iphoneos/Tempo.app
xcrun devicectl device process launch --device "$TEMPO_DEVICE_ID" com.yograo.tempo
```

Bundle identifiers are `com.yograo.tempo` and `com.yograo.tempo.activity`. Configure the intended Apple team for both targets. The original machine had an organization development identity available; that is not evidence of a personal Tempo developer membership. Do not hardcode its signing identity or silently change teams for distribution/App Attest. Preserve the user's existing app data when updating.

Read the signing team from the certificate's organizational-unit (`OU`) field or a matching provisioning profile's `TeamIdentifier`. The parenthesized identifier in an `Apple Development` identity's display name can differ from its team ID; do not copy it into `DEVELOPMENT_TEAM`. Match the profile's developer certificate to an available signing identity and verify that the intended phone is provisioned. A paired iPhone can be installed over Wi-Fi; device discovery may initially report disconnected until a device-info call establishes the connection.

## Backend contract and security

The public submission route is `POST /v1/feature-requests`, using HTTPS and JSON. All five input fields are required:

| Field | Validation |
| --- | --- |
| `requestId` | UUID v4, normalized lowercase; one ID per submission |
| `title` | Trimmed, single line, 3–120 Unicode code points |
| `description` | Trimmed, 10–4,000 Unicode code points; permits line breaks and tabs |
| `appVersion` | Numeric version such as `1.1` or `1.1.2`, at most 32 characters |
| `email` | Common ASCII address, at most 254 characters; local part at most 64, domain labels at most 63; plus addressing allowed, only domain lowercased |

Swift validation counts `unicodeScalars`, corresponding to the server's `Array.from(text).length`; Swift grapheme count is different. The body limit is 24 KiB. Reject unknown fields, malformed JSON/Unicode, unsupported encodings, and invalid emails. Add `createdAt` and `status: "new"` on the server, not from client input. Older stored records can lack email; current submissions cannot.

A new submission or duplicate retry returns only `202 {"requestId":"...","status":"received"}`. Never return an old request or email to a caller. See [backend/README.md](backend/README.md) for error statuses.

- The API currently has **no user authentication**: API Gateway authorization is `NONE`. Email is not an authenticated identity. The endpoint cannot prove that a caller is Tempo.
- Feature requests have no public reads, edits, or deletes. Owner review uses AWS IAM or the authenticated owner dashboard. Authorized account administrators and deployment identities may also have access; this is not cryptographic isolation from AWS administrators.
- The Lambda's data permission is `dynamodb:PutItem` on its own table, with `dynamodb:ReturnValues = NONE`. This also restricts old values from conditional failures. Preserve both that IAM condition and the handler's conditional `attribute_not_exists` write. `PutItem` alone is not an immutability guarantee if the handler were compromised.
- Do not log request content, email, client headers, IPs, or SDK exceptions. Application write failures use a static marker. API access logs are disabled; Lambda logs expire after 30 days.
- DynamoDB encryption, point-in-time recovery, retention on stack deletion, and deletion protection are enabled. Preserve user data. Do not remove a retained table merely to unblock deployment; inspect its provenance and contents first and resolve any real-data deletion with the owner.
- The API's global throttle is approximately 1 request/second with burst 5. Table maximum read/write request units are 25 each; Lambda has 128 MiB and a five-second timeout. These are not a hard spending cap or comprehensive abuse prevention.
- The iOS client uses an ephemeral session, has no embedded AWS credentials/shared API key, and refuses redirects. Keep request contents out of networking logs and caches.

### Owner dashboard

See [backend/DASHBOARD.md](backend/DASHBOARD.md) for setup and operation. The new `TempoFeatureRequests-STAGE-Dashboard` stack is enabled only with `-c dashboardTable=EXISTING_TABLE_NAME`; select this stack explicitly when deploying it. It imports the table by name and must never replace the production submission stack/table. The dashboard first deployed in Ohio on 2026-11-26 and was updated with challenge management on 2026-12-06 at https://yvofsdc4wb.execute-api.us-east-2.amazonaws.com/. The reviewed Cognito policy is applied (default version v5). The owner account is confirmed and enabled, and its `TempoOwners` membership was verified. The first login was denied because the group was empty; membership is now assigned, and the owner must sign in again to obtain a token with that group. Successful dashboard access after this change remains to be confirmed. Live anonymous/invalid-token checks passed, and IAM-invoked deployed-handler tests passed for group rejection, listing, status updates and stale edits; the temporary sample row was removed.

The website is served by a separate Lambda/HTTP API. Its role has no data access. Cognito uses a closed username pool, required authenticator TOTP MFA, authorization-code PKCE, and administrator-only recovery. Only access tokens with exact `TempoOwners` membership may invoke admin storage; API Gateway verifies JWT issuer/client/expiry and the `openid` scope. Owner accounts must be created deliberately with invitations suppressed; do not send emails or retrieve owner credentials. The owner enrolls MFA manually.

Admin permissions are only `Scan`/`UpdateItem` on the existing table. Reads are bounded to 50 rows/1 MiB per page; the client filters/sorts/counts loaded rows and explicitly marks partial results. Scan pagination is not a point-in-time snapshot. Status changes allow `new`, `planned`, `in_progress`, `implemented`, `declined`, compare the current revision atomically (missing revision = 0), and update only status/revision/updatedAt. A `409` requires refresh. Preserve submitted text/email and support older records without email. There is no dashboard delete route or automatic email sending.

Access tokens and request data stay in browser memory; only the one-time PKCE transaction is placed in session storage. Tokens expire after ten minutes. Offline JWT validation means revocation, sign-out or group changes can take up to that expiry to remove API access. The site uses no-store responses, strict CSP, text-only rendering of customer content, no third-party scripts and no payload/access logging. Never screenshot real requests. `npm run preview:dashboard` serves synthetic data only on `127.0.0.1:4173`; the deployed config always disables preview mode.

The generated deployment policy adds Cognito creation gated by the Tempo tag and management of tagged pools in the assigned account/region. Updating the boundary is an owner action, not an agent credential escalation. Use a freshly named generated policy file, and verify the saved default policy version. Do not re-bootstrap for this update.

### Discussed but not implemented

Apple App Attest, per-install quotas, iOS user login, verified email ownership, and automatic email replies are not implemented. The optional owner web dashboard is implemented separately; verify its deployment state before claiming it is live. Do not report them as existing protections. App Attest requires client and server verification work, a deliberate Apple signing-team choice, and physical-device testing. TestFlight/App Store attestation uses production even when development used the sandbox. Merely adding an entitlement does not protect this API.

## Building and checking the backend

Node.js **24** is required. Use the pinned lockfile and the public npm registry configured in `backend/.npmrc`.

```sh
cd backend
npm ci
npm run check
npm audit --omit=dev
```

`check` compiles TypeScript, bundles Lambda, runs tests, and synthesizes CDK. The latest verified baseline is **138 tests**. Tests cover validation, required email, conditional writes, challenge publishing/reporting, cold-start loading of the bundle, artwork routes, and infrastructure permissions.

The bundler is `esbuild-wasm`: native esbuild was killed on the original machine. Lambda is a bundled CommonJS artifact with its own `dist/lambda/package.json`; retain the cold-start test. CDK has a documented build-only `minimatch` advisory, absent from the Lambda bundle. Do not blindly run `npm audit fix --force`: the suggested downgrade previously broke CDK. Respect any configured dependency release-age delay rather than overriding it. npm may also warn about the pinned Smithy version’s custom-logger redaction bug; this backend has no custom AWS SDK logger. Reassess dependency upgrades separately and do not introduce request logging.

## AWS operations

The deployed environment uses the local CLI profile **`tempo`** and **`us-east-2` (Ohio)**. The original account uses AWS's new project-based experience, which assigns a region and manages organization policies. Deploying in `us-west-2` was denied by an SCP. Check **AWS Settings → Projects → project → Overview → Additional Info → Region** before changing regions. Enabling advanced features is not needed for the existing backend; it is irreversible and removes project spend limits.

| Resource | Identifier |
| --- | --- |
| API stack | `TempoFeatureRequests-prod` |
| Dedicated bootstrap stack | `TempoCDKToolkit` |
| Bootstrap qualifier | `tempofb` |
| Managed deployment/boundary policy | `TempoFeedbackDeploymentBoundary` |
| Bootstrap version parameter | `/cdk-bootstrap/tempofb/version` |
| Public submission URL | `https://b9rd3v0sc5.execute-api.us-east-2.amazonaws.com/v1/feature-requests` |
| Public challenge catalog | `https://b9rd3v0sc5.execute-api.us-east-2.amazonaws.com/v1/challenges` |

The URL is public, not a secret. Verify it against stack outputs before changing clients. `FeatureRequestClient.endpoint` contains the app's URL. Physical table/role names are generated; obtain them from CloudFormation rather than inventing names or relying on an old failed deployment.

```sh
export AWS_PROFILE=tempo
export AWS_REGION=us-east-2
export AWS_EC2_METADATA_DISABLED=true
aws sts get-caller-identity
aws cloudformation describe-stacks --stack-name TempoFeatureRequests-prod \
  --query 'Stacks[0].Outputs' --output json
```

Do not print AWS credential files or paste access keys into chat. Account IDs can be derived from STS; do not embed them in generic configuration. Output files, generated access policies, `cdk.out`, `dist`, and environment files are git-ignored.

### Existing deployment updates

The dedicated bootstrap is already deployed. Do not bootstrap the default `CDKToolkit` as part of ordinary updates.

```sh
# From backend/, with the AWS environment above.
npm run build
npm run cdk -- diff -c stage=prod --method=template
npm run cdk -- deploy -c stage=prod --outputs-file cdk-outputs.prod.json
```

Review resource replacements and IAM changes before applying a deployment. A request-schema change should normally update Lambda code, not replace the requests table. `stage` defaults to `dev`; specify `-c stage=prod` for the existing production API. Merging or pushing does not auto-deploy.

`npm run cdk` includes the custom toolkit name. Some CLI versions warn that `diff` ignores that option; the stack synthesizer's `tempofb` qualifier still selects the correct asset/role names. Do not switch qualifiers in response to that warning.

### Bootstrap and permission troubleshooting

For a new account or a deliberate permission update, follow [backend/README.md](backend/README.md). `npm run prepare-access -- ACCOUNT_ID REGION` only creates local `cdk.out/deployment-policy.json` and `cdk.out/tempo-bootstrap.json`.

The owner creates/updates the managed policy in IAM and attaches it to the deployer. It is also the permissions boundary on every bootstrap role and the app runtime role, and the execution policy for CloudFormation. The deployer cannot change the boundary policy itself. Do not try to elevate the agent's credentials when access is denied.

Use the generated custom bootstrap template, qualifier `tempofb`, policy `TempoFeedbackDeploymentBoundary`, and `--bootstrap-kms-key-id AWS_MANAGED_KEY` as documented. The custom template uses a private S3-managed-encryption artifact bucket and avoids CDK's default administrator execution policy. Most permissions are resource-scoped; API Gateway management covers the chosen region because AWS assigns API IDs.

Two real deployment issues to remember:

1. Editing an IAM policy must update its **default version** and all regional resource references. An editor previously showed stale `us-west-2` JSON. Verify the policy version and contents through AWS rather than assuming a save changed them; use a newly named generated file if necessary.
2. Tagged HTTP API stage creation required **`apigateway:TagResource` on `/apis/*/stages`**, in addition to API Gateway HTTP-method permissions. The generator includes this after an observed `CreateStage` denial. Do not remove it just because a generic action reference lists tagging under `PATCH`.

If creation rolls back, inspect stack events and retained resources before retrying. A `ROLLBACK_COMPLETE` stack may need removal, and its retained DynamoDB table may still exist. The original empty table from a failed attempt was verified empty and removed; it is not the current live table. Never confuse that cleanup with permission to delete production requests.

### Live verification and owner review

```sh
# This creates one labeled synthetic request; it is not a read-only health check.
npm run smoke -- 'https://b9rd3v0sc5.execute-api.us-east-2.amazonaws.com/v1/feature-requests'
```

The smoke test verifies submission, immutable retries, required-email validation, and blocked public reads. Use the printed UUID to fetch only that test item through the owner's AWS identity and confirm the original title/email. Do not scan real user content unnecessarily. Clean up only identified synthetic test records when appropriate; do not delete user requests or tables as test cleanup. Existing labeled smoke-test records may remain for owner inspection.

The owner reads requests in **AWS Console → DynamoDB (Ohio) → Tables → output table name → Explore table items**. The `email` field supports manual replies. IAM read access is separate from the public API; no app user receives it.

The error alarm currently has no notification subscription. Configure budgets/notifications when requested and verify their actual state; do not claim that a hard cost cap, automatic alert email, or background monitoring is active merely because an alarm resource exists.

## Git and review workflow

Keep changes reviewable, preserve user work, and update docs with behavior changes. Run appropriate checks once; repeat them for changes, failures, or unresolved concerns rather than as a ritual. Use reserved test email domains such as `example.com` or `.test`. Some workstation Git privacy hooks treat uppercase or malformed synthetic domains differently; use documented allowed test values rather than disabling checks or committing real contact details.

For stacked PRs, merge the parent first and retarget the child to `main` before merging it. Preserve commit ancestry when a child depends on its parent's branch. Check the actual PR state and head SHA before merging, and honor repository checks/reviews. Once merged, fast-forward the main checkout and verify the combined code. Prior feature work is recorded in PRs #1 (workout features), #2 (backend), and #3 (request form); their old branches are not the source of truth for future work.

## Public site and release preparation (2026-12-17)

Candidate **1.1 (3)** includes minimal Settings, offline privacy/support, notification-readiness warnings and explicit default-off challenge sharing. Consent applies only to future joins; opt-out cancels sending and durably clears the queue while preserving progress. The user confirmed the updated development app opens normally; private before/after checks verified data preservation. Personal distribution membership is still pending. See `release/README.md` and `release/VALIDATION.md`.

Public app information is at https://yvofsdc4wb.execute-api.us-east-2.amazonaws.com/tempo/index.html; `/tempo` redirects there. The owner dashboard remains at `/`. `backend/PUBLIC_SITE.md` describes the website Lambda, binary assets, bounded MP4 range requests and NoEcho contact parameter. Preserve all three live table contexts. A public App Store URL is configurable but empty until a real listing exists. Never commit/print the private support contact. Backend builds require Python 3.9+ and bundle `release/web/`, shared information text and reviewed iPhone screenshots. The website generator does not modify native source; the project generator refreshes native information separately. CSS/preview script/video use content-hash URL versions.

Validation: 102 core tests in Debug and Release, 35 distinct iPhone UI scenarios across the full run and corrected reruns, seven selected iPad scenarios, and one additional synthetic preview-recording scenario. Ten App Store screenshots were exported and inspected. The final unsigned archive passes local packaging checks; these are not App Store validation. The backend now passes 146 tests/synthesis; the public site deployment preserves existing data/auth resource identities. See the release validation document for exact evidence and browser/physical-device limits.


## CueFit rename (2026-12-17)

Candidate **CueFit 1.1 (4)** updates visible app/extension text, notifications, website/dashboard, metadata, screenshots and the real-app preview. Preserve all legacy internal identities listed at the top of this guide. PNG website references now use content-hash query versions as well. Validation: 102 core tests, four distinct iPhone scenarios, two iPad scenarios, 146 backend tests/synthesis, and an unsigned Release archive with display-name/stable-bundle-ID checks. See `release/VALIDATION.md` for details. The subsequent user-requested installation updated the phone to CueFit 1.1 (4) over Wi-Fi. Both signatures, the existing signing identity and device provisioning were verified. Routines and the complete history/challenge archive were byte-for-byte unchanged immediately after installation. Normal launch succeeded without test flags, and the app appeared in the running process list.

The CueFit website and owner shell are deployed at the existing URLs. The reviewed update changes only website Lambda code; both production stacks are UPDATE_COMPLETE and all 101 existing physical resource identities are preserved. 57 read-only live checks passed. Public homepage and owner sign-in desktop captures were inspected. See release validation for the static-browser verification limits.
