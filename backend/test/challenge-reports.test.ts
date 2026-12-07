import assert from "node:assert/strict";
import { test } from "node:test";
import { createRequire } from "node:module";
import type { APIGatewayProxyEventV2WithJWTAuthorizer } from "aws-lambda";
import { ScanCommand, type DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { createChallengeReportReader, createChallengeReportsHandler } from "../src/challenge-reports.js";
const request = (claims: Record<string, string> = { sub: "test-owner", token_use: "access", "cognito:groups": "[TempoOwners]" }) => ({ rawPath: "/admin/challenge-reports",
  requestContext: { http: { method: "GET" }, authorizer: { jwt: { claims: { sub: "test-owner", ...claims } } } } }) as unknown as APIGatewayProxyEventV2WithJWTAuthorizer;
const client = (send: (command: any) => Promise<any>) => ({ send }) as unknown as Pick<DynamoDBClient, "send">;
test("reports require exact owner group and access-token claims before storage", async () => {
  const handler = createChallengeReportsHandler({ read: async () => assert.fail(), reportFailure: () => assert.fail() });
  for (const claims of [{}, { token_use: "id", "cognito:groups": "[TempoOwners]" }, { token_use: "access", "cognito:groups": "[NotTempoOwners]" }]) assert.equal((await handler(request(claims))).statusCode, 403);
});
test("owner reports validate cursor and route, return only aggregate page", async () => {
  const handler = createChallengeReportsHandler({ read: async cursor => { assert.equal(cursor, "wall-sit-30#1"); return { items: [] }; }, reportFailure: () => assert.fail() });
  assert.equal((await handler({ ...request(), queryStringParameters: { cursor: "wall-sit-30#1" } })).statusCode, 200);
  for (const cursor of ["", "id#0", "id#2147483648", "id#1/secret", "id#01"]) assert.equal((await handler({ ...request(), queryStringParameters: { cursor } })).statusCode, 400);
  assert.equal((await handler({ ...request(), rawPath: "/admin/other" })).statusCode, 404);
  assert.equal((await handler({ ...request(), queryStringParameters: { enrollmentId: "private" } })).statusCode, 400);
});
test("bounded report scans return allowlisted aggregate fields and opaque version cursor", async () => {
  const read = createChallengeReportReader(client(async command => {
    assert.ok(command instanceof ScanCommand); assert.equal(command.input.TableName, "metrics"); assert.equal(command.input.Limit, 50); assert.equal(command.input.ConsistentRead, true);
    assert.deepEqual(command.input.ExclusiveStartKey, { challengeVersion: { S: "plank-30#1" } });
    return { Items: [{ challengeVersion: { S: "wall-sit-30#1" }, challengeId: { S: "wall-sit-30" }, challengeRevision: { N: "1" }, joins: { N: "5" }, milestone_1: { N: "4" }, milestone_15: { N: "2" }, enrollmentId: { S: "never-return" } }], LastEvaluatedKey: { challengeVersion: { S: "wall-sit-30#1" } } };
  }), "metrics");
  assert.deepEqual(await read("plank-30#1"), { items: [{ challengeVersion: "wall-sit-30#1", challengeId: "wall-sit-30", challengeRevision: 1, joins: 5, milestones: { 1: 4, 15: 2 } }], nextCursor: "wall-sit-30#1" });
});
test("corrupt counts and storage errors fail closed without logging data", async () => {
  const bad = createChallengeReportReader(client(async () => ({ Items: [{ challengeVersion: { S: "id#1" }, challengeId: { S: "id" }, challengeRevision: { N: "1" }, joins: { N: "-1" } }] })), "metrics");
  let failures = 0;
  const result = await createChallengeReportsHandler({ read: bad, reportFailure: () => { failures++; } })(request());
  assert.equal(result.statusCode, 503); assert.equal(failures, 1); assert.doesNotMatch(result.body!, /Invalid report count/);
});
test("reports bundle rejects anonymous callers without accessing AWS", async () => {
  process.env.CHALLENGE_METRICS_TABLE_NAME = "packaging-metrics";
  const handler = createRequire(import.meta.url)("../challenge-report-lambda/index.js").handler;
  assert.equal((await handler(request({}))).statusCode, 403);
});
