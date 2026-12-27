// Auto-extracted from functions/api/[[route]].js
import { extractTzOffsetMinutes, formatClientLocalTime, parseBackupLocalPeriod } from "./http.js";
const encoder = new TextEncoder();
import {
  compressGzip,
  decompressGzip,
  decryptUserPayload,
  decryptUserPayloadToGzipBytes,
  deriveUserAesKey,
  encryptCompressedBytes,
  encryptRecordWithKey,
  encryptUserPayload,
} from "./crypto.js";
import {
  applySyncChangesToSnapshot,
  ensureUserSyncMeta,
  loadDecryptedSyncChangesSince,
  notifyDurableObjectSync,
} from "./sync.js";

const MAX_D1_CHUNK_CHARS = 380000; // ~380 KB por query SQL (limite D1 = 1 MB)
const ORPHAN_CHUNK_GRACE_MS = 10 * 60 * 1000; // 10 min: evita apagar blocos de uploads em andamento

export function parseChunkRange(rawPayload) {
  if (!rawPayload || typeof rawPayload !== "string") return null;
  if (rawPayload.startsWith("chunked:v3:")) {
    const parts = rawPayload.split(":");
    const batchSlot = Number(parts[2] || 0);
    const count = Number(parts[3] || 0);
    if (batchSlot > 0 && count > 0) {
      return { start: batchSlot, end: batchSlot + count };
    }
  } else if (rawPayload.startsWith("chunked:v2:")) {
    const parts = rawPayload.split(":");
    const count = Number(parts[2] || 0);
    if (count > 0) {
      return { start: 0, end: count };
    }
  }
  return null;
}

export async function cleanupOrphanedChunksForUser(db, userId, options = {}) {
  try {
    const ranges = [];
    if (options && options.excludeRange) {
      ranges.push(options.excludeRange);
    }
    const nowMs =
      options && Number.isFinite(options.nowMs) ? options.nowMs : Date.now();

    const mainRow = await db
      .prepare(`SELECT payload FROM user_databases WHERE user_id = ?1`)
      .bind(userId)
      .first();
    if (mainRow && mainRow.payload) {
      const r = parseChunkRange(mainRow.payload);
      if (r) ranges.push(r);
    }

    const backupRows = await db
      .prepare(`SELECT payload FROM user_database_backups WHERE user_id = ?1`)
      .bind(userId)
      .all();
    for (const b of (backupRows && backupRows.results) || []) {
      const r = parseChunkRange(b.payload);
      if (r) ranges.push(r);
    }

    let chunkRows;
    try {
      chunkRows = await db
        .prepare(
          `SELECT chunk_index, created_at FROM user_database_chunks WHERE user_id = ?1`
        )
        .bind(userId)
        .all();
    } catch (_) {
      chunkRows = await db
        .prepare(
          `SELECT chunk_index FROM user_database_chunks WHERE user_id = ?1`
        )
        .bind(userId)
        .all();
    }
    const allChunks = (chunkRows && chunkRows.results) || [];
    const toDelete = [];
    for (const c of allChunks) {
      const idx = Number(c.chunk_index);
      const isReferenced = ranges.some((r) => idx >= r.start && idx < r.end);
      if (isReferenced) continue;

      if (c.created_at) {
        const createdMs = Date.parse(c.created_at);
        if (
          Number.isFinite(createdMs) &&
          nowMs - createdMs < ORPHAN_CHUNK_GRACE_MS
        ) {
          continue;
        }
      }
      toDelete.push(idx);
    }

    const BATCH_SIZE = 50;
    for (let i = 0; i < toDelete.length; i += BATCH_SIZE) {
      const slice = toDelete.slice(i, i + BATCH_SIZE);
      await db.batch(
        slice.map((idx) =>
          db
            .prepare(
              `DELETE FROM user_database_chunks WHERE user_id = ?1 AND chunk_index = ?2`
            )
            .bind(userId, idx)
        )
      );
    }
  } catch (e) {
    console.warn("Aviso ao limpar chunks órfãos:", e);
  }
}

const MAX_DAILY_AUTO_BACKUPS = 4;
const MIN_BACKUP_INTERVAL_MINUTES = 180;
const MIN_PERIOD_CHANGE_INTERVAL_MINUTES = 30;
const CLOUD_BACKUP_RETENTION_DAYS = 15;
const CLOUD_BACKUP_MIN_KEEP = 28;


export async function pruneOldCloudBackups(db, userId) {
  try {
    const cutoffIso = new Date(
      Date.now() - CLOUD_BACKUP_RETENTION_DAYS * 86400 * 1000
    ).toISOString();
    await db
      .prepare(
        `DELETE FROM user_database_backups
         WHERE user_id = ?1
           AND created_at < ?2
           AND id NOT IN (
             SELECT id FROM user_database_backups
             WHERE user_id = ?1
             ORDER BY created_at DESC, backup_date DESC
             LIMIT ?3
           )`
      )
      .bind(userId, cutoffIso, CLOUD_BACKUP_MIN_KEEP)
      .run();
  } catch (_) {}
}

