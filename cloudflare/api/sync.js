// Auto-extracted from functions/api/[[route]].js
import { decryptRecordWithKey } from "./crypto.js";

export function catIdOf(c) {
  if (typeof c === "string") return c;
  if (!c || typeof c !== "object") return "";
  const p = c.parent ? String(c.parent).trim() : "";
  const n = c.name ? String(c.name).trim() : "";
  return p ? `${p} › ${n}` : n;
}

export function applySyncChangesToSnapshot(payloadObj, prefsObj, changes) {
  if (!payloadObj || typeof payloadObj !== "object") return;
  if (!Array.isArray(changes) || changes.length === 0) return;

  if (!Array.isArray(payloadObj.accounts)) payloadObj.accounts = [];
  if (!Array.isArray(payloadObj.cats)) payloadObj.cats = [];
  if (!Array.isArray(payloadObj.txs)) payloadObj.txs = [];
  if (!Array.isArray(payloadObj.recs)) payloadObj.recs = [];
  if (!Array.isArray(payloadObj.investAssets)) payloadObj.investAssets = [];
  if (!Array.isArray(payloadObj.investOps)) payloadObj.investOps = [];
  if (!Array.isArray(payloadObj.investPlans)) payloadObj.investPlans = [];
  if (!Array.isArray(payloadObj.taxDarfs)) payloadObj.taxDarfs = [];
  if (!Array.isArray(payloadObj.pjInvoices)) payloadObj.pjInvoices = [];
  if (!Array.isArray(payloadObj.pjPayrolls)) payloadObj.pjPayrolls = [];
  if (!Array.isArray(payloadObj.pjDasRecords)) payloadObj.pjDasRecords = [];
  if (!Array.isArray(payloadObj.pjProfitDistributions)) payloadObj.pjProfitDistributions = [];
  if (!Array.isArray(payloadObj.tags)) payloadObj.tags = [];
  if (!Array.isArray(payloadObj.payees)) payloadObj.payees = [];
  if (!payloadObj.budgets || typeof payloadObj.budgets !== "object") {
    payloadObj.budgets = {};
  }
  if (!payloadObj.comments || typeof payloadObj.comments !== "object") {
    payloadObj.comments = {};
  }

  let accMap = null;
  let catMap = null;
  let txMap = null;
  let recMap = null;
  let investAssetMap = null;
  let investOpMap = null;
  let investPlanMap = null;
  let taxDarfMap = null;
  let pjInvoiceMap = null;
  let pjPayrollMap = null;
  let pjDasMap = null;
  let pjProfitMap = null;
  let pendingAccountOrder = null;

  for (const ch of changes) {
    if (!ch || !ch.coll || ch.id === undefined || ch.id === null) continue;
    const coll = String(ch.coll);
    const id = String(ch.id);
    const isDel = Boolean(ch.deleted) || ch.data === null || ch.data === undefined;

    if (coll === "txs") {
      if (!txMap) {
        txMap = new Map();
        for (const t of payloadObj.txs) {
          if (t && t.id !== undefined) txMap.set(String(t.id), t);
        }
      }
      if (isDel) {
        txMap.delete(id);
      } else {
        txMap.set(id, ch.data);
      }
    } else if (coll === "accounts") {
      if (!accMap) {
        accMap = new Map();
        for (const a of payloadObj.accounts) {
          if (a && a.id !== undefined) accMap.set(String(a.id), a);
        }
      }
      if (isDel) {
        accMap.delete(id);
      } else {
        accMap.set(id, ch.data);
      }
    } else if (coll === "cats") {
      if (!catMap) {
        catMap = new Map();
        for (const c of payloadObj.cats) {
          const cid = catIdOf(c);
          if (cid) catMap.set(cid, c);
        }
      }
      if (isDel) {
        catMap.delete(id);
      } else {
        catMap.set(id, ch.data);
      }
    } else if (coll === "recs") {
      if (!recMap) {
        recMap = new Map();
        for (const r of payloadObj.recs) {
          if (r && r.id !== undefined) recMap.set(String(r.id), r);
        }
      }
      if (isDel) {
        recMap.delete(id);
      } else {
        recMap.set(id, ch.data);
      }
    } else if (coll === "budgets") {
      if (isDel) {
        delete payloadObj.budgets[id];
      } else {
        payloadObj.budgets[id] = Number(ch.data) || 0;
      }
    } else if (coll === "comments") {
      if (isDel) {
        delete payloadObj.comments[id];
      } else {
        payloadObj.comments[id] = String(ch.data);
      }
    } else if (coll === "tags") {
      const targetKey = id.trim().toLowerCase();
      payloadObj.tags = payloadObj.tags.filter(
        (t) => String(t).trim().toLowerCase() !== targetKey,
      );
      if (!isDel) {
        const clean = String(ch.data ?? id).trim();
        if (clean) payloadObj.tags.push(clean);
        payloadObj.tags.sort((a, b) =>
          String(a).toLowerCase().localeCompare(String(b).toLowerCase()),
        );
      }
    } else if (coll === "payees") {
      const targetKey = id.trim().toLowerCase();
      payloadObj.payees = payloadObj.payees.filter(
        (p) => String(p).trim().toLowerCase() !== targetKey,
      );
      if (!isDel) {
        const clean = String(ch.data ?? id).trim();
        if (clean) payloadObj.payees.push(clean);
        payloadObj.payees.sort((a, b) =>
          String(a).toLowerCase().localeCompare(String(b).toLowerCase()),
        );
      }
    } else if (coll === "investAssets") {
      if (!investAssetMap) {
        investAssetMap = new Map();
        for (const a of payloadObj.investAssets) {
          if (a && a.id !== undefined) investAssetMap.set(String(a.id), a);
        }
      }
      if (isDel) {
        investAssetMap.delete(id);
      } else {
        investAssetMap.set(id, ch.data);
      }
    } else if (coll === "investOps") {
      if (!investOpMap) {
        investOpMap = new Map();
        for (const o of payloadObj.investOps) {
          if (o && o.id !== undefined) investOpMap.set(String(o.id), o);
        }
      }
      if (isDel) {
        investOpMap.delete(id);
      } else {
        investOpMap.set(id, ch.data);
      }
    } else if (coll === "investPlans") {
      if (!investPlanMap) {
        investPlanMap = new Map();
        for (const p of payloadObj.investPlans) {
          if (p && p.id !== undefined) investPlanMap.set(String(p.id), p);
        }
      }
      if (isDel) {
        investPlanMap.delete(id);
      } else {
        investPlanMap.set(id, ch.data);
      }
    } else if (coll === "taxDarfs") {
      if (!taxDarfMap) {
        taxDarfMap = new Map();
        for (const d of payloadObj.taxDarfs) {
          if (d && d.id !== undefined) taxDarfMap.set(String(d.id), d);
        }
      }
      if (isDel) {
        taxDarfMap.delete(id);
      } else {
        taxDarfMap.set(id, ch.data);
      }
    } else if (coll === "pjInvoices") {
      if (!pjInvoiceMap) {
        pjInvoiceMap = new Map();
        for (const inv of payloadObj.pjInvoices) {
          if (inv && inv.id !== undefined) pjInvoiceMap.set(String(inv.id), inv);
        }
      }
      if (isDel) {
        pjInvoiceMap.delete(id);
      } else {
        pjInvoiceMap.set(id, ch.data);
      }
    } else if (coll === "pjPayrolls") {
      if (!pjPayrollMap) {
        pjPayrollMap = new Map();
        for (const pay of payloadObj.pjPayrolls) {
          if (pay && pay.id !== undefined) pjPayrollMap.set(String(pay.id), pay);
        }
      }
      if (isDel) {
        pjPayrollMap.delete(id);
      } else {
        pjPayrollMap.set(id, ch.data);
      }
    } else if (coll === "pjDasRecords") {
      if (!pjDasMap) {
        pjDasMap = new Map();
        for (const das of payloadObj.pjDasRecords) {
          if (das && das.id !== undefined) pjDasMap.set(String(das.id), das);
        }
      }
      if (isDel) {
        pjDasMap.delete(id);
      } else {
        pjDasMap.set(id, ch.data);
      }
    } else if (coll === "pjProfitDistributions") {
      if (!pjProfitMap) {
        pjProfitMap = new Map();
        for (const p of payloadObj.pjProfitDistributions) {
          if (p && p.id !== undefined) pjProfitMap.set(String(p.id), p);
        }
      }
      if (isDel) {
        pjProfitMap.delete(id);
      } else {
        pjProfitMap.set(id, ch.data);
      }
    } else if (coll === "meta") {
      if (id === "predMode" && !isDel) {
        payloadObj.predMode = ch.data === "invoice" ? "invoice" : "month";
      } else if (id === "accountOrder" && Array.isArray(ch.data)) {
        pendingAccountOrder = ch.data.map((x) => String(x));
      } else if (id === "investIndicators" && !isDel && ch.data && typeof ch.data === "object") {
        payloadObj.investIndicators = ch.data;
      } else if (id === "taxProfile") {
        if (isDel) {
          delete payloadObj.taxProfile;
        } else if (ch.data && typeof ch.data === "object") {
          payloadObj.taxProfile = ch.data;
        }
      } else if (id === "pjProfile") {
        if (isDel) {
          delete payloadObj.pjProfile;
        } else if (ch.data && typeof ch.data === "object") {
          payloadObj.pjProfile = ch.data;
        }
      }
    } else if (coll === "prefs") {
      if (id === "userPrefs" && ch.data && typeof ch.data === "object") {
        Object.assign(prefsObj, ch.data);
      }
    }
  }

  if (txMap) payloadObj.txs = Array.from(txMap.values());
  if (accMap) payloadObj.accounts = Array.from(accMap.values());
  if (catMap) payloadObj.cats = Array.from(catMap.values());
  if (recMap) payloadObj.recs = Array.from(recMap.values());
  if (investAssetMap) payloadObj.investAssets = Array.from(investAssetMap.values());
  if (investOpMap) payloadObj.investOps = Array.from(investOpMap.values());
  if (investPlanMap) payloadObj.investPlans = Array.from(investPlanMap.values());
  if (taxDarfMap) payloadObj.taxDarfs = Array.from(taxDarfMap.values());
  if (pjInvoiceMap) payloadObj.pjInvoices = Array.from(pjInvoiceMap.values());
  if (pjPayrollMap) payloadObj.pjPayrolls = Array.from(pjPayrollMap.values());
  if (pjDasMap) payloadObj.pjDasRecords = Array.from(pjDasMap.values());
  if (pjProfitMap) payloadObj.pjProfitDistributions = Array.from(pjProfitMap.values());

  if (pendingAccountOrder && Array.isArray(payloadObj.accounts)) {
    const byId = new Map();
    for (const a of payloadObj.accounts) {
      if (a && a.id !== undefined) byId.set(String(a.id), a);
    }
    const ordered = [];
    for (const aid of pendingAccountOrder) {
      if (byId.has(aid)) {
        ordered.push(byId.get(aid));
        byId.delete(aid);
      }
    }
    for (const rem of byId.values()) {
      ordered.push(rem);
    }
    payloadObj.accounts = ordered;
  }
}

