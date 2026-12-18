# CueFit App Store preparation

This folder is the release handoff. The app is free, with no purchases, subscriptions, or advertising. The current candidate is **CueFit 1.1 (4)**. Personal Apple Developer enrollment, App Store Connect registration, distribution signing, TestFlight upload, and App Review remain separate future actions.

## Prepared materials

- [`metadata.en-US.json`](metadata.en-US.json): chosen name and subtitle, description, keywords, pricing, and version. The chosen name is CueFit: Workout Timer. A quick US App Store search found no obvious matching name; App Store Connect availability and trademarks remain unverified.
- [`app-information.json`](app-information.json): shared privacy policy and support text. It generates the native offline screens and static website.
- [`PRIVACY.md`](PRIVACY.md): data inventory, manifest rationale, and App Store privacy-answer draft.
- [`REVIEW_NOTES.md`](REVIEW_NOTES.md): review instructions and age-rating/export answers to enter later.
- [`DEVICE_CHECKS.md`](DEVICE_CHECKS.md): physical-device checks and the distinction between observed and unverified behavior.
- `screenshots/iphone/` and `screenshots/ipad/`: full-resolution simulator captures, using synthetic local data only. See [`SCREENSHOTS.md`](SCREENSHOTS.md).
- [`VALIDATION.md`](VALIDATION.md): exact build/test results and remaining release gates.

## Public website, privacy and support

The public website includes app details, five real simulator screenshots, privacy and support pages, and a future App Store download action. It is HTML/CSS with a small local preview controller and no cookies, analytics, or forms. Its contact link uses a private local configuration so a real support address is not committed or printed in logs. The user selected a temporary support address and intends to change it near launch.

```sh
python3 scripts/generate_app_information.py \
  --site-output release/site \
  --contact-file release/private/support-contact.txt
python3 -m http.server 4175 --bind 127.0.0.1 --directory release/site
```

`release/site/` and `release/private/` are Git-ignored. The contact file contains a `mailto:` address or HTTPS contact-page URL. Configure it privately; do not paste a real address into shell commands, committed files, screenshots, or build logs. For shareable previews, use `--contact mailto:support@example.com` and a separate output directory. Omitting contact configuration produces a clearly marked, noindex draft.

The [public website](https://yvofsdc4wb.execute-api.us-east-2.amazonaws.com/tempo/index.html) is live at the existing AWS address under `/tempo/`; the private owner dashboard remains at `/`. See [PUBLIC_SITE.md](../backend/PUBLIC_SITE.md) for deployment, the private contact parameter, public asset verification, and the configurable App Store URL. Until a real listing exists, the site shows **Coming to the App Store**. A custom domain can be added later. Native policy/support screens are available offline independently of hosting. Publication and verification status are recorded in [VALIDATION.md](VALIDATION.md).

## Build without a personal developer account

```sh
python3 scripts/generate_project.py
swift test --disable-swift-testing
python3 scripts/check_release.py
xcodebuild -project Tempo.xcodeproj -scheme Tempo -configuration Release \
  -destination 'generic/platform=iOS' -archivePath /tmp/Tempo-release.xcarchive \
  -derivedDataPath /tmp/tempo-release-build CODE_SIGNING_ALLOWED=NO archive
python3 scripts/check_release.py --archive /tmp/Tempo-release.xcarchive
```

This creates an **unsigned validation archive**, not an uploadable App Store build. The release checker verifies bundled manifests, version consistency, icon format, metadata lengths, release fixture exclusion, and screenshot dimensions when available. It is not Apple's upload validation.

## Once the personal developer account is available

1. Confirm the legal seller name, copyright holder, territories, and any applicable trader declarations. An individual account normally displays the person's legal name.
2. Verify/register the intended app and extension bundle IDs with the personal team. The current development identity belongs to an organization. Do not infer the team from the parenthesized certificate display-name identifier: use its `OU` or a matching profile's `TeamIdentifier`. Do not change bundle IDs without considering existing installation/data migration.
3. Create the App Store Connect app record and check the chosen name's availability. Enter the free pricing, listing, public support/privacy URLs, review contact, privacy answers, age-rating questionnaire, and export answers.
4. Archive with the intended personal team and App Store distribution signing. Keep app and extension version/build values identical; increment the build for subsequent uploads.
5. Validate/upload through Xcode Organizer. Test the processed build in TestFlight, including update/data preservation, offline use, notifications and speech, and device rotation. TestFlight is recommended, not mandatory for submission.
6. Review the final metadata and build, submit to App Review, and choose manual release if you want a final launch decision after approval.

Do not mark App Store validation, distribution testing, or review as passed based on the unsigned archive or development installation.
