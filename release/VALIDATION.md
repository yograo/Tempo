# Release preparation validation — 2026-12-17

## CueFit rename — 1.1 (4), 2026-12-17

The chosen public name is **CueFit**, with listing **CueFit: Workout Timer**. Display names, library/workout wordmarks, Live Activity, notifications, settings, errors, shared privacy/support text, public website and owner dashboard use the new name. App and extension bundle IDs, local storage paths, preferences, notification identifiers, URL scheme, AWS resources and existing website URLs remain unchanged. No data migration is needed.

- **102 core tests passed** (`/tmp/cuefit-core.log`).
- **Four distinct iPhone UI scenarios and two iPad scenarios passed.** These cover store captures, Settings/privacy/support, iPhone accessibility text and the website recording. The screenshot scenario was repeated after the final workout wordmark edit. Results: `/tmp/cuefit-iphone.xcresult`, `/tmp/cuefit-iphone-final.xcresult`, `/tmp/cuefit-ipad-final.xcresult`, `/tmp/cuefit-web-preview-ui.xcresult`.
- All ten store captures were re-exported and inspected, along with [Settings](../design/cuefit-release-settings.png) and [large-text support](../design/cuefit-release-support-large-text.png). The real app recording was refreshed: 30.375 seconds, H.264, 660 × 1434, 24 fps, 567,813 bytes. Representative frames show navigation, preparation, countdown, pause/resume and challenge progress with CueFit branding.
- **146 backend tests and synthesis passed** with the final media (`/tmp/cuefit-backend-final.log`). PNG references now have content hashes, alongside the existing stylesheet/script/video versions, to refresh cached branding.
- The unsigned Release archive `/tmp/CueFit-final-1.1-4.xcarchive` passes `scripts/check_release.py`, including the new display-name and stable-bundle-ID checks. This is local packaging validation, not distribution signing or Apple's upload validation.

The first iPhone run passed all assertions but stalled collecting verbose simulator diagnostics. Only that post-test diagnostic process was stopped; Xcode then finalized a successful result bundle. Final screenshot and iPad runs completed normally. The video run disabled verbose diagnostics. Existing XCTest/SDK warnings remain a simulator limitation.

The user subsequently requested installation. **CueFit 1.1 (4) installed over Wi-Fi**, using the same development signing identity as build 3 and the unchanged app/extension bundle IDs. Both signatures and provisioning coverage were verified. Private before/after copies showed routines and the full history/challenge archive byte-for-byte unchanged immediately after installation. Normal launch succeeded without test flags, and the running process check passed. Evidence is kept privately at `/tmp/cuefit-install-private/checks.json`; the signed app is in `/tmp/cuefit-device-build`. This confirms installation and startup, not a repeat of the physical audio/Focus test matrix. Personal developer enrollment, name reservation in App Store Connect, distribution signing, TestFlight, and App Review remain pending. A quick US App Store search found no obvious matching CueFit name; it does not reserve the name or establish trademark clearance.

The CueFit website and owner shell are deployed at the existing URLs. The reviewed CloudFormation diff changed only the website Lambda code. Both stacks are `UPDATE_COMPLETE`; all 101 pre-existing physical resource IDs match. **57 read-only live checks passed**, including branding, exact image/video bytes, Safari media ranges, private contact configuration, admin authorization and the unchanged two-plan catalog. Logs: `/tmp/cuefit-public-site-diff.log`, `/tmp/cuefit-public-site-deploy.log`, `/tmp/cuefit-live-checks.json`, `/tmp/cuefit-resource-verification.json`.

Visually inspected the deployed [public homepage](../design/cuefit-public-site.png) and [owner sign-in shell](../design/cuefit-owner-sign-in.png). Static desktop browser captures show the renamed wordmarks and poster. They do not establish autoplay or mobile browser interaction; preview behavior is unchanged and the new recording's frames and deployed bytes were checked. No real owner records were opened. Artifact receipts remain in ignored `release/private/cuefit-browser-evidence.md`.

## Previous Tempo 1.1 (3) preparation

Candidate: **Tempo 1.1 (3)**, free with no purchases or subscriptions. Prepared on `release/app-store-preparation`. Git integration is separate from the completed AWS deployment and development installation. App Store upload and distribution signing have not occurred.

## App checks

