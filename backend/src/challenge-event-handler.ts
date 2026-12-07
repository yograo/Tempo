import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { createChallengeEventHandler } from "./challenge-events.js";
import { createChallengeEventWriter } from "./challenge-event-storage.js";
const events = process.env.CHALLENGE_EVENTS_TABLE_NAME, metrics = process.env.CHALLENGE_METRICS_TABLE_NAME;
if (!events || !metrics) throw new Error("Challenge reporting tables are required.");
export const handler = createChallengeEventHandler({ write: createChallengeEventWriter(new DynamoDBClient({ maxAttempts: 2 }), events, metrics),
  now: () => new Date(), reportFailure: () => console.error("challenge_event_write_failed") });
