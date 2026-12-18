# Privacy inventory and App Store answers

Reviewed against the app and backend source on 2026-12-17. These are prepared answers for the current code; the owner should confirm them before submission. They are not an App Store Connect submission.

## Data flow

| Data | Destination and purpose | Consent/association | Retention |
| --- | --- | --- | --- |
| Routines, ordinary history, challenge snapshots/progress | Local application storage; device backups may include them | No app account; not uploaded as a library/history | Until locally deleted, app removal, or backup retention |
| Feature/support request title, description, reply email, app version, random request ID | Private AWS request table; review, deduplication, manual replies | User explicitly submits a non-primary form; email required; content is linked to that email | No automatic expiry; manual removal; backup retention applies |
| Challenge join/milestone, enrollment UUID, challenge ID/revision, event time and plan/milestone values | AWS event table for deduplication and aggregate metrics for developer analytics | **Off by default.** Explicit Settings opt-in; applies only to new joins. No name/email/device identity is sent or joined to these events | No TTL; deduplication records and aggregates retained |
| Reminder preferences and inactivity recency | Local archive and iOS notification scheduler | Reminder opt-in; recency not uploaded | Local until changed/deleted |
| Rendered speech cues | Local `Library/Sounds` cache | Synthesized speech, no microphone recording | Bounded local cache |
| Static operational errors | AWS CloudWatch logs | No request/event content, emails, IDs, IPs, or headers logged by the application; network infrastructure processes addresses to serve HTTPS | 30 days for application logs |

Turning off challenge sharing cancels the sender and clears queued events after a successful save. Existing progress/badges stay intact. Enabling or re-enabling sharing does not backfill past activity or resume older enrollments. An already-accepted/in-flight request may already be on the server. Older archives have no opt-in and therefore do not send until the user explicitly enables sharing; enabling discards the old outbox rather than uploading it.

The app contains no advertising/tracking SDK, IDFA access, cross-app advertising linkage, HealthKit integration, user login, microphone recording, or analytics SDK. Do not claim **Data Not Collected**: optional server-bound requests and opted-in challenge activity exist.

## Prepared App Privacy selections

Tracking: **No**, for every declared type. Privacy manifests use the official constants below; the extension declares no independent collection.

| App Store data type | Manifest constant suffix | Purpose | Linked to identity? | Rationale |
| --- | --- | --- | --- | --- |
| Email address | `EmailAddress` | App Functionality | Yes | Required reply email for an explicitly submitted request |
| Customer support | `CustomerSupport` | App Functionality | Yes | Request text stored with the reply email |
| Fitness | `Fitness` | Analytics | No | Opted-in challenge milestone completion is exercise information, although it is client-reported |
| Product interaction | `ProductInteraction` | Analytics | No | Opted-in challenge enrollment/milestone interactions |
| Other data | `OtherDataTypes` | App Functionality, Analytics | Yes (conservative combined category) | App version and random request/enrollment/event metadata; request metadata is stored with email, while enrollment metadata is separate |

The random enrollment ID identifies one enrollment rather than a user account or device; no stable user/device identifier is collected. “Not linked” applies to the challenge activity path only. Do not join that data to support emails or other identity data without revisiting the policy, consent, and labels. Free-text requests can contain information supplied voluntarily; request only what is necessary for support.

Apple permits optional disclosure for some infrequent, optional feedback/support forms only when **all** of its criteria are satisfied. This release conservatively discloses the form data rather than relying on that exception. Confirm classifications against the actual App Store Connect questionnaire and any operational changes before release.

## Required-reason API audit

| API category | Approved reason | Actual use |
| --- | --- | --- |
| `NSPrivacyAccessedAPICategoryUserDefaults` | `CA92.1` | The app's own spoken-cue preference; no other app/system defaults are read |
| `NSPrivacyAccessedAPICategorySystemBootTime` | `35F9.1` | Continuous-clock elapsed time/deadlines for workouts; no boot-time fingerprint or raw boot value is uploaded |

Removed the unused request for cached speech files' modification-date metadata. No file-timestamp reason is declared solely for ordinary file reads/writes. No disk-space, active-keyboard, or other required-reason API use was found in the current app source. App and extension bundle their own `PrivacyInfo.xcprivacy`; the extension's arrays are empty because its SwiftUI/ActivityKit display does not independently collect data or access these APIs.

## Owner review before publication

- Confirm the policy's current indefinite backend retention accurately reflects intended operations; implementing a shorter retention/deletion policy would require a separate change, especially for deduplication.
- Confirm the public support contact and the person/entity responsible for responding to privacy requests. The current address remains in private local release configuration and is intended to change near launch.
- The HTTPS policy and support pages are published; their URLs are recorded in `metadata.en-US.json`. Recheck them and the configured contact before submission. Offline in-app documents are also implemented.
- Review availability/trader requirements for selected territories and provide any mandatory App Store Connect identity/contact details privately.

Sources: [Apple App Privacy details](https://developer.apple.com/app-store/app-privacy-details/), [required-reason API documentation](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype), [collected-data constants](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacycollecteddatatypes/nsprivacycollecteddatatype), [App Review Guidelines §5.1](https://developer.apple.com/app-store/review/guidelines/#privacy).
