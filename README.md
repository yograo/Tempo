# CueFit

CueFit was previously called Tempo. The Xcode project, bundle identifiers, local storage paths, AWS resources and published URLs retain their existing names so updates preserve saved data and links.

AI contributors: read [AGENTS.md](AGENTS.md) for architecture, verification, deployment, and operational context.

A native SwiftUI exercise timer for iPhone and iPad, supporting iOS 17 and later. Workouts require no account or network connection. The feature-request form and challenge catalog use an internet connection; joined challenges work offline. The app has no third-party dependencies.

## Run

1. Open `Tempo.xcodeproj` in Xcode.
2. Select the **Tempo** scheme and an iPhone simulator, then press **Run**.
3. To run on your iPhone, select your device and choose your Apple development team under **Signing & Capabilities** for both the **Tempo** and **TempoActivity** targets.

The included **Everyday energy** routine is ready to try. Tap **Create routine** to build your own.

Simulator previews: [library](design/library.png), [routine](design/routine.png), [preparation](design/preparation.png), [landscape countdown](design/countdown.png), [rest](design/rest.png), [completion](design/complete.png), [editor](design/editor.png), and [icon picker](design/icon-picker.png).

Feature requests: [form](design/feature-request-form.png), [confirmation](design/feature-request-success.png), and [saved retry](design/feature-request-retry.png).

Workout layouts: [portrait](design/workout-portrait.png) and [landscape](design/workout-landscape.png).

New screens: [workout history](design/workout-history.png), [workout settings](design/workout-settings.png), and [Lock Screen countdown and alert](design/lock-screen.png).

## Features

The app uses compact headings, cards, forms and challenge calendars so more content fits on screen. Wider screens show cards in multiple columns; accessibility text sizes expand and reflow. The main workout countdown and Pause/Resume controls stay prominent. Previews: [three routines on one screen](design/compact-library-multiple.png), [challenge catalog](design/compact-catalog.png), [30-day preview](design/compact-challenge-preview.png), and [request form](design/compact-feature-form.png).

- Explore backend-managed daily challenges and add a wall-sit or plank plan to your routines. The initial 30-day plans grow from 10 seconds to one minute, with the last 10 days at one minute.
- Follow a fixed calendar: completed and missed days stay visible, and missing a day never resets progress. Earn independent badges for completing days 1, 10, 20, and 30.
- Choose an optional daily challenge reminder. Joined plans, progress, and badges remain available offline.
- Enable **Workout settings → Inactivity reminder → After 3 days away** for one reminder after 72 hours without opening CueFit. Returning resets it; turning it off cancels it. The notification is scheduled on the device and can arrive while the app is closed.
- Save any number of routines locally; no app-imposed routine limit.
- Add named exercises and rest intervals, each lasting 1 second to 59 minutes, 59 seconds.
- Choose from 60 icons: 48 original exercise illustrations and 12 activity symbols. Browse Core, Legs, Upper body, Cardio & full body, Mobility & yoga, or Activities; search exercise names and common terms such as “abs,” “dumbbell,” or “pull-up.” Solid silhouettes and rounded limbs match the activity icons. App, workout, history and Live Activity artwork works offline. [View the complete library](EXERCISE_ICONS.md) or [preview all 48 exercise icons](design/exercise-icons.png).
- New exercises automatically choose an icon from a recognized name, including common plurals and aliases such as “Push-ups,” “Wall seating,” and “Rower.” You can choose another icon at any time; a manual choice stays selected as you rename the exercise. Unrecognized names use the default Strength icon. Renaming a saved step keeps its existing icon.
- Edit durations with minute/second wheels or quick presets.
- New exercises and rests reuse the last saved duration of the same type within the routine. Reopening a routine uses its last exercise and rest durations as defaults; canceling a step leaves defaults unchanged.
- Edit, duplicate, and delete routines; edit, reorder, and delete their steps.
- See each routine’s total time, exercise count, rest time, and ordered lineup.
- Run a large countdown with progress, next-step preview, pause/resume, skip, and restart.
- Get six seconds to prepare before the first exercise, with a beep each second. Restarting also includes preparation; the first exercise keeps its full duration.
- Workouts support portrait and both landscape orientations. Portrait stacks a large timer above the controls; landscape places them side by side. Rotate at any point without resetting or pausing the timer. Exiting returns to portrait.
- Hear spoken exercise names and durations, countdowns, and completion. When rest starts, the cue also announces the next exercise so you can prepare; this applies to foreground speech and spoken Lock Screen alerts. Turn spoken cues off in **Workout settings** for the original tones, or toggle voice during a workout.
- See workout history with date, actual workout time, skipped intervals, and finished/ended-early status. The weekly summary includes rest time and excludes preparation, pauses, and skipped time.
- Keep the workout running when you lock the screen or switch apps. A Live Activity shows the overall time left on the Lock Screen and Dynamic Island; tap it to return to CueFit.
- Restore an unfinished workout after relaunch. If it finished while CueFit was suspended, its history entry is saved once when you reopen the app.
- Mute sounds during a workout. Step changes and completion also provide haptics on supported hardware.
- Keep the screen awake while the timer runs.
- Send an idea from **Workout settings → Request a feature**, with a required reply email. Requests are private to the developer; email is used only to respond about the request.

