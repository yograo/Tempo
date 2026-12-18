# Screenshot handoff

The captures come from the real simulator UI with **synthetic local fixtures** and fake activity/request senders. No real user data, email addresses, or production dashboard content is included. The app's normal features and layout are used; fixture code is DEBUG-only and requires both `-ui-testing` and `-app-store-fixture`.

| Order | Capture | Suggested listing message |
| --- | --- | --- |
| 1 | `store-01-library` | Make time for movement |
| 2 | `store-02-routine` | Build your exercise and rest intervals |
| 3 | `store-03-workout` | Focus on the next interval |
| 4 | `store-04-challenge` | Small steps, stronger days |
| 5 | `store-05-history` | See the work you put in |

Deliverables are unframed, full-resolution PNG screenshots, without invented device mockups or composited UI. They can be uploaded directly or used later with a designed marketing surround that preserves accurate app content.

- iPhone 17 Pro Max: portrait **1320 × 2868**, accepted for the 6.9-inch screenshot slot.
- iPad Pro 13-inch: portrait **2064 × 2752**, accepted for the 13-inch iPad slot.
- Screenshots show English; additional localizations require separate captures/copy review.

Regenerate the project, then run `TempoUITests/ReleasePreparationUITests/testAppStoreScreenshots` on the chosen simulator. Export attachments with `xcrun xcresulttool export attachments --path RESULT.xcresult --output-path OUTPUT`. `scripts/export_store_screenshots.py` selects the five named captures and writes a dimension/hash manifest. Inspect the originals after each UI change; a passing UI test alone is insufficient.

Apple's [screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/) were checked on 2026-12-17. Recheck before submission if requirements change.