- **102 core tests passed in Debug and optimized Release**. Coverage includes consent defaults/legacy archives, opt-out/re-enable, persistence/cancellation, notification readiness and rest-start next-exercise cues. Logs: `/tmp/tempo-release-core-final.log`, `/tmp/tempo-release-core-optimized.log`.
- **35 distinct iPhone regression/release UI scenarios passed across the full run and corrected reruns.** The initial full run passed 33/35. One test needed to scroll Stop Challenge fully above the fixed Start button; another still expected a removed Settings status label. The final six selected scenarios all passed, including those two and all four release-preparation scenarios. Results: `/tmp/tempo-release-iphone-full.xcresult`, `/tmp/tempo-release-iphone-final.xcresult`.
- **Seven selected iPad scenarios passed**: four release-preparation scenarios, challenge join/completion/offline recovery, largest-text navigation/actions and workout rotation. Result: `/tmp/tempo-release-ipad-final.xcresult`.
- A separate **iPhone preview-recording scenario passed**, exercising routine navigation, timer progression, pause/resume and challenge progress. Result: `/tmp/tempo-web-preview-ui.xcresult`. This adds one capture scenario; it is not a repeated full suite.
- Five full-resolution screenshots per device family were exported and visually inspected: iPhone 1320 × 2868 and iPad 2064 × 2752. The original iPhone capture with a system setup banner was excluded. All screenshots/recordings use synthetic local fixtures and fake senders. Settings and support/privacy captures are retained under `design/release-*`.
- The final unsigned iOS archive built at `/tmp/Tempo-release-ready-1.1-3.xcarchive`. `scripts/check_release.py` verifies version consistency, privacy-manifest bundling, export declarations, opaque 1024-pixel icon, fixture exclusion and screenshot dimensions. Build log: `/tmp/tempo-release-ready-archive.log`. This is not Apple's upload validation.

## Physical iPhone

Development build **1.1 (3)** installed over Wi-Fi without deleting the existing app or using test flags. On-device metadata confirmed version/build. Private before/after comparisons verified routines, workout records, challenge snapshots/progress, reminders and the outbox were preserved; challenge sharing defaults off. Remote launch timed out, but the user subsequently opened the updated app and confirmed normal launch. Evidence: `/tmp/tempo-release-device-checks.json`.

The user previously confirmed locked-phone speech on build 1.1 (2), and confirmed the daily reminder after switching from Scheduled Summary to Immediate Delivery. These are user-reported physical results. The broader audio/Focus/routing matrix and distribution checks remain in [DEVICE_CHECKS.md](DEVICE_CHECKS.md).

## Website and AWS

The [public website](https://yvofsdc4wb.execute-api.us-east-2.amazonaws.com/tempo/index.html), support and privacy pages are live. `/tempo` redirects to the homepage. The owner dashboard remains at `/`, and admin JWT/group protection is unchanged. The real App Store download URL is still absent, so availability correctly says **Coming to the App Store**. Public support contact is set via a NoEcho parameter, kept out of source and logs.

**146 backend tests and synthesis passed** after adding the video preview, including binary packaging, media byte ranges, public configuration validation, preview pause/resume and reduced-motion/data-saving behavior. The runtime dependency audit reported zero vulnerabilities. Evidence: `/tmp/tempo-release-backend-motion.log`, `/tmp/tempo-release-audit.log`.

The initial deployment added six website routes and their invoke permissions, contact/download parameters and a public-site output. It changed only the website Lambda; existing data resources, Cognito identities and admin IAM policies were preserved. Both stacks reached `UPDATE_COMPLETE`, and all pre-existing physical resource IDs matched before/after. **44 read-only live checks passed** for the initial pages, assets, contact, security headers, protected admin routes and unchanged two-plan catalog. No production challenge definitions or customer records were changed. Evidence: `/tmp/tempo-public-site-initial-diff.log`, `/tmp/tempo-public-site-initial-deploy.log`, `/tmp/tempo-public-site-initial-live-checks.json`, `/tmp/tempo-public-site-resources-verified.json`.

The follow-up replaces the hero image with an actual 30.625-second, silent, looping app recording (660 × 1434, H.264, 730,960 bytes). It includes Play/Pause, still-poster behavior for reduced motion/data-saving, and Safari-compatible bounded byte ranges. CSS/JavaScript/video URLs use content hashes to avoid stale browser caches. The reviewed follow-up diff changes only website code. **54 read-only live checks passed** after the update, including exact MP4/JavaScript/CSS/image bytes and the Safari two-byte media probe. The user refreshed the production website and confirmed that the preview animates through the app screens. Evidence: `/tmp/tempo-public-site-deploy.log`, `/tmp/tempo-public-site-live-checks.json`.

## Browser evidence

The [initial production desktop homepage](../design/public-site-desktop.png) was visually inspected through a remote screenshot browser after local browser interaction failed. The [updated capture](../design/public-site-preview.png) rendered the still fallback, so it does **not** establish animated browser playback. The user separately confirmed that the production preview animates through the app screens. Interactive browser control testing and mobile browser layout remain manual; controller behavior is unit-tested. No policy restriction was bypassed. Tool-specific delivery receipts are retained in private local verification notes.

## Remaining account and launch steps

Personal Apple Developer enrollment and bundle-ID ownership, App Store Connect registration/name availability, seller/copyright/territory details, distribution signing, upload validation, TestFlight checks, App Review and publication remain future actions. The organization development identity is not evidence of a personal distribution membership. Replace the temporary support contact near launch and set the real App Store URL when the listing exists.

Sanitizer suites were not repeated for this preparation; earlier results remain in [TEST_REPORT.md](../TEST_REPORT.md). Simulator delivery does not establish physical-device sound, Focus or haptics, and a development installation does not establish distribution behavior.