**Feature requests:** The form accepts a 3–120-character title and 10–4,000-character description, counted as Unicode code points to match the API. A reply email is required, supports common ASCII addresses and plus addressing, and is limited to 254 characters. The form explains what is sent before submission. Email ownership is not verified, and collecting an address does not subscribe the user or send an automatic email.

Drafts are stored in the app's private Application Support folder, excluded from backup, and protected on iOS. Before sending, CueFit saves an immutable payload and a random request ID. A failed or uncertain request can be retried with that same ID, including after relaunch; fields stay locked until receipt is confirmed or the user explicitly discards the saved copy. Discarding a local copy does not retract an already received request. A confirmed receipt clears the saved draft. Networking uses an ephemeral session and does not follow redirects or log request contents. The endpoint is public and has no client secret.

**Lock Screen alerts:** Open **Workout settings → Enable interval alerts** before starting a workout. CueFit prepares short speech sound files, then asks iOS to deliver interval and completion notifications even while the app is suspended. With spoken cues off (or if a speech file cannot be generated), notifications use tones. Foreground countdowns use the device’s media volume; locked-screen notifications follow silent mode, Focus, and notification sound settings. Muting a workout also silences its scheduled alerts.

The Live Activity displays the **overall workout countdown**, including preparation, rather than a potentially stale current interval. Pause and skip controls are in the app. At zero, reopen CueFit to finalize the completion display and save history. Live Activities require permission in iOS Settings and can stay active for up to eight hours. Workouts still keep time when Live Activities or notifications are disabled.

For long routines, the system notification limit means CueFit schedules up to 63 interval alerts plus completion. Daily challenge reminders share that limit; up to 30 reminders leave 33 interval alerts plus completion. An enabled inactivity reminder uses one additional slot. Reopening CueFit refreshes the schedule. Notifications may be delayed or suppressed by iOS settings; they are not precision alarms. No silent background audio, server, or background execution entitlement is used to keep the app awake. The timer reconciles continuous-clock deadlines when execution resumes; a saved checkpoint allows recovery after process termination. Foreground audio interruptions pause the workout when delivered to the active app.

Routines are saved atomically in the app’s Application Support directory. Deleting all routines leaves an empty library; the starter routine is added only on first launch. If an existing save cannot be read, the app preserves it and reports the problem instead of replacing it.

## Responsiveness and storage

CueFit loads and saves routines, workout history, request drafts and the challenge cache off the UI thread. Saves stay ordered, and editors wait for successful storage before closing. The app waits for local data to load at startup and drains pending writes when it moves into the background. UI updates and timer controls stay on the main actor; audio-file work runs separately. Network requests use asynchronous URLSession APIs, with reporting and feature requests saved locally before sending.

## Verification

Core tests cover preparation, deadline accuracy, countdown cue timing, pause/resume, skipping, background/relaunch reconciliation, notification schedules and limits, actual workout time, history deduplication and persistence, corrupt-file preservation, weekly totals, persistence of 150 routines, and compatibility with routines saved before icons were added:

```sh
swift test --disable-swift-testing
```

UI tests exercise creation, persistence across relaunch, editing/deletion, natural completion, pause/resume, skipping, muting, restart, background continuation, history recovery/deletion, spoken-cue preferences, notification permission, and the Live Activity. They use separate routine and history files.

```sh
xcodebuild -project Tempo.xcodeproj -scheme Tempo \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO test
```

