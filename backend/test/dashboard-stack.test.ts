import assert from "node:assert/strict";
import { test } from "node:test";
import { App } from "aws-cdk-lib";
import { Template, Match } from "aws-cdk-lib/assertions";
import { DashboardStack } from "../lib/dashboard-stack.js";
const stack = new DashboardStack(new App(), "TempoFeatureRequests-test-Dashboard", { tableName: "TempoFeatureRequests-test-existing", stage: "dev" });
const template = Template.fromStack(stack);
test("dashboard imports the existing table and creates no replacement data resources", () => {
  template.resourceCountIs("AWS::DynamoDB::Table", 0);
  template.resourceCountIs("AWS::Lambda::Function", 2);
  template.resourceCountIs("AWS::ApiGatewayV2::Api", 1);
});
test("closed Cognito pool requires authenticator MFA and retains identity data", () => {
  template.hasResource("AWS::Cognito::UserPool", { DeletionPolicy: "Retain", Properties: Match.objectLike({
    AdminCreateUserConfig: { AllowAdminCreateUserOnly: true }, MfaConfiguration: "ON", EnabledMfas: ["SOFTWARE_TOKEN_MFA"], DeletionProtection: "ACTIVE",
    AccountRecoverySetting: { RecoveryMechanisms: [{ Name: "admin_only", Priority: 1 }] },
  }) });
  template.hasResourceProperties("AWS::Cognito::UserPoolGroup", { GroupName: "TempoOwners" });
  template.hasResourceProperties("AWS::Cognito::UserPoolClient", { GenerateSecret: false, AllowedOAuthFlows: ["code"], AllowedOAuthScopes: ["openid"], EnableTokenRevocation: true, AccessTokenValidity: 10 });
});
test("every admin route requires the pool JWT and OAuth access-token scope", () => {
  const routes = Object.values(template.findResources("AWS::ApiGatewayV2::Route")) as any[];
  const admin = routes.filter((r) => r.Properties.RouteKey.includes("/admin/"));
  assert.equal(admin.length, 2);
  for (const route of admin) { assert.equal(route.Properties.AuthorizationType, "JWT"); assert.deepEqual(route.Properties.AuthorizationScopes, ["openid"]); assert.ok(route.Properties.AuthorizerId); }
  for (const route of routes.filter((r) => !r.Properties.RouteKey.includes("/admin/"))) assert.equal(route.Properties.AuthorizationType, "NONE");
  template.hasResourceProperties("AWS::ApiGatewayV2::Authorizer", { AuthorizerType: "JWT", IdentitySource: ["$request.header.Authorization"] });
});
test("exercise artwork GET route targets the website integration, without a public data route", () => {
  const routes = Object.values(template.findResources("AWS::ApiGatewayV2::Route")) as any[];
  const root = routes.find(r => r.Properties.RouteKey === "GET /");
  const icons = routes.find(r => r.Properties.RouteKey === "GET /icons/{icon}");
  assert.ok(icons);
  assert.equal(icons.Properties.AuthorizationType, "NONE");
  assert.deepEqual(icons.Properties.Target, root.Properties.Target);
  const sprite = routes.find(r => r.Properties.RouteKey === "GET /exercise-icons.svg");
  assert.ok(sprite);
  assert.equal(sprite.Properties.AuthorizationType, "NONE");
  assert.deepEqual(sprite.Properties.Target, root.Properties.Target);
  assert.equal(routes.some(r => r.Properties.RouteKey === "ANY /{proxy+}"), false);
});
test("public information routes share only the website integration and keep contact out of outputs", () => {
  const routes = Object.values(template.findResources("AWS::ApiGatewayV2::Route")) as any[];
  const root = routes.find(r => r.Properties.RouteKey === "GET /");
  for (const path of ["/tempo", "/tempo/index.html", "/tempo/privacy.html", "/tempo/support.html", "/tempo/style.css", "/tempo/assets/{asset}"]) {
    const route = routes.find(r => r.Properties.RouteKey === `GET ${path}`);
    assert.ok(route, path);
    assert.equal(route.Properties.AuthorizationType, "NONE");
    assert.deepEqual(route.Properties.Target, root.Properties.Target);
  }
  const json = template.toJSON();
  assert.equal(json.Parameters.PublicSupportContact.NoEcho, true);
  assert.equal(json.Parameters.PublicAppStoreURL.Default, "");
  assert.doesNotMatch(JSON.stringify(json.Outputs), /PublicSupportContact/);
  assert.ok(json.Outputs.PublicSiteUrl);
});
test("only the admin function can scan and update, and both runtime roles have a boundary", () => {
  const statements = Object.values(template.findResources("AWS::IAM::Policy")).flatMap((r: any) => r.Properties.PolicyDocument.Statement);
  const data = statements.filter((s: any) => JSON.stringify(s.Action).includes("dynamodb:"));
  assert.equal(data.length, 1); assert.deepEqual(data[0].Action, ["dynamodb:Scan", "dynamodb:UpdateItem"]);
  assert.ok(JSON.stringify(data[0].Resource).includes("table/TempoFeatureRequests-test-existing"));
  for (const role of Object.values(template.findResources("AWS::IAM::Role")) as any[]) assert.ok(JSON.stringify(role.Properties.PermissionsBoundary).includes("TempoFeedbackDeploymentBoundary"));
  const all = JSON.stringify(statements); assert.equal(all.includes("cognito-idp:"), false); assert.equal(all.includes("dynamodb:DeleteItem"), false);
});

