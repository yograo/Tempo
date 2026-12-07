import assert from "node:assert/strict";
import { test } from "node:test";
import { App } from "aws-cdk-lib";
import { Template } from "aws-cdk-lib/assertions";
import { FeedbackStack } from "../lib/feedback-stack.js";
import { DashboardStack } from "../lib/dashboard-stack.js";
function dataGrants(template: Template, environment: string) {
  const fn = Object.values(template.findResources("AWS::Lambda::Function")).find(f => f.Properties.Environment?.Variables?.[environment]);
  assert.ok(fn); const role = fn.Properties.Role["Fn::GetAtt"][0];
  return Object.values(template.findResources("AWS::IAM::Policy")).filter(p => p.Properties.Roles.some((r: any) => r.Ref === role))
    .flatMap(p => p.Properties.PolicyDocument.Statement).filter(s => JSON.stringify(s.Action).includes("dynamodb:"));
}
test("reporting writer has only scoped transactional writes/checks and cannot return old data", () => {
  const template = Template.fromStack(new FeedbackStack(new App(), "TempoReportingTest"));
  const grants = dataGrants(template, "CHALLENGE_EVENTS_TABLE_NAME");
  assert.equal(grants.length, 2);
  assert.deepEqual(grants[0].Action, ["dynamodb:PutItem", "dynamodb:ConditionCheckItem"]);
  assert.equal(grants[1].Action, "dynamodb:UpdateItem");
  for (const grant of grants) assert.deepEqual(grant.Condition, { StringEqualsIfExists: { "dynamodb:ReturnValues": "NONE" } });
  const tables = template.findResources("AWS::DynamoDB::Table");
  const events = Object.keys(tables).find(id => id.startsWith("ChallengeEvents"));
  const metrics = Object.keys(tables).find(id => id.startsWith("ChallengeMetrics"));
  assert.deepEqual(grants[0].Resource, { "Fn::GetAtt": [events, "Arn"] }); assert.deepEqual(grants[1].Resource, { "Fn::GetAtt": [metrics, "Arn"] });
  for (const id of [events!, metrics!]) {
    const table = tables[id]!; assert.equal(table.DeletionPolicy, "Retain"); assert.equal(table.Properties.DeletionProtectionEnabled, true);
    assert.equal(table.Properties.PointInTimeRecoverySpecification.PointInTimeRecoveryEnabled, true);
    assert.deepEqual(table.Properties.OnDemandThroughput, { MaxReadRequestUnits: 25, MaxWriteRequestUnits: 25 });
    assert.equal(table.Properties.TimeToLiveSpecification, undefined); // Dedup records must outlive delayed retries.
  }
  template.hasResourceProperties("AWS::ApiGatewayV2::Route", { RouteKey: "POST /v1/challenge-events", AuthorizationType: "NONE" });
});
test("owner reports can scan only aggregates, all existing data/auth resources remain isolated", () => {
  const template = Template.fromStack(new DashboardStack(new App(), "TempoFeatureRequests-test-Reporting", {
    tableName: "TempoFeatureRequests-test-requests", challengeTableName: "TempoFeatureRequests-test-catalog",
    metricsTableName: "TempoFeatureRequests-test-metrics", stage: "dev",
  }));
  template.resourceCountIs("AWS::DynamoDB::Table", 0);
  const grants = dataGrants(template, "CHALLENGE_METRICS_TABLE_NAME");
  assert.equal(grants.length, 1); assert.equal(grants[0].Action, "dynamodb:Scan");
  assert.match(JSON.stringify(grants[0].Resource), /table\/TempoFeatureRequests-test-metrics/);
  template.hasResourceProperties("AWS::ApiGatewayV2::Route", { RouteKey: "GET /admin/challenge-reports", AuthorizationType: "JWT", AuthorizationScopes: ["openid"] });
  assert.equal(dataGrants(template, "AUTH_ORIGIN").length, 0);
  assert.deepEqual(dataGrants(template, "REQUESTS_TABLE_NAME")[0].Action, ["dynamodb:Scan", "dynamodb:UpdateItem"]);
  for (const role of Object.values(template.findResources("AWS::IAM::Role"))) assert.match(JSON.stringify(role.Properties.PermissionsBoundary), /TempoFeedbackDeploymentBoundary/);
});
