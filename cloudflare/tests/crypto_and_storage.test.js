import test from "node:test";
import assert from "node:assert/strict";
import {
  base64UrlEncode,
  bytesToBase64,
  createSingleFileZip,
  decryptUserPayload,
  encryptUserPayload,
  hashPasswordPBKDF2,
  signJwt,
  timingSafeEqual,
  verifyJwt,
} from "../api/crypto.js";
import { loadEncryptedPayloadFromD1, saveEncryptedPayloadToD1 } from "../api/storage.js";
import { MockD1Database } from "./mock_d1.js";

const TEST_ENV = {
  JWT_SECRET: "test-master-secret-at-least-32-chars-long-123456",
};

async function signCustomJwt(payload, secret) {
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

test("AES-256-GCM + Gzip payload round-trip preserves UTF-8 JSON", async () => {
  const sample = JSON.stringify({
    v: 7,
    accounts: [{ id: "a1", name: "Conta Corrente", opening: 125000 }],
    txs: [{ id: "t1", payee: "Café Padaria São João", amt: -1850 }],
  });

  const encrypted = await encryptUserPayload(sample, "user-123", TEST_ENV);
  assert.ok(encrypted.startsWith("enc:v2:"));

  const decrypted = await decryptUserPayload(encrypted, "user-123", TEST_ENV);
  assert.equal(decrypted, sample);

  // Isolamento estrito por usuário: chave de outro user_id não descriptografa
  await assert.rejects(() => decryptUserPayload(encrypted, "other-user", TEST_ENV));
});

test("PBKDF2 password hash verifies correctly and rejects wrong password", async () => {
  const saltB64 = bytesToBase64(crypto.getRandomValues(new Uint8Array(16)));
  const hashB64 = await hashPasswordPBKDF2("SenhaForte#2026", saltB64);
  const validCheck = await hashPasswordPBKDF2("SenhaForte#2026", saltB64);
  const wrongCheck = await hashPasswordPBKDF2("SenhaErrada", saltB64);

  assert.equal(timingSafeEqual(hashB64, validCheck), true);
  assert.equal(timingSafeEqual(hashB64, wrongCheck), false);
});

test("JWT 90-day token signs, verifies, and rejects expired/tampered tokens", async () => {
  const token = await signJwt({ sub: "u-1", email: "user@example.com" }, TEST_ENV);
  const verified = await verifyJwt(token, TEST_ENV);
  assert.equal(verified.sub, "u-1");
  assert.equal(verified.email, "user@example.com");
  assert.ok(verified.exp - verified.iat >= 89 * 24 * 3600);

  // Token expirado assinado com a mesma chave
  const nowSec = Math.floor(Date.now() / 1000);
  const expiredToken = await signCustomJwt(
    { sub: "u-1", iat: nowSec - 200, exp: nowSec - 10 },
    TEST_ENV.JWT_SECRET
  );
  assert.equal(await verifyJwt(expiredToken, TEST_ENV), null);

  // Token adulterado
  const tampered = token.slice(0, -4) + "AAAA";
  assert.equal(await verifyJwt(tampered, TEST_ENV), null);
});

test("Chunked D1 storage saves and reconstructs large payloads transparently", async () => {
  const db = new MockD1Database();
  const largePayload = "X".repeat(800_000); // > MAX_D1_CHUNK_CHARS (380k) => 3 chunks

  await saveEncryptedPayloadToD1(
    db,
    "user-chunk",
    42,
    largePayload,
    "{}",
    "2026-12-10T12:00:00.000Z",
    -180,
    largePayload.length
  );

  const row = await db
    .prepare("SELECT payload FROM user_databases WHERE user_id = ?1")
    .bind("user-chunk")
    .first();
  assert.ok(row.payload.startsWith("chunked:"));
  const loaded = await loadEncryptedPayloadFromD1(db, "user-chunk", row.payload);
  assert.equal(loaded, largePayload);
});

test("createSingleFileZip produces valid PKZIP header and stores uncompressed content", () => {
  const data = new TextEncoder().encode('{"v":7,"ok":true}');
  const zip = createSingleFileZip("openmoney.json", data);
  assert.equal(zip[0], 0x50);
  assert.equal(zip[1], 0x4b);
  assert.equal(zip[2], 0x03);
  assert.equal(zip[3], 0x04);
  assert.ok(zip.length > data.length);
});
