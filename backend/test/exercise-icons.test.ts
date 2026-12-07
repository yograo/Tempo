import assert from "node:assert/strict";
import { test } from "node:test";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { exerciseIcons, exerciseIconGroups, matchesExerciseIcon, icons, parseChallengeInput, buildChallenge } from "../src/challenge-model.js";
const require = createRequire(import.meta.url);

test("expanded library has unique stable IDs and searches common exercise terms", () => {
  assert.equal(exerciseIcons.length, 48); assert.equal(icons.length, 60);
  assert.equal(new Set(icons).size, 60);
  for (const icon of exerciseIcons) { assert.ok(exerciseIconGroups.includes(icon.group)); assert.match(icon.id, /^[a-zA-Z]{1,40}$/); }
  const find = (query: string) => exerciseIcons.filter(icon => matchesExerciseIcon(icon, query)).map(icon => icon.id);
  assert.ok(find("PULL-UP").includes("pullUp"));
  assert.ok(find("dumbbell").includes("bicepsCurl"));
  assert.ok(find("child's pose").includes("childPose"));
  assert.ok(find("abs").includes("bicycleCrunch"));
  assert.equal(find("  ").length, 48);
  assert.deepEqual(find("NoSuchExercise"), []);
});

test("every exercise icon can be published without changing the challenge schedule", () => {
  for (const icon of icons) {
    const input = parseChallengeInput({ name: "Daily hold", exerciseName: "Hold", summary: "A little every day.", icon,
      days: 30, startSeconds: 10, maximumSeconds: 60, stepSeconds: 5, plateauDays: 10, badgeDays: [1, 10, 20, 30] });
    const challenge = buildChallenge("daily-hold", 2, input);
    assert.equal(challenge.icon, icon);
    assert.deepEqual(challenge.daySeconds.slice(20), Array(10).fill(60));
  }
});

test("app, widget and dashboard share identical bundled exercise artwork", () => {
  for (const icon of exerciseIcons) {
    const asset = `../Shared/ExerciseIcons.xcassets/exercise-${icon.id}.imageset/`;
    assert.equal(readFileSync(`${asset}icon.svg`, "utf8"), readFileSync(`dashboard/icons/${icon.id}.svg`, "utf8"));
    const contents = JSON.parse(readFileSync(`${asset}Contents.json`, "utf8"));
    assert.equal(contents.properties["template-rendering-intent"], "template");
    assert.equal(contents.properties["preserves-vector-representation"], true);
  }
});

test("website serves only allowlisted icon assets with restrictive headers", async () => {
  process.env.AUTH_ORIGIN = "https://tempo-test.auth.us-east-2.amazoncognito.com";
  process.env.CLIENT_ID = "test-client";
  const site = require("../site-lambda/index.js");
  const sprite = await site.handler({ rawPath: "/exercise-icons.svg", requestContext: { http: { method: "GET" } } });
  assert.equal(sprite.statusCode, 200); assert.equal(sprite.headers["content-type"], "image/svg+xml");
  for (const icon of exerciseIcons) assert.ok(sprite.body.includes(`id="${icon.id}"`));
  assert.doesNotMatch(sprite.body, /<script|href=|onload=/);
  for (const icon of exerciseIcons) {
    const response = await site.handler({ rawPath: `/icons/${icon.id}.svg`, requestContext: { http: { method: "GET" } } });
    assert.equal(response.statusCode, 200);
    assert.equal(response.headers["content-type"], "image/svg+xml");
    assert.equal(response.headers["x-content-type-options"], "nosniff");
    assert.match(response.body, /<svg/);
    assert.doesNotMatch(response.body, /<script|href=|onload=/);
  }
  for (const rawPath of ["/icons/unknown.svg", "/icons/../app.js", "/icons/%2e%2e/app.js"]) {
    assert.equal((await site.handler({ rawPath, requestContext: { http: { method: "GET" } } })).statusCode, 404);
  }
});
