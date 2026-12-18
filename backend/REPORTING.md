# Challenge activity reporting

Tempo records new challenge enrollments and earned calendar-day badges, including day 1, 10, 20 and 30 for starter plans and custom badge days. These are **client-reported enrollments and milestones**, not unique people, verified workouts, or streaks. There are no app user accounts or App Attest checks. The public endpoint can be called by other clients; counters must not be treated as fraud-resistant measurements.

## App behavior and privacy

The App Store preparation build makes reporting optional through **Share challenge activity** in Workout settings, off by default. Only enrollments created after a successful opt-in participate. Turning it off cancels sending and clears unsent events while preserving local progress. Re-enabling applies only to future enrollments; existing enrollments and their subsequent progress stay local, with no historical backfill. Older archives without the consent field do not send their previous queue; opting in clears that old queue. Each reported join uses its existing random UUID v4, unique to that enrollment. Rejoining creates another enrollment and counts again. No name, email, install/device identifier, timezone, or full workout record is sent. This is a client update; the deployed API contract is unchanged, and older installed app versions retain their previous behavior until updated.

Joining durably saves the enrollment and its event together in `Tempo/history.json`. Completing a full, unskipped challenge workout saves progress, history, and any newly earned milestone in that same atomic archive. Early-ended/skipped workouts and ordinary non-badge days produce no milestone event. Missed days remain incomplete and never block later calendar-day badges. Recovery reports the actual workout finish timestamp, not the relaunch time.

A persisted outbox sends joins before their milestones. Foreground retries use the identical event, with exponential delay up to 60 seconds. Backgrounding cancels sending; reopening resumes it. An event is removed only after a matching `202` receipt and successful local acknowledgment save. Save failures prevent new uploads; ambiguous delivery or acknowledgment failures retry idempotently. Rejected payloads remain saved and pause the queue for a later app/server fix. UI tests use a fake sender and never send activity to AWS.

## Public contract

`POST /v1/challenge-events`, uncompressed UTF-8 JSON, at most 8 KiB. Unknown fields are rejected. Common fields:

| Field | Meaning |
| --- | --- |
| `enrollmentId` | Lowercase UUID v4, random per join |
| `challengeId` | Stable catalog ID, 1–80 lowercase ASCII letters, digits or hyphens |
| `challengeRevision` | Published version, integer 1–2,147,483,647 |
| `kind` | `joined` or `milestone` |
| `occurredAt` | Client event timestamp in UTC, exactly `YYYY-MM-DDTHH:mm:ss.SSSZ` (2000–2099) |

Joins additionally require `challengeDays` (1–366) and `milestoneDays` (unique integer badge days within that range). Milestones instead require `day` (1–366). The backend stores server `receivedAt` separately. It checks that milestones match an accepted enrollment's version, declared badge day and chronological ordering; it does not attest exercise or revalidate the enrollment snapshot against the current catalog, which may have changed while the client was offline.

Success and duplicate retries return only `202 {"eventId":"ENROLLMENT:joined","status":"received"}` or `ENROLLMENT:milestone:DAY`. A previously accepted event is immutable; a changed retry never changes counts or returns its stored data. Invalid input returns `400`, missing/mismatched enrollment returns `409`, oversized input `413`, unsupported media/encoding `415`, and storage errors `503`. The existing public API throttle (approximately 1 request/sec, burst 5) also applies.

## Storage and access

Two separate DynamoDB tables isolate reporting from requests and catalog:

- `ChallengeEvents`: partition `enrollmentId`, sort `eventKey` (`joined` or `milestone#DAY`). Contains the minimum event metadata and deduplication record.
- `ChallengeMetrics`: partition `challengeVersion` (`challengeId#revision`). Stores all-time `joins` and `milestone_DAY` counters with challenge ID/revision. Contains no enrollment identifiers.

A DynamoDB transaction conditionally inserts the event and increments its metric together. Milestone transactions also condition-check the enrollment. A duplicate event fails the insertion condition, so its counter cannot increment again. Deduplication records have no TTL; expiring them would allow delayed retries to inflate counts. Both tables use encryption, point-in-time recovery, deletion protection, retention on deletion/replacement, and maximum read/write request units of 25.

