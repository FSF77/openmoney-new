// Auto-extracted from functions/api/[[route]].js
import { corsHeaders, extractTzOffsetMinutes, jsonResponse } from "../http.js";
import {
  base64UrlDecodeToBytes,
  base64UrlEncode,
  bytesToBase64,
  compressGzip,
  createSingleFileZip,
  decompressGzip,
  decryptUserPayload,
  decryptUserPayloadToGzipBytes,
  deriveUserAesKey,
  encryptCompressedBytes,
  encryptUserPayload,
} from "../crypto.js";
const encoder = new TextEncoder();
const decoder = new TextDecoder();
import { buildAccountDeletionEmailHtml, sendResendEmail } from "../email.js";
import {
  cleanupOrphanedChunksForUser,
  defaultOpenMoneyV7Payload,
  ensurePeriodicCloudBackup,
  ensurePeriodicCloudBackupFromCurrentDb,
  loadEncryptedPayloadFromD1,
  loadEncryptedPayloadWithFallback,
  saveEncryptedPayloadToD1,
} from "../storage.js";
import {
  applySyncChangesToSnapshot,
  ensureUserSyncMeta,
  loadDecryptedSyncChangesSince,
  notifyDurableObjectSync,
} from "../sync.js";

export async function handleDbRoutes(ctx) {
  const { context, request, env, url, path, origin, isPublicOrAi } = ctx;
  const { userId, claims } = ctx;
  // ==========================================================================
  // 3.5. GET /api/db/revision ou HEAD /api/db (Consulta leve de revisão remota sem tráfego de dados)
  // ==========================================================================
  if (
    (path === "/api/db/revision" && request.method === "GET") ||
    (path === "/api/db" && request.method === "HEAD")
  ) {
    const meta = await ensureUserSyncMeta(env.DB, userId);
    const currentRev = meta.seq;
    const updatedAt = meta.updatedAt;

    if (request.method === "HEAD") {
      return new Response(null, {
        status: 200,
        headers: {
          ...corsHeaders(origin),
          "X-OpenMoney-Revision": String(currentRev),
          "X-OpenMoney-Updated-At": updatedAt,
        },
      });
    }

    return jsonResponse(
      {
        ok: true,
        revision: currentRev,
        updatedAt: updatedAt,
      },
      200,
      origin
    );
  }


  // ==========================================================================
  // 4. GET /api/db (Leitura isolada e descriptografada do openmoney.json)
  // ==========================================================================
  if (path === "/api/db" && request.method === "GET") {
    const meta = await ensureUserSyncMeta(env.DB, userId);
    const row = await env.DB.prepare(
      "SELECT schema_version, revision, payload, preferences, updated_at FROM user_databases WHERE user_id = ?1"
    )
      .bind(userId)
      .first();

    const wantBinary = url.searchParams.get("format") === "binary";

    if (!row) {
      const initial = defaultOpenMoneyV7Payload();
      if (wantBinary) {
        const gzipBytes = await compressGzip(JSON.stringify(initial));
        return new Response(gzipBytes, {
          status: 200,
          headers: {
            ...corsHeaders(origin),
            "Content-Type": "application/octet-stream",
            "X-OpenMoney-Compression": "gzip",
            "X-OpenMoney-Revision": "1",
            "X-OpenMoney-Sync-Seq": String(meta.seq),
            "X-OpenMoney-Snapshot-Seq": String(meta.snapshotSeq),
            "X-OpenMoney-Updated-At": new Date().toISOString(),
            "X-OpenMoney-Prefs": base64UrlEncode("{}"),
          },
        });
      }
      return jsonResponse(
        {
          schemaVersion: 7,
          revision: 1,
          syncSeq: meta.seq,
          snapshotSeq: meta.snapshotSeq,
          payload: initial,
          preferences: {},
          updatedAt: new Date().toISOString(),
        },
        200,
        origin
      );
    }

    try {
      const {
        encryptedPayload: fullEncrypted,
        recoveredFromBackup,
        backupRevision,
      } = await loadEncryptedPayloadWithFallback(env.DB, userId, row.payload);

      const snapshotRev = recoveredFromBackup
        ? Number(backupRevision || 1)
        : Number(row.revision || 1);
      const syncSeq = Math.max(meta.seq, snapshotRev);
      const snapshotSeq = recoveredFromBackup
        ? Math.min(snapshotRev, syncSeq)
        : Math.min(meta.snapshotSeq, syncSeq);
      const tzOffset = extractTzOffsetMinutes(request, url);

      if (wantBinary) {
        // Caminho binário ultrarrápido: retorna os bytes Gzip direto sem JSON.parse/decompress no Worker
        const gzipBytes = await decryptUserPayloadToGzipBytes(
          fullEncrypted,
          userId,
          env
        );
        if (!recoveredFromBackup) {
          await ensurePeriodicCloudBackupFromCurrentDb(
            env.DB,
            userId,
            new Date().toISOString(),
            tzOffset
          );
        }
        return new Response(gzipBytes, {
          status: 200,
          headers: {
            ...corsHeaders(origin),
            "Content-Type": "application/octet-stream",
            "X-OpenMoney-Compression": "gzip",
            "X-OpenMoney-Revision": String(snapshotRev),
            "X-OpenMoney-Sync-Seq": String(syncSeq),
            "X-OpenMoney-Snapshot-Seq": String(snapshotSeq),
            "X-OpenMoney-Updated-At": String(row.updated_at || ""),
            "X-OpenMoney-Prefs": base64UrlEncode(row.preferences || "{}"),
          },
        });
      }

      const decryptedStr = await decryptUserPayload(fullEncrypted, userId, env);
      const parsedPayload = JSON.parse(decryptedStr);

      let parsedPrefs = {};
      try {
        parsedPrefs = JSON.parse(row.preferences || "{}");
      } catch (_) {}

      if (!recoveredFromBackup) {
        await ensurePeriodicCloudBackupFromCurrentDb(
          env.DB,
          userId,
          new Date().toISOString(),
          tzOffset
        );
      }

      return jsonResponse(
        {
          schemaVersion: Number(row.schema_version || 7),
          revision: snapshotRev,
          syncSeq,
          snapshotSeq,
          payload: parsedPayload,
          preferences: parsedPrefs,
          updatedAt: row.updated_at,
        },
        200,
        origin
      );
    } catch (decryptErr) {
      // NUNCA sobrescreve user_databases ou apaga chunks em caso de erro de leitura/CPU!
      console.error(
        "Erro ao ler/descriptografar base para user_id:",
        userId,
        decryptErr
      );
      return jsonResponse(
        {
          error: `Erro temporário ao ler base criptografada na nuvem: ${
            decryptErr.message || decryptErr
          }`,
        },
        500,
        origin
      );
    }
  }

  // ==========================================================================
  // 5. PUT /api/db (Gravação criptografada AES-256-GCM + Chunking D1 + Backup Diário)
  // ==========================================================================
  if (path === "/api/db" && request.method === "PUT") {
    const contentType = (
      request.headers.get("Content-Type") || ""
    ).toLowerCase();

    let encryptedPayload = "";
    let prefsStr = "{}";
    let sizeBytes = 0;

    if (contentType.includes("application/octet-stream")) {
      // Caminho binário Gzip pré-comprimido no cliente (zero CPU de JSON/Gzip no Worker!)
      const rawBuf = await request.arrayBuffer();
      const compressedBytes = new Uint8Array(rawBuf);
      if (compressedBytes.byteLength === 0) {
        return jsonResponse({ error: "Payload binário vazio." }, 400, origin);
      }
      sizeBytes = Number(
        request.headers.get("X-OpenMoney-Raw-Size") ||
          compressedBytes.byteLength
      );
      const prefsHeader = request.headers.get("X-OpenMoney-Prefs") || "";
      if (prefsHeader) {
        try {
          prefsStr = decoder.decode(base64UrlDecodeToBytes(prefsHeader));
        } catch (_) {
          prefsStr = "{}";
        }
      }
      encryptedPayload = await encryptCompressedBytes(
        compressedBytes,
        userId,
        env
      );
    } else {
      // Compatibilidade JSON para payloads menores ou clientes legados
      const body = await request.json();
      const payloadObj = body.payload;
      const prefsObj = body.preferences || {};

      if (!payloadObj || typeof payloadObj !== "object") {
        return jsonResponse(
          { error: "Payload openmoney.json inválido." },
          400,
          origin
        );
      }
      const plainJsonStr = JSON.stringify(payloadObj);
      sizeBytes = encoder.encode(plainJsonStr).byteLength;
      encryptedPayload = await encryptUserPayload(plainJsonStr, userId, env);
      prefsStr = JSON.stringify(prefsObj);
    }

    const meta = await ensureUserSyncMeta(env.DB, userId);
    const current = await env.DB.prepare(
      "SELECT revision, payload FROM user_databases WHERE user_id = ?1"
    )
      .bind(userId)
      .first();

    const currentRev = Math.max(
      meta.seq,
      current ? Number(current.revision || 1) : 0
    );

    const isForce =
      request.headers.get("X-OpenMoney-Force") === "true" ||
      url.searchParams.get("force") === "true";

    // Proteção absoluta contra perda de dados: se a base atual no D1 é grande (chunked)
    // e o envio não tem force=true explícito, bloqueia qualquer payload vazio/pequeno (<50KB)!
    // Nota: uma base vazia com 66 categorias padrão em JSON possui ~4.2KB.
    const currentIsChunked =
      current &&
      typeof current.payload === "string" &&
      current.payload.startsWith("chunked:");
    if (currentIsChunked && sizeBytes < 50000 && !isForce) {
      return jsonResponse(
        {
          error:
            "Proteção anti-perda ativada: tentativa de sobrescrever base grande com payload vazio/reduzido bloqueada.",
        },
        409,
        origin
      );
    }

    // Modo de compactação em background enviado pelo cliente após aplicar deltas Sync v2
    const compactSeqHeader =
      request.headers.get("X-OpenMoney-Compact-Seq") ||
      url.searchParams.get("compactSeq");
    if (compactSeqHeader !== null && compactSeqHeader !== undefined) {
      if (currentIsChunked && sizeBytes < 50000) {
        return jsonResponse(
          {
            error:
              "Proteção anti-perda ativada: compactação em lote reduzido (<50KB) sobre base grande bloqueada.",
          },
          409,
          origin
        );
      }
      const compactSeq = parseInt(compactSeqHeader, 10);
      if (isNaN(compactSeq) || compactSeq < meta.seq) {
        return jsonResponse(
          {
            ok: false,
            skipped: true,
            seq: meta.seq,
          },
          200,
          origin
        );
      }
      const nowIso = new Date().toISOString();
      const tzOffset = extractTzOffsetMinutes(request, url);

      await saveEncryptedPayloadToD1(
        env.DB,
        userId,
        compactSeq,
        encryptedPayload,
        prefsStr,
        nowIso,
        tzOffset,
        sizeBytes,
        true
      );

      const minKeepSeq = Math.max(1, compactSeq - 500);
      await env.DB.batch([
        env.DB.prepare(
          `UPDATE user_sync_meta
           SET snapshot_seq = ?1, base_seq = ?2, updated_at = ?3
           WHERE user_id = ?4 AND seq = ?1`
        ).bind(compactSeq, minKeepSeq, nowIso, userId),
        env.DB.prepare(
          `DELETE FROM user_sync_records WHERE user_id = ?1 AND seq < ?2`
        ).bind(userId, minKeepSeq),
        env.DB.prepare(
          `DELETE FROM user_sync_ops WHERE user_id = ?1 AND seq < ?2`
        ).bind(userId, Math.max(1, compactSeq - 200)),
      ]);

      return jsonResponse(
        {
          ok: true,
          compacted: true,
          revision: compactSeq,
          updatedAt: nowIso,
        },
        200,
        origin
      );
    }

    // Proteção estrita contra sobrescrita e perda de dados (Concorrência Optimista)
    const baseRevHeader = request.headers.get("X-OpenMoney-Base-Revision");
    let clientBaseRev = 0;
    if (baseRevHeader !== null && baseRevHeader !== undefined) {
      clientBaseRev = parseInt(baseRevHeader, 10);
      if (!isNaN(clientBaseRev) && currentRev > clientBaseRev && !isForce) {
        return jsonResponse(
          {
            error: `Conflito de sincronização: existe uma versão mais recente na nuvem (r${currentRev} vs r${clientBaseRev}). Sincronize antes de sobrescrever.`,
            conflict: true,
            currentRevision: currentRev,
            clientRevision: clientBaseRev,
          },
          409,
          origin
        );
      }
    }

    const nextRev = Math.max(currentRev, isNaN(clientBaseRev) ? 0 : clientBaseRev) + 1;
    const nowIso = new Date().toISOString();
    const tzOffset = extractTzOffsetMinutes(request, url);

    await saveEncryptedPayloadToD1(
      env.DB,
      userId,
      nextRev,
      encryptedPayload,
      prefsStr,
      nowIso,
      tzOffset,
      sizeBytes,
      false
    );

    await env.DB.batch([
      env.DB.prepare(
        `DELETE FROM user_sync_records WHERE user_id = ?1`
      ).bind(userId),
      env.DB.prepare(
        `INSERT INTO user_sync_meta (user_id, seq, base_seq, snapshot_seq, updated_at)
         VALUES (?1, ?2, ?2, ?2, ?3)
         ON CONFLICT(user_id) DO UPDATE SET
           seq = excluded.seq,
           base_seq = excluded.base_seq,
           snapshot_seq = excluded.snapshot_seq,
           updated_at = excluded.updated_at`
      ).bind(userId, nextRev, nowIso),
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
        updatedAt: nowIso,
      },
      200,
      origin
    );
  }


  // ==========================================================================
  // 8. POST /api/db/delete ou DELETE /api/db (Exclui base existente ou conta completa)
  // ==========================================================================
  if (
    (path === "/api/db/delete" && request.method === "POST") ||
    (path === "/api/db" && request.method === "DELETE")
  ) {
    let body = {};
    try {
      body = await request.json();
    } catch (_) {}

    const confirmWord = String(body.confirm || "")
      .trim()
      .toUpperCase();
    if (confirmWord !== "EXCLUIR") {
      return jsonResponse(
        {
          error:
            "Confirmação de segurança obrigatória: digite EXCLUIR para prosseguir.",
        },
        400,
        origin
      );
    }

    const mode = String(body.mode || "db_only").trim();

    // 1. Obtém dados do usuário e base para gerar backup preventivo imutável por e-mail
    const userRow = await env.DB.prepare(
      "SELECT name, email FROM users WHERE id = ?1"
    )
      .bind(userId)
      .first();

    const targetEmail = (userRow && userRow.email) || claims.email;
    const targetName = (userRow && userRow.name) || claims.name || "";

    let backupZipBase64 = null;
    let hasBackupData = false;

    try {
      const dbRow = await env.DB.prepare(
        "SELECT payload FROM user_databases WHERE user_id = ?1"
      )
        .bind(userId)
        .first();

      if (dbRow && dbRow.payload) {
        const fullEncrypted = await loadEncryptedPayloadFromD1(
          env.DB,
          userId,
          dbRow.payload
        );
        const decryptedJson = await decryptUserPayload(
          fullEncrypted,
          userId,
          env
        );
        if (decryptedJson && decryptedJson.length > 20) {
          const zipBytes = createSingleFileZip(
            "openmoney.json",
            encoder.encode(decryptedJson)
          );
          backupZipBase64 = bytesToBase64(zipBytes);
          hasBackupData = true;
        }
      }
    } catch (e) {
      console.warn("Não foi possível gerar backup pré-exclusão para e-mail:", e.message);
    }

    if (mode === "full_account") {
      let emailDispatched = false;
      // Envia e-mail notificando a exclusão definitiva da conta e com o backup .zip ANTES de apagar
      if (targetEmail) {
        try {
          const htmlText = buildAccountDeletionEmailHtml({
            name: targetName,
            email: targetEmail,
            mode: "full_account",
            hasBackupAttachment: hasBackupData,
          });
          const attachments = hasBackupData && backupZipBase64
            ? [
                {
                  filename: "openmoney-backup-pre-exclusao.zip",
                  content: backupZipBase64,
                },
              ]
            : [];
          await sendResendEmail({
            env,
            to: targetEmail,
            subject: "OpenMoney: Confirmação de Exclusão da Conta e Backup de Segurança",
            htmlText,
            attachments,
          });
          emailDispatched = true;
        } catch (mailErr) {
          console.warn("Falha no disparo do e-mail de exclusão:", mailErr.message);
        }
      }

      await env.DB.batch([
        env.DB.prepare(
          `DELETE FROM user_sync_records WHERE user_id = ?1`
        ).bind(userId),
        env.DB.prepare(
          `DELETE FROM user_sync_ops WHERE user_id = ?1`
        ).bind(userId),
        env.DB.prepare(
          `DELETE FROM user_sync_meta WHERE user_id = ?1`
        ).bind(userId),
        env.DB.prepare(
          `DELETE FROM user_database_chunks WHERE user_id = ?1`
        ).bind(userId),
        env.DB.prepare(
          `DELETE FROM user_database_backups WHERE user_id = ?1`
        ).bind(userId),
        env.DB.prepare(
          `DELETE FROM user_audit_logs WHERE user_id = ?1`
        ).bind(userId),
        env.DB.prepare(
          `DELETE FROM user_ai_usage WHERE user_id = ?1`
        ).bind(userId),
        env.DB.prepare(
          `DELETE FROM user_databases WHERE user_id = ?1`
        ).bind(userId),
        env.DB.prepare(`DELETE FROM users WHERE id = ?1`).bind(userId),
      ]);

      return jsonResponse(
        {
          ok: true,
          deletedAccount: true,
          backupEmailed: emailDispatched,
        },
        200,
        origin
      );
    }

    // Modo db_only: apaga todos os lançamentos/blocos/backups da nuvem e recria base limpa v7
    const meta = await ensureUserSyncMeta(env.DB, userId);
    const nextRev = meta.seq + 1;
    const nowIso = new Date().toISOString();
    const freshPayload = await encryptUserPayload(
      JSON.stringify(defaultOpenMoneyV7Payload()),
      userId,
      env
    );

    await env.DB.batch([
      env.DB.prepare(
        `DELETE FROM user_sync_records WHERE user_id = ?1`
      ).bind(userId),
      env.DB.prepare(
        `DELETE FROM user_sync_ops WHERE user_id = ?1`
      ).bind(userId),
      env.DB.prepare(
        `INSERT INTO user_sync_meta (user_id, seq, base_seq, snapshot_seq, updated_at)
         VALUES (?1, ?2, ?2, ?2, ?3)
         ON CONFLICT(user_id) DO UPDATE SET
           seq = excluded.seq,
           base_seq = excluded.base_seq,
           snapshot_seq = excluded.snapshot_seq,
           updated_at = excluded.updated_at`
      ).bind(userId, nextRev, nowIso),
      env.DB.prepare(
        `DELETE FROM user_database_chunks WHERE user_id = ?1`
      ).bind(userId),
      env.DB.prepare(
        `DELETE FROM user_database_backups WHERE user_id = ?1`
      ).bind(userId),
      env.DB.prepare(
        `INSERT INTO user_databases (user_id, schema_version, revision, payload, preferences, updated_at)
         VALUES (?1, 7, ?2, ?3, '{}', ?4)
         ON CONFLICT(user_id) DO UPDATE SET
           schema_version = 7,
           revision = excluded.revision,
           payload = excluded.payload,
           updated_at = excluded.updated_at`
      ).bind(userId, nextRev, freshPayload, nowIso),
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

    // Envia e-mail notificando a reinicialização da base e com o backup .zip
    let emailDispatched = false;
    if (targetEmail) {
      try {
        const htmlText = buildAccountDeletionEmailHtml({
          name: targetName,
          email: targetEmail,
          mode: "db_only",
          hasBackupAttachment: hasBackupData,
        });
        const attachments = hasBackupData && backupZipBase64
          ? [
              {
                filename: "openmoney-backup-pre-exclusao.zip",
                content: backupZipBase64,
              },
            ]
          : [];
        await sendResendEmail({
          env,
          to: targetEmail,
          subject: "OpenMoney: Confirmação de Exclusão da Base e Backup de Segurança",
          htmlText,
          attachments,
        });
        emailDispatched = true;
      } catch (mailErr) {
        console.warn("Falha no disparo do e-mail de exclusão de base:", mailErr.message);
      }
    }

    return jsonResponse(
      {
        ok: true,
        deletedAccount: false,
        revision: nextRev,
        backupEmailed: emailDispatched,
      },
      200,
      origin
    );
  }


  return null;
}
