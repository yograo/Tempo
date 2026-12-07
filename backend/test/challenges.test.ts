import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";
import type { APIGatewayProxyEventV2 } from "aws-lambda";
import { catalog, handler, progression, validateCatalog } from "../src/challenges.js";

test("30-day progression starts at 10 seconds and holds 60 only for the last ten days", () => {
  const seconds = progression(30, 10, 60, 10);
  assert.equal(seconds.length, 30);
  assert.equal(seconds[0], 10);
  assert.ok(seconds.slice(0, 20).every(s => s < 60));
  assert.deepEqual(seconds.slice(20), Array(10).fill(60));
  assert.ok(seconds.every((s, i) => i === 0 || s >= seconds[i - 1]!));
  assert.deepEqual(progression(2, 10, 60, 1), [10, 60]);
  for (const args of [[0, 10, 60, 1], [30, 60, 10, 10], [30, 10, 60, 30], [30, 10, 4000, 10], [30.5, 10, 60, 10]]) {
    assert.throws(() => progression(args[0]!, args[1]!, args[2]!, args[3]!));
  }
});

test("all published definitions satisfy the versioned app contract", () => {
  validateCatalog(catalog);
  assert.deepEqual(catalog.challenges.map(c => c.id), ["wall-sit-30", "plank-30"]);
  for (const challenge of catalog.challenges) assert.deepEqual(challenge.badgeDays, [1, 10, 20, 30]);
  const bad = structuredClone(catalog);
  bad.challenges[0]!.daySeconds[1] = 0;
  assert.throws(() => validateCatalog(bad));
  const duplicate = structuredClone(catalog);
  duplicate.challenges.push(duplicate.challenges[0]!);
  assert.throws(() => validateCatalog(duplicate));
});

function event(path = "/v1/challenges", method = "GET") {
  return { rawPath: path, requestContext: { http: { method } } } as APIGatewayProxyEventV2;
}

test("catalog reads need no identity and never expose requests or progress", async () => {
  const response = await handler(event());
  assert.equal(response.statusCode, 200);
  assert.equal(response.headers?.["cache-control"], "public, max-age=300");
  assert.deepEqual(JSON.parse(response.body!), catalog);
  assert.equal((await handler(event("/v1/feature-requests"))).statusCode, 404);
  assert.equal((await handler(event("/v1/challenges", "POST"))).statusCode, 404);
});

test("catalog bundle cold-starts and rejects other routes without accessing AWS", async () => {
  process.env.CHALLENGES_TABLE_NAME = "catalog-packaging-test";
  const require = createRequire(import.meta.url);
  const bundle = require("../challenges-lambda/index.js");
  assert.equal((await bundle.handler(event("/v1/feature-requests"))).statusCode, 404);
});
