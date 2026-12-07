#!/usr/bin/env node
import { App, Tags } from "aws-cdk-lib";
import { DashboardStack } from "../lib/dashboard-stack.js";
import { FeedbackStack } from "../lib/feedback-stack.js";

const app = new App();
const stage: unknown = app.node.tryGetContext("stage") ?? "dev";
if (stage !== "dev" && stage !== "prod") throw new Error("stage must be dev or prod.");

const stack = new FeedbackStack(app, `TempoFeatureRequests-${stage}`, {
  description: "Feature submissions with reply emails for Tempo; private owner review through AWS IAM.",
});
Tags.of(stack).add("Application", "TempoFeatureRequests");
Tags.of(stack).add("Environment", stage);
const dashboardTable: unknown = app.node.tryGetContext("dashboardTable");
const challengeTable: unknown = app.node.tryGetContext("challengeTable");
if (challengeTable !== undefined && (typeof challengeTable !== "string" || !/^TempoFeatureRequests-[A-Za-z0-9_-]+$/.test(challengeTable) || challengeTable === dashboardTable || dashboardTable === undefined)) {
  throw new Error("challengeTable must name a separate existing TempoFeatureRequests catalog table and requires dashboardTable.");
}
const metricsTable: unknown = app.node.tryGetContext("metricsTable");
if (metricsTable !== undefined && (typeof metricsTable !== "string" || !/^TempoFeatureRequests-[A-Za-z0-9_-]+$/.test(metricsTable) ||
    metricsTable === dashboardTable || metricsTable === challengeTable || dashboardTable === undefined)) {
  throw new Error("metricsTable must name a separate existing TempoFeatureRequests metrics table and requires dashboardTable.");
}
if (dashboardTable !== undefined) {
  if (typeof dashboardTable !== "string" || !/^TempoFeatureRequests-[A-Za-z0-9_-]+$/.test(dashboardTable)) {
    throw new Error("dashboardTable must be an existing TempoFeatureRequests table name.");
  }
  const dashboard = new DashboardStack(app, `TempoFeatureRequests-${stage}-Dashboard`, {
    tableName: dashboardTable, stage, ...(typeof metricsTable === "string" ? { metricsTableName: metricsTable } : {}), ...(typeof challengeTable === "string" ? { challengeTableName: challengeTable } : {}),
    description: "Private Tempo owner dashboard with Cognito sign-in and status management.",
  });
  Tags.of(dashboard).add("Application", "TempoFeatureRequests");
  Tags.of(dashboard).add("Environment", stage);
}
app.synth();
