// Lightweight in-memory Cloudflare D1 mock for backend unit & route tests.

export class MockD1Database {
  constructor() {
    this.tables = {
      users: new Map(),
      user_databases: new Map(),
      user_database_chunks: new Map(), // key: `${userId}::${chunkIndex}`
      user_database_backups: new Map(), // key: id
      user_sync_meta: new Map(), // key: userId
      sync_changes: [], // { user_id, seq, entity_type, entity_id, op, payload, created_at }
      audit_logs: [],
      user_api_tokens: new Map(),
      passkey_credentials: new Map(),
      passkey_challenges: new Map(),
    };
  }

  prepare(sql) {
    return new MockD1Statement(this, sql);
  }

  async batch(statements) {
    const results = [];
    for (const stmt of statements) {
      results.push(await stmt.run());
    }
    return results;
  }
}

class MockD1Statement {
  constructor(db, sql) {
    this.db = db;
    this.sql = sql.replace(/\s+/g, " ").trim();
    this.params = [];
  }

  bind(...args) {
    this.params = args;
    return this;
  }

  async first(colName = null) {
    const res = await this.all();
    const row = res.results[0] || null;
    if (!row) return null;
    return colName ? row[colName] : row;
  }

  async all() {
    const s = this.sql;
    const p = this.params;
    const t = this.db.tables;

    // DDL statements (ensureSchema)
    if (/^(CREATE TABLE|CREATE INDEX|ALTER TABLE)/i.test(s)) {
      return { success: true, results: [] };
    }

    // SELECT from users
    if (/^SELECT .* FROM users WHERE email = \?1/i.test(s)) {
      const email = String(p[0] || "").toLowerCase();
      const found = [...t.users.values()].filter((u) => u.email === email);
      return { success: true, results: found };
    }
    if (/^SELECT .* FROM users WHERE id = \?1/i.test(s)) {
      const u = t.users.get(p[0]);
      return { success: true, results: u ? [u] : [] };
    }

    // SELECT from user_databases
    if (/^SELECT .* FROM user_databases WHERE user_id = \?1/i.test(s)) {
      const row = t.user_databases.get(p[0]);
      return { success: true, results: row ? [row] : [] };
    }

    // SELECT from user_database_chunks
    if (/^SELECT COUNT\(\*\) AS cnt FROM user_database_chunks WHERE user_id = \?1 AND chunk_index >= \?2 AND chunk_index < \?3/i.test(s)) {
      const [userId, startIdx, endIdx] = p;
      const cnt = [...t.user_database_chunks.entries()]
        .filter(([k, v]) => k.startsWith(`${userId}::`) && v.chunk_index >= Number(startIdx) && v.chunk_index < Number(endIdx))
        .length;
      return { success: true, results: [{ cnt }] };
    }
    if (/^SELECT chunk_index(?:, created_at)? FROM user_database_chunks WHERE user_id = \?1$/i.test(s)) {
      const userId = p[0];
      const rows = [...t.user_database_chunks.entries()]
        .filter(([k]) => k.startsWith(`${userId}::`))
        .map(([, v]) => ({ chunk_index: v.chunk_index, created_at: v.created_at ?? null }))
        .sort((a, b) => a.chunk_index - b.chunk_index);
      return { success: true, results: rows };
    }
    if (/^SELECT chunk_data FROM user_database_chunks WHERE user_id = \?1 AND chunk_index = \?2$/i.test(s)) {
      const [userId, chunkIndex] = p;
      const row = t.user_database_chunks.get(`${userId}::${chunkIndex}`);
      return { success: true, results: row ? [row] : [] };
    }
    if (/^SELECT chunk_data FROM user_database_chunks WHERE user_id = \?1 AND chunk_index >= \?2 AND chunk_index < \?3/i.test(s)) {
      const [userId, startIdx, endIdx] = p;
      const rows = [...t.user_database_chunks.entries()]
        .filter(([k, v]) => k.startsWith(`${userId}::`) && v.chunk_index >= Number(startIdx) && v.chunk_index < Number(endIdx))
        .map(([, v]) => v)
        .sort((a, b) => a.chunk_index - b.chunk_index);
      return { success: true, results: rows };
    }
    if (/^SELECT chunk_data FROM user_database_chunks WHERE user_id = \?1/i.test(s)) {
      const userId = p[0];
      const rows = [...t.user_database_chunks.entries()]
        .filter(([k]) => k.startsWith(`${userId}::`))
        .map(([, v]) => v)
        .sort((a, b) => a.chunk_index - b.chunk_index);
      return { success: true, results: rows };
    }

    // SELECT from user_sync_meta
    if (/^SELECT .* FROM user_sync_meta WHERE user_id = \?1/i.test(s)) {
      const row = t.user_sync_meta.get(p[0]);
      return { success: true, results: row ? [row] : [] };
    }

    // SELECT from sync_changes
    if (/^SELECT .* FROM sync_changes WHERE user_id = \?1 AND seq > \?2/i.test(s)) {
      const [userId, sinceSeq] = p;
      const rows = t.sync_changes
        .filter((c) => c.user_id === userId && c.seq > Number(sinceSeq))
        .sort((a, b) => a.seq - b.seq);
      return { success: true, results: rows };
    }

    // SELECT from user_database_backups
    if (/^SELECT .* FROM user_database_backups WHERE user_id = \?1/i.test(s)) {
      const userId = p[0];
      const orderByRevision = /ORDER BY revision DESC/i.test(s);
      const rows = [...t.user_database_backups.values()]
        .filter((b) => b.user_id === userId)
        .sort((a, b) => {
          if (orderByRevision) {
            const revDiff = Number(b.revision || 0) - Number(a.revision || 0);
            if (revDiff !== 0) return revDiff;
            return String(b.created_at || "").localeCompare(String(a.created_at || ""));
          }
          return b.backup_date > a.backup_date ? 1 : -1;
        });
      return { success: true, results: rows };
    }

    return { success: true, results: [] };
  }

