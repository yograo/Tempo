import assert from "node:assert/strict";
import { test } from "node:test";
import type { APIGatewayProxyEventV2WithJWTAuthorizer } from "aws-lambda";
import { ConflictError } from "../src/admin.js";
import { createChallengeAdminHandler, initialChallengeState, publishedCatalog } from "../src/challenge-admin.js";
import { parseChallengeInput, buildChallenge } from "../src/challenge-model.js";
import { createCatalogHandler } from "../src/challenges.js";

const input = () => ({ name: "30 days of stretching", exerciseName: "Stretch", summary: "Build a gentle daily practice.",
  icon: "stretching", days: 30, startSeconds: 10, maximumSeconds: 60, plateauDays: 10, badgeDays: [1, 10, 20, 30] });
const claims = { sub: "test-owner", token_use: "access", "cognito:groups": "[TempoOwners]" };
function event(method = "GET", path = "/admin/challenges", body?: unknown, ownerClaims: object | undefined = claims): APIGatewayProxyEventV2WithJWTAuthorizer {
  return { rawPath: path, headers: { "content-type": "application/json" }, body: JSON.stringify(body), isBase64Encoded: false,
    requestContext: { http: { method }, authorizer: { jwt: { claims: ownerClaims } } } } as unknown as APIGatewayProxyEventV2WithJWTAuthorizer;
}
function setup() {
  let state = initialChallengeState(), failures = 0;
  const handler = createChallengeAdminHandler({ async read() { return structuredClone(state); },
    async save(next, revision) { if (revision !== state.revision) throw new ConflictError(); state = structuredClone(next); },
    now: () => new Date("2026-12-06T12:00:00Z"), reportFailure() { failures++; } });
  return { handler, state: () => state, failures: () => failures };
}

test("owner authorization is checked before any catalog storage", async () => {
  const handler = createChallengeAdminHandler({ read: async () => { throw new Error("Storage should not run"); },
    save: async () => { throw new Error("Storage should not run"); }, now: () => new Date(), reportFailure() { assert.fail("No storage for unauthorized callers"); } });
  for (const owner of [{}, { ...claims, token_use: "id" }, { ...claims, "cognito:groups": "[NotTempoOwners]" }, { ...claims, sub: "" }]) {
    assert.equal((await handler(event("GET", "/admin/challenges", undefined, owner))).statusCode, 403);
    assert.equal((await handler(event("PUT", "/admin/challenges/new", { revision: 0, action: "publish", challenge: input() }, owner))).statusCode, 403);
  }
});

test("drafts, publishing, edits, unpublishing and republishing preserve a stable public contract", async () => {
  const app = setup();
  const put = (revision: number, action: string, challenge?: unknown) => app.handler(event("PUT", "/admin/challenges/stretch-30", { revision, action, ...(challenge ? { challenge } : {}) }));
  assert.equal((await put(0, "save", input())).statusCode, 200);
  assert.equal(app.state().items.length, 3);
  assert.equal(publishedCatalog(app.state()).challenges.length, 2);
  assert.equal((await put(1, "publish", input())).statusCode, 200);
  const first = publishedCatalog(app.state()).challenges.at(-1)!;
  assert.equal(first.id, "stretch-30"); assert.equal(first.revision, 1);
  assert.deepEqual(first.daySeconds.slice(20), Array(10).fill(60));
  assert.equal((await put(2, "save", { ...input(), name: "An edited draft" })).statusCode, 200);
  assert.deepEqual(publishedCatalog(app.state()).challenges.at(-1), first);
  assert.equal((await put(3, "publish", { ...input(), name: "An edited draft" })).statusCode, 200);
  assert.equal(publishedCatalog(app.state()).challenges.at(-1)!.revision, 2);
  assert.equal((await put(4, "unpublish")).statusCode, 200);
  assert.equal(publishedCatalog(app.state()).challenges.length, 2);
  assert.equal(app.state().items.at(-1)!.draft.name, "An edited draft");
  assert.equal((await put(5, "publish", input())).statusCode, 200);
  assert.equal(publishedCatalog(app.state()).challenges.at(-1)!.revision, 3);
});

