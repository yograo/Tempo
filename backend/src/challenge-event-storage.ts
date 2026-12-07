import { TransactWriteItemsCommand, type AttributeValue, type DynamoDBClient, type TransactWriteItem } from "@aws-sdk/client-dynamodb";
import { challengeVersion, EnrollmentConflict, type ChallengeEvent } from "./challenge-events.js";

export function createChallengeEventWriter(client: Pick<DynamoDBClient, "send">, eventsTable: string, metricsTable: string) {
  return async (event: ChallengeEvent, receivedAt: string): Promise<void> => {
    const version = challengeVersion(event);
    const item: Record<string, AttributeValue> = {
      enrollmentId: { S: event.enrollmentId }, eventKey: { S: event.kind === "joined" ? "joined" : `milestone#${event.day}` },
      challengeVersion: { S: version }, occurredAt: { S: event.occurredAt }, receivedAt: { S: receivedAt },
      ...(event.kind === "joined" ? { challengeDays: { N: String(event.challengeDays) },
        milestoneDays: { L: event.milestoneDays!.map(day => ({ N: String(day) })) } } : { day: { N: String(event.day) } }),
    };
    const writes: TransactWriteItem[] = [{ Put: { TableName: eventsTable, Item: item,
      ConditionExpression: "attribute_not_exists(enrollmentId)", ReturnValuesOnConditionCheckFailure: "NONE" } }];
    if (event.kind === "milestone") writes.push({ ConditionCheck: { TableName: eventsTable,
      Key: { enrollmentId: { S: event.enrollmentId }, eventKey: { S: "joined" } },
      ConditionExpression: "challengeVersion = :version AND contains(milestoneDays, :day) AND occurredAt <= :occurredAt",
      ExpressionAttributeValues: { ":version": { S: version }, ":day": { N: String(event.day) }, ":occurredAt": { S: event.occurredAt } },
      ReturnValuesOnConditionCheckFailure: "NONE",
    } });
    writes.push({ Update: { TableName: metricsTable, Key: { challengeVersion: { S: version } },
      UpdateExpression: "SET challengeId = if_not_exists(challengeId, :id), challengeRevision = if_not_exists(challengeRevision, :revision) ADD #counter :one",
      ExpressionAttributeNames: { "#counter": event.kind === "joined" ? "joins" : `milestone_${event.day}` },
      ExpressionAttributeValues: { ":id": { S: event.challengeId }, ":revision": { N: String(event.challengeRevision) }, ":one": { N: "1" } },
      ReturnValuesOnConditionCheckFailure: "NONE",
    } });
    try { await client.send(new TransactWriteItemsCommand({ TransactItems: writes })); }
    catch (failure) {
      if (failure instanceof Error && failure.name === "TransactionCanceledException") {
        const reasons = (failure as Error & { CancellationReasons?: { Code?: string }[] }).CancellationReasons;
        // The event and increment commit together. A saved event proves its count
        // already committed, even after an uncertain response or process restart.
        if (reasons?.[0]?.Code === "ConditionalCheckFailed") return;
        if (event.kind === "milestone" && reasons?.[1]?.Code === "ConditionalCheckFailed") throw new EnrollmentConflict();
      }
      throw failure;
    }
  };
}
