import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { createRoutineAdminHandler } from "./routine-admin.js";
import { createRoutineStore } from "./routine-storage.js";
const table = process.env.ROUTINES_TABLE_NAME;
if (!table) throw new Error("ROUTINES_TABLE_NAME is required.");
export const handler = createRoutineAdminHandler({ ...createRoutineStore(new DynamoDBClient({ maxAttempts: 2 }), table),
  now: () => new Date(), reportFailure: () => console.error("routine_admin_failed") });
