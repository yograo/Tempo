import assert from "node:assert/strict";
import { test } from "node:test";
import { mergeReports, reportTotals } from "../dashboard/reports.js";
test("overlapping report pages never add a version twice and updated counts replace earlier counts", () => {
  const row = { challengeVersion: "wall-sit-30#1", challengeId: "wall-sit-30", challengeRevision: 1, joins: 10, milestones: { 1: 8, 10: 4 } };
  const result = mergeReports([row], [{ ...row, joins: 11 }, { ...row, challengeVersion: "wall-sit-30#2", challengeRevision: 2, joins: 2, milestones: { 1: 1 } }]);
  assert.equal(result.length, 2); assert.equal(result[0].challengeRevision, 2);
  assert.deepEqual(reportTotals(result), { joins: 13, milestones: 13 });
  assert.deepEqual(reportTotals([]), { joins: 0, milestones: 0 });
});
