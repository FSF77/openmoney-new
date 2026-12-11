import test from "node:test";
import assert from "node:assert/strict";
import { onRequest } from "../../functions/api/[[route]].js";
import { resetSchemaInitializedForTest } from "../api/schema.js";
import { signJwt } from "../api/crypto.js";
import { applySyncChangesToSnapshot } from "../api/sync.js";
import { MockD1Database } from "./mock_d1.js";

const TEST_ENV_BASE = {
  JWT_SECRET: "test-master-secret-at-least-32-chars-long-123456",
};

test("PUT /api/db Anti-Wipe Guard blocks < 50 KB payload over chunked:* without force=true (HTTP 409)", async () => {
  resetSchemaInitializedForTest();
  const db = new MockD1Database();
  const env = { ...TEST_ENV_BASE, DB: db };
  const userId = "u-antiwipe";

  await db
    .prepare(
      `INSERT INTO user_databases (user_id, schema_version, revision, payload, preferences, updated_at)
       VALUES (?1, ?2, ?3, ?4, ?5, ?6)`
    )
    .bind(userId, 7, 10, "chunked:4", "{}", "2026-12-09T00:00:00.000Z")
    .run();

  const token = await signJwt({ sub: userId, email: "u@test.local" }, env);

  const tinyDb = {
    v: 7,
    accounts: [{ id: "a1", name: "Conta Corrente", type: "Corrente", opening: 0 }],
    cats: [],
    txs: [],
    recs: [],
    budgets: {},
  };

  // Sem force=true -> HTTP 409
  const blockedReq = new Request("https://openmoney.app.br/api/db", {
    method: "PUT",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({ payload: tinyDb }),
  });
  const blockedRes = await onRequest({ request: blockedReq, env });
  assert.equal(blockedRes.status, 409);

  // Com force=true -> HTTP 200
  const forcedReq = new Request("https://openmoney.app.br/api/db?force=true", {
    method: "PUT",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({ payload: tinyDb }),
  });
  const forcedRes = await onRequest({ request: forcedReq, env });
  assert.equal(forcedRes.status, 200);
});

test("applySyncChangesToSnapshot applies tx upsert, tx delete, account upsert, and prefs merge", () => {
  const payloadObj = {
    v: 7,
    accounts: [{ id: "a1", name: "Banco", type: "Corrente", opening: 10000 }],
    cats: [],
    txs: [{ id: "t1", acc: "a1", date: "2026-12-01", payee: "Padaria", amt: -500 }],
    recs: [],
    budgets: {},
  };
  const prefsObj = { theme: "dark" };

  applySyncChangesToSnapshot(payloadObj, prefsObj, [
    {
      coll: "txs",
      id: "t2",
      data: { id: "t2", acc: "a1", date: "2026-12-02", payee: "Mercado", amt: -2500 },
    },
    {
      coll: "txs",
      id: "t1",
      deleted: true,
      data: null,
    },
    {
      coll: "accounts",
      id: "a2",
      data: { id: "a2", name: "Carteira", type: "Dinheiro", opening: 5000 },
    },
    {
      coll: "prefs",
      id: "userPrefs",
      data: { accent: "emerald" },
    },
  ]);

  assert.equal(payloadObj.txs.length, 1);
  assert.equal(payloadObj.txs[0].id, "t2");
  assert.equal(payloadObj.accounts.length, 2);
  assert.equal(prefsObj.theme, "dark");
  assert.equal(prefsObj.accent, "emerald");
});

test("GET /api/db (JSON & binary Gzip) and GET /api/sync?since=0 succeed with 200", async () => {
  resetSchemaInitializedForTest();
  const db = new MockD1Database();
  const env = { ...TEST_ENV_BASE, DB: db };
  const userId = "u-pull";
  const token = await signJwt({ sub: userId, email: "pull@test.local" }, env);

  const sampleDb = {
    v: 7,
    accounts: [{ id: "a1", name: "Conta", type: "Corrente", opening: 15000 }],
    cats: [],
    txs: [{ id: "t1", acc: "a1", date: "2026-12-10", payee: "Teste", amt: -500 }],
    recs: [],
    budgets: {},
  };

  // Seed via PUT /api/db
  const putRes = await onRequest({
    request: new Request("https://openmoney.app.br/api/db?force=true", {
      method: "PUT",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({ payload: sampleDb, preferences: { theme: "dark" } }),
    }),
    env,
  });
  assert.equal(putRes.status, 200);

  // GET /api/db (JSON)
  const getJsonRes = await onRequest({
    request: new Request("https://openmoney.app.br/api/db", {
      method: "GET",
      headers: { Authorization: `Bearer ${token}` },
    }),
    env,
  });
  assert.equal(getJsonRes.status, 200);
  const jsonBody = await getJsonRes.json();
  assert.equal(jsonBody.payload.accounts[0].name, "Conta");

  // GET /api/db (binary Gzip path — exercises compressGzip + base64UrlEncode + ensurePeriodicCloudBackupFromCurrentDb)
  const getBinRes = await onRequest({
    request: new Request("https://openmoney.app.br/api/db?format=binary", {
      method: "GET",
      headers: {
        Authorization: `Bearer ${token}`,
        Accept: "application/octet-stream",
      },
    }),
    env,
  });
  assert.equal(getBinRes.status, 200);
  assert.equal(getBinRes.headers.get("X-OpenMoney-Compression"), "gzip");

  // GET /api/sync?since=0 (exercises extractTzOffsetMinutes + sync pull)
  const syncRes = await onRequest({
    request: new Request("https://openmoney.app.br/api/sync?since=0", {
      method: "GET",
      headers: { Authorization: `Bearer ${token}` },
    }),
    env,
  });
  assert.equal(syncRes.status, 200);
});
