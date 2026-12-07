import { GetItemCommand, TransactWriteItemsCommand, type DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { ConflictError } from "./admin.js";
import { catalog, validateCatalog } from "./challenges.js";
import { initialChallengeState, publishedCatalog, validateState, type ChallengeState } from "./challenge-admin.js";

export function createCatalogReader(client: Pick<DynamoDBClient, "send">, table: string) {
  return async (): Promise<typeof catalog> => {
    const result = await client.send(new GetItemCommand({ TableName: table, Key: { catalogKey: { S: "published" } }, ConsistentRead: true }));
    if (!result.Item) return structuredClone(catalog);
    const value = JSON.parse(result.Item.document?.S ?? "null") as typeof catalog;
    validateCatalog(value);
    return value;
  };
}

export function createChallengeStore(client: Pick<DynamoDBClient, "send">, table: string) {
  return {
    async read(): Promise<ChallengeState> {
      const result = await client.send(new GetItemCommand({ TableName: table, Key: { catalogKey: { S: "owner" } }, ConsistentRead: true }));
      if (!result.Item) return initialChallengeState();
      const state = JSON.parse(result.Item.document?.S ?? "null") as ChallengeState;
      validateState(state);
      if (result.Item.revision?.N !== String(state.revision)) throw new Error("Invalid stored catalog revision.");
      return state;
    },
    async save(state: ChallengeState, expectedRevision: number): Promise<void> {
      validateState(state);
      if (state.revision !== expectedRevision + 1) throw new Error("Invalid catalog revision.");
      const published = publishedCatalog(state);
      try {
        // Either both documents are written or neither is: drafts cannot leak into
        // the public document and competing owners cannot silently overwrite edits.
        await client.send(new TransactWriteItemsCommand({ TransactItems: [
          { Put: { TableName: table,
            Item: { catalogKey: { S: "owner" }, revision: { N: String(state.revision) }, document: { S: JSON.stringify(state) } },
            ConditionExpression: expectedRevision === 0 ? "attribute_not_exists(catalogKey)" : "revision = :expected",
            ...(expectedRevision === 0 ? {} : { ExpressionAttributeValues: { ":expected": { N: String(expectedRevision) } } }),
            ReturnValuesOnConditionCheckFailure: "NONE" } },
          { Put: { TableName: table, Item: { catalogKey: { S: "published" }, document: { S: JSON.stringify(published) } },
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
