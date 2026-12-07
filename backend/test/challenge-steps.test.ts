import assert from "node:assert/strict";
import { test } from "node:test";
import { progression, parseChallengeInput, buildChallenge } from "../src/challenge-model.js";
import { initialChallengeState, createChallengeAdminHandler, publishedCatalog } from "../src/challenge-admin.js";
const input = { name: "Stepped wall sits", exerciseName: "Wall sit", summary: "A steady daily practice.", icon: "strength",
  days: 30, startSeconds: 10, maximumSeconds: 60, stepSeconds: 5, plateauDays: 10, badgeDays: [1, 10, 20, 30] };
test("five-second steps repeat across the ramp and only final ten days reach maximum", () => {
  const expected = [...Array.from({ length: 20 }, (_, index) => 10 + Math.floor(index / 2) * 5), ...Array(10).fill(60)];
  assert.deepEqual(progression(30, 10, 60, 10, 5), expected);
  assert.deepEqual(buildChallenge("wall-sit", 2, input).daySeconds, expected);
  assert.equal(parseChallengeInput(input).stepSeconds, 5);
});
test("old drafts and published schedules retain their exact one-second resolution", () => {
  const { stepSeconds: _, ...legacy } = input;
  assert.equal(parseChallengeInput(legacy).stepSeconds, 1);
  const original = [...Array.from({ length: 20 }, (_, i) => 10 + Math.floor(50 * i / 20)), ...Array(10).fill(60)];
  assert.deepEqual(buildChallenge("legacy", 1, legacy).daySeconds, original);
  for (const item of initialChallengeState().items) assert.deepEqual(buildChallenge(item.id, item.publicationRevision, item.draft).daySeconds, item.published!.daySeconds);
});
test("steps validate integer bounds and cap the final step without reaching maximum early", () => {
  for (const stepSeconds of [0, -1, 1.5, 3600, null, "5"]) assert.throws(() => parseChallengeInput({ ...input, stepSeconds }));
  for (const [days, start, max, hold, step] of [[30, 10, 62, 10, 5], [5, 10, 60, 2, 5], [30, 10, 60, 10, 100], [2, 1, 3599, 1, 7]]) {
    const schedule = progression(days!, start!, max!, hold!, step!);
    assert.equal(schedule[0], start); assert.equal(schedule.length, days);
    assert.ok(schedule.slice(0, -hold!).every(n => n < max!));
    assert.ok(schedule.slice(-hold!).every(n => n === max));
    assert.ok(schedule.every((n, i) => i === 0 || n >= schedule[i - 1]!));
    assert.ok(schedule.slice(0, -hold!).every(n => (n - start!) % step! === 0));
  }
});
test("saving a step leaves publication unchanged until explicitly publishing a new version", async () => {
  let state = initialChallengeState(); const original = structuredClone(state.items[0]!.published);
  const handler = createChallengeAdminHandler({ read: async () => structuredClone(state), save: async next => { state = next; }, now: () => new Date(), reportFailure: () => assert.fail() });
  const request = (action: string, revision: number) => ({ rawPath: "/admin/challenges/wall-sit-30", headers: { "content-type": "application/json" }, body: JSON.stringify({ action, revision, challenge: input }),
    requestContext: { http: { method: "PUT" }, authorizer: { jwt: { claims: { sub: "owner-test", token_use: "access", "cognito:groups": "[TempoOwners]" } } } } }) as any;
  assert.equal((await handler(request("save", 0))).statusCode, 200);
  assert.equal(state.items[0]!.draft.stepSeconds, 5); assert.deepEqual(publishedCatalog(state).challenges[0], original);
  assert.equal((await handler(request("publish", 1))).statusCode, 200);
  assert.equal(state.items[0]!.published!.revision, 2);
  assert.deepEqual(state.items[0]!.published!.daySeconds, progression(30, 10, 60, 10, 5));
});
