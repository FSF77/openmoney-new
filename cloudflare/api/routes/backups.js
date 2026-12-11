// Auto-extracted from functions/api/[[route]].js
import { extractTzOffsetMinutes, formatClientLocalTime, jsonResponse, parseBackupLocalPeriod } from "../http.js";
import { decryptUserPayload, encryptUserPayload } from "../crypto.js";
import { ensurePeriodicCloudBackupFromCurrentDb, loadEncryptedPayloadFromD1, saveEncryptedPayloadToD1 } from "../storage.js";
import { ensureUserSyncMeta, notifyDurableObjectSync } from "../sync.js";

export async function handleBackupsRoutes(ctx) {
  const { context, request, env, url, path, origin, isPublicOrAi } = ctx;
  const { userId, claims } = ctx;
  // ==========================================================================
  // 6. GET /api/backups (Lista os snapshots automáticos do próprio usuário)
  // ==========================================================================
  if (path === "/api/backups" && request.method === "GET") {
    const tzOffset = extractTzOffsetMinutes(request, url);
    await ensurePeriodicCloudBackupFromCurrentDb(
      env.DB,
      userId,
      new Date().toISOString(),
      tzOffset
    );

    const res = await env.DB.prepare(
      `SELECT id, backup_date, revision, size_bytes, created_at
       FROM user_database_backups
       WHERE user_id = ?1
       ORDER BY created_at DESC, backup_date DESC
       LIMIT 30`
    )
      .bind(userId)
      .all();

    return jsonResponse(
      { backups: (res && res.results) || [] },
      200,
      origin
    );
  }

  // ==========================================================================
  // 7. POST /api/backups/restore (Restaura um backup diário do próprio usuário)
  // ==========================================================================
  if (path === "/api/backups/restore" && request.method === "POST") {
    const body = await request.json();
    const backupId = String(body.backupId || "");

    const backupRow = await env.DB.prepare(
      `SELECT payload FROM user_database_backups WHERE id = ?1 AND user_id = ?2`
    )
      .bind(backupId, userId)
      .first();

    if (!backupRow) {
      return jsonResponse(
        { error: "Backup não encontrado para este usuário." },
        404,
        origin
      );
    }

    try {
      await loadEncryptedPayloadFromD1(env.DB, userId, backupRow.payload);
    } catch (chunkErr) {
      return jsonResponse(
        {
          error: `Não foi possível restaurar este backup porque seus blocos foram substituídos anteriormente (${chunkErr.message}). Tente restaurar outro snapshot ou importar seu arquivo .json.`,
        },
        422,
        origin
      );
    }

    const meta = await ensureUserSyncMeta(env.DB, userId);
    const current = await env.DB.prepare(
      "SELECT revision FROM user_databases WHERE user_id = ?1"
    )
      .bind(userId)
      .first();
    const nextRev =
      Math.max(meta.seq, current ? Number(current.revision || 1) : 1) + 1;
    const nowIso = new Date().toISOString();

    await env.DB.batch([
      env.DB.prepare(
        `UPDATE user_databases SET revision = ?1, payload = ?2, updated_at = ?3 WHERE user_id = ?4`
      ).bind(nextRev, backupRow.payload, nowIso, userId),
      env.DB.prepare(
        `DELETE FROM user_sync_records WHERE user_id = ?1`
      ).bind(userId),
      env.DB.prepare(
        `UPDATE user_sync_meta SET seq = ?1, base_seq = ?1, snapshot_seq = ?1, updated_at = ?2 WHERE user_id = ?3`
      ).bind(nextRev, nowIso, userId),
    ]);

    if (typeof context.waitUntil === "function") {
      context.waitUntil(
        notifyDurableObjectSync(env, userId, {
          seq: nextRev,
          reset: true,
          changes: [],
        })
      );
    }

    return jsonResponse(
      {
        ok: true,
        revision: nextRev,
      },
      200,
      origin
    );
  }


  return null;
}