  async run() {
    const s = this.sql;
    const p = this.params;
    const t = this.db.tables;

    if (/^(CREATE TABLE|CREATE INDEX|ALTER TABLE)/i.test(s)) {
      return { success: true, meta: { changes: 0 } };
    }

    // users
    if (/^INSERT INTO users/i.test(s)) {
      const [id, email, name, password_hash, password_salt, created_at] = p;
      t.users.set(id, {
        id,
        email: String(email).toLowerCase(),
        name: name || "",
        password_hash,
        password_salt,
        failed_attempts: 0,
        locked_until: null,
        created_at,
        last_login_at: null,
      });
      return { success: true, meta: { changes: 1 } };
    }
    if (/^UPDATE users SET failed_attempts = 0, locked_until = NULL, last_login_at = \?1 WHERE id = \?2/i.test(s)) {
      const u = t.users.get(p[1]);
      if (u) {
        u.failed_attempts = 0;
        u.locked_until = null;
        u.last_login_at = p[0];
      }
      return { success: true, meta: { changes: u ? 1 : 0 } };
    }
    if (/^UPDATE users SET failed_attempts = \?1, locked_until = \?2 WHERE id = \?3/i.test(s)) {
      const u = t.users.get(p[2]);
      if (u) {
        u.failed_attempts = p[0];
        u.locked_until = p[1];
      }
      return { success: true, meta: { changes: u ? 1 : 0 } };
    }

    // user_databases
    if (/^INSERT INTO user_databases/i.test(s)) {
      if (p.length === 5) {
        const [user_id, revision, payload, preferences, updated_at] = p;
        t.user_databases.set(user_id, {
          user_id,
          schema_version: 7,
          revision,
          payload,
          preferences: preferences || "{}",
          updated_at,
        });
      } else {
        const [user_id, schema_version, revision, payload, preferences, updated_at] = p;
        t.user_databases.set(user_id, {
          user_id,
          schema_version,
          revision,
          payload,
          preferences: preferences || "{}",
          updated_at,
        });
      }
      return { success: true, meta: { changes: 1 } };
    }
    if (/^UPDATE user_databases SET /i.test(s)) {
      const existing = t.user_databases.get(
        s.includes("WHERE user_id = ?3 AND payload = ?4") ? p[2] : p[p.length - 1]
      );
      if (s.includes("WHERE user_id = ?3 AND payload = ?4")) {
        if (!existing || existing.payload !== p[3]) {
          return { success: true, meta: { changes: 0 } };
        }
        existing.payload = p[0];
        existing.revision = p[1];
        return { success: true, meta: { changes: 1 } };
      }
      if (existing && s.includes("payload = ?1")) {
        existing.payload = p[0];
        if (s.includes("revision = ?2")) existing.revision = p[1];
        if (s.includes("updated_at = ?3")) existing.updated_at = p[2];
      }
      return { success: true, meta: { changes: existing ? 1 : 0 } };
    }

    // user_database_chunks
    if (/^DELETE FROM user_database_chunks WHERE user_id = \?1 AND chunk_index = \?2$/i.test(s)) {
      const [userId, chunkIndex] = p;
      const deleted = t.user_database_chunks.delete(`${userId}::${chunkIndex}`);
      return { success: true, meta: { changes: deleted ? 1 : 0 } };
    }
    if (/^DELETE FROM user_database_chunks WHERE user_id = \?1 AND chunk_index >= \?2/i.test(s)) {
      const [userId, minIdx] = p;
      for (const [k, v] of t.user_database_chunks.entries()) {
        if (k.startsWith(`${userId}::`) && v.chunk_index >= Number(minIdx)) {
          t.user_database_chunks.delete(k);
        }
      }
      return { success: true, meta: { changes: 1 } };
    }
    if (/^DELETE FROM user_database_chunks WHERE user_id = \?1/i.test(s)) {
      const userId = p[0];
      for (const k of t.user_database_chunks.keys()) {
        if (k.startsWith(`${userId}::`)) t.user_database_chunks.delete(k);
      }
      return { success: true, meta: { changes: 1 } };
    }
    if (/^INSERT INTO user_database_chunks/i.test(s)) {
      const [user_id, chunk_index, chunk_data, created_at] = p;
      t.user_database_chunks.set(`${user_id}::${chunk_index}`, {
        user_id,
        chunk_index,
        chunk_data,
        created_at: created_at ?? null,
      });
      return { success: true, meta: { changes: 1 } };
    }

    // user_sync_meta
    if (/^INSERT INTO user_sync_meta/i.test(s)) {
      const [user_id, seq, updated_at] = p;
      if (!t.user_sync_meta.has(user_id)) {
        t.user_sync_meta.set(user_id, { user_id, seq: Number(seq), updated_at });
      }
      return { success: true, meta: { changes: 1 } };
    }
    if (/^UPDATE user_sync_meta SET seq = \?1, updated_at = \?2 WHERE user_id = \?3/i.test(s)) {
      const [seq, updated_at, user_id] = p;
      t.user_sync_meta.set(user_id, { user_id, seq: Number(seq), updated_at });
      return { success: true, meta: { changes: 1 } };
    }

    // user_database_backups
    if (/^INSERT INTO user_database_backups/i.test(s)) {
      const [id, user_id, backup_date, revision, size_bytes, payload, created_at] = p;
      t.user_database_backups.set(id, {
        id,
        user_id,
        backup_date,
        revision,
        size_bytes,
        payload,
        created_at,
      });
      return { success: true, meta: { changes: 1 } };
    }

    return { success: true, meta: { changes: 0 } };
  }
}
