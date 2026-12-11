// Auto-extracted from functions/api/[[route]].js
import { corsHeaders, extractTzOffsetMinutes, jsonResponse } from "../http.js";
import { deriveUserAesKey, encryptRecordWithKey } from "../crypto.js";
import { ensurePeriodicCloudBackupFromCurrentDb, loadDecryptedUserDatabase } from "../storage.js";
import {
  applySyncChangesToSnapshot,
  ensureUserSyncMeta,
  loadDecryptedSyncChangesSince,
  notifyDurableObjectSync,
} from "../sync.js";

export async function handleSyncRoutes(ctx) {
  const { context, request, env, url, path, origin, isPublicOrAi } = ctx;
  const { userId, claims } = ctx;
  // ==========================================================================
  // 3.8. GET & POST /api/sync (Motor Sync v2 Granular por Registro em Tempo Real)
  // ==========================================================================
  if (path === "/api/sync" && request.method === "GET") {
    const upgradeHeader = (request.headers.get("Upgrade") || "").toLowerCase();
    if (upgradeHeader === "websocket") {
      if (env.SYNC) {
        const doId = env.SYNC.idFromName(userId);
        const stub = env.SYNC.get(doId);
        return stub.fetch(request);
      }
      return jsonResponse(
        { ok: false, wsSupported: false, message: "Durable Object não vinculado; usando canal delta rápido." },
        426,
        origin
      );
    }

    const since = Math.max(
      0,
      parseInt(url.searchParams.get("since") || "0", 10) || 0
    );
    const meta = await ensureUserSyncMeta(env.DB, userId);

    if (url.searchParams.get("ensureBackup") === "1") {
      const tzOffset = extractTzOffsetMinutes(request, url);
      await ensurePeriodicCloudBackupFromCurrentDb(
        env.DB,
        userId,
        new Date().toISOString(),
        tzOffset
      );
    }

    // 1. Caminho ultrarrápido: cliente já está na sequência exata da nuvem
    if (since > 0 && since >= meta.seq && since >= meta.baseSeq) {
      return jsonResponse(
        {
          ok: true,
          seq: meta.seq,
          snapshotSeq: meta.snapshotSeq,
          full: false,
          fullReloadRequired: false,
          changes: [],
        },
        200,
        origin
      );
    }

    // 2. Sincronização incremental (Delta): retorna apenas os registros alterados desde `since`
    if (since > 0 && since >= meta.baseSeq && since < meta.seq) {
      const aesKey = await deriveUserAesKey(userId, env);
      const changes = await loadDecryptedSyncChangesSince(
        env.DB,
        userId,
        since,
        aesKey
      );
      return jsonResponse(
        {
          ok: true,
          seq: meta.seq,
          snapshotSeq: meta.snapshotSeq,
          full: false,
          fullReloadRequired: false,
          changes,
        },
        200,
        origin
      );
    }

    // 3. Carga inicial (`since == 0`) ou após reset/importação completa (`since < baseSeq`):
    // Instrui o cliente a baixar o snapshot binário Gzip via GET /api/db?format=binary (0.5ms CPU no Worker)
    // e aplicar os deltas posteriores a snapshotSeq localmente no navegador.
    return jsonResponse(
      {
        ok: true,
        seq: meta.seq,
        snapshotSeq: meta.snapshotSeq,
        full: false,
        fullReloadRequired: true,
        changes: [],
      },
      200,
      origin
    );
  }

  if (path === "/api/sync" && request.method === "POST") {
    let body;
    try {
      body = await request.json();
    } catch (_) {
      return jsonResponse({ error: "JSON inválido em /api/sync." }, 400, origin);
    }

    const opId = String(body.opId || "").trim();
    const clientSince = Math.max(0, Number(body.since || 0));
    const incomingChanges = Array.isArray(body.changes) ? body.changes : [];
    const meta = await ensureUserSyncMeta(env.DB, userId);
    const aesKey = await deriveUserAesKey(userId, env);

    // Verifica idempotência por opId (evita duplicação em retentativas de rede)
    if (opId) {
      const existingOp = await env.DB.prepare(
        `SELECT seq FROM user_sync_ops WHERE user_id = ?1 AND op_id = ?2`
      )
        .bind(userId, opId)
        .first();
      if (existingOp) {
        const remoteChanges =
          clientSince >= meta.baseSeq && clientSince < meta.seq
            ? await loadDecryptedSyncChangesSince(
                env.DB,
                userId,
                clientSince,
                aesKey
              )
            : [];
        return jsonResponse(
          {
            ok: true,
            duplicate: true,
            opId,
            seq: meta.seq,
            snapshotSeq: meta.snapshotSeq,
            remoteChanges,
          },
          200,
          origin
        );
      }
    }

    // Busca alterações feitas por outros dispositivos desde `clientSince` antes de gravar o lote atual
    let remoteChanges = [];
    let fullReloadRequired = false;
    if (clientSince === 0 || clientSince < meta.baseSeq) {
      fullReloadRequired = true;
    } else if (clientSince < meta.seq) {
      remoteChanges = await loadDecryptedSyncChangesSince(
        env.DB,
        userId,
        clientSince,
        aesKey
      );
    }

    // Se o cliente ainda não carregou o snapshot base ou está antes de um reset/restore,
    // exige pull completo antes de aceitar gravações para jamais corromper a base!
    if (fullReloadRequired) {
      return jsonResponse(
        {
          ok: true,
          opId,
          seq: meta.seq,
          snapshotSeq: meta.snapshotSeq,
          remoteChanges: [],
          fullReloadRequired: true,
        },
        200,
        origin
      );
    }

    if (incomingChanges.length === 0) {
      return jsonResponse(
        {
          ok: true,
          opId,
          seq: meta.seq,
          snapshotSeq: meta.snapshotSeq,
          remoteChanges,
          fullReloadRequired: false,
        },
        200,
        origin
      );
    }

    const nextSeq = meta.seq + 1;
    const nowIso = new Date().toISOString();
    const stmts = [];
    const broadcastChanges = [];

    for (const ch of incomingChanges) {
      if (!ch || !ch.coll || ch.id === undefined || ch.id === null) continue;
      const coll = String(ch.coll).trim();
      const recId = String(ch.id);
      if (!coll || !recId) continue;

      const isDel =
        Boolean(ch.deleted) || ch.data === null || ch.data === undefined;
      let encData = null;
      if (!isDel) {
        encData = await encryptRecordWithKey(JSON.stringify(ch.data), aesKey);
      }

      stmts.push(
        env.DB.prepare(
          `INSERT INTO user_sync_records (user_id, coll, record_id, encrypted_data, deleted, seq, updated_at)
           VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
           ON CONFLICT(user_id, coll, record_id) DO UPDATE SET
             encrypted_data = excluded.encrypted_data,
             deleted = excluded.deleted,
             seq = excluded.seq,
             updated_at = excluded.updated_at`
        ).bind(userId, coll, recId, encData, isDel ? 1 : 0, nextSeq, nowIso)
      );

      broadcastChanges.push({
        coll,
        id: recId,
        data: isDel ? null : ch.data,
        deleted: isDel,
        seq: nextSeq,
      });
    }

    // Executa em lotes seguros para o D1
    const BATCH_LIMIT = 75;
    for (let i = 0; i < stmts.length; i += BATCH_LIMIT) {
      await env.DB.batch(stmts.slice(i, i + BATCH_LIMIT));
    }

    const metaStmts = [
      env.DB.prepare(
        `UPDATE user_sync_meta SET seq = ?1, updated_at = ?2 WHERE user_id = ?3`
      ).bind(nextSeq, nowIso, userId),
    ];
    if (opId) {
      metaStmts.push(
        env.DB.prepare(
          `INSERT INTO user_sync_ops (user_id, op_id, seq, created_at)
           VALUES (?1, ?2, ?3, ?4)
           ON CONFLICT(user_id, op_id) DO UPDATE SET seq = excluded.seq`
        ).bind(userId, opId, nextSeq, nowIso)
      );
    }
    await env.DB.batch(metaStmts);

    if (typeof context.waitUntil === "function") {
      context.waitUntil(
        notifyDurableObjectSync(env, userId, {
          seq: nextSeq,
          opId,
          reset: false,
          changes: broadcastChanges,
        })
      );
    }

    return jsonResponse(
      {
        ok: true,
        opId,
        seq: nextSeq,
        snapshotSeq: meta.snapshotSeq,
        updatedAt: nowIso,
        remoteChanges,
        fullReloadRequired: false,
      },
      200,
      origin
    );
  }


  return null;
}
