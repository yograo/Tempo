import type { APIGatewayProxyEventV2, APIGatewayProxyStructuredResultV2 } from "aws-lambda";

import { progression, type Challenge } from "./challenge-model.js";
export { progression, type Challenge } from "./challenge-model.js";

// Starter catalog used only until the first owner save. Later catalog changes live in DynamoDB.
export const catalog = {
  schemaVersion: 1,
  challenges: [
    {
      id: "wall-sit-30", revision: 1, name: "30 days of wall sits", exerciseName: "Wall sit",
      summary: "Start with 10 seconds. Build a little each day, then hold one minute for the final 10 days. Missing a day is okay.",
      icon: "wallSit", daySeconds: progression(30, 10, 60, 10), badgeDays: [1, 10, 20, 30],
    },
    {
      id: "plank-30", revision: 1, name: "30 days of planks", exerciseName: "Plank",
      summary: "A little time for your core. Grow from 10 seconds to one minute, with the final 10 days at your goal.",
      icon: "plank", daySeconds: progression(30, 10, 60, 10), badgeDays: [1, 10, 20, 30],
    },
  ] satisfies Challenge[],
};

export function validateCatalog(value: typeof catalog): void {
  if (value.schemaVersion !== 1 || value.challenges.length > 100 ||
      new Set(value.challenges.map(c => c.id)).size !== value.challenges.length) throw new Error("Invalid challenge catalog");
  for (const c of value.challenges) {
    if (!/^[a-z0-9-]{1,80}$/.test(c.id) || !Number.isInteger(c.revision) || c.revision < 1 ||
        ![c.name, c.exerciseName].every(s => s.trim().length > 0 && Array.from(s).length <= 120) ||
        Array.from(c.summary).length > 1000 || !/^[a-zA-Z]{1,40}$/.test(c.icon) ||
        c.daySeconds.length < 1 || c.daySeconds.length > 366 ||
        c.daySeconds.some(s => !Number.isInteger(s) || s < 1 || s > 3599) ||
        c.daySeconds.some((s, i) => i > 0 && s < c.daySeconds[i - 1]!) ||
        new Set(c.badgeDays).size !== c.badgeDays.length ||
        c.badgeDays.some(d => !Number.isInteger(d) || d < 1 || d > c.daySeconds.length)) {
      throw new Error("Invalid challenge definition");
    }
  }
}
validateCatalog(catalog);

export function createCatalogHandler(read: () => Promise<typeof catalog>, reportFailure: () => void = () => {}) {
  return async (event: APIGatewayProxyEventV2): Promise<APIGatewayProxyStructuredResultV2> => {
    if (event.rawPath !== "/v1/challenges" || event.requestContext.http.method !== "GET") {
      return { statusCode: 404, body: JSON.stringify({ message: "Not found" }) };
    }
    try {
      const published = await read();
      validateCatalog(published);
      return { statusCode: 200, headers: { "content-type": "application/json", "cache-control": "public, max-age=300" }, body: JSON.stringify(published) };
    } catch {
      reportFailure();
      return { statusCode: 503, headers: { "content-type": "application/json", "cache-control": "no-store", "retry-after": "5" },
        body: JSON.stringify({ message: "Challenges are temporarily unavailable." }) };
    }
  };
}
// Pure default handler for contract tests and local previews; the deployed entry reads storage.
export const handler = createCatalogHandler(async () => catalog);
