import type { APIGatewayProxyEventV2, APIGatewayProxyStructuredResultV2 } from "aws-lambda";

export interface ChallengeEvent {
  enrollmentId: string; challengeId: string; challengeRevision: number;
  kind: "joined" | "milestone"; occurredAt: string;
  challengeDays?: number; milestoneDays?: number[]; day?: number;
}
export class EnrollmentConflict extends Error {}
export const eventId = (event: ChallengeEvent) => `${event.enrollmentId}:${event.kind}${event.kind === "milestone" ? `:${event.day}` : ""}`;
export const challengeVersion = (event: Pick<ChallengeEvent, "challengeId" | "challengeRevision">) => `${event.challengeId}#${event.challengeRevision}`;
const integer = (value: unknown, max: number): value is number => Number.isInteger(value) && (value as number) >= 1 && (value as number) <= max;
export function parseChallengeEvent(value: unknown): ChallengeEvent | undefined {
  if (!value || typeof value !== "object" || Array.isArray(value)) return;
  const data = value as Record<string, unknown>;
  const fields = ["enrollmentId", "challengeId", "challengeRevision", "kind", "occurredAt", ...(data.kind === "joined" ? ["challengeDays", "milestoneDays"] : ["day"])];
  if (Object.keys(data).some(k => !fields.includes(k)) ||
      typeof data.enrollmentId !== "string" || !/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(data.enrollmentId) ||
      typeof data.challengeId !== "string" || !/^[a-z0-9-]{1,80}$/.test(data.challengeId) ||
      !integer(data.challengeRevision, 2_147_483_647) || typeof data.occurredAt !== "string" ||
      !/^20\d{2}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(data.occurredAt)) return;
  const parsed = new Date(data.occurredAt);
  if (!Number.isFinite(parsed.getTime()) || parsed.toISOString() !== data.occurredAt) return;
  if (data.kind === "joined") {
    if (!integer(data.challengeDays, 366) || !Array.isArray(data.milestoneDays) ||
        data.milestoneDays.length > data.challengeDays || new Set(data.milestoneDays).size !== data.milestoneDays.length ||
        !data.milestoneDays.every(d => integer(d, data.challengeDays as number))) return;
  } else if (data.kind !== "milestone" || !integer(data.day, 366)) return;
  return data as unknown as ChallengeEvent;
}
export const jsonResponse = (statusCode: number, body: unknown): APIGatewayProxyStructuredResultV2 => ({ statusCode,
  headers: { "content-type": "application/json", "cache-control": "no-store", "x-content-type-options": "nosniff" }, body: JSON.stringify(body) });
export function createChallengeEventHandler(deps: { write: (event: ChallengeEvent, receivedAt: string) => Promise<void>; now: () => Date; reportFailure: () => void }) {
  return async (request: APIGatewayProxyEventV2) => {
    if (request.rawPath !== "/v1/challenge-events") return jsonResponse(404, { error: "Endpoint not found." });
    if (request.requestContext.http.method !== "POST") return jsonResponse(405, { error: "Use POST." });
    const headers = Object.fromEntries(Object.entries(request.headers).map(([k, v]) => [k.toLowerCase(), v]));
    if (headers["content-type"]?.split(";")[0]?.trim().toLowerCase() !== "application/json" ||
        (headers["content-encoding"] && headers["content-encoding"].toLowerCase() !== "identity")) return jsonResponse(415, { error: "Use uncompressed application/json." });
    if ((request.body ?? "").length > (request.isBase64Encoded ? 10924 : 8192)) return jsonResponse(413, { error: "Event too large." });
    let event: ChallengeEvent | undefined;
    try {
      const bytes = Buffer.from(request.body ?? "", request.isBase64Encoded ? "base64" : "utf8");
      if (bytes.length > 8192) return jsonResponse(413, { error: "Event too large." });
      event = parseChallengeEvent(JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes)));
    } catch { /* Invalid input is not logged. */ }
    if (!event) return jsonResponse(400, { error: "Invalid challenge event." });
    try { await deps.write(event, deps.now().toISOString()); }
    catch (failure) {
      if (failure instanceof EnrollmentConflict) return jsonResponse(409, { error: "Milestone must match a previously received enrollment." });
      deps.reportFailure();
      return jsonResponse(503, { error: "Retry the same event later." });
    }
    return jsonResponse(202, { eventId: eventId(event), status: "received" });
  };
}
