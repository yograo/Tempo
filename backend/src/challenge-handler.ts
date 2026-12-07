import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { createCatalogHandler } from "./challenges.js";
import { createCatalogReader } from "./challenge-storage.js";
const table = process.env.CHALLENGES_TABLE_NAME;
if (!table) throw new Error("CHALLENGES_TABLE_NAME is required.");
export const handler = createCatalogHandler(createCatalogReader(new DynamoDBClient({ maxAttempts: 2 }), table),
  () => console.error("challenge_catalog_read_failed"));
