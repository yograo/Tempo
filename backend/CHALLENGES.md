# Daily challenges

The owner dashboard's **Challenges** section creates and publishes plans without a code change, backend deployment, or app update for each new challenge. The initial rollout requires deploying the catalog storage/API and updated dashboard once, plus releasing the app with challenge support.

## Create and publish

1. Sign in to the owner dashboard and choose **Challenges → New challenge**.
2. Enter a name, exercise name, short description, activity icon, number of days, starting duration, maximum duration, final days at maximum, and badge days.
3. Review **Your daily targets**. For a 30-day plan starting at 10 seconds, maximum 60 seconds, and ten final days at maximum, days 21–30 are exactly 60 seconds. Days 1–20 increase from 10 to 57 seconds. The preview and server share the same schedule generator.
4. Choose **Save draft** to keep working privately, or **Publish challenge** to make it available in Explore. Publishing asks you to confirm the schedule.
5. To update a published plan, edit its draft, preview it, and choose **Publish changes**. Saved draft edits do not change the public version. To stop new enrollments, choose **Unpublish**; the draft remains available for later publishing.

Users get published plans when opening or refreshing Explore. HTTP caches can take up to five minutes to update. Existing enrollments keep their saved definition, progress, and badges even if a plan is edited or unpublished. Detailed progress remains on the device. New enrollments and earned milestone days are reported as described in [REPORTING.md](REPORTING.md); the dashboard reads only aggregate counts.

### Exercise icons

The icon selector supports **60 choices: 48 exercise illustrations and 12 activity symbols**. Categories are Core, Legs, Upper body, Cardio & full body, Mobility & yoga, and Activities. **Browse 48 exercise icons** includes category filters and search by name or common term (for example “dumbbell,” “abs,” “rower,” or “pull-up”). Filters do not edit the draft, and Enter in the search field does not save the challenge. See [the full library](../EXERCISE_ICONS.md).

Saving/publishing still uses the `icon` field and revision checks. Existing raw icon IDs and saved selections remain stable; older app builds fall back to strength for new IDs they do not recognize. Durations, enrollments and reporting are unchanged.

Artwork is original Tempo vector art generated from `scripts/generate_exercise_icons.py` and `scripts/exercise_icon_library.py`. Those sources also generate the Swift icon model and server/editor metadata. The app and Live Activity extension bundle identical template assets; the website serves the shared `/exercise-icons.svg` sprite and retains allowlisted individual SVG files under `/icons/`. The editor fetches the sprite once per page, validates its size, elements, attributes and expected IDs, then keeps the definitions in memory for all 48 drawings. Filtering and editor refreshes reuse local references without another artwork request. If loading fails, names remain selectable and a preview-unavailable message appears. Regenerate from the repository root before building the backend when changing artwork. There is no remote icon download in the app: the first release of these drawings requires an app update, after which any number of dashboard-created challenges can reuse them. New drawings require another app release. Stored challenge definitions and existing enrollments keep their selected icon; changing the starter defaults does not rewrite already saved catalogs.

If another browser tab changes the catalog, saving returns a conflict. Refresh before trying again; the editor asks before discarding unsaved changes. After a connection error, refresh to confirm whether the write succeeded. Retrying with the old revision cannot duplicate a challenge or silently overwrite someone else's edit.

## Storage and authorization

The public API stack owns a **separate** DynamoDB catalog table, encrypted with point-in-time recovery, deletion protection, and retention. It never stores challenge definitions in the feature-request table.

