import assert from "node:assert/strict";
import { test } from "node:test";
import { createRequire } from "node:module";
import type { APIGatewayProxyEventV2 } from "aws-lambda";
import { TransactWriteItemsCommand, type DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { createChallengeEventHandler, parseChallengeEvent, eventId, EnrollmentConflict, type ChallengeEvent } from "../src/challenge-events.js";
import { createChallengeEventWriter } from "../src/challenge-event-storage.js";
const joined: ChallengeEvent = { enrollmentId: "00000000-0000-4000-8000-000000000001", challengeId: "wall-sit-30", challengeRevision: 1,
  kind: "joined", occurredAt: "2026-12-06T12:00:00.000Z", challengeDays: 30, milestoneDays: [1, 10, 20, 30] };
const milestone: ChallengeEvent = { enrollmentId: joined.enrollmentId, challengeId: joined.challengeId, challengeRevision: 1,
  kind: "milestone", occurredAt: "2026-12-06T12:00:16.000Z", day: 1 };
const request = (value: unknown = joined) => ({ rawPath: "/v1/challenge-events", requestContext: { http: { method: "POST" } },
  headers: { "content-type": "application/json" }, body: JSON.stringify(value), isBase64Encoded: false }) as unknown as APIGatewayProxyEventV2;
const client = (send: (command: any) => Promise<any>) => ({ send }) as unknown as Pick<DynamoDBClient, "send">;
const cancellation = (...codes: string[]) => Object.assign(new Error("not logged"), { name: "TransactionCanceledException", CancellationReasons: codes.map(Code => ({ Code })) });

test("valid joins and configured/custom milestones have stable receipt IDs", () => {
  assert.deepEqual(parseChallengeEvent(joined), joined);
  assert.deepEqual(parseChallengeEvent(milestone), milestone);
  assert.ok(parseChallengeEvent({ ...joined, milestoneDays: [2, 15, 30] }));
  assert.equal(eventId(joined), `${joined.enrollmentId}:joined`);
  assert.equal(eventId({ ...milestone, day: 10 }), `${joined.enrollmentId}:milestone:10`);
});
test("event schema rejects unknown/private fields, wrong kinds, invalid IDs, dates and plan bounds", () => {
  for (const value of [null, [], {}, { ...joined, email: "sample@example.com" }, { ...joined, enrollmentId: "not-a-uuid" },
    { ...joined, challengeId: "bad/id" }, { ...joined, challengeRevision: 0 }, { ...joined, challengeRevision: 2.5 },
    { ...joined, challengeRevision: 2147483648 }, { ...joined, occurredAt: "2026-02-30T12:00:00.000Z" },
    { ...joined, occurredAt: "2026-12-06" }, { ...joined, challengeDays: 367 }, { ...joined, milestoneDays: [31] },
    { ...joined, milestoneDays: [1, 1] }, { ...joined, milestoneDays: ["1"] }, { ...joined, day: 1 },
    { ...joined, kind: "finished" }, { ...milestone, challengeDays: 30 }, { ...milestone, milestoneDays: [] },
    { ...milestone, day: 0 }, { ...milestone, day: 367 }, { ...milestone, day: null }]) assert.equal(parseChallengeEvent(value), undefined, JSON.stringify(value));
});
test("ingest stores server receive time and returns only a matching receipt", async () => {
  let saved: unknown;
  const handler = createChallengeEventHandler({ write: async (event, time) => { saved = { event, time }; }, now: () => new Date("2026-12-07T00:00:00Z"), reportFailure: () => assert.fail() });
  const result = await handler(request());
  assert.equal(result.statusCode, 202); assert.equal(result.headers?.["cache-control"], "no-store");
  assert.deepEqual(JSON.parse(result.body!), { eventId: eventId(joined), status: "received" });
  assert.deepEqual(saved, { event: joined, time: "2026-12-07T00:00:00.000Z" });
});
test("ingest rejects oversized, malformed and compressed bodies before storage", async () => {
  const handler = createChallengeEventHandler({ write: async () => assert.fail(), now: () => new Date(), reportFailure: () => assert.fail() });
  for (const [extra, status] of [
    [{ rawPath: "/other" }, 404], [{ requestContext: { http: { method: "GET" } } }, 405],
    [{ headers: {} }, 415], [{ headers: { "content-type": "application/json", "content-encoding": "gzip" } }, 415],
    [{ body: "x".repeat(8193) }, 413], [{ body: "{" }, 400], [{ body: Buffer.from([0xff]).toString("base64"), isBase64Encoded: true }, 400],
    [{ body: JSON.stringify({ ...joined, timezone: "UTC" }) }, 400],
  ] as const) assert.equal((await handler({ ...request(), ...extra } as APIGatewayProxyEventV2)).statusCode, status);
});
test("conflicts and unavailable storage reveal no stored data or SDK details", async () => {
  let failures = 0;
  for (const [error, status] of [[new EnrollmentConflict(), 409], [new Error("private SDK data"), 503]] as const) {
    const result = await createChallengeEventHandler({ write: async () => { throw error; }, now: () => new Date(), reportFailure: () => { failures++; } })(request());
    assert.equal(result.statusCode, status); assert.doesNotMatch(result.body!, /private SDK data/);
  }
  assert.equal(failures, 1);
});
test("join atomically inserts a write-once event and adds one enrollment to its version", async () => {
  const writer = createChallengeEventWriter(client(async command => {
    assert.ok(command instanceof TransactWriteItemsCommand);
    const [put, update] = command.input.TransactItems!;
    assert.equal(command.input.TransactItems!.length, 2);
    assert.equal(put!.Put!.TableName, "events"); assert.equal(put!.Put!.ConditionExpression, "attribute_not_exists(enrollmentId)");
    assert.equal(put!.Put!.Item!.eventKey!.S, "joined");
    assert.deepEqual(put!.Put!.Item!.milestoneDays, { L: [1, 10, 20, 30].map(day => ({ N: String(day) })) });
    assert.equal(update!.Update!.TableName, "metrics"); assert.deepEqual(update!.Update!.Key, { challengeVersion: { S: "wall-sit-30#1" } });
    assert.equal(update!.Update!.ExpressionAttributeNames!["#counter"], "joins"); assert.equal(update!.Update!.ExpressionAttributeValues![":one"]!.N, "1");
    assert.match(update!.Update!.UpdateExpression!, /ADD #counter :one/);
    for (const write of command.input.TransactItems!) assert.equal((write.Put ?? write.Update)!.ReturnValuesOnConditionCheckFailure, "NONE");
    return {};
  }), "events", "metrics");
  await writer(joined, "2026-12-06T12:00:01.000Z");
});
test("milestones require a matching prior join and declared badge day in the same transaction", async () => {
  await createChallengeEventWriter(client(async command => {
    const [put, check, update] = command.input.TransactItems;
    assert.equal(put.Put.Item.eventKey.S, "milestone#1"); assert.equal(check.ConditionCheck.TableName, "events");
    assert.deepEqual(check.ConditionCheck.Key, { enrollmentId: { S: joined.enrollmentId }, eventKey: { S: "joined" } });
    assert.equal(check.ConditionCheck.ConditionExpression, "challengeVersion = :version AND contains(milestoneDays, :day) AND occurredAt <= :occurredAt");
    assert.equal(check.ConditionCheck.ExpressionAttributeValues[":version"].S, "wall-sit-30#1");
    assert.equal(check.ConditionCheck.ExpressionAttributeValues[":day"].N, "1");
    assert.equal(update.Update.ExpressionAttributeNames["#counter"], "milestone_1"); return {};
  }), "events", "metrics")(milestone, "2026-12-06T12:00:20.000Z");
});
test("uncertain retries after commit never increment again, while missing join and storage failures propagate", async () => {
  for (const event of [joined, milestone]) {
    let calls = 0, increments = 0; const seen = new Set<string>();
    const write = createChallengeEventWriter(client(async () => {
      calls++; const key = eventId(event);
      if (seen.has(key)) throw cancellation("ConditionalCheckFailed", "None", "None");
      seen.add(key); increments++; throw new Error("response lost after atomic commit");
    }), "events", "metrics");
    await assert.rejects(write(event, "now")); await write(event, "later"); await write(event, "later");
    assert.equal(calls, 3); assert.equal(increments, 1);
  }
  await assert.rejects(createChallengeEventWriter(client(async () => { throw cancellation("None", "ConditionalCheckFailed", "None"); }), "events", "metrics")(milestone, "now"), EnrollmentConflict);
  for (const failure of [cancellation("TransactionConflict", "None"), cancellation("None", "ProvisionedThroughputExceeded"), new Error("outage")]) {
    await assert.rejects(createChallengeEventWriter(client(async () => { throw failure; }), "events", "metrics")(joined, "now"), error => error === failure);
  }
});
test("event bundle cold-starts and validates before reaching AWS", async () => {
  process.env.CHALLENGE_EVENTS_TABLE_NAME = "packaging-events"; process.env.CHALLENGE_METRICS_TABLE_NAME = "packaging-metrics";
  const handler = createRequire(import.meta.url)("../challenge-event-lambda/index.js").handler;
  assert.equal((await handler(request({}))).statusCode, 400);
});
