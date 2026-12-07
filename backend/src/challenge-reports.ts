import { ScanCommand, type AttributeValue, type DynamoDBClient } from "@aws-sdk/client-dynamodb";
import type { APIGatewayProxyEventV2WithJWTAuthorizer } from "aws-lambda";
import { isOwner } from "./admin.js";
import { jsonResponse } from "./challenge-events.js";
export interface ChallengeReport { challengeVersion: string; challengeId: string; challengeRevision: number; joins: number; milestones: Record<string, number> }
export interface ReportPage { items: ChallengeReport[]; nextCursor?: string }
export const validReportCursor = (value: string) => /^[a-z0-9-]{1,80}#[1-9][0-9]{0,9}$/.test(value) && Number(value.split("#")[1]) <= 2_147_483_647;
const count = (value: AttributeValue | undefined): number => {
  const number = Number(value?.N ?? "0");
  if (!Number.isSafeInteger(number) || number < 0) throw new Error("Invalid report count.");
  return number;
};
export function createChallengeReportReader(client: Pick<DynamoDBClient, "send">, table: string) {
  return async (cursor?: string): Promise<ReportPage> => {
    const result = await client.send(new ScanCommand({ TableName: table, Limit: 50, ConsistentRead: true,
      ...(cursor ? { ExclusiveStartKey: { challengeVersion: { S: cursor } } } : {}) }));
    const items = (result.Items ?? []).map(item => {
      const version = item.challengeVersion?.S ?? "", id = item.challengeId?.S ?? "", revision = count(item.challengeRevision);
      if (!validReportCursor(version) || version !== `${id}#${revision}`) throw new Error("Invalid report version.");
      const milestones: Record<string, number> = {};
      for (const [key, value] of Object.entries(item)) if (/^milestone_[1-9][0-9]{0,2}$/.test(key) && Number(key.slice(10)) <= 366) milestones[key.slice(10)] = count(value);
      // Explicit allowlist: never expose raw event records or unexpected attributes.
      return { challengeVersion: version, challengeId: id, challengeRevision: revision, joins: count(item.joins), milestones };
    });
    const cursorValue = result.LastEvaluatedKey?.challengeVersion?.S;
    if (cursorValue && !validReportCursor(cursorValue)) throw new Error("Invalid stored cursor.");
    return { items, ...(cursorValue ? { nextCursor: cursorValue } : {}) };
  };
}
export function createChallengeReportsHandler(deps: { read: (cursor?: string) => Promise<ReportPage>; reportFailure: () => void }) {
  return async (event: APIGatewayProxyEventV2WithJWTAuthorizer) => {
    if (!isOwner(event.requestContext.authorizer?.jwt?.claims)) return jsonResponse(403, { error: "Owner access required." });
    if (event.rawPath !== "/admin/challenge-reports" || event.requestContext.http.method !== "GET") return jsonResponse(404, { error: "Endpoint not found." });
    const query = event.queryStringParameters ?? {}, cursor = query.cursor;
    if (Object.keys(query).some(k => k !== "cursor") || (cursor !== undefined && !validReportCursor(cursor))) return jsonResponse(400, { error: "Invalid report cursor." });
    try { return jsonResponse(200, await deps.read(cursor)); }
    catch { deps.reportFailure(); return jsonResponse(503, { error: "Reports are temporarily unavailable." }); }
  };
}