export async function ensurePeriodicCloudBackup(
  db,
  {
    userId,
    revision,
    encryptedPayloadOrMarker,
    sizeBytes,
    nowIso,
    tzOffsetMinutes = -180,
    forceNew = false,
    isCompaction = false,
    skipAntiWipe = false,
  }
) {
  if (!userId || !encryptedPayloadOrMarker) return false;

  const localNow = formatClientLocalTime(nowIso, tzOffsetMinutes);
  const dateStr = localNow.dateStr;

  try {
    const todayRes = await db
      .prepare(
        `SELECT id, backup_date, revision, size_bytes, created_at
         FROM user_database_backups
         WHERE user_id = ?1 AND backup_date LIKE ?2
         ORDER BY created_at DESC, backup_date DESC`
      )
      .bind(userId, `${dateStr}%`)
      .all();

    const todayBackups = (todayRes && todayRes.results) || [];

    const lastAny = await db
      .prepare(
        `SELECT size_bytes FROM user_database_backups
         WHERE user_id = ?1
         ORDER BY created_at DESC, backup_date DESC
         LIMIT 1`
      )
      .bind(userId)
      .first();

    if (
      !skipAntiWipe &&
      lastAny &&
      Number(lastAny.size_bytes || 0) >= 2000 &&
      sizeBytes < Number(lastAny.size_bytes) / 2
    ) {
      return false;
    }

    if (todayBackups.length > 0) {
      const latest = todayBackups[0];
      const latestSize = Number(latest.size_bytes || 0);
      const latestCreatedMs = Date.parse(latest.created_at || "");
      const elapsedSec = Number.isFinite(latestCreatedMs)
        ? Math.max(0, (localNow.utcMs - latestCreatedMs) / 1000)
        : 999999;

      if (
        !skipAntiWipe &&
        latestSize >= 2000 &&
        sizeBytes < latestSize / 2
      ) {
        return false;
      }

      const shouldUpgradeEmpty = latestSize < 2000 && sizeBytes >= 2000;
      const shouldUpdateFreshCompaction =
        isCompaction &&
        elapsedSec < 60 &&
        Number(revision || 0) > Number(latest.revision || 0);

      if (!forceNew && (shouldUpgradeEmpty || shouldUpdateFreshCompaction)) {
        await db
          .prepare(
            `UPDATE user_database_backups
             SET revision = ?1, size_bytes = ?2, payload = ?3, created_at = ?4
             WHERE id = ?5 AND user_id = ?6`
          )
          .bind(
            revision,
            sizeBytes,
            encryptedPayloadOrMarker,
            nowIso,
            latest.id,
            userId
          )
          .run();
        return true;
      }

      if (!forceNew) {
        if (todayBackups.length >= MAX_DAILY_AUTO_BACKUPS) {
          return false;
        }
        const elapsedMinutes = elapsedSec / 60;
        const latestPeriod = parseBackupLocalPeriod(latest, tzOffsetMinutes);
        const periodChanged = localNow.period !== latestPeriod;
        if (
          elapsedMinutes < MIN_BACKUP_INTERVAL_MINUTES &&
          !(periodChanged && elapsedMinutes >= MIN_PERIOD_CHANGE_INTERVAL_MINUTES)
        ) {
          return false;
        }
      }
    }

    const existingIds = new Set(todayBackups.map((b) => String(b.id || "")));
    let slotIdx = 1;
    while (existingIds.has(`${userId}_${dateStr}_${slotIdx}`)) {
      slotIdx++;
    }
    const backupId = `${userId}_${dateStr}_${slotIdx}`;

    const existingDates = new Set(
      todayBackups.map((b) => String(b.backup_date || ""))
    );
    let backupDateLabel = localNow.label;
    if (existingDates.has(backupDateLabel)) {
      backupDateLabel = `${localNow.label}:${localNow.secStr}`;
      if (existingDates.has(backupDateLabel)) {
        backupDateLabel = `${localNow.label}:${localNow.secStr}_${slotIdx}`;
      }
    }

    await db
      .prepare(
        `INSERT INTO user_database_backups (id, user_id, backup_date, revision, size_bytes, payload, created_at)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)`
      )
      .bind(
        backupId,
        userId,
        backupDateLabel,
        revision,
        sizeBytes,
        encryptedPayloadOrMarker,
        nowIso
      )
      .run();

    await pruneOldCloudBackups(db, userId);
    return true;
  } catch (_) {
    return false;
  }
}

export async function ensurePeriodicCloudBackupFromCurrentDb(
  db,
  userId,
  nowIso,
  tzOffsetMinutes = -180
) {
  if (!db || !userId) return false;
  try {
    const row = await db
      .prepare(
        `SELECT revision, payload FROM user_databases WHERE user_id = ?1`
      )
      .bind(userId)
      .first();
    if (!row || !row.payload) return false;

    const meta = await ensureUserSyncMeta(db, userId);
    const rev = Math.max(Number(row.revision || 1), Number(meta.snapshotSeq || 1));

    // Tenta reutilizar o size_bytes exato se este mesmo payload já tiver sido salvo em backup
    const matchedBackup = await db
      .prepare(
        `SELECT size_bytes FROM user_database_backups
         WHERE user_id = ?1 AND payload = ?2
         LIMIT 1`
      )
      .bind(userId, row.payload)
      .first();

    let sizeBytes = matchedBackup ? Number(matchedBackup.size_bytes || 0) : 0;
    const isChunked =
      typeof row.payload === "string" && row.payload.startsWith("chunked:");
    if (sizeBytes <= 0) {
      if (isChunked) {
        const r = parseChunkRange(row.payload);
        if (r) {
          const sumRow = await db
            .prepare(
              `SELECT COALESCE(SUM(LENGTH(chunk_data)), 0) AS total
               FROM user_database_chunks
               WHERE user_id = ?1 AND chunk_index >= ?2 AND chunk_index < ?3`
            )
            .bind(userId, r.start, r.end)
            .first();
          sizeBytes = Number((sumRow && sumRow.total) || 0);
        }
      } else {
        sizeBytes = String(row.payload).length;
      }
    }

    const created = await ensurePeriodicCloudBackup(db, {
      userId,
      revision: rev,
      encryptedPayloadOrMarker: row.payload,
      sizeBytes,
      nowIso,
      tzOffsetMinutes,
      skipAntiWipe: isChunked,
    });
    if (created) {
      await cleanupOrphanedChunksForUser(db, userId);
    }
    return created;
  } catch (_) {
    return false;
  }
}