export async function ensureUserSyncMeta(db, userId) {
  let meta = await db
    .prepare(
      `SELECT seq, base_seq, snapshot_seq, updated_at FROM user_sync_meta WHERE user_id = ?1`
    )
    .bind(userId)
    .first();
  if (meta) {
    return {
      seq: Number(meta.seq || 1),
      baseSeq: Number(meta.base_seq || 1),
      snapshotSeq: Number(meta.snapshot_seq || 1),
      updatedAt: String(meta.updated_at || new Date().toISOString()),
    };
  }
  const dbRow = await db
    .prepare(`SELECT revision, updated_at FROM user_databases WHERE user_id = ?1`)
    .bind(userId)
    .first();
  const initialSeq = dbRow ? Math.max(1, Number(dbRow.revision || 1)) : 1;
  const nowIso = dbRow?.updated_at || new Date().toISOString();
  await db
    .prepare(
      `INSERT INTO user_sync_meta (user_id, seq, base_seq, snapshot_seq, updated_at)
       VALUES (?1, ?2, ?2, ?2, ?3)
       ON CONFLICT(user_id) DO NOTHING`
    )
    .bind(userId, initialSeq, nowIso)
    .run();
  return {
    seq: initialSeq,
    baseSeq: initialSeq,
    snapshotSeq: initialSeq,
    updatedAt: nowIso,
  };
}

