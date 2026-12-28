import { GetItemCommand, TransactWriteItemsCommand, type DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { ConflictError } from "./admin.js";
import { emptyRoutineCatalog } from "./routines.js";
import { validateRoutineCatalog, type RoutineCatalog } from "./routine-model.js";
import { initialRoutineState, publishedRoutines, validateRoutineState, type RoutineState } from "./routine-admin.js";

// Routines share the protected catalog table with challenges under their own keys.
export const OWNER_KEY = "routines-owner", PUBLISHED_KEY = "routines-published";

export function createRoutineReader(client: Pick<DynamoDBClient, "send">, table: string) {
  return async (): Promise<RoutineCatalog> => {
    const result = await client.send(new GetItemCommand({ TableName: table, Key: { catalogKey: { S: PUBLISHED_KEY } }, ConsistentRead: true }));
    if (!result.Item) return emptyRoutineCatalog();
    const value = JSON.parse(result.Item.document?.S ?? "null") as RoutineCatalog;
    validateRoutineCatalog(value);
    return value;
  };
}

export function createRoutineStore(client: Pick<DynamoDBClient, "send">, table: string) {
  return {
    async read(): Promise<RoutineState> {
      const result = await client.send(new GetItemCommand({ TableName: table, Key: { catalogKey: { S: OWNER_KEY } }, ConsistentRead: true }));
      if (!result.Item) return initialRoutineState();
      const state = JSON.parse(result.Item.document?.S ?? "null") as RoutineState;
      validateRoutineState(state);
      if (result.Item.revision?.N !== String(state.revision)) throw new Error("Invalid stored routine revision.");
      return state;
    },
    async save(state: RoutineState, expectedRevision: number): Promise<void> {
      validateRoutineState(state);
      if (state.revision !== expectedRevision + 1) throw new Error("Invalid routine revision.");
      const published = publishedRoutines(state);
      try {
        // Both documents are written or neither is: drafts cannot leak into the
        // public document and competing owners cannot silently overwrite edits.
        await client.send(new TransactWriteItemsCommand({ TransactItems: [
          { Put: { TableName: table,
            Item: { catalogKey: { S: OWNER_KEY }, revision: { N: String(state.revision) }, document: { S: JSON.stringify(state) } },
            ConditionExpression: expectedRevision === 0 ? "attribute_not_exists(catalogKey)" : "revision = :expected",
            ...(expectedRevision === 0 ? {} : { ExpressionAttributeValues: { ":expected": { N: String(expectedRevision) } } }),
            ReturnValuesOnConditionCheckFailure: "NONE" } },
          { Put: { TableName: table, Item: { catalogKey: { S: PUBLISHED_KEY }, document: { S: JSON.stringify(published) } },
            ReturnValuesOnConditionCheckFailure: "NONE" } },
        ] }));
      } catch (failure) {
        if (failure instanceof Error && failure.name === "TransactionCanceledException" &&
            (failure as Error & { CancellationReasons?: { Code?: string }[] }).CancellationReasons?.some(r => r.Code === "ConditionalCheckFailed")) {
          throw new ConflictError();
        }
        throw failure;
      }
    },
  };
}
