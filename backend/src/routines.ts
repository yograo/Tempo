import type { APIGatewayProxyEventV2, APIGatewayProxyStructuredResultV2 } from "aws-lambda";
import { validateRoutineCatalog, type RoutineCatalog } from "./routine-model.js";

// Nothing is published until the owner publishes a routine.
export const emptyRoutineCatalog = (): RoutineCatalog => ({ schemaVersion: 1, routines: [] });

export function createRoutineCatalogHandler(read: () => Promise<RoutineCatalog>, reportFailure: () => void = () => {}) {
  return async (event: APIGatewayProxyEventV2): Promise<APIGatewayProxyStructuredResultV2> => {
    if (event.rawPath !== "/v1/routines" || event.requestContext.http.method !== "GET") {
      return { statusCode: 404, body: JSON.stringify({ message: "Not found" }) };
    }
    try {
      const published = await read();
      validateRoutineCatalog(published);
      return { statusCode: 200, headers: { "content-type": "application/json", "cache-control": "public, max-age=300" }, body: JSON.stringify(published) };
    } catch {
      reportFailure();
      return { statusCode: 503, headers: { "content-type": "application/json", "cache-control": "no-store", "retry-after": "5" },
        body: JSON.stringify({ message: "Routines are temporarily unavailable." }) };
    }
  };
}
