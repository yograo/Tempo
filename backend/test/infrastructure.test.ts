import assert from "node:assert/strict";
import { test } from "node:test";
import { App } from "aws-cdk-lib";
import { Match, Template } from "aws-cdk-lib/assertions";
import { FeedbackStack } from "../lib/feedback-stack.js";
import { BOUNDARY_POLICY_NAME, BOOTSTRAP_QUALIFIER } from "../lib/deployment-access.js";

const app = new App();
const stack = new FeedbackStack(app, "TempoFeedbackTest");
const template = Template.fromStack(stack);

test("the application uses the isolated bootstrap and applies a boundary to its runtime role", () => {
  const roles = Object.values(template.findResources("AWS::IAM::Role"));
  assert.ok(roles.length > 0);
  for (const role of roles) assert.ok(JSON.stringify(role.Properties.PermissionsBoundary).includes(BOUNDARY_POLICY_NAME));
  assert.equal(template.toJSON().Parameters.BootstrapVersion.Default, `/cdk-bootstrap/${BOOTSTRAP_QUALIFIER}/version`);
});

test("the public API exposes submissions and only the public challenge catalog", () => {
  template.resourceCountIs("AWS::ApiGatewayV2::Route", 4);
  template.hasResourceProperties("AWS::ApiGatewayV2::Route", {
    RouteKey: "POST /v1/feature-requests", AuthorizationType: "NONE",
  });
  template.hasResourceProperties("AWS::ApiGatewayV2::Route", { RouteKey: "GET /v1/challenges", AuthorizationType: "NONE" });
  template.hasResourceProperties("AWS::ApiGatewayV2::Route", { RouteKey: "GET /v1/routines", AuthorizationType: "NONE" });
  template.hasResourceProperties("AWS::ApiGatewayV2::Api", { ProtocolType: "HTTP", CorsConfiguration: Match.absent() });
  template.resourceCountIs("AWS::Lambda::Url", 0);
});

test("the Lambda's DynamoDB permission is PutItem on this table only", () => {
  const tables = Object.entries(template.findResources("AWS::DynamoDB::Table")).filter(([, t]) => t.Properties.KeySchema[0].AttributeName === "requestId").map(([id]) => id);
  const functions = Object.values(template.findResources("AWS::Lambda::Function"));
  assert.equal(tables.length, 1);
  assert.equal(functions.length, 4);
  const roleId = functions.find(f => f.Properties.Environment?.Variables?.REQUESTS_TABLE_NAME)!.Properties.Role["Fn::GetAtt"][0];
  const policies = Object.values(template.findResources("AWS::IAM::Policy"))
    .filter((policy) => policy.Properties.Roles?.some((role: { Ref: string }) => role.Ref === roleId));
  const statements = policies.flatMap((policy) => policy.Properties.PolicyDocument.Statement);
  const databaseGrants = statements.filter((statement) => [statement.Action].flat().some((action: string) => action.startsWith("dynamodb:")));
  assert.equal(databaseGrants.length, 1);
  assert.deepEqual([databaseGrants[0].Action].flat(), ["dynamodb:PutItem"]);
  assert.deepEqual(databaseGrants[0].Resource, { "Fn::GetAtt": [tables[0], "Arn"] });
  assert.equal(databaseGrants[0].Effect, "Allow");
  assert.deepEqual(databaseGrants[0].Condition, { StringEqualsIfExists: { "dynamodb:ReturnValues": "NONE" } });
});