export async function saveEncryptedPayloadToD1(
  db,
  userId,
  nextRev,
  encryptedPayload,
  prefsStr,
  nowIso,
  tzOffsetMinutes,
  sizeBytes,
  isCompaction = false
) {
  if (encryptedPayload.length <= MAX_D1_CHUNK_CHARS) {
    await db
      .prepare(
        `INSERT INTO user_databases (user_id, schema_version, revision, payload, preferences, updated_at)
         VALUES (?1, 7, ?2, ?3, ?4, ?5)
         ON CONFLICT(user_id) DO UPDATE SET
           schema_version = 7,
           revision = excluded.revision,
           payload = excluded.payload,
           preferences = excluded.preferences,
           updated_at = excluded.updated_at`
      )
      .bind(userId, nextRev, encryptedPayload, prefsStr, nowIso)
      .run();

    await ensurePeriodicCloudBackup(db, {
      userId,
      revision: nextRev,
      encryptedPayloadOrMarker: encryptedPayload,
      sizeBytes,
      nowIso,
      tzOffsetMinutes,
      isCompaction,
    });

    await cleanupOrphanedChunksForUser(db, userId);
  } else {
    // Copy-On-Write (MVCC): usa um batchSlot exclusivo por gravação para que uploads
    // simultâneos ou interrompidos JAMAIS misturem blocos de IVs AES-GCM diferentes!
    const chunks = [];
    for (let i = 0; i < encryptedPayload.length; i += MAX_D1_CHUNK_CHARS) {
      chunks.push(encryptedPayload.slice(i, i + MAX_D1_CHUNK_CHARS));
    }

    const batchSlot =
      (Math.floor(Math.random() * 899999) + 100000) * 1000; // ex: 543210000 (suporta até 1000 blocos)

    for (let idx = 0; idx < chunks.length; idx++) {
      try {
        await db
          .prepare(
            `INSERT INTO user_database_chunks (user_id, chunk_index, chunk_data, created_at)
             VALUES (?1, ?2, ?3, ?4)
             ON CONFLICT(user_id, chunk_index) DO UPDATE SET
               chunk_data = excluded.chunk_data,
               created_at = excluded.created_at`
          )
          .bind(userId, batchSlot + idx, chunks[idx], nowIso)
          .run();
      } catch (_) {
        await db
          .prepare(
            `INSERT INTO user_database_chunks (user_id, chunk_index, chunk_data)
             VALUES (?1, ?2, ?3)
             ON CONFLICT(user_id, chunk_index) DO UPDATE SET
               chunk_data = excluded.chunk_data`
          )
          .bind(userId, batchSlot + idx, chunks[idx])
          .run();
      }
    }

    // Verifica integridade dos blocos gravados antes de atualizar o ponteiro em user_databases
    const checkRow = await db
      .prepare(
        `SELECT COUNT(*) AS cnt FROM user_database_chunks
         WHERE user_id = ?1 AND chunk_index >= ?2 AND chunk_index < ?3`
      )
      .bind(userId, batchSlot, batchSlot + chunks.length)
      .first();
    const writtenCount = Number((checkRow && checkRow.cnt) || 0);
    if (writtenCount !== chunks.length) {
      throw new Error(
        `Falha de integridade ao gravar blocos v3 no D1 (${writtenCount}/${chunks.length}).`
      );
    }

    const marker = `chunked:v3:${batchSlot}:${chunks.length}`;
    await db
      .prepare(
        `INSERT INTO user_databases (user_id, schema_version, revision, payload, preferences, updated_at)
         VALUES (?1, 7, ?2, ?3, ?4, ?5)
         ON CONFLICT(user_id) DO UPDATE SET
           schema_version = 7,
           revision = excluded.revision,
           payload = excluded.payload,
           preferences = excluded.preferences,
           updated_at = excluded.updated_at`
      )
      .bind(userId, nextRev, marker, prefsStr, nowIso)
      .run();

    await ensurePeriodicCloudBackup(db, {
      userId,
      revision: nextRev,
      encryptedPayloadOrMarker: marker,
      sizeBytes,
      nowIso,
      tzOffsetMinutes,
      isCompaction,
    });

    // Limpa apenas blocos antigos que não são referenciados nem por user_databases nem por user_database_backups
    await cleanupOrphanedChunksForUser(db, userId, {
      excludeRange: { start: batchSlot, end: batchSlot + chunks.length },
    });
  }
}

export async function loadEncryptedPayloadFromD1(db, userId, rawPayloadField) {
  if (!rawPayloadField) {
    return rawPayloadField;
  }
  if (rawPayloadField.startsWith("chunked:v3:")) {
    const partsMeta = rawPayloadField.split(":");
    const batchSlot = Number(partsMeta[2] || 0);
    const totalChunks = Number(partsMeta[3] || 0);
    const parts = [];
    for (let idx = 0; idx < totalChunks; idx++) {
      const cRow = await db
        .prepare(
          `SELECT chunk_data FROM user_database_chunks WHERE user_id = ?1 AND chunk_index = ?2`
        )
        .bind(userId, batchSlot + idx)
        .first();
      if (!cRow || !cRow.chunk_data) {
        throw new Error(
          `Bloco v3 ${idx + 1}/${totalChunks} não localizado no D1.`
        );
      }
      parts.push(cRow.chunk_data);
    }
    return parts.join("");
  }
  if (rawPayloadField.startsWith("chunked:v2:")) {
    const totalChunks = Number(rawPayloadField.split(":")[2] || 0);
    const parts = [];
    for (let idx = 0; idx < totalChunks; idx++) {
      const cRow = await db
        .prepare(
          `SELECT chunk_data FROM user_database_chunks WHERE user_id = ?1 AND chunk_index = ?2`
        )
        .bind(userId, idx)
        .first();
      if (!cRow || !cRow.chunk_data) {
        throw new Error(
          `Bloco v2 ${idx + 1}/${totalChunks} não localizado no D1.`
        );
      }
      parts.push(cRow.chunk_data);
    }
    return parts.join("");
  }
  return rawPayloadField;
}