export async function loadDecryptedSyncChangesSince(db, userId, sinceSeq, aesKey) {
  const res = await db
    .prepare(
      `SELECT coll, record_id, encrypted_data, deleted, seq, updated_at
       FROM user_sync_records
       WHERE user_id = ?1 AND seq > ?2
       ORDER BY seq ASC`
    )
    .bind(userId, sinceSeq)
    .all();
  const rows = (res && res.results) || [];
  const changes = [];
  for (const r of rows) {
    const isDel = Number(r.deleted || 0) === 1 || !r.encrypted_data;
    let data = null;
    if (!isDel) {
      try {
        data = await decryptRecordWithKey(r.encrypted_data, aesKey);
      } catch (_) {
        continue;
      }
    }
    changes.push({
      coll: String(r.coll),
      id: String(r.record_id),
      data: isDel ? null : data,
      deleted: isDel,
      seq: Number(r.seq || 0),
    });
  }
  return changes;
}

export async function notifyDurableObjectSync(env, userId, payload) {
  if (!env.SYNC) return;
  try {
    const id = env.SYNC.idFromName(userId);
    const stub = env.SYNC.get(id);
    await stub.fetch("https://sync.internal/notify", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-OpenMoney-User-Id": userId,
      },
      body: JSON.stringify(payload),
    });
  } catch (_) {}
}

