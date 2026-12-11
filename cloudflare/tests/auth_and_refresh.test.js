import test from "node:test";
import assert from "node:assert/strict";
import { onRequest } from "../../functions/api/[[route]].js";
import { resetSchemaInitializedForTest } from "../api/schema.js";
import {
  base64UrlEncode,
  bytesToBase64,
  hashPasswordPBKDF2,
  signJwt,
  verifyJwt,
} from "../api/crypto.js";
import { MockD1Database } from "./mock_d1.js";

const TEST_ENV_BASE = {
  JWT_SECRET: "test-master-secret-at-least-32-chars-long-123456",
};

async function seedUser(
  db,
  { id = "u-1", email = "fabiano@openmoney.test", password = "Password123!" } = {}
) {
  const saltB64 = bytesToBase64(crypto.getRandomValues(new Uint8Array(16)));
  const hashB64 = await hashPasswordPBKDF2(password, saltB64);
  await db
    .prepare(
      `INSERT INTO users (id, email, name, password_hash, password_salt, created_at) VALUES (?1, ?2, ?3, ?4, ?5, ?6)`
    )
    .bind(id, email, "Fabiano", hashB64, saltB64, "2026-12-01T00:00:00.000Z")
    .run();
}

async function signExpiredJwt(payload, secret) {
  const enc = new TextEncoder();
  const header = { alg: "HS256", typ: "JWT" };
  const input = `${base64UrlEncode(JSON.stringify(header))}.${base64UrlEncode(JSON.stringify(payload))}`;
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const sig = await crypto.subtle.sign("HMAC", key, enc.encode(input));
  return `${input}.${base64UrlEncode(new Uint8Array(sig))}`;
}

test("POST /api/auth/login issues 90-day JWT and rejects invalid password", async () => {
  resetSchemaInitializedForTest();
  const db = new MockD1Database();
  await seedUser(db);
  const env = { ...TEST_ENV_BASE, DB: db };

  const okReq = new Request("https://openmoney.app.br/api/auth/login", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email: "fabiano@openmoney.test", password: "Password123!" }),
  });
  const okRes = await onRequest({ request: okReq, env });
  assert.equal(okRes.status, 200);
  const okBody = await okRes.json();
  assert.ok(okBody.token);

  const claims = await verifyJwt(okBody.token, env);
  assert.equal(claims.sub, "u-1");
  assert.ok(claims.exp - claims.iat >= 89 * 24 * 3600);

  const badReq = new Request("https://openmoney.app.br/api/auth/login", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email: "fabiano@openmoney.test", password: "WrongPassword" }),
  });
  const badRes = await onRequest({ request: badReq, env });
  assert.equal(badRes.status, 401);
});

test("POST /api/auth/refresh renews valid JWT and returns HTTP 401 for expired token", async () => {
  resetSchemaInitializedForTest();
  const db = new MockD1Database();
  await seedUser(db);
  const env = { ...TEST_ENV_BASE, DB: db };

  const validJwt = await signJwt(
    { sub: "u-1", email: "fabiano@openmoney.test", name: "Fabiano" },
    env
  );

  const refreshReq = new Request("https://openmoney.app.br/api/auth/refresh", {
    method: "POST",
    headers: { Authorization: `Bearer ${validJwt}` },
  });
  const refreshRes = await onRequest({ request: refreshReq, env });
  assert.equal(refreshRes.status, 200);
  const refreshBody = await refreshRes.json();
  assert.equal(refreshBody.ok, true);
  assert.ok(refreshBody.token);

  const renewed = await verifyJwt(refreshBody.token, env);
  assert.equal(renewed.sub, "u-1");
  assert.ok(renewed.exp - renewed.iat >= 89 * 24 * 3600);

  // Token expirado -> HTTP 401
  const nowSec = Math.floor(Date.now() / 1000);
  const expiredJwt = await signExpiredJwt(
    {
      sub: "u-1",
      email: "fabiano@openmoney.test",
      iat: nowSec - 5000,
      exp: nowSec - 60,
    },
    TEST_ENV_BASE.JWT_SECRET
  );
  const expiredReq = new Request("https://openmoney.app.br/api/auth/refresh", {
    method: "POST",
    headers: { Authorization: `Bearer ${expiredJwt}` },
  });
  const expiredRes = await onRequest({ request: expiredReq, env });
  assert.equal(expiredRes.status, 401);
});