test("stale and uncertain retried writes cannot overwrite or duplicate a challenge", async () => {
  const app = setup();
  const request = event("PUT", "/admin/challenges/stretch-30", { revision: 0, action: "publish", challenge: input() });
  assert.equal((await app.handler(request)).statusCode, 200);
  assert.equal((await app.handler(request)).statusCode, 409);
  assert.equal(app.state().items.length, 3);
  assert.equal(app.state().revision, 1);
  const racing = createChallengeAdminHandler({ read: async () => initialChallengeState(), save: async () => { throw new ConflictError(); },
    now: () => new Date(), reportFailure() { assert.fail("Conflict is not an infrastructure failure"); } });
  assert.equal((await racing(request)).statusCode, 409);
});

test("invalid schedules and unexpected input never reach storage", async () => {
  const app = setup();
  for (const bad of [{ ...input(), days: 1 }, { ...input(), plateauDays: 30 }, { ...input(), startSeconds: 60 },
    { ...input(), maximumSeconds: 3600 }, { ...input(), badgeDays: [1, 31] }, { ...input(), badgeDays: [1, 1] },
    { ...input(), revision: 99 }, { ...input(), name: "" }, { ...input(), summary: "two\nlines" }, { ...input(), icon: "script" }]) {
    assert.equal((await app.handler(event("PUT", "/admin/challenges/test", { revision: 0, action: "publish", challenge: bad }))).statusCode, 400);
  }
  assert.equal(app.state().revision, 0);
  assert.equal(app.failures(), 0);
  assert.equal((await app.handler(event("PUT", "/admin/challenges/test", { revision: 0, action: "unpublish", challenge: input() }))).statusCode, 400);
  assert.equal((await app.handler(event("DELETE", "/admin/challenges/test"))).statusCode, 404);
});

test("body limits, encodings, malformed JSON, and IDs are rejected", async () => {
  const app = setup();
  const request = event("PUT", "/admin/challenges/test", {});
  assert.equal((await app.handler({ ...request, body: "x".repeat(33_000) })).statusCode, 413);
  assert.equal((await app.handler({ ...request, body: "{" })).statusCode, 400);
  assert.equal((await app.handler({ ...request, body: "/w==", isBase64Encoded: true })).statusCode, 400);
  assert.equal((await app.handler({ ...request, headers: { "content-type": "text/plain" } })).statusCode, 415);
  assert.equal((await app.handler({ ...request, headers: { "content-type": "application/json", "content-encoding": "gzip" } })).statusCode, 415);
  assert.equal((await app.handler({ ...request, rawPath: "/admin/challenges/../requests" })).statusCode, 404);
});

test("storage errors fail closed without logging or returning the exception", async () => {
  let reports = 0;
  const handler = createChallengeAdminHandler({ read: async () => { throw new Error("private-sdk-exception"); }, save: async () => {}, now: () => new Date(), reportFailure() { reports++; } });
  const response = await handler(event());
  assert.equal(response.statusCode, 503); assert.doesNotMatch(response.body!, /private-sdk-exception/); assert.equal(reports, 1);
  const publicHandler = createCatalogHandler(async () => { throw new Error("private-sdk-exception"); });
  const publicResponse = await publicHandler({ rawPath: "/v1/challenges", requestContext: { http: { method: "GET" } } } as any);
  assert.equal(publicResponse.statusCode, 503); assert.doesNotMatch(publicResponse.body!, /private-sdk-exception/);
});

test("preview and published schedules share Unicode-safe validation and the same generator", () => {
  const parsed = parseChallengeInput({ ...input(), name: " 💪 ", badgeDays: [30, 10, 1, 20] });
  assert.equal(parsed.name, "💪"); assert.deepEqual(parsed.badgeDays, [1, 10, 20, 30]);
  assert.deepEqual(buildChallenge("preview", 1, parsed).daySeconds, buildChallenge("published", 2, parsed).daySeconds);
  assert.throws(() => parseChallengeInput({ ...input(), name: "\ud800" }));
});

test("unpublishing every entry returns an empty catalog instead of restoring starter challenges", async () => {
  const app = setup();
  for (const [revision, id] of ["wall-sit-30", "plank-30"].entries()) {
    assert.equal((await app.handler(event("PUT", `/admin/challenges/${id}`, { revision, action: "unpublish" }))).statusCode, 200);
  }
  assert.deepEqual(publishedCatalog(app.state()), { schemaVersion: 1, challenges: [] });
});
