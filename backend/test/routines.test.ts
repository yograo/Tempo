import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { GetItemCommand, TransactWriteItemsCommand, type DynamoDBClient } from "@aws-sdk/client-dynamodb";
import type { APIGatewayProxyEventV2, APIGatewayProxyEventV2WithJWTAuthorizer } from "aws-lambda";
import { ConflictError } from "../src/admin.js";
import { createRoutineAdminHandler, initialRoutineState, publishedRoutines } from "../src/routine-admin.js";
import { buildRoutine, moveStep, parseRoutineInput, RoutineValidationError, type RoutineInput } from "../src/routine-model.js";
import { createRoutineCatalogHandler, emptyRoutineCatalog } from "../src/routines.js";
import { createRoutineReader, createRoutineStore } from "../src/routine-storage.js";

const input = (): RoutineInput => ({ name: "Desk break", summary: "Five quick minutes.", icon: "intervals", steps: [
  { kind: "exercise", name: "Squats", seconds: 40, icon: "squat" }, { kind: "rest", name: "Breathe", seconds: 20 },
  { kind: "exercise", name: "Plank", seconds: 30, icon: "plank" }] });
const claims = { sub: "owner", token_use: "access", "cognito:groups": "[TempoOwners]" };
const event = (method = "GET", path = "/admin/routines", body?: unknown, ownerClaims: object | undefined = claims) =>
  ({ rawPath: path, headers: { "content-type": "application/json" }, body: JSON.stringify(body), isBase64Encoded: false,
    requestContext: { http: { method }, authorizer: { jwt: { claims: ownerClaims } } } }) as unknown as APIGatewayProxyEventV2WithJWTAuthorizer;
function setup() {
  let state = initialRoutineState(), failures = 0;
  const handler = createRoutineAdminHandler({ async read() { return structuredClone(state); },
    async save(next, revision) { if (revision !== state.revision) throw new ConflictError(); state = structuredClone(next); },
    now: () => new Date("2026-12-27T12:00:00Z"), reportFailure() { failures++; } });
  return { handler, state: () => state, failures: () => failures };
}
const body = (r: { body?: string | undefined }) => JSON.parse(r.body ?? "null");

test("routine input is validated strictly and normalized", () => {
  const parsed = parseRoutineInput({ ...input(), name: "  Desk break  " });
  assert.equal(parsed.name, "Desk break");
  const bad: Array<(i: any) => void> = [
    i => { i.name = " "; }, i => { i.name = "a\nb"; }, i => { i.extra = 1; }, i => { i.icon = "nope"; }, i => { i.steps = []; },
    i => { i.steps = Array.from({ length: 61 }, () => i.steps[0]); }, i => { i.steps = [{ kind: "rest", name: "", seconds: 10 }]; },
    i => { i.steps[0].seconds = 0; }, i => { i.steps[0].seconds = 3600; }, i => { i.steps[0].seconds = 1.5; },
    i => { i.steps[0].name = ""; }, i => { i.steps[0].icon = "nope"; }, i => { delete i.steps[0].icon; },
    i => { i.steps[1].icon = "squat"; }, i => { i.steps[0].kind = "walk"; }, i => { i.steps[0].extra = true; },
    i => { i.summary = "x".repeat(501); },
  ];
  for (const mutate of bad) { const value = input(); mutate(value); assert.throws(() => parseRoutineInput(value), RoutineValidationError); }
  assert.deepEqual(parseRoutineInput({ ...input(), summary: "" }).summary, "");
  assert.equal(parseRoutineInput({ ...input(), steps: [...input().steps.slice(0, 1), { kind: "rest", seconds: 5, name: "" }] }).steps[1]!.name, "");
});

test("the public handler serves only GET /v1/routines and validates before responding", async () => {
  const published = { schemaVersion: 1 as const, routines: [buildRoutine("desk-break", 1, input())] };
  let reported = 0;
  const handler = createRoutineCatalogHandler(async () => published, () => { reported++; });
  const request = (path: string, method = "GET") => ({ rawPath: path, requestContext: { http: { method } } }) as unknown as APIGatewayProxyEventV2;
  const ok = await handler(request("/v1/routines"));
  assert.equal(ok.statusCode, 200); assert.equal(body(ok).routines[0].id, "desk-break");
  assert.equal((await handler(request("/v1/routines", "POST"))).statusCode, 404);
  assert.equal((await handler(request("/v1/challenges"))).statusCode, 404);
  const corrupt = createRoutineCatalogHandler(async () => ({ schemaVersion: 1, routines: [{ id: "x", revision: 0 } as any] }), () => { reported++; });
  assert.equal((await corrupt(request("/v1/routines"))).statusCode, 503); assert.equal(reported, 1);
  assert.equal((await createRoutineCatalogHandler(async () => emptyRoutineCatalog())(request("/v1/routines"))).statusCode, 200);
});

test("owners save drafts, publish, and unpublish; drafts never reach the catalog", async () => {
  const { handler, state } = setup();
  assert.equal((await handler(event("GET", "/admin/routines", undefined, { sub: "x" }))).statusCode, 403);
  assert.deepEqual(body(await handler(event())), { revision: 0, items: [] });
  let r = await handler(event("PUT", "/admin/routines/desk-break", { revision: 0, action: "save", routine: input() }));
  assert.equal(r.statusCode, 200);
  assert.deepEqual(publishedRoutines(state()).routines, []);
  r = await handler(event("PUT", "/admin/routines/desk-break", { revision: 1, action: "publish", routine: input() }));
  assert.equal(r.statusCode, 200);
  assert.equal(publishedRoutines(state()).routines[0]!.revision, 1);
  r = await handler(event("PUT", "/admin/routines/desk-break", { revision: 2, action: "publish", routine: { ...input(), name: "Desk break 2" } }));
  assert.equal(publishedRoutines(state()).routines[0]!.revision, 2);
  r = await handler(event("PUT", "/admin/routines/desk-break", { revision: 3, action: "unpublish" }));
  assert.deepEqual(publishedRoutines(state()).routines, []);
  assert.equal(state().items[0]!.draft.name, "Desk break 2");
});

