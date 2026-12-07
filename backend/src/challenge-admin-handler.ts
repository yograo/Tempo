import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { createChallengeAdminHandler } from "./challenge-admin.js";
import { createChallengeStore } from "./challenge-storage.js";
const table = process.env.CHALLENGES_TABLE_NAME;
if (!table) throw new Error("CHALLENGES_TABLE_NAME is required.");
export const handler = createChallengeAdminHandler({ ...createChallengeStore(new DynamoDBClient({ maxAttempts: 2 }), table),
  now: () => new Date(), reportFailure: () => console.error("challenge_admin_failed") });
