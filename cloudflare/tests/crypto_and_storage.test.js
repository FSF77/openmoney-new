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
import {
  cleanupOrphanedChunksForUser,
  loadEncryptedPayloadFromD1,
  loadEncryptedPayloadWithFallback,
  saveEncryptedPayloadToD1,
} from "../api/storage.js";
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

test("cleanupOrphanedChunksForUser preserves recent in-flight chunks and deletes expired/legacy orphans", async () => {
  const db = new MockD1Database();
  const userId = "user-grace";
  const nowMs = Date.parse("2026-12-27T15:00:00.000Z");

  // Main DB points to slot 100000000 (2 chunks)
  await db
    .prepare(
      "INSERT INTO user_databases (user_id, schema_version, revision, payload, preferences, updated_at) VALUES (?1, 7, ?2, ?3, ?4, ?5)"
    )
    .bind(userId, 10, "chunked:v3:100000000:2", "{}", "2026-12-27T14:00:00.000Z")
    .run();
  await db
    .prepare(
      "INSERT INTO user_database_chunks (user_id, chunk_index, chunk_data, created_at) VALUES (?1, ?2, ?3, ?4)"
    )
    .bind(userId, 100000000, "active-0", "2026-12-27T14:00:00.000Z")
    .run();
  await db
    .prepare(
      "INSERT INTO user_database_chunks (user_id, chunk_index, chunk_data, created_at) VALUES (?1, ?2, ?3, ?4)"
    )
    .bind(userId, 100000001, "active-1", "2026-12-27T14:00:00.000Z")
    .run();

  // Recent in-flight orphan chunk (2 min old -> MUST be preserved)
  await db
    .prepare(
      "INSERT INTO user_database_chunks (user_id, chunk_index, chunk_data, created_at) VALUES (?1, ?2, ?3, ?4)"
    )
    .bind(userId, 200000000, "inflight-0", "2026-12-27T14:58:00.000Z")
    .run();

  // Expired orphan chunk (20 min old -> MUST be deleted)
  await db
    .prepare(
      "INSERT INTO user_database_chunks (user_id, chunk_index, chunk_data, created_at) VALUES (?1, ?2, ?3, ?4)"
    )
    .bind(userId, 300000000, "expired-0", "2026-12-27T14:40:00.000Z")
    .run();

  // Legacy orphan chunk (created_at null -> MUST be deleted)
  await db
    .prepare(
      "INSERT INTO user_database_chunks (user_id, chunk_index, chunk_data, created_at) VALUES (?1, ?2, ?3, ?4)"
    )
    .bind(userId, 400000000, "legacy-0", null)
    .run();

  await cleanupOrphanedChunksForUser(db, userId, { nowMs });

  assert.ok(db.tables.user_database_chunks.has(`${userId}::100000000`));
  assert.ok(db.tables.user_database_chunks.has(`${userId}::100000001`));
  assert.ok(db.tables.user_database_chunks.has(`${userId}::200000000`));
  assert.equal(db.tables.user_database_chunks.has(`${userId}::300000000`), false);
  assert.equal(db.tables.user_database_chunks.has(`${userId}::400000000`), false);
});

test("saveEncryptedPayloadToD1 pre-commit check aborts and preserves previous user_databases.payload if a chunk is missing", async () => {
  const db = new MockD1Database();
  const userId = "user-integrity";
  await db
    .prepare(
      "INSERT INTO user_databases (user_id, schema_version, revision, payload, preferences, updated_at) VALUES (?1, 7, ?2, ?3, ?4, ?5)"
    )
    .bind(userId, 5, "enc:v2:previous-intact-payload", "{}", "2026-12-27T12:00:00.000Z")
    .run();

  // Wrap db.prepare so SELECT COUNT(*) returns fewer chunks than written
  const wrappedDb = {
    prepare(sql) {
      if (/SELECT COUNT\(\*\) AS cnt FROM user_database_chunks/i.test(sql)) {
        return {
          bind() {
            return {
              async first() {
                return { cnt: 1 };
              },
            };
          },
        };
      }
      return db.prepare(sql);
    },
    batch(stmts) {
      return db.batch(stmts);
    },
  };

  const largePayload = "Y".repeat(800_000); // 3 chunks
  await assert.rejects(
    () =>
      saveEncryptedPayloadToD1(
        wrappedDb,
        userId,
        6,
        largePayload,
        "{}",
        "2026-12-27T13:00:00.000Z",
        -180,
        largePayload.length
      ),
    /Falha de integridade ao gravar blocos v3 no D1/
  );

  const row = await db
    .prepare("SELECT payload, revision FROM user_databases WHERE user_id = ?1")
    .bind(userId)
    .first();
  assert.equal(row.payload, "enc:v2:previous-intact-payload");
  assert.equal(row.revision, 5);
});

test("loadEncryptedPayloadWithFallback recovers from latest intact backup and self-heals user_databases", async () => {
  const db = new MockD1Database();
  const userId = "user-recover";

  // Broken primary pointer (chunk 0 is missing)
  const brokenMarker = "chunked:v3:500000000:2";
  await db
    .prepare(
      "INSERT INTO user_databases (user_id, schema_version, revision, payload, preferences, updated_at) VALUES (?1, 7, ?2, ?3, ?4, ?5)"
    )
    .bind(userId, 25, brokenMarker, "{}", "2026-12-27T13:00:00.000Z")
    .run();
  await db
    .prepare(
      "INSERT INTO user_database_chunks (user_id, chunk_index, chunk_data, created_at) VALUES (?1, ?2, ?3, ?4)"
    )
    .bind(userId, 500000001, "partial-chunk-1", "2026-12-27T13:00:00.000Z")
    .run();

  // Intact backup at revision 22
  const intactMarker = "chunked:v3:600000000:2";
  await db
    .prepare(
      "INSERT INTO user_database_backups (id, user_id, backup_date, revision, size_bytes, payload, created_at) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)"
    )
    .bind(
      `${userId}_2026-12-27_1`,
      userId,
      "2026-12-27 10:00",
      22,
      760000,
      intactMarker,
      "2026-12-27T13:00:00.000Z"
    )
    .run();
  await db
    .prepare(
      "INSERT INTO user_database_chunks (user_id, chunk_index, chunk_data, created_at) VALUES (?1, ?2, ?3, ?4)"
    )
    .bind(userId, 600000000, "INTACT_PART_0_", "2026-12-27T10:00:00.000Z")
    .run();
  await db
    .prepare(
      "INSERT INTO user_database_chunks (user_id, chunk_index, chunk_data, created_at) VALUES (?1, ?2, ?3, ?4)"
    )
    .bind(userId, 600000001, "INTACT_PART_1", "2026-12-27T10:00:00.000Z")
    .run();

  const res = await loadEncryptedPayloadWithFallback(db, userId, brokenMarker);
  assert.equal(res.recoveredFromBackup, true);
  assert.equal(res.backupRevision, 22);
  assert.equal(res.encryptedPayload, "INTACT_PART_0_INTACT_PART_1");

  // Verify user_databases was self-healed to the intact backup pointer
  const healedRow = await db
    .prepare("SELECT payload, revision FROM user_databases WHERE user_id = ?1")
    .bind(userId)
    .first();
  assert.equal(healedRow.payload, intactMarker);
  assert.equal(healedRow.revision, 22);
});