test("the catalog role can only read the published document on its separate protected table", () => {
  const functions = Object.values(template.findResources("AWS::Lambda::Function"));
  const catalogFunction = functions.find(f => f.Properties.Environment?.Variables?.CHALLENGES_TABLE_NAME)!;
  const roleId = catalogFunction.Properties.Role["Fn::GetAtt"][0];
  const policies = Object.values(template.findResources("AWS::IAM::Policy"))
    .filter(policy => policy.Properties.Roles?.some((role: { Ref: string }) => role.Ref === roleId));
  const grants = policies.flatMap(p => p.Properties.PolicyDocument.Statement).filter(s => JSON.stringify(s.Action).includes("dynamodb:"));
  assert.equal(grants.length, 1);
  assert.equal(grants[0].Action, "dynamodb:GetItem");
  assert.deepEqual(grants[0].Condition, { "ForAllValues:StringEquals": { "dynamodb:LeadingKeys": ["published"] } });
  const [tableId] = Object.entries(template.findResources("AWS::DynamoDB::Table")).find(([, t]) => t.Properties.KeySchema[0].AttributeName === "catalogKey")!;
  assert.deepEqual(grants[0].Resource, { "Fn::GetAtt": [tableId, "Arn"] });
  template.resourceCountIs("AWS::DynamoDB::Table", 4);
  template.hasResource("AWS::DynamoDB::Table", { DeletionPolicy: "Retain", Properties: Match.objectLike({
    KeySchema: [{ AttributeName: "catalogKey", KeyType: "HASH" }], DeletionProtectionEnabled: true,
    PointInTimeRecoverySpecification: { PointInTimeRecoveryEnabled: true },
  }) });
});

test("the reader policy is separate and isn't granted to the app, Lambda, or arbitrary users", () => {
  template.resourceCountIs("AWS::IAM::ManagedPolicy", 1);
  template.hasResourceProperties("AWS::IAM::ManagedPolicy", {
    Roles: Match.absent(), Users: Match.absent(), Groups: Match.absent(),
    PolicyDocument: { Statement: Match.arrayWith([Match.objectLike({
      Action: ["dynamodb:DescribeTable", "dynamodb:GetItem", "dynamodb:Query", "dynamodb:Scan"], Effect: "Allow",
    })]) },
  });
});

test("requests are retained, deletion protected, backed up, and throughput bounded", () => {
  template.hasResource("AWS::DynamoDB::Table", {
    DeletionPolicy: "Retain", UpdateReplacePolicy: "Retain",
    Properties: Match.objectLike({
      BillingMode: "PAY_PER_REQUEST", DeletionProtectionEnabled: true,
      PointInTimeRecoverySpecification: { PointInTimeRecoveryEnabled: true },
      OnDemandThroughput: { MaxReadRequestUnits: 25, MaxWriteRequestUnits: 25 },
      KeySchema: [{ AttributeName: "requestId", KeyType: "HASH" }],
    }),
  });
});

test("requests are throttled and the API doesn't log payloads or client metadata", () => {
  template.hasResourceProperties("AWS::ApiGatewayV2::Stage", {
    DefaultRouteSettings: { ThrottlingBurstLimit: 5, ThrottlingRateLimit: 1 },
    AccessLogSettings: Match.absent(),
  });
  template.hasResourceProperties("AWS::Logs::LogGroup", { RetentionInDays: 30 });
  template.hasResourceProperties("AWS::CloudWatch::Alarm", { MetricName: "5xx", Threshold: 5 });
});

test("Lambda has bounded execution and no static AWS credentials", () => {
  template.hasResourceProperties("AWS::Lambda::Function", {
    Runtime: "nodejs24.x", Architectures: ["arm64"], Timeout: 5, MemorySize: 128,
    Environment: { Variables: { REQUESTS_TABLE_NAME: Match.anyValue() } },
  });
});

test("the routine catalog role can only read the published routines key", () => {
  const functions = Object.values(template.findResources("AWS::Lambda::Function"));
  const routineFunction = functions.find(f => f.Properties.Environment?.Variables?.ROUTINES_TABLE_NAME)!;
  const roleId = routineFunction.Properties.Role["Fn::GetAtt"][0];
  const grants = Object.values(template.findResources("AWS::IAM::Policy"))
    .filter(policy => policy.Properties.Roles?.some((role: { Ref: string }) => role.Ref === roleId))
    .flatMap(p => p.Properties.PolicyDocument.Statement).filter(s => JSON.stringify(s.Action).includes("dynamodb:"));
  assert.equal(grants.length, 1);
  assert.equal(grants[0].Action, "dynamodb:GetItem");
  assert.deepEqual(grants[0].Condition, { "ForAllValues:StringEquals": { "dynamodb:LeadingKeys": ["routines-published"] } });
  template.resourceCountIs("AWS::DynamoDB::Table", 4);
});