- The `owner` item holds the catalog revision, editable drafts, publication counters, and last published definitions.
- The `published` item holds only the public schema-version-1 catalog.
- Each save/publish/unpublish atomically writes both documents in one DynamoDB transaction. A condition on the owner's current revision rejects stale writes. An uncertain retry returns a conflict if its earlier attempt committed.
- The public catalog Lambda has only `GetItem` on this table with `dynamodb:LeadingKeys = published`. It cannot read drafts or feature requests, or write anything.
- A separate challenge-admin Lambda has `GetItem` for `owner` and `PutItem` for `owner`/`published`, on this table only. The existing feature-request admin and public submission permissions remain unchanged. It has no scan or delete grant.
- Both challenge admin routes require the same Cognito JWT, `openid` scope, access-token type, and exact `TempoOwners` membership as request administration. Website code has no database permission. Tokens and draft fields stay in browser memory and are cleared on sign-out, expiry, and page hide; they are never saved to browser storage.
- Errors log only static markers. There is no customer payload, token, SDK exception, or access logging.

Until the first owner save, absent catalog documents return the two starter plans from `src/challenges.ts`. Once saved, stored documents are the source of truth. Unpublishing every plan returns an empty public catalog; it does not restore starters. Corrupt or unavailable stored data returns an error rather than being reset. Do not manually delete individual catalog documents; keep table restores coherent.