The ingest role has only `PutItem`/`ConditionCheckItem` on events and `UpdateItem` on metrics, with `dynamodb:ReturnValues = NONE`; no reads or deletes. An independent owner report Lambda has only `Scan` on metrics. Existing request/catalog roles and website data isolation are preserved. No request bodies, IDs, headers, IPs, tokens, or SDK exceptions are logged. AWS account administrators retain normal IAM access.

## Owner reports

The dashboard **Reports** section uses `GET /admin/challenge-reports?cursor=CHALLENGE%23REVISION`. API Gateway verifies the existing JWT and `openid` scope; the handler requires an access token and exact `TempoOwners` membership. Responses contain `{items, nextCursor?}` with only `challengeVersion`, `challengeId`, `challengeRevision`, `joins`, and a `milestones` day/count map. No raw event/enrollment identifiers are exposed.

Each scan is bounded to 50 rows / 1 MiB. Counts and totals apply to loaded versions only, and overlapping pages replace rows by version rather than adding them twice. Scan pagination is not a point-in-time snapshot. Refresh to see later uploads. The browser separately loads current catalog titles when available and falls back to stable IDs. The table shows enrollments, day 1/10/20/30 and other achieved milestones, grouped by version; absent counts display zero. Offline uploads may arrive much later. There is no date-range or unique-user report.

## Deployment

Use Node 24, `AWS_PROFILE=tempo`, `AWS_REGION=us-east-2`, and `AWS_EC2_METADATA_DISABLED=true`. Run `npm run check` and `npm audit --omit=dev`, then review changes before applying. The existing deployment boundary already covers the new Tempo tables; do not re-bootstrap or expand credentials.

Deploy `TempoFeatureRequests-prod` first with `-c stage=prod`. Resolve actual `RequestsTableName`, `ChallengesTableName`, and **`ChallengeMetricsTableName`** from its stack outputs. Deploy the dashboard with all three contexts:

```sh
npm run cdk -- diff TempoFeatureRequests-prod-Dashboard -c stage=prod \
  -c dashboardTable="$TEMPO_REQUESTS_TABLE" -c challengeTable="$TEMPO_CHALLENGES_TABLE" \
  -c metricsTable="$TEMPO_METRICS_TABLE" --method=template
npm run cdk -- deploy TempoFeatureRequests-prod-Dashboard -c stage=prod \
  -c dashboardTable="$TEMPO_REQUESTS_TABLE" -c challengeTable="$TEMPO_CHALLENGES_TABLE" \
  -c metricsTable="$TEMPO_METRICS_TABLE" --outputs-file cdk-outputs.dashboard.prod.json
```

Keep all three contexts on future deployments. Omitting `metricsTable` removes Reports and its API route. Never pass the events, catalog or requests table as the metrics table. Deployment does not release the updated iOS app; old installations do not emit these events.

Use a fresh, labeled synthetic challenge ID/revision for live verification, avoiding real report counts. Verify join/milestone duplicate counts, missing enrollment rejection, anonymous owner-route rejection, and authorized aggregate output. Cleanup only that known synthetic enrollment and its isolated metric row; deleting real dedup records could inflate retries. IAM-invoked handler checks do not establish interactive Cognito login. Safari owner login is a manual acceptance check. Local preview includes only synthetic report counts.

## Reporting and step-time rollout (2026-12-06)

Both production stacks reached `UPDATE_COMPLETE` with enrollment/milestone reporting and configurable step time. All previous resource identities were preserved; the two new reporting tables have verified deletion protection, point-in-time recovery and bounded throughput. Existing published schedules were preserved.

Validation passed: 67 Swift core tests, 133 backend tests, three challenge simulator checks, backend synthesis, and a clean runtime dependency audit. The simulator disclosure screenshot was inspected and the user's verification simulator was updated while preserving its test data. Its UI-test mode uses fake reporting and does not upload test activity. Git changes remain local and no TestFlight/App Store release was made.

Twenty-six live checks passed for event receipts, duplicate counters, invalid/missing enrollment rejection, anonymous/invalid-token report rejection, owner-only aggregate reads, step draft privacy, publication and unpublishing. Deployed report/editor assets and no-store headers also passed. Authenticated checks used IAM-invoked Lambda handlers with synthetic claims; they do not establish interactive Cognito/JWT browser login. The synthetic event rows, isolated aggregate row and step draft were removed with conditional writes, preserving other data. Safari interaction and dashboard layout remain manual acceptance checks under the earlier browser automation restriction.
