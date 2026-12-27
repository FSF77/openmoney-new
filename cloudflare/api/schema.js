// Auto-extracted from functions/api/[[route]].js
let schemaInitialized = false;

async function ensureSchema(db) {
  if (schemaInitialized || !db) return;
  await db.batch([
    db.prepare(`
      CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY,
        email TEXT UNIQUE NOT NULL,
        name TEXT NOT NULL DEFAULT '',
        password_hash TEXT NOT NULL,
        password_salt TEXT NOT NULL,
        failed_attempts INTEGER NOT NULL DEFAULT 0,
        locked_until TEXT,
        created_at TEXT NOT NULL,
        last_login_at TEXT
      )
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS user_databases (
        user_id TEXT PRIMARY KEY,
        schema_version INTEGER NOT NULL DEFAULT 7,
        revision INTEGER NOT NULL DEFAULT 1,
        payload TEXT NOT NULL,
        preferences TEXT NOT NULL DEFAULT '{}',
        updated_at TEXT NOT NULL
      )
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS user_database_chunks (
        user_id TEXT NOT NULL,
        chunk_index INTEGER NOT NULL,
        chunk_data TEXT NOT NULL,
        created_at TEXT,
        PRIMARY KEY (user_id, chunk_index)
      )
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS user_database_backups (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        backup_date TEXT NOT NULL,
        revision INTEGER NOT NULL DEFAULT 1,
        size_bytes INTEGER NOT NULL DEFAULT 0,
        payload TEXT NOT NULL,
        created_at TEXT NOT NULL,
        UNIQUE (user_id, backup_date)
      )
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS password_reset_tokens (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        email TEXT NOT NULL,
        code_hash TEXT NOT NULL,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0,
        used INTEGER NOT NULL DEFAULT 0
      )
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS email_verification_tokens (
        id TEXT PRIMARY KEY,
        user_id TEXT,
        email TEXT NOT NULL,
        type TEXT NOT NULL,
        code_hash TEXT NOT NULL,
        pending_payload TEXT,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0,
        used INTEGER NOT NULL DEFAULT 0
      )
    `),
    db.prepare(`
      CREATE INDEX IF NOT EXISTS idx_email_verification_tokens
      ON email_verification_tokens (email, type, used)
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS user_sync_meta (
        user_id TEXT PRIMARY KEY,
        seq INTEGER NOT NULL DEFAULT 1,
        base_seq INTEGER NOT NULL DEFAULT 1,
        snapshot_seq INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL
      )
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS user_sync_records (
        user_id TEXT NOT NULL,
        coll TEXT NOT NULL,
        record_id TEXT NOT NULL,
        encrypted_data TEXT,
        deleted INTEGER NOT NULL DEFAULT 0,
        seq INTEGER NOT NULL,
        updated_at TEXT NOT NULL,
        PRIMARY KEY (user_id, coll, record_id)
      )
    `),
    db.prepare(`
      CREATE INDEX IF NOT EXISTS idx_user_sync_records_seq
      ON user_sync_records (user_id, seq)
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS user_sync_ops (
        user_id TEXT NOT NULL,
        op_id TEXT NOT NULL,
        seq INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        PRIMARY KEY (user_id, op_id)
      )
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS user_audit_logs (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        action TEXT NOT NULL,
        entity TEXT NOT NULL,
        target_id TEXT,
        summary TEXT NOT NULL,
        details TEXT,
        created_at TEXT NOT NULL
      )
    `),
    db.prepare(`
      CREATE INDEX IF NOT EXISTS idx_audit_user_created
      ON user_audit_logs (user_id, created_at DESC)
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS user_ai_usage (
        user_id TEXT NOT NULL,
        usage_date TEXT NOT NULL,
        request_count INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (user_id, usage_date)
      )
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS user_api_tokens (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        token_hash TEXT NOT NULL,
        token_prefix TEXT NOT NULL,
        permissions TEXT NOT NULL DEFAULT 'read_write',
        last_used_at TEXT,
        created_at TEXT NOT NULL
      )
    `),
    db.prepare(`
      CREATE INDEX IF NOT EXISTS idx_api_tokens_hash
      ON user_api_tokens (token_hash)
    `),
    db.prepare(`
      CREATE INDEX IF NOT EXISTS idx_api_tokens_user
      ON user_api_tokens (user_id)
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS oauth_codes (
        code TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        client_id TEXT NOT NULL,
        redirect_uri TEXT NOT NULL,
        scope TEXT NOT NULL DEFAULT 'read_write',
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL
      )
    `),
    db.prepare(`
      CREATE INDEX IF NOT EXISTS idx_oauth_codes_expires
      ON oauth_codes (expires_at)
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS mcp_debug_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at TEXT NOT NULL,
        method TEXT NOT NULL,
        path TEXT NOT NULL,
        status INTEGER NOT NULL,
        user_agent TEXT,
        note TEXT
      )
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS user_passkeys (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        credential_id TEXT UNIQUE NOT NULL,
        public_key TEXT NOT NULL,
        counter INTEGER NOT NULL DEFAULT 0,
        device_name TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        last_used_at TEXT
      )
    `),
    db.prepare(`
      CREATE INDEX IF NOT EXISTS idx_user_passkeys_user
      ON user_passkeys (user_id)
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS passkey_challenges (
        id TEXT PRIMARY KEY,
        challenge TEXT NOT NULL,
        user_id TEXT,
        type TEXT NOT NULL,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL
      )
    `),
    db.prepare(`
      CREATE INDEX IF NOT EXISTS idx_passkey_challenges_expires
      ON passkey_challenges (expires_at)
    `),
    db.prepare(`
      CREATE TABLE IF NOT EXISTS passkey_desktop_sessions (
        id TEXT PRIMARY KEY,
        token TEXT,
        user_id TEXT,
        status TEXT NOT NULL DEFAULT 'pending',
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL
      )
    `),
    db.prepare(`
      CREATE INDEX IF NOT EXISTS idx_passkey_desktop_expires
      ON passkey_desktop_sessions (expires_at)
    `),
  ]);
  try {
    await db.prepare("ALTER TABLE password_reset_tokens ADD COLUMN attempts INTEGER NOT NULL DEFAULT 0").run();
  } catch (_) {}
  try {
    await db.prepare("ALTER TABLE email_verification_tokens ADD COLUMN attempts INTEGER NOT NULL DEFAULT 0").run();
  } catch (_) {}
  try {
    await db.prepare("ALTER TABLE user_database_chunks ADD COLUMN created_at TEXT").run();
  } catch (_) {}
  schemaInitialized = true;
}

export { ensureSchema };
export function resetSchemaInitializedForTest() { schemaInitialized = false; }