The catalog is bounded to 100 total plans, including drafts, and a 350 KiB owner document (below DynamoDB's 400 KiB item limit). Reads retrieve one bounded document; no scans or pagination are needed. Updating the whole catalog is suitable for this scale; larger catalogs need a revised storage design.

## API contract

`GET /v1/challenges` is public and responds with `200 application/json`, `Cache-Control: public, max-age=300`:

```json
{
  "schemaVersion": 1,
  "challenges": [{
    "id": "short-plank",
    "revision": 1,
    "name": "3 days of planks",
    "exerciseName": "Plank",
    "summary": "Build from 10 to 20 seconds.",
    "icon": "core",
    "daySeconds": [10, 15, 20],
    "badgeDays": [1, 3]
  }]
}
```

The public contract is unchanged by dashboard publishing. IDs match `[a-z0-9-]{1,80}`. Names are nonempty and at most 120 Unicode code points; summaries are at most 1,000. Plans have 1–366 nondecreasing integer durations of 1–3,599 seconds. Badge days are unique day numbers within the plan. Unknown alphabetic icons fall back to strength in the app. The app rejects unsupported schemas, invalid catalogs, or responses over 1 MiB and preserves its last valid cache. Joined definitions are saved separately from that disposable cache.

`GET /admin/challenges` returns `{revision, items}` with drafts and publication state. `PUT /admin/challenges/ID` accepts one of:

```json
{
  "revision": 0,
  "action": "save",
  "challenge": {
    "name": "30 days of wall sits",
    "exerciseName": "Wall sit",
    "summary": "Build a little each day.",
    "icon": "strength",
    "days": 30,
    "startSeconds": 10,
    "maximumSeconds": 60,
    "plateauDays": 10,
    "badgeDays": [1, 10, 20, 30]
  }
}
```

Use `action: "publish"` with the same input to publish atomically, or `{ "revision": CURRENT_REVISION, "action": "unpublish" }` to hide a plan. `revision` is the catalog revision returned by GET, not the individual publication counter. Success returns the complete new owner state. Unknown fields, malformed Unicode/JSON, unsupported encodings, invalid IDs, and bodies over 24 KiB are rejected. `409` means refresh; `503` means the outcome may be uncertain. There is no delete route.

The editor supports 2–366 days, `startSeconds < maximumSeconds`, and 1–`days-1` plateau days. The ramp is `start + floor((maximum - start) * zeroBasedDay / rampDays)`, then the maximum for the plateau. Badge lists allow at most 30 unique milestones. Each publish increments the plan's publication revision, including after unpublishing.

## Deploy the initial dashboard integration

Use Node 24, the existing `tempo` AWS profile, and Ohio. Run `npm run check` and `npm audit --omit=dev` first. Review both stack changes. No re-bootstrap or permissions-boundary expansion is needed; the existing boundary covers the separate Tempo table and bounded roles.

First deploy the API stack to create the separate catalog table and public GET route:

```sh
export AWS_PROFILE=tempo AWS_REGION=us-east-2 AWS_EC2_METADATA_DISABLED=true
npm run cdk -- diff TempoFeatureRequests-prod -c stage=prod --method=template
npm run cdk -- deploy TempoFeatureRequests-prod -c stage=prod --outputs-file cdk-outputs.prod.json
```

The diff should add catalog resources without replacing or modifying the feature-request table. Resolve the actual requests, catalog and metrics table names from stack outputs, then explicitly deploy the dashboard:

```sh
TEMPO_REQUESTS_TABLE=$(aws cloudformation describe-stacks --stack-name TempoFeatureRequests-prod \
  --query 'Stacks[0].Outputs[?OutputKey==`RequestsTableName`].OutputValue | [0]' --output text)
TEMPO_CHALLENGES_TABLE=$(aws cloudformation describe-stacks --stack-name TempoFeatureRequests-prod \
  --query 'Stacks[0].Outputs[?OutputKey==`ChallengesTableName`].OutputValue | [0]' --output text)
TEMPO_METRICS_TABLE=$(aws cloudformation describe-stacks --stack-name TempoFeatureRequests-prod \
  --query 'Stacks[0].Outputs[?OutputKey==`ChallengeMetricsTableName`].OutputValue | [0]' --output text)
npm run cdk -- diff TempoFeatureRequests-prod-Dashboard -c stage=prod \
  -c dashboardTable="$TEMPO_REQUESTS_TABLE" -c challengeTable="$TEMPO_CHALLENGES_TABLE" \
  -c metricsTable="$TEMPO_METRICS_TABLE" --method=template
npm run cdk -- deploy TempoFeatureRequests-prod-Dashboard -c stage=prod \
  -c dashboardTable="$TEMPO_REQUESTS_TABLE" -c challengeTable="$TEMPO_CHALLENGES_TABLE" \
  -c metricsTable="$TEMPO_METRICS_TABLE" --outputs-file cdk-outputs.dashboard.prod.json
```

The dashboard imports these three tables by name and creates no DynamoDB resources. It adds separate challenge-admin and aggregate-report Lambdas with owner-authorized routes, without replacing the Cognito pool or changing request-admin permissions. Keep passing all three table contexts on later dashboard deployments; omitting `challengeTable` disables the section and its routes. Never pass the requests table as `challengeTable`.

Verify `ChallengesUrl` from the API stack, anonymous/invalid-token rejection on both admin routes, and manual owner login. Use a clearly labeled synthetic challenge to confirm saving a draft does not expose it, publishing appears in the public catalog, stale edits conflict, and unpublishing hides it. Do not read or screenshot real requests as part of challenge verification.

**Release state (2026-12-06):** both production stacks deployed successfully in Ohio and reached `UPDATE_COMPLETE`. The [public catalog](https://b9rd3v0sc5.execute-api.us-east-2.amazonaws.com/v1/challenges) serves the wall-sit and plank plans. The [owner dashboard](https://yvofsdc4wb.execute-api.us-east-2.amazonaws.com/) enables Challenges with preview mode off. All existing stack resource identities were preserved. The catalog table's deletion protection, point-in-time recovery, and throughput limits were verified. AWS deployment did not merge Git changes or install/release an iOS app.

## App calendar and reminders

Joining creates a dedicated routine in **Daily challenges**, starting on the join date. Days use a fixed calendar in the joining timezone, including DST; travel does not renumber them. Missed days remain incomplete and do not delay progression or reset a streak. Completing calendar days 1, 10, 20, and 30 earns independent badges for the starter plans.

Only a full, unskipped workout that starts and finishes on its scheduled day counts. Preparation may be skipped. Early-ended or skipped workouts remain in ordinary history and may be retried that day. Recovery uses the actual finish deadline, including after termination. Progress and history are saved atomically in `Tempo/history.json`; deleting history does not erase badges. Stop preserves progress, and joining again creates a new enrollment.

After joining, users can enable a daily reminder, initially 18:00. One reminder covers all due challenges. Up to 30 upcoming dates are scheduled, never past the end; foregrounding and completion refresh them. Longer plans require reopening to extend that horizon. Reminders share iOS's 64 pending slots with interval alerts: up to 30 reminders leave 33 interval alerts plus completion. iOS settings and Focus can delay or suppress notifications; physical-device delivery/audio still require device checks.

## Local verification

`npm run preview:dashboard` serves synthetic requests and a synthetic challenge catalog on `127.0.0.1:4173`. All draft/publish changes remain in that server's memory. `/v1/challenges` exposes its synthetic published catalog for integration checks; production credentials are never loaded. Restarting the preview resets its data.

Core app tests cover calendar/DST boundaries, missed days, badges, atomic history, recovery, corrupt saves, and reminder limits. Simulator tests use an isolated debug catalog. Backend tests cover owner authorization, schedule validation, draft/public separation, publication revisions, stale and uncertain retries, empty catalogs, corrupt storage, transactional writes, bundle cold starts, and resource-scoped IAM permissions.

Initial challenge-rollout verification: 112 backend tests and a clean runtime dependency audit; the synthetic HTTP publishing workflow passed. Browser automation was incomplete at that stage. Later Safari verification is recorded below.

Live deployment checks also passed for anonymous/invalid-token API rejection and IAM-invoked owner/non-owner handlers. A synthetic draft stayed private, publishing produced the expected public schedule, stale edits returned `409`, and unpublishing hid the plan. Only the identified synthetic entry was then removed, using the latest owner document and a revision condition. Both real starter plans remain published. These checks exercise deployed IAM/storage; manual Cognito login and interactive Safari publishing remain unverified.

The expanded icon library passed 138 backend tests/synthesis and a clean runtime dependency audit on 2026-12-06. Safari's local synthetic preview passed icon category/search/selection and save/refresh/publish checks with one sprite request across the workflow. The production dashboard reached `UPDATE_COMPLETE`; its final JavaScript and shared sprite matched local files, unknown SVGs returned 404, and anonymous challenge administration returned 401. These browser checks do not establish production Cognito login or publishing through a signed-in owner session. See [the test report](../TEST_REPORT.md#expanded-exercise-library-2026-12-06).

## Enrollment and milestone reporting

The updated app reports new joins and earned configured badge days with a random per-enrollment ID. Detailed history remains local; existing enrollments are not backfilled. The dashboard Reports section presents aggregate client-reported counts. See [REPORTING.md](REPORTING.md). Keep the new `-c metricsTable="$TEMPO_METRICS_TABLE"` context alongside both table contexts above on future dashboard deployments, using `ChallengeMetricsTableName` from the API stack.

## Step time

The owner editor now includes **Step time (seconds)**, defaulting to 5 for new challenges. Steps are spread over the build-up so the maximum remains reserved for the final configured days. For 30 days, 10 seconds starting, 60 seconds maximum, 5-second steps and 10 final days, targets are `10, 10, 15, 15, …, 55, 55`, then ten days at `60`.

`stepSeconds` is an optional whole number from 1–3,599 in the admin challenge input. Omitted values use 1, preserving the exact schedules of existing drafts and publications. The number of increments is `ceil((maximum - start) / stepSeconds)`; ramp day index `i` uses `start + floor(increments * i / rampDays) * stepSeconds`, and the plateau uses the exact maximum. Short plans may advance multiple steps at once; a final partial step is capped at the maximum. The preview shows every exact target before publishing. Saving a draft does not change the published plan; publishing increments its version. Already joined routines retain their snapshot. The public app contract remains `daySeconds`, so additional plans and step changes need no app update.

Step time and aggregate reporting were deployed successfully on 2026-12-06. A live synthetic publication verified the exact five-second schedule and private drafts, and cleanup preserved existing plans. Current validation and rollout status are in [REPORTING.md](REPORTING.md#reporting-and-step-time-rollout-2026-12-06).
