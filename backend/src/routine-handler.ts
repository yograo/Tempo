import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { createRoutineCatalogHandler } from "./routines.js";
import { createRoutineReader } from "./routine-storage.js";
const table = process.env.ROUTINES_TABLE_NAME;
if (!table) throw new Error("ROUTINES_TABLE_NAME is required.");
export const handler = createRoutineCatalogHandler(createRoutineReader(new DynamoDBClient({ maxAttempts: 2 }), table),
  () => console.error("routine_catalog_read_failed"));
