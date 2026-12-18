# CueFit public website

CueFit's [public app information](https://yvofsdc4wb.execute-api.us-east-2.amazonaws.com/tempo/index.html) lives at `/tempo/index.html` on the existing dashboard HTTP API. `/tempo` redirects to that page; the trailing-slash path is not an explicit API route. The owner dashboard remains at `/`; all `/admin/` routes retain their JWT/group checks. The website Lambda has no data-table or Cognito administration permissions.

The public site contains app details, five synthetic iPhone screenshots, privacy and support pages. It uses HTML/CSS with a small local preview controller and no cookies, analytics, or submission forms. HTML is served with `no-store` and a restrictive CSP. Allowlisted CSS/JavaScript/PNG/MP4 files may be cached for one hour. PNG and MP4 responses use API Gateway binary/base64 encoding. MP4 requests support bounded single byte ranges for Safari. Unknown files are rejected.

The public name is CueFit. The existing `/tempo/` paths and AWS resource identities remain stable so previously shared links and owner sign-in continue working.

## Sources and build

Builds require Node 24 and Python 3.9 or later. `npm run build` bundles the website and invokes `scripts/generate_app_information.py` with `--runtime-config`. It reads:

- `release/web/`: homepage and styles.
- `release/app-information.json`: policy and support text shared with the offline native screens.
- `release/screenshots/iphone/`: reviewed, synthetic App Store captures.
- The app's generated icon.

Generated files belong in `backend/dist/site-lambda/public/`. Never embed a real support address in source or a bundle. Local preview instructions are in [the release handoff](../release/README.md).

## Deployment configuration

Use the existing `TempoFeatureRequests-prod-Dashboard` stack in `us-east-2`, with **all three** `dashboardTable`, `challengeTable`, and `metricsTable` contexts resolved from the live public stack outputs. Follow [DASHBOARD.md](DASHBOARD.md#deploy-in-ohio), review the diff, and deploy only the dashboard stack. Adding the public pages requires no new infrastructure account, custom domain, data permissions, or Cognito pool.

Two CloudFormation parameters configure the public pages:

| Parameter | Value |
| --- | --- |
| `PublicSupportContact` | Public `mailto:` address or HTTPS contact URL. `NoEcho` is enabled. Missing or invalid configuration returns a static 503 for public HTML while the owner dashboard remains available. |
| `PublicAppStoreURL` | Empty until a real App Store listing exists. Later set the actual `https://apps.apple.com/.../id...` URL to replace “Coming to the App Store” with a download link. |

Keep the contact in the Git-ignored `release/private/support-contact.txt`. Read it into a subprocess argument privately when setting `--parameters TempoFeatureRequests-prod-Dashboard:PublicSupportContact=...`; do not paste the address into shell history or print the command. Redact any deployment diagnostics before writing them to logs. `NoEcho` hides the CloudFormation parameter but the address is intentionally public in the website contact link and visible to authorized Lambda configuration readers. Subsequent CDK deployments preserve previous parameter values unless explicitly overridden; do not use `--no-previous-parameters`.

The stack outputs `PublicSiteUrl` separately from `DashboardUrl`. A deployment does not install an iOS app or publish an App Store listing.

After deployment, check the homepage, privacy/support, CSS and every screenshot over HTTPS. Confirm the owner root/config still load, both catalog/reporting feature flags remain enabled, anonymous admin reads return 401, the separate public catalog still returns both plans, and pre-existing physical resource IDs remain unchanged. Do not inspect or screenshot real customer records.

Run the read-only production checks from `backend/` after deployment (they compare binary assets with the built bundle and validate the private configured contact without printing it):

```sh
node scripts/check-public-site.mjs \
  https://yvofsdc4wb.execute-api.us-east-2.amazonaws.com/tempo/index.html \
  https://b9rd3v0sc5.execute-api.us-east-2.amazonaws.com/v1/challenges
```

The availability check expects the current prelaunch state; update it when enabling the real App Store link. These checks do not sign into the owner dashboard or write production data.

## Animated app preview

`release/web/app-preview.mp4` is a silent 30.375-second recording of the actual simulator app using synthetic local fixtures. It shows the library, routine, running timer, pause/resume and challenge progress. The optimized H.264 file is 660 × 1434 pixels, 24 fps, about 555 KiB. It loops inline with a Play/Pause control. Reduced-motion or data-saving preferences keep the still poster and defer the video request until Play; autoplay denial also leaves Play available. Hiding the tab pauses playback.

Capture choreography is `ReleasePreparationUITests/testWebsitePreviewRecording`. Record only the synthetic simulator, between `TEMPO_PREVIEW_READY` and `TEMPO_PREVIEW_DONE`, using `simctl io ... recordVideo --codec=h264`. Compress with ffmpeg, no audio, `fps=24,scale=660:1434`, H.264/CRF 25/yuv420p and `-movflags +faststart`. Inspect representative frames and actual browser playback. Keep the base64-encoded file plus response overhead below Lambda’s synchronous response limit; the bundle test enforces this. A new video only needs a website deployment, not an app update.

Styles, preview JavaScript, PNG images and video references include content-hash query versions so returning visitors receive changed assets immediately while binaries remain cacheable.