export async function loadEncryptedPayloadWithFallback(
  db,
  userId,
  primaryPayloadField
) {
  try {
    const encryptedPayload = await loadEncryptedPayloadFromD1(
      db,
      userId,
      primaryPayloadField
    );
    return {
      encryptedPayload,
      recoveredFromBackup: false,
      backupRevision: null,
      payloadField: primaryPayloadField,
    };
  } catch (primaryErr) {
    if (
      typeof primaryPayloadField !== "string" ||
      !primaryPayloadField.startsWith("chunked:")
    ) {
      throw primaryErr;
    }

    const backupRes = await db
      .prepare(
        `SELECT id, revision, payload, backup_date, created_at
         FROM user_database_backups
         WHERE user_id = ?1
         ORDER BY revision DESC, created_at DESC
         LIMIT 15`
      )
      .bind(userId)
      .all();

    const backups = (backupRes && backupRes.results) || [];
    for (const backup of backups) {
      if (!backup || !backup.payload || backup.payload === primaryPayloadField) {
        continue;
      }
      try {
        const encryptedPayload = await loadEncryptedPayloadFromD1(
          db,
          userId,
          backup.payload
        );
        const backupRev = Number(backup.revision || 1);
        console.warn(
          `[Self-Heal] Recuperação automática de snapshot chunked para user_id=${userId} via backup id=${backup.id} (rev=${backupRev}).`
        );
        try {
          await db
            .prepare(
              `UPDATE user_databases SET payload = ?1, revision = ?2 WHERE user_id = ?3 AND payload = ?4`
            )
            .bind(backup.payload, backupRev, userId, primaryPayloadField)
            .run();
        } catch (_) {}
        return {
          encryptedPayload,
          recoveredFromBackup: true,
          backupRevision: backupRev,
          payloadField: backup.payload,
        };
      } catch (_) {
        // Tenta o próximo backup íntegro
      }
    }

    throw primaryErr;
  }
}

export function defaultOpenMoneyV7Payload() {
  return {
    v: 7,
    accounts: [
      {
        id: "a1",
        name: "Conta Corrente",
        type: "Corrente",
        opening: 0,
      },
    ],
    cats: [
      { name: "Alimentação", parent: null, type: "Despesa" },
      { name: "Bares e Restaurantes", parent: "Alimentação", type: "Despesa" },
      { name: "Mercado", parent: "Alimentação", type: "Despesa" },
      { name: "Assinaturas e Serviços", parent: null, type: "Despesa" },
      { name: "Apple", parent: "Assinaturas e Serviços", type: "Despesa" },
      { name: "Games", parent: "Assinaturas e Serviços", type: "Despesa" },
      { name: "Google", parent: "Assinaturas e Serviços", type: "Despesa" },
      { name: "IA", parent: "Assinaturas e Serviços", type: "Despesa" },
      { name: "Microsoft", parent: "Assinaturas e Serviços", type: "Despesa" },
      { name: "Nintendo", parent: "Assinaturas e Serviços", type: "Despesa" },
      { name: "Sites e Domínios", parent: "Assinaturas e Serviços", type: "Despesa" },
      { name: "Streaming", parent: "Assinaturas e Serviços", type: "Despesa" },
      { name: "Casa", parent: null, type: "Despesa" },
      { name: "Água, Esgoto", parent: "Casa", type: "Despesa" },
      { name: "Condomínio", parent: "Casa", type: "Despesa" },
      { name: "Despesas da casa", parent: "Casa", type: "Despesa" },
      { name: "Eletricidade", parent: "Casa", type: "Despesa" },
      { name: "Gás", parent: "Casa", type: "Despesa" },
      { name: "Internet", parent: "Casa", type: "Despesa" },
      { name: "IPTU", parent: "Casa", type: "Despesa" },
      { name: "Telefonia", parent: "Casa", type: "Despesa" },
      { name: "TV", parent: "Casa", type: "Despesa" },
      { name: "Compras", parent: null, type: "Despesa" },
      { name: "Automóveis", parent: "Compras", type: "Despesa" },
      { name: "Eletrodomésticos", parent: "Compras", type: "Despesa" },
      { name: "Eletrônicos e Informática", parent: "Compras", type: "Despesa" },
      { name: "Móveis", parent: "Compras", type: "Despesa" },
      { name: "Músicas & Filmes", parent: "Compras", type: "Despesa" },
      { name: "Softwares", parent: "Compras", type: "Despesa" },
      { name: "Videogames", parent: "Compras", type: "Despesa" },
      { name: "Cuidados pessoais", parent: null, type: "Despesa" },
      { name: "Educação", parent: null, type: "Despesa" },
      { name: "Família", parent: null, type: "Despesa" },
      { name: "Festas", parent: null, type: "Despesa" },
      { name: "Impostos e Taxas", parent: null, type: "Despesa" },
      { name: "Investimentos (D)", parent: null, type: "Despesa" },
      { name: "Lazer e hobbies", parent: null, type: "Despesa" },
      { name: "Academia", parent: "Lazer e hobbies", type: "Despesa" },
      { name: "Cinema, Teatro", parent: "Lazer e hobbies", type: "Despesa" },
      { name: "Diversão", parent: "Lazer e hobbies", type: "Despesa" },
      { name: "Saúde", parent: null, type: "Despesa" },
      { name: "Medicamentos", parent: "Saúde", type: "Despesa" },
      { name: "Médicos", parent: "Saúde", type: "Despesa" },
      { name: "Plano de saúde", parent: "Saúde", type: "Despesa" },
      { name: "Seguro de Vida", parent: "Saúde", type: "Despesa" },
      { name: "Terapeutas", parent: "Saúde", type: "Despesa" },
      { name: "Transporte", parent: null, type: "Despesa" },
      { name: "Combustível", parent: "Transporte", type: "Despesa" },
      { name: "Documentação", parent: "Transporte", type: "Despesa" },
      { name: "Estacionamento, Pedágio", parent: "Transporte", type: "Despesa" },
      { name: "Manutenção, Serviços", parent: "Transporte", type: "Despesa" },
      { name: "Metro, Ônibus, Taxi", parent: "Transporte", type: "Despesa" },
      { name: "Multas", parent: "Transporte", type: "Despesa" },
      { name: "Seguro Auto", parent: "Transporte", type: "Despesa" },
      { name: "Viagem", parent: null, type: "Despesa" },
      { name: "Cashback", parent: null, type: "Receita" },
      { name: "Investimentos (C)", parent: null, type: "Receita" },
      { name: "Renda", parent: null, type: "Receita" },
      { name: "Distribuição de Lucros", parent: "Renda", type: "Receita" },
      { name: "Pró-labore", parent: "Renda", type: "Receita" },
      { name: "Outras Rendas", parent: null, type: "Receita" },
      { name: "Benefícios", parent: "Outras Rendas", type: "Receita" },
      { name: "Devolução de impostos", parent: "Outras Rendas", type: "Receita" },
      { name: "Prestação de Serviços", parent: "Outras Rendas", type: "Receita" },
      { name: "Reembolso", parent: "Outras Rendas", type: "Receita" },
      { name: "Rendimentos", parent: null, type: "Receita" },
      { name: "Vendas", parent: null, type: "Receita" },
      { name: "Automóveis", parent: "Vendas", type: "Receita" },
      { name: "Eletrodomésticos", parent: "Vendas", type: "Receita" },
      { name: "Eletrônicos e Informática", parent: "Vendas", type: "Receita" },
      { name: "Móveis", parent: "Vendas", type: "Receita" },
    ],
    txs: [],
    recs: [],
    budgets: {},
  };
}


