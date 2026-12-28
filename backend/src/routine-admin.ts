import type { APIGatewayProxyEventV2WithJWTAuthorizer, APIGatewayProxyStructuredResultV2 } from "aws-lambda";
import { isOwner, ConflictError } from "./admin.js";
import { buildRoutine, parseRoutineInput, validRoutineId, validateRoutineCatalog, MAX_ROUTINES, RoutineValidationError,
  type PublishedRoutine, type RoutineCatalog, type RoutineInput } from "./routine-model.js";

export interface ManagedRoutine { id: string; draft: RoutineInput; published?: PublishedRoutine; publicationRevision: number; updatedAt?: string }
export interface RoutineState { revision: number; items: ManagedRoutine[] }
export const initialRoutineState = (): RoutineState => ({ revision: 0, items: [] });
export function publishedRoutines(state: RoutineState): RoutineCatalog {
  return { schemaVersion: 1, routines: state.items.flatMap(item => item.published ? [item.published] : []) };
}
export function validateRoutineState(state: RoutineState): void {
  if (!state || !Number.isSafeInteger(state.revision) || state.revision < 0 || !Array.isArray(state.items) || state.items.length > MAX_ROUTINES ||
      new Set(state.items.map(i => i.id)).size !== state.items.length) throw new Error("Invalid stored routines.");
  for (const item of state.items) {
    if (!validRoutineId(item.id) || !Number.isSafeInteger(item.publicationRevision) || item.publicationRevision < 0 ||
        (item.published && (item.published.id !== item.id || item.published.revision !== item.publicationRevision))) throw new Error("Invalid stored routine.");
    parseRoutineInput(item.draft);
  }
  validateRoutineCatalog(publishedRoutines(state));
}

export interface RoutineAdminDependencies {
  read: () => Promise<RoutineState>;
  save: (state: RoutineState, expectedRevision: number) => Promise<void>;
  now: () => Date;
  reportFailure: () => void;
}
const reply = (statusCode: number, body: unknown): APIGatewayProxyStructuredResultV2 => ({ statusCode,
  headers: { "content-type": "application/json", "cache-control": "no-store", "x-content-type-options": "nosniff" }, body: JSON.stringify(body) });
const error = (status: number, message: string) => reply(status, { error: message });

export function createRoutineAdminHandler(deps: RoutineAdminDependencies) {
  return async (event: APIGatewayProxyEventV2WithJWTAuthorizer): Promise<APIGatewayProxyStructuredResultV2> => {
    if (!isOwner(event.requestContext.authorizer?.jwt?.claims)) return error(403, "Owner access required.");
    const method = event.requestContext.http.method;
    try {
      if (event.rawPath === "/admin/routines" && method === "GET") return reply(200, await deps.read());
      const id = event.rawPath.startsWith("/admin/routines/") ? event.rawPath.slice("/admin/routines/".length) : "";
      if (method !== "PUT" || !validRoutineId(id)) return error(404, "Endpoint not found.");
      const headers = Object.fromEntries(Object.entries(event.headers).map(([k, v]) => [k.toLowerCase(), v]));
      if (headers["content-type"]?.split(";")[0]?.trim().toLowerCase() !== "application/json" ||
          (headers["content-encoding"] && headers["content-encoding"] !== "identity")) return error(415, "Use uncompressed application/json.");
      if ((event.body ?? "").length > 32768) return error(413, "Routine too large.");
      let value: unknown;
      try {
        const bytes = Buffer.from(event.body ?? "", event.isBase64Encoded ? "base64" : "utf8");
        if (bytes.length > 24 * 1024) return error(413, "Routine too large.");
        value = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
      } catch { return error(400, "Invalid JSON."); }
      if (!value || typeof value !== "object" || Array.isArray(value)) return error(400, "Invalid routine update.");
      const data = value as Record<string, unknown>;
      if (Object.keys(data).some(k => !["revision", "action", "routine"].includes(k)) ||
          !Number.isSafeInteger(data.revision) || (data.revision as number) < 0 || (data.revision as number) >= Number.MAX_SAFE_INTEGER ||
          !["save", "publish", "unpublish"].includes(data.action as string) || (data.action === "unpublish" && "routine" in data)) {
        return error(400, "Supply a valid action and current routine revision.");
      }
      const draft = data.action === "unpublish" ? undefined : parseRoutineInput(data.routine);
      const state = await deps.read();
      if (state.revision !== data.revision) throw new ConflictError();
      const index = state.items.findIndex(item => item.id === id);
      const existing = state.items[index];
      if (!existing && data.action === "unpublish") return error(404, "Routine not found.");
      if (!existing && state.items.length >= MAX_ROUTINES) return error(400, `The catalog supports up to ${MAX_ROUTINES} routines, including drafts.`);
      const updated: ManagedRoutine = { ...(existing ?? { id, publicationRevision: 0 }), draft: draft ?? existing!.draft, updatedAt: deps.now().toISOString() };
      if (data.action === "publish") {
        updated.publicationRevision++;
        updated.published = buildRoutine(id, updated.publicationRevision, updated.draft);
      } else if (data.action === "unpublish") { delete updated.published; }
      const next = structuredClone(state);
      if (index < 0) next.items.push(updated); else next.items[index] = updated;
      next.revision++;
      // Each DynamoDB item has a 400 KiB limit. Reserve space for attribute names/metadata.
      if (Buffer.byteLength(JSON.stringify(next)) > 350 * 1024) return error(400, "The catalog is full. Remove unused routines before saving.");
      await deps.save(next, state.revision);
      return reply(200, next);
    } catch (failure) {
      if (failure instanceof RoutineValidationError) return error(400, failure.message);
      if (failure instanceof ConflictError) return error(409, "The routines changed elsewhere. Refresh before saving again.");
      deps.reportFailure();
      return error(503, "Routines are temporarily unavailable. Refresh to confirm the saved state before retrying.");
    }
  };
}
