import assert from "node:assert/strict";
import { test } from "node:test";
import { GetItemCommand, TransactWriteItemsCommand, type DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { createCatalogReader, createChallengeStore } from "../src/challenge-storage.js";
import { initialChallengeState } from "../src/challenge-admin.js";
import { ConflictError } from "../src/admin.js";
const client = (send: (command: any) => Promise<any>) => ({ send }) as unknown as Pick<DynamoDBClient, "send">;

test("public reads address only the published key and preserve an explicitly empty catalog", async () => {
  const read = createCatalogReader(client(async command => {
    assert.ok(command instanceof GetItemCommand);
    assert.deepEqual(command.input.Key, { catalogKey: { S: "published" } });
    assert.equal(command.input.ConsistentRead, true);
    return { Item: { document: { S: '{"schemaVersion":1,"challenges":[]}' } } };
  }), "catalog-table");
  assert.deepEqual(await read(), { schemaVersion: 1, challenges: [] });
});

test("a missing document bootstraps defaults, but corrupt or unavailable data is never reset", async () => {
  assert.equal((await createCatalogReader(client(async () => ({})), "catalog")()).challenges.length, 2);
  assert.equal((await createChallengeStore(client(async () => ({})), "catalog").read()).items.length, 2);
  for (const result of [{ Item: {} }, { Item: { document: { S: "{" } } }, { Item: { document: { S: "null" } } }]) {
    await assert.rejects(createCatalogReader(client(async () => result), "catalog")());
    await assert.rejects(createChallengeStore(client(async () => result), "catalog").read());
  }
  await assert.rejects(createCatalogReader(client(async () => { throw new Error("network"); }), "catalog")());
});

test("saving owner state and publishing is one conditional transaction", async () => {
  const state = initialChallengeState(); state.revision = 1;
  const store = createChallengeStore(client(async command => {
    assert.ok(command instanceof TransactWriteItemsCommand);
    const writes = command.input.TransactItems!;
    assert.equal(writes.length, 2);
    assert.deepEqual(writes.map((w: any) => w.Put.TableName), ["catalog-table", "catalog-table"]);
    const owner = writes[0]!.Put!, publication = writes[1]!.Put!;
    assert.equal(owner.ConditionExpression, "attribute_not_exists(catalogKey)");
    assert.equal(owner.Item!.catalogKey!.S, "owner");
    assert.equal(publication.Item!.catalogKey!.S, "published");
    assert.equal(owner.ReturnValuesOnConditionCheckFailure, "NONE");
    const published = JSON.parse(publication.Item!.document!.S!);
    assert.equal(published.challenges.length, 2);
    assert.equal("draft" in published.challenges[0], false);
    return {};
  }), "catalog-table");
  await store.save(state, 0);
});

test("later writes compare the current revision and classify conflicts without hiding infrastructure errors", async () => {
  const state = initialChallengeState(); state.revision = 3;
  const conflict = Object.assign(new Error(), { name: "TransactionCanceledException", CancellationReasons: [{ Code: "ConditionalCheckFailed" }] });
  const store = createChallengeStore(client(async command => {
    assert.equal(command.input.TransactItems[0].Put.ConditionExpression, "revision = :expected");
    assert.deepEqual(command.input.TransactItems[0].Put.ExpressionAttributeValues, { ":expected": { N: "2" } });
    throw conflict;
  }), "catalog");
  await assert.rejects(store.save(state, 2), ConflictError);
  const outage = new Error("network unavailable");
  await assert.rejects(createChallengeStore(client(async () => { throw outage; }), "catalog").save(state, 2), e => e === outage);
});