export function formatCurrencyCents(cents, currency = "BRL") {
  const val = Number(cents || 0) / 100;
  return new Intl.NumberFormat("pt-BR", {
    style: "currency",
    currency: currency || "BRL",
  }).format(val);
}

export function addMonthsIso(dateIso, months) {
  if (!months) return dateIso;
  const parts = String(dateIso || "").split("-");
  if (parts.length < 3) return dateIso;
  let y = parseInt(parts[0], 10);
  let m = parseInt(parts[1], 10);
  let d = parseInt(parts[2], 10);
  m += months;
  while (m > 12) {
    m -= 12;
    y++;
  }
  while (m < 1) {
    m += 12;
    y--;
  }
  const mm = String(m).padStart(2, "0");
  const dd = String(Math.min(d, 28)).padStart(2, "0");
  return `${y}-${mm}-${dd}`;
}

export async function loadDecryptedUserDatabase(env, userId) {
  const row = await env.DB.prepare(
    "SELECT schema_version, revision, payload, preferences, updated_at FROM user_databases WHERE user_id = ?1"
  )
    .bind(userId)
    .first();

  if (!row || !row.payload) {
    return {
      db: defaultOpenMoneyV7Payload(),
      revision: 1,
      preferences: {},
      isNew: true,
    };
  }

  const {
    encryptedPayload: fullEncrypted,
    recoveredFromBackup,
    backupRevision,
  } = await loadEncryptedPayloadWithFallback(env.DB, userId, row.payload);
  const plainStr = await decryptUserPayload(fullEncrypted, userId, env);
  let parsed;
  try {
    parsed = JSON.parse(plainStr);
  } catch (_) {
    parsed = defaultOpenMoneyV7Payload();
  }
  let prefs = {};
  try {
    prefs = JSON.parse(row.preferences || "{}");
  } catch (_) {}

  // Aplica alterações incrementais em user_sync_records posteriores ao snapshot carregado
  const meta = await ensureUserSyncMeta(env.DB, userId);
  const snapSeq = recoveredFromBackup
    ? Number(backupRevision || 1)
    : Math.max(Number(row.revision || 1), Number(meta.snapshotSeq || 1));
  if (meta.seq > snapSeq) {
    const aesKey = await deriveUserAesKey(userId, env);
    const uncompacted = await loadDecryptedSyncChangesSince(
      env.DB,
      userId,
      snapSeq,
      aesKey
    );
    if (uncompacted.length > 0) {
      applySyncChangesToSnapshot(parsed, prefs, uncompacted);
    }
  }

  return {
    db: parsed,
    revision: Number(meta.seq || row.revision || 1),
    preferences: prefs,
    isNew: false,
  };
}

export async function saveDecryptedUserDatabase(
  env,
  userId,
  dbObj,
  prefsObj = {},
  syncChanges = null
) {
  const meta = await ensureUserSyncMeta(env.DB, userId);
  const nextSeq = (meta.seq || 1) + 1;
  const nowIso = new Date().toISOString();
  const plainJsonStr = JSON.stringify(dbObj);
  const sizeBytes = encoder.encode(plainJsonStr).byteLength;
  const encryptedPayload = await encryptUserPayload(plainJsonStr, userId, env);
  const prefsStr = JSON.stringify(prefsObj || {});
  const aesKey = await deriveUserAesKey(userId, env);

  // 1. Grava o snapshot completo criptografado em user_databases
  await saveEncryptedPayloadToD1(
    env.DB,
    userId,
    nextSeq,
    encryptedPayload,
    prefsStr,
    nowIso,
    0,
    sizeBytes,
    false
  );

  // 2. Grava cada delta em user_sync_records para que clientes conectados via Sync v2
  // (WebSocket ou HTTP polling) recebam a alteração imediatamente e integrem em suas memórias locais!
  if (Array.isArray(syncChanges) && syncChanges.length > 0) {
    const stmts = [];
    for (const ch of syncChanges) {
      if (!ch || !ch.coll || ch.id === undefined || ch.id === null) continue;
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
        ).bind(
          userId,
          String(ch.coll),
          String(ch.id),
          encData,
          isDel ? 1 : 0,
          nextSeq,
          nowIso
        )
      );
    }
    if (stmts.length > 0) {
      await env.DB.batch(stmts);
    }
  }

  // 3. Atualiza user_sync_meta: seq = nextSeq, snapshot_seq = nextSeq
  // Como acabamos de gravar o snapshot completo em user_databases, snapshot_seq avança junto!
  await env.DB.prepare(
    "UPDATE user_sync_meta SET seq = ?1, snapshot_seq = ?1, updated_at = ?2 WHERE user_id = ?3"
  )
    .bind(nextSeq, nowIso, userId)
    .run();

  // 4. Notifica o Durable Object com as alterações reais para broadcast instantâneo via WebSocket
  const broadcastChanges = (syncChanges || []).map((ch) => ({
    coll: String(ch.coll),
    id: String(ch.id),
    data: ch.deleted ? null : ch.data,
    deleted: Boolean(ch.deleted),
    seq: nextSeq,
  }));

  await notifyDurableObjectSync(env, userId, {
    seq: nextSeq,
    reset: false,
    changes: broadcastChanges,
  });

  return nextSeq;
}