test("challenge publishing imports a separate table and keeps every new route owner-authorized", () => {
  const challengeTemplate = Template.fromStack(new DashboardStack(new App(), "TempoFeatureRequests-test-ChallengesDashboard", {
    tableName: "TempoFeatureRequests-test-existing", challengeTableName: "TempoFeatureRequests-test-catalog", stage: "dev",
  }));
  challengeTemplate.resourceCountIs("AWS::DynamoDB::Table", 0);
  challengeTemplate.resourceCountIs("AWS::Lambda::Function", 4);
  for (const route of Object.values(challengeTemplate.findResources("AWS::ApiGatewayV2::Route")) as any[]) {
    if (route.Properties.RouteKey.includes("/admin/")) {
      assert.equal(route.Properties.AuthorizationType, "JWT");
      assert.deepEqual(route.Properties.AuthorizationScopes, ["openid"]);
    }
  }
  const functions = Object.values(challengeTemplate.findResources("AWS::Lambda::Function")) as any[];
  const roleId = functions.find(f => f.Properties.Environment?.Variables?.CHALLENGES_TABLE_NAME).Properties.Role["Fn::GetAtt"][0];
  const policies = (Object.values(challengeTemplate.findResources("AWS::IAM::Policy")) as any[])
    .filter(p => p.Properties.Roles.some((r: any) => r.Ref === roleId));
  const data = policies.flatMap(p => p.Properties.PolicyDocument.Statement).filter(s => JSON.stringify(s.Action).includes("dynamodb:"));
  assert.equal(data.length, 2);
  assert.deepEqual(data.map(s => s.Action), ["dynamodb:GetItem", "dynamodb:PutItem"]);
  for (const statement of data) assert.ok(JSON.stringify(statement.Resource).includes("table/TempoFeatureRequests-test-catalog"));
  assert.deepEqual(data[0].Condition, { "ForAllValues:StringEquals": { "dynamodb:LeadingKeys": ["owner"] } });
  assert.deepEqual(data[1].Condition, { "ForAllValues:StringEquals": { "dynamodb:LeadingKeys": ["owner", "published"] } });
  for (const f of functions.filter(f => f.Properties.Environment?.Variables?.AUTH_ORIGIN)) assert.equal(f.Properties.Environment.Variables.CHALLENGES_ENABLED, "true");
});

test("routine publishing is owner-only and limited to its own catalog keys", () => {
  const template = Template.fromStack(new DashboardStack(new App(), "TempoFeatureRequests-test-RoutinesDashboard", {
    tableName: "TempoFeatureRequests-test-existing", challengeTableName: "TempoFeatureRequests-test-catalog", stage: "dev",
  }));
  for (const key of ["GET /admin/routines", "PUT /admin/routines/{routineId}"]) {
    template.hasResourceProperties("AWS::ApiGatewayV2::Route", { RouteKey: key, AuthorizationType: "JWT", AuthorizationScopes: ["openid"] });
  }
  const functions = Object.values(template.findResources("AWS::Lambda::Function")) as any[];
  const roleId = functions.find(f => f.Properties.Environment?.Variables?.ROUTINES_TABLE_NAME).Properties.Role["Fn::GetAtt"][0];
  const data = (Object.values(template.findResources("AWS::IAM::Policy")) as any[])
    .filter(p => p.Properties.Roles.some((r: any) => r.Ref === roleId))
    .flatMap(p => p.Properties.PolicyDocument.Statement).filter((s: any) => JSON.stringify(s.Action).includes("dynamodb:"));
  assert.deepEqual(data.map((s: any) => s.Action), ["dynamodb:GetItem", "dynamodb:PutItem"]);
  assert.deepEqual(data[0].Condition, { "ForAllValues:StringEquals": { "dynamodb:LeadingKeys": ["routines-owner"] } });
  assert.deepEqual(data[1].Condition, { "ForAllValues:StringEquals": { "dynamodb:LeadingKeys": ["routines-owner", "routines-published"] } });
  for (const statement of data) assert.ok(JSON.stringify(statement.Resource).includes("table/TempoFeatureRequests-test-catalog"));
  // Without the catalog table, no routine feature or function exists.
  const plain = Template.fromStack(new DashboardStack(new App(), "TempoFeatureRequests-test-NoRoutines", { tableName: "TempoFeatureRequests-test-existing", stage: "dev" }));
  assert.equal(Object.values(plain.findResources("AWS::Lambda::Function")).some((f: any) => f.Properties.Environment?.Variables?.ROUTINES_TABLE_NAME), false);
});
