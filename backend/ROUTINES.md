# Routine catalog

The owner can publish ready-made routines that the app lists under **Browse** in the routine library. People add a routine to their own library; the app never edits a published definition in place and never overwrites a routine they already have.

## Contract

`GET /v1/routines` is public, read-only and served by its own Lambda (`GetItem` on the `routines-published` key only, same table as challenges). It returns:

```json
{ "schemaVersion": 1, "routines": [{
  "id": "desk-break", "revision": 2, "name": "Desk break", "summary": "Five quick minutes.", "icon": "intervals",
  "steps": [{ "kind": "exercise", "name": "Squats", "seconds": 40, "icon": "squat" }, { "kind": "rest", "name": "Breathe", "seconds": 20 }] }] }
```

An unpublished catalog returns an empty list. Responses are cached for five minutes.

Limits (enforced by `src/routine-model.ts`, the owner dashboard, the public handler and the app): ID `[a-z0-9-]{1,80}`; name 1–80 and summary 0–500 single-line characters; 1–60 steps with at least one exercise; 1–3,599 seconds per step; exercise steps need a name (1–60) and a supported icon; rest steps have an optional name and no icon; at most 100 routines including drafts. Icons must exist in the shared icon list. Artwork the installed app doesn't know falls back to Strength; new artwork needs an app release.

## Owner workflow

The dashboard's **Routines** tab (available whenever challenge publishing is deployed) supports drafts, a preview, **Publish**, and **Unpublish**. Each publish increments the routine's `revision`. Admin routes are `GET /admin/routines` and `PUT /admin/routines/{routineId}` with `{ "revision": <catalog revision>, "action": "save" | "publish" | "unpublish", "routine": {...} }`; a stale catalog revision returns `409`. The owner and public documents are written in one conditional transaction, so drafts never reach the public document.

## Storage and permissions

Routines use the existing protected catalog table (no new table, no replacement) under keys `routines-owner` and `routines-published`:

- public routines Lambda: `GetItem` where leading key is `routines-published`;
- routine-admin Lambda (dashboard stack, owner-group JWT only): `GetItem` on `routines-owner`; `PutItem` on `routines-owner` and `routines-published`; no request-table access and no access to the challenge documents.

## App behavior

Catalog fetching mirrors challenges: ephemeral session, no redirects, 1 MiB limit, strict validation, and a last-good copy cached under Caches for offline browsing. Adding creates a new local routine with new IDs and records `catalogID`/`catalogRevision` so the app can say "already in your library" or "you have an earlier version". It then offers an explicit **Add another copy**. Nothing is uploaded: the request carries no user data.

UI tests use a debug-only fixture; `-routine-catalog-offline` simulates failure.

## Deployment

Merging does not deploy. Deploy the API stack first (adds the public route and Lambda), then the dashboard stack with all three existing contexts (`dashboardTable`, `challengeTable`, `metricsTable`) taken from the live stack outputs. Reviewing `cdk diff` should show only new Lambdas, routes, log groups and IAM statements. The routes only help phones once they run a build that includes the catalog screen.