export const MCP_TOOLS = [
  {
    name: "openmoney_get_financial_overview",
    description:
      "Obtém resumo financeiro consolidado: patrimônio líquido, saldo em contas bancárias e carteiras, status das faturas de cartões de crédito (fechamento, vencimento e total) e totais de receitas, despesas e resultado do mês.",
    inputSchema: {
      type: "object",
      properties: {
        month: {
          type: "string",
          description:
            "Mês no formato YYYY-MM (ex: 2026-11). Se omitido, usa o mês atual.",
        },
      },
    },
  },
  {
    name: "openmoney_list_transactions",
    description:
      "Lista e pesquisa transações no OpenMoney com filtros flexíveis por período, conta, categoria, texto livre ou status de conciliação.",
    inputSchema: {
      type: "object",
      properties: {
        startDate: {
          type: "string",
          description: "Data inicial no formato YYYY-MM-DD",
        },
        endDate: {
          type: "string",
          description: "Data final no formato YYYY-MM-DD",
        },
        accountId: {
          type: "string",
          description: "ID ou nome da conta para filtrar",
        },
        category: {
          type: "string",
          description:
            "Nome ou caminho da categoria (também busca dentro de lançamentos rateados)",
        },
        search: {
          type: "string",
          description: "Termo de busca no favorecido (payee) ou notas (memo)",
        },
        onlyUnreconciled: {
          type: "boolean",
          description: "Se true, filtra apenas transações não conciliadas",
        },
        limit: {
          type: "number",
          description:
            "Limite máximo de registros a retornar (padrão: 35, máx: 100)",
        },
      },
    },
  },
  {
    name: "openmoney_get_cashflow_projection",
    description:
      "Calcula a projeção futura de fluxo de caixa mês a mês (contas a pagar e receber, parcelamentos, despesas recorrentes e saldo projetado).",
    inputSchema: {
      type: "object",
      properties: {
        monthsAhead: {
          type: "number",
          description:
            "Quantidade de meses futuros para projetar (1 a 12, padrão: 3)",
        },
      },
    },
  },
  {
    name: "openmoney_create_transaction",
    description:
      "Cria uma nova despesa, receita ou transferência no OpenMoney. Registrado com auditoria [MCP Remoto] nos logs do sistema.",
    inputSchema: {
      type: "object",
      required: ["date", "accountId", "payee", "amountCents"],
      properties: {
        date: {
          type: "string",
          description: "Data da transação no formato YYYY-MM-DD",
        },
        accountId: {
          type: "string",
          description: "ID ou nome da conta de origem/débito",
        },
        payee: {
          type: "string",
          description: "Nome do estabelecimento, favorecido ou descrição",
        },
        category: {
          type: "string",
          description:
            "Categoria da transação (ex: Alimentação › Restaurante)",
        },
        amountCents: {
          type: "number",
          description:
            "Valor em centavos inteiros (negativo para despesa, positivo para receita, ex: -4590 para R$ 45,90)",
        },
        memo: {
          type: "string",
          description: "Observação opcional da transação",
        },
        tags: {
          type: "array",
          items: { type: "string" },
          description:
            'Lista de tags (sem #, ex: ["Viagem", "Trabalho"])',
        },
        toAccountId: {
          type: "string",
          description: "Se for transferência, ID ou nome da conta de destino",
        },
        installments: {
          type: "number",
          description: "Número total de parcelas (padrão 1)",
        },
        splits: {
          type: "array",
          description:
            "Rateio opcional em múltiplas categorias (não usar em transferências). A soma dos amountCents deve igualar o amountCents total do lançamento.",
          items: {
            type: "object",
            required: ["category", "amountCents"],
            properties: {
              category: {
                type: "string",
                description: "Categoria da fatia (ex: Alimentação › Mercado)",
              },
              amountCents: {
                type: "number",
                description:
                  "Valor da fatia em centavos inteiros com sinal (ex: -20000 para despesa de R$ 200,00)",
              },
              memo: {
                type: "string",
                description: "Observação opcional desta fatia",
              },
            },
          },
        },
      },
    },
  },
  {
    name: "openmoney_update_transaction",
    description:
      "Atualiza um lançamento existente pelo ID (alteração de valor, categoria, favorecido, data ou nota). Registrado nos logs de auditoria.",
    inputSchema: {
      type: "object",
      required: ["transactionId"],
      properties: {
        transactionId: {
          type: "string",
          description: "ID da transação a ser editada",
        },
        payee: {
          type: "string",
          description: "Novo favorecido/estabelecimento",
        },
        category: { type: "string", description: "Nova categoria" },
        amountCents: { type: "number", description: "Novo valor em centavos" },
        date: { type: "string", description: "Nova data YYYY-MM-DD" },
        memo: { type: "string", description: "Nova observação" },
        tags: {
          type: "array",
          items: { type: "string" },
          description: "Novas tags",
        },
        splits: {
          type: "array",
          description:
            "Novo rateio em múltiplas categorias (a soma de amountCents deve igualar o valor total). Envie [] para remover o rateio e voltar à categoria única.",
          items: {
            type: "object",
            required: ["category", "amountCents"],
            properties: {
              category: { type: "string" },
              amountCents: { type: "number" },
              memo: { type: "string" },
            },
          },
        },
      },
    },
  },
  {
    name: "openmoney_delete_transaction",
    description:
      "Exclui permanentemente um lançamento no OpenMoney pelo ID com registro no log de auditoria.",
    inputSchema: {
      type: "object",
      required: ["transactionId"],
      properties: {
        transactionId: {
          type: "string",
          description: "ID da transação a ser excluída",
        },
      },
    },
  },
  {
    name: "openmoney_get_predictions_and_budgets",
    description:
      "Avalia os limites de gastos (orçamento mensal configurado por categoria em Limite de Gastos) e o status das previsões de gastos para o mês especificado, mostrando o teto planejado, gastos realizados, % consumido e saldo restante.",
    inputSchema: {
      type: "object",
      properties: {
        month: {
          type: "string",
          description: "Mês no formato YYYY-MM (opcional, padrão: mês atual)",
        },
      },
    },
  },
  {
    name: "openmoney_get_budget_status",
    description:
      "Alias para openmoney_get_predictions_and_budgets. Avalia os limites/tetos mensais de gastos configurados por categoria e o quanto já foi consumido no mês.",
    inputSchema: {
      type: "object",
      properties: {
        month: {
          type: "string",
          description: "Mês YYYY-MM (opcional, padrão: mês atual)",
        },
      },
    },
  },
  {
    name: "openmoney_get_investments_overview",
    description:
      "Retorna o resumo consolidado da carteira de investimentos (valor aplicado, valor bruto atualizado, IR estimado, valor líquido, rentabilidade, lucro realizado, proventos, caixa livre em corretoras), alocação por classe/corretora e insights automáticos (concentração, maiores altas/baixas, vencimentos próximos de Renda Fixa e alertas de queda de alíquota na tabela regressiva de IR).",
    inputSchema: {
      type: "object",
      properties: {
        accountId: {
          type: "string",
          description: "ID ou nome da corretora/conta de investimento para filtrar (opcional)",
        },
      },
    },
  },
  {
    name: "openmoney_list_investment_positions",
    description:
      "Lista as posições da carteira de investimentos com quantidade, PM de compra, PM de venda, preço atual, valor bruto/líquido, rentabilidade e proventos.",
    inputSchema: {
      type: "object",
      properties: {
        assetClass: {
          type: "string",
          description: "Filtrar por classe: stock, fii, etf, bdr, fixedIncome, tesouro, pension, fund, crypto, other",
        },
        accountId: {
          type: "string",
          description: "ID ou nome da corretora/conta para filtrar",
        },
        search: {
          type: "string",
          description: "Busca por ticker ou nome do ativo",
        },
        includeZero: {
          type: "boolean",
          description: "Se true, inclui posições já encerradas (padrão: false)",
        },
      },
    },
  },
  {
    name: "openmoney_list_investment_operations",
    description:
      "Lista o histórico de operações de investimentos (compras, vendas, dividendos, JCP, rendimentos de FIIs, amortizações, posição inicial) com filtros.",
    inputSchema: {
      type: "object",
      properties: {
        ticker: {
          type: "string",
          description: "Filtrar por ticker/nome do ativo",
        },
        type: {
          type: "string",
          description: "Tipo: buy, sell, dividend, jcp, fiiYield, amortization, split, inplit, bonus, initialPosition, comeCotas",
        },
        accountId: {
          type: "string",
          description: "ID ou nome da corretora/conta",
        },
        startDate: { type: "string", description: "Data inicial YYYY-MM-DD" },
        endDate: { type: "string", description: "Data final YYYY-MM-DD" },
        limit: { type: "number", description: "Limite de operações (padrão: 35, máx: 100)" },
      },
    },
  },
  {
    name: "openmoney_create_investment_operation",
    description:
      "Registra uma nova operação na carteira de investimentos (compra, venda, dividendo, JCP ou rendimento de FII) para um ativo existente, opcionalmente movimentando o caixa da conta.",
    inputSchema: {
      type: "object",
      required: ["asset", "type", "quantity", "unitPrice"],
      properties: {
        asset: {
          type: "string",
          description: "Ticker, nome ou ID do ativo cadastrado",
        },
        type: {
          type: "string",
          description: "Tipo da operação: buy, sell, dividend, jcp, fiiYield, amortization, comeCotas",
        },
        accountId: {
          type: "string",
          description: "ID ou nome da conta/corretora (opcional; usa a conta padrão do ativo)",
        },
        date: {
          type: "string",
          description: "Data YYYY-MM-DD (padrão: hoje)",
        },
        quantity: { type: "number", description: "Quantidade de cotas/títulos/moedas" },
        unitPrice: { type: "number", description: "Preço unitário em reais (ex: 38.50)" },
        fees: { type: "number", description: "Taxas/corretagem em reais (opcional)" },
        tax: { type: "number", description: "IR retido na fonte em reais, se houver (opcional)" },
        affectAccountCash: {
          type: "boolean",
          description: "Se true (padrão), cria o lançamento correspondente no caixa da conta",
        },
        memo: { type: "string", description: "Observação opcional" },
      },
    },
  },
  {
    name: "openmoney_search_market_assets",
    description:
      "Pesquisa ativos e títulos disponíveis no mercado (Ações, FIIs, ETFs, BDRs, Criptomoedas, Tesouro Direto, Fundos CVM ou Previdência) para consultar ticker, CNPJ, nome oficial, moeda e PU/cota antes de cadastrar ou operar.",
    inputSchema: {
      type: "object",
      properties: {
        query: {
          type: "string",
          description: "Termo de busca (nome, ticker, CNPJ ou ano do título)",
        },
        assetClass: {
          type: "string",
          enum: ["stock", "fii", "etf", "bdr", "crypto", "tesouro", "fund", "pension"],
          description: "Classe do ativo (padrão: stock)",
        },
        limit: {
          type: "number",
          description: "Quantidade máxima de resultados (padrão: 15, máximo: 30)",
        },
      },
    },
  },
  {
    name: "openmoney_get_tax_monthly_darf",
    description:
      "Calcula a apuração mensal de Renda Variável e Criptomoedas (Operações Comuns, Day Trade, FIIs, Cripto Nacional e Exterior/Lei 14.754), prejuízos acumulados por cesta, isenções e DARFs devidos (6015/4600) ou já pagos.",
    inputSchema: {
      type: "object",
      properties: {
        year: {
          type: "number",
          description: "Ano-calendário (padrão: ano atual)",
        },
        monthYM: {
          type: "string",
          description: "Mês específico YYYY-MM (opcional; se omitido retorna resumo do ano)",
        },
        businessScope: {
          type: "string",
          enum: ["PF", "ALL"],
          description: "Escopo das contas: PF (padrão) ou ALL",
        },
      },
    },
  },
  {
    name: "openmoney_get_tax_optimization",
    description:
      "Analisa oportunidades fiscais ativas em tempo real: margem restante da isenção de R$ 20k (Ações) e R$ 35k (Cripto), teto dedutível de 12% em PGBL com economia estimada e lotes de Renda Fixa/Fundos/Previdência próximos de queda de alíquota regressiva.",
    inputSchema: {
      type: "object",
      properties: {
        asOfDate: {
          type: "string",
          description: "Data de referência YYYY-MM-DD (opcional)",
        },
        businessScope: {
          type: "string",
          enum: ["PF", "ALL"],
          description: "Escopo das contas: PF (padrão) ou ALL",
        },
      },
    },
  },
  {
    name: "openmoney_get_irpf_annual_report",
    description:
      "Gera o Espelho Anual do IRPF para o ano-calendário informado: Bens e Direitos em 31/12 pelo custo de aquisição (Bancos e Investimentos), Rendimentos Tributáveis/Isentos/Exclusivos, Pagamentos Dedutíveis (Saúde, Educação, PGBL) e Renda Variável/Exterior.",
    inputSchema: {
      type: "object",
      properties: {
        year: {
          type: "number",
          description: "Ano-calendário da declaração (padrão: ano atual)",
        },
        section: {
          type: "string",
          enum: ["all", "accounts", "assets", "incomes", "payments", "variable"],
          description: "Seção específica do espelho (padrão: all)",
        },
        businessScope: {
          type: "string",
          enum: ["PF", "ALL"],
          description: "Escopo das contas: PF (padrão) ou ALL",
        },
      },
    },
  },
  {
    name: "openmoney_get_pj_simples_summary",
    description:
      "Calcula a apuração do Simples Nacional (PJ) para o mês ou ano informado: Faturamento Bruto por competência (NFs emitidas), RBT12 (12 meses anteriores), Folha/Pró-labore 12M (FS12), Fator R (>= 28% migra Anexo V para Anexo III), alíquota efetiva, valor e vencimento do DAS e simulador de Pró-labore para o mês seguinte.",
    inputSchema: {
      type: "object",
      properties: {
        year: {
          type: "number",
          description: "Ano-calendário (padrão: ano atual)",
        },
        monthYM: {
          type: "string",
          description: "Competência específica YYYY-MM (opcional; se omitido retorna resumo do mês atual e totais do ano)",
        },
      },
    },
  },
  {
    name: "openmoney_upsert_pj_invoice",
    description:
      "Registra ou atualiza uma Nota Fiscal emitida (PJ — Simples Nacional) por competência, opcionalmente gerando o lançamento pendente a receber no caixa.",
    inputSchema: {
      type: "object",
      required: ["number", "issueDate", "clientName", "amountCents"],
      properties: {
        id: { type: "string", description: "ID da NF existente para atualização (opcional)" },
        number: { type: "string", description: "Número da Nota Fiscal" },
        issueDate: { type: "string", description: "Data de emissão YYYY-MM-DD" },
        competenceYM: { type: "string", description: "Competência YYYY-MM (padrão: mês da emissão)" },
        clientName: { type: "string", description: "Nome do cliente / tomador" },
        description: { type: "string", description: "Descrição dos serviços (opcional)" },
        amountCents: { type: "number", description: "Valor bruto da NF em centavos inteiros" },
        annexMode: {
          type: "string",
          enum: ["anexo3", "anexo5FatorR", "anexo5Pure"],
          description: "Anexo do Simples Nacional (padrão: anexo3 ou padrão da empresa)",
        },
        expectedReceiptDate: { type: "string", description: "Data prevista de recebimento YYYY-MM-DD (opcional)" },
        canceled: { type: "boolean", description: "Se true, marca a NF como cancelada" },
        createReceivableTx: {
          type: "boolean",
          description: "Se true, cria lançamento pendente a receber no caixa",
        },
        accountId: { type: "string", description: "ID ou nome da conta para o lançamento a receber (se createReceivableTx=true)" },
      },
    },
  },
  {
    name: "openmoney_upsert_pj_payroll",
    description:
      "Registra ou atualiza o Pró-labore bruto e folha mensal (competência YYYY-MM) para composição do FS12 e Fator R do Simples Nacional.",
    inputSchema: {
      type: "object",
      required: ["monthYM", "proLaboreGrossCents"],
      properties: {
        monthYM: { type: "string", description: "Competência YYYY-MM" },
        proLaboreGrossCents: { type: "number", description: "Pró-labore bruto em centavos inteiros" },
        salariesGrossCents: { type: "number", description: "Salários brutos adicionais em centavos (opcional)" },
        fgtsAndCppCents: { type: "number", description: "FGTS/CPP em centavos (opcional)" },
        memo: { type: "string", description: "Observação opcional" },
      },
    },
  },
];

