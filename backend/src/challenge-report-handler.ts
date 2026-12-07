import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { createChallengeReportReader, createChallengeReportsHandler } from "./challenge-reports.js";
const table = process.env.CHALLENGE_METRICS_TABLE_NAME;
if (!table) throw new Error("CHALLENGE_METRICS_TABLE_NAME is required.");
export const handler = createChallengeReportsHandler({ read: createChallengeReportReader(new DynamoDBClient({ maxAttempts: 2 }), table),
  reportFailure: () => console.error("challenge_reports_failed") });
