# App Review notes and questionnaire draft

## Review notes to paste after final verification

CueFit is a free exercise timer for iPhone and iPad. No login, purchase, subscription, or reviewer account is required. The private owner website is not part of the app's user sign-in flow and no owner credentials are needed to review CueFit.

1. Open **Everyday energy** and start a workout. Preparation lasts six seconds. Pause, resume, skip, and restart are available inside the app. Rotate during a workout to see the landscape layout.
2. Add or edit a routine to change exercise/rest intervals and illustrations. Routines and workout history work offline.
3. Explore **Daily challenges**, preview a plan, and add it. A full, unskipped workout must start and finish on its scheduled calendar day to complete the day. Progress uses a fixed calendar; missed days do not reset it. Joining is available with activity sharing off.
4. Under **Workout settings**, optional reminders request notification permission. Spoken interval/completion sounds while locked use local notifications and obey Silent Mode, Focus, Ringtone and Alerts volume, Sounds permission, and Scheduled Summary. Countdown numbers are foreground-only. The Live Activity shows overall time remaining; reopening finalizes completion and saves history.
5. **Share challenge activity** is off by default. Enabling it allows future enrollments and milestones to be reported with a random enrollment ID. Existing enrollments are not backfilled. Privacy and Help are available offline in Settings.
6. **Request a feature** is optional and requires a reply email only if you choose to submit. It sends to the developer's HTTPS backend and may receive a manual reply. Exercise routines do not require an email.

No audio/background entitlement is used to keep the process running indefinitely. Timer accuracy comes from deadline reconciliation and saved checkpoints. Notification delivery is controlled by iOS and is not a precision alarm.

Reviewer contact details must be entered privately in App Store Connect; do not commit them. Use a labeled synthetic request if testing submission against production and clean up only that known record afterward. Automated UI tests use fake senders and never submit to production.

## Age rating draft

Complete the current questionnaire in App Store Connect; let Apple calculate the rating rather than promising a fixed rating in the listing.

- Health/wellness topics: **Yes**, general exercise routines and timers.
- Medical/treatment information: **None**; no diagnosis, treatment, medical measurements, or professional advice.
- Violence, sexual content, profanity, substance use, horror, gambling, contests: **None** in supplied content.
- Advertising, purchases, subscriptions, loot boxes: **No**.
- Public user-generated content, user-to-user messaging/social features: **No**. Private routine names and messages to the developer are not a public feed.
- Unrestricted in-app web browsing: **No**. The app is native; external links, if configured later, use normal system navigation.
- Kids Category: **Not proposed**. This is a general-audience fitness utility; the owner must confirm the final audience/territories.

## Encryption/export draft

The app uses Apple's HTTPS/networking and SHA-256 to name a local generated-audio cache. It implements no custom encryption algorithm or encrypted-messaging feature. Shared generated build settings declare `ITSAppUsesNonExemptEncryption = NO` for the current implementation. Confirm the export questionnaire against the final build; re-evaluate if cryptography or dependencies change. This is a technical inventory, not a completed export submission.

## Name and availability

Proposed name: **CueFit: Workout Timer**. Subtitle: **Intervals, rest & daily goals**. Name availability can only be finalized when the personal App Store Connect record is created. The owner must choose territories and confirm legal seller/copyright information. No changes to development bundle IDs or signing ownership have been made as part of this preparation.
