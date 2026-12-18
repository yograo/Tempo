# Physical-device acceptance

## Observed so far

- 2026-12-17: development build 1.1 (2), including the rest-start “Up next” cue, installed over Wi-Fi and launched normally on the existing iPhone. Saved routines, history, challenge enrollments, and challenge progress were present after installation.
- During this preparation, the user confirmed: **locked-phone exercise/rest speech works** with the latest installed build, Silent Mode off, and Tempo notification Sounds on. This is a user-reported physical-device pass, not an automated audio measurement.
- The earlier challenge-reminder issue was resolved by changing Tempo from Scheduled Summary to Immediate Delivery, confirmed by the user.

- 2026-12-17: development build **1.1 (3)** installed over Wi-Fi. On-device metadata confirmed version/build. Private before/after comparisons verified routines, workout records, challenge snapshots/progress, reminder preferences and the outbox were preserved; sharing defaults off. Remote launch timed out, and the user then confirmed the updated app opens normally.

## Recheck with the final release candidate / TestFlight

Use an ordinary test routine in the normal app. Never launch a real phone with UI-test reset/corrupt-data/fast-reminder flags. Do not reinstall by deleting the existing app.

| Scenario | Expected result | Status |
| --- | --- | --- |
| Lock during an exercise with Immediate Delivery, Sounds on, Silent Mode off | Next interval and completion notification sounds play; a rest previews the next exercise | Development build user-confirmed; candidate/TestFlight pending |
| Silent Mode or notification Sounds off | Foreground media speech and locked-screen notification sounds follow their respective iOS controls; no claim of bypassing silence | Manual matrix pending |
| Focus on/off, wired/Bluetooth audio | Delivery/audio follows system routing and Focus; timer remains accurate | Pending |
| Mute during workout, then lock | Scheduled workout alerts do not play sound | Pending on physical candidate |
| Spoken cues off | Transitions/completion use tones; timing remains correct | Pending on physical candidate |
| Phone locked through completion; reopen | Completion saved once; Live Activity/history finalize | Simulator covered; candidate pending |
| Daily reminder and inactivity reminder | Opt-in and opt-out behave as described; test real durations or a chosen near-future daily time | Daily delivery user-confirmed; 72-hour physical duration pending |
| Upgrade over existing installation | Existing routines/history/challenges remain; challenge sharing defaults off when the optional preference is absent | 1.1 (3) upgrade/data/default-off checks passed; TestFlight pending |
| Enable/disable sharing | Setting persists; disabling preserves progress and removes unsent activity; only future joins report after enabling | Core/UI verification recorded in VALIDATION.md |
| Offline use / connectivity return | Routines and joined challenges work; pending requests/events use immutable retries | Automated coverage; final physical smoke pending |

Notifications are not precision alarms. TestFlight/App Store signing can differ from development signing; do not treat development playback as final distribution validation.
