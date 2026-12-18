# Release preparation validation — 2026-12-17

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