`testVisualTour` saves screenshots of the main screens as Xcode test attachments.

Feature-request tests cover required email, validation, payload encoding, receipt matching, duplicate prevention, persistence across relaunch, and storage failures. `FeatureRequestUITests` exercises the form and captures empty, filled, retry, and success screens. UI tests use an isolated draft file and a debug-only fake sender, so automated UI checks do not upload requests. The API is tested separately against its live endpoint.

The expanded icon library passed 84 core tests, 138 backend tests/synthesis, three targeted iPhone scenarios, two iPad scenarios and synthetic Safari search/save/publish checks. The concurrency pass verified 82 core tests (also under Thread Sanitizer) and 23 unique iPhone UI scenarios across the initial run and targeted reruns; nine UI scenarios ran under Thread Sanitizer. Earlier checks covered 75 core tests under Address Sanitizer, 133 backend tests and 11 representative iPad scenarios. The compact-layout follow-up passed eight targeted iPhone UI scenarios and five iPad scenarios, including large text and rotation. The [regression report](TEST_REPORT.md) covers positive/negative cases, fixes, screenshots, and diagnostic limitations.

Physical-device notification audio, Focus behavior, and haptics require device verification; simulator checks cannot establish their behavior on a locked physical iPhone.

## Project layout

- `Tempo/Core`: models, JSON persistence, and a deterministic timer state machine.
- `Tempo/UI`: SwiftUI library, editor, routine detail, and workout screens.
- `Tempo/Timer`: main-thread workout orchestration and interruption handling.
- `Tempo/Audio`: bundled PCM playback, foreground speech, and generated notification speech sounds.
- `TempoActivity` and `Shared`: Lock Screen / Dynamic Island Live Activity extension and shared attributes.
- `Tests/TempoCoreTests`: portable core tests.
- `TempoUITests`: simulator interaction tests.

`python3 scripts/generate_project.py` regenerates the Xcode project, app icon, WAV cues and exercise artwork using only Python’s standard library. `scripts/generate_exercise_icons.py` and `scripts/exercise_icon_library.py` are the artwork/catalog sources; they produce the shared app/widget asset catalog, dashboard SVGs and shared sprite, the Swift icon model, backend metadata, library guide and design preview sheets. Run the project generator after adding new Swift source files. The generated project and resources are already included.

## Challenge catalog

Simulator previews: [challenge section](design/challenge-library.png), [catalog](design/challenge-catalog.png), [milestones](design/challenge-milestones.png), [completed/missed days](design/challenge-missed-days.png), and [daily reminder](design/challenge-reminder.png).

The catalog and owner Challenges section are deployed in Ohio (2026-12-06). The [challenge guide](backend/CHALLENGES.md) describes the public catalog, creating and publishing challenges from the owner dashboard without further deployments or app updates, daily progression, calendar rules, badges, reminders, and release verification. Joined challenges are dedicated routines in the library’s **Daily challenges** section.

## Feature-request backend

The [backend](backend/README.md) implements a public `POST /v1/feature-requests` API on AWS. App users submit requests with a reply email; reviewing stored requests requires your AWS identity or an authorized owner login in the optional [web dashboard](backend/DASHBOARD.md). It includes AWS CDK infrastructure, validation and permission tests, deployment instructions, and a live smoke test. The iOS submission form is available under Workout settings → Help shape CueFit → Request a feature.

Optional **Share challenge activity** in Workout settings defaults off. When enabled, new enrollments and earned milestone days are reported using a random ID per enrollment, without names or email addresses. Offline events retry durably without duplicate counts. Turning sharing off clears unsent events and preserves progress; enabling or re-enabling never backfills existing enrollments. The owner dashboard shows aggregate counts, not unique people or verified exercise. See [reporting architecture and deployment](backend/REPORTING.md).

## App Store preparation

The [release handoff](release/README.md) contains the proposed free-app listing, privacy inventory, review notes, screenshot exports, and device checks. Settings keeps explanations brief and provides offline **Privacy policy** and **Help and support** screens. The shared content also generates a static support/privacy website, with a private configurable contact address. The [public website](https://yvofsdc4wb.execute-api.us-east-2.amazonaws.com/tempo/index.html), support and privacy pages are deployed. Personal developer enrollment, distribution signing, TestFlight, and App Review remain separate future steps; the site shows Coming to the App Store until a listing exists.