test("stale revisions, bad bodies and unknown routes are rejected; storage failures are reported", async () => {
  const { handler, failures } = setup();
  const put = (b: unknown, path = "/admin/routines/a-b") => handler(event("PUT", path, b));
  assert.equal((await put({ revision: 5, action: "save", routine: input() })).statusCode, 409);
  assert.equal((await put({ revision: 0, action: "save", routine: { ...input(), steps: [] } })).statusCode, 400);
  assert.equal((await put({ revision: 0, action: "save", routine: input(), extra: 1 })).statusCode, 400);
  assert.equal((await put({ revision: 0, action: "unpublish" })).statusCode, 404);
  assert.equal((await put({ revision: 0, action: "save", routine: input() }, "/admin/routines/Bad_ID")).statusCode, 404);
  assert.equal((await handler(event("DELETE", "/admin/routines/a-b"))).statusCode, 404);
  const broken = createRoutineAdminHandler({ read: async () => { throw new Error("boom"); }, save: async () => {}, now: () => new Date(), reportFailure: () => { failures(); } });
  assert.equal((await broken(event())).statusCode, 503);
});

const client = (send: (command: any) => Promise<any>) => ({ send }) as unknown as Pick<DynamoDBClient, "send">;
test("storage addresses only routine keys, bootstraps empty, and never resets bad data", async () => {
  const read = createRoutineReader(client(async command => {
    assert.ok(command instanceof GetItemCommand);
    assert.deepEqual(command.input.Key, { catalogKey: { S: "routines-published" } });
    return {};
  }), "t");
  assert.deepEqual(await read(), emptyRoutineCatalog());
  for (const result of [{ Item: {} }, { Item: { document: { S: "{" } } }, { Item: { document: { S: "null" } } }]) {
    await assert.rejects(createRoutineReader(client(async () => result), "t")());
    await assert.rejects(createRoutineStore(client(async () => result), "t").read());
  }
  assert.deepEqual(await createRoutineStore(client(async () => ({})), "t").read(), initialRoutineState());
});

test("saving routines is one conditional transaction over the two routine keys", async () => {
  const state = { revision: 1, items: [{ id: "a", draft: input(), publicationRevision: 1, published: buildRoutine("a", 1, input()) },
    { id: "b", draft: input(), publicationRevision: 0 }] };
  await createRoutineStore(client(async command => {
    assert.ok(command instanceof TransactWriteItemsCommand);
    const [owner, publication] = command.input.TransactItems!.map((w: any) => w.Put);
    assert.equal(owner.Item.catalogKey.S, "routines-owner"); assert.equal(publication.Item.catalogKey.S, "routines-published");
    assert.equal(owner.ConditionExpression, "attribute_not_exists(catalogKey)");
    assert.equal(owner.ReturnValuesOnConditionCheckFailure, "NONE");
    assert.deepEqual(JSON.parse(publication.Item.document.S).routines.map((r: any) => r.id), ["a"]);
    return {};
  }), "t").save(state, 0);
  const conflict = Object.assign(new Error("x"), { name: "TransactionCanceledException", CancellationReasons: [{ Code: "ConditionalCheckFailed" }] });
  await assert.rejects(createRoutineStore(client(async () => { throw conflict; }), "t").save({ ...state, revision: 4 }, 3), ConflictError);
  await assert.rejects(createRoutineStore(client(async () => { throw new Error("net"); }), "t").save({ ...state, revision: 4 }, 3), /net/);
});

test("single-line text rules match the shared fixture used by the app", () => {
  const { cases } = JSON.parse(readFileSync(new URL("../../../Tests/Fixtures/routine-text.json", import.meta.url), "utf8")) as { cases: { name: string; text: string; valid: boolean }[] };
  assert.ok(cases.length >= 10);
  for (const { name, text, valid } of cases) {
    const routine = () => parseRoutineInput({ ...input(), name: text, summary: text, steps: [{ kind: "exercise", name: text, seconds: 10, icon: "squat" }, { kind: "rest", name: text, seconds: 5 }] });
    if (valid) { assert.equal(routine().steps[0]!.name, text.trim(), name); } else { assert.throws(routine, RoutineValidationError, name); }
  }
  assert.throws(() => parseRoutineInput({ ...input(), name: "A\ud800B" }), RoutineValidationError, "lone surrogate");
});

test("reordering never inserts holes or changes the list at its edges", () => {
  assert.deepEqual(moveStep(["a", "b", "c"], 1, -1), ["b", "a", "c"]);
  assert.deepEqual(moveStep(["a", "b", "c"], 1, 1), ["a", "c", "b"]);
  for (const [index, delta] of [[0, -1], [2, 1], [-1, 1], [3, -1], [1.5, 1]] as const) assert.deepEqual(moveStep(["a", "b", "c"], index, delta), ["a", "b", "c"]);
  assert.deepEqual(moveStep([], 0, -1), []);
});
