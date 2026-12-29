// Auto-extracted from functions/api/[[route]].js
import { escapeHtml } from "./http.js";
import { getMasterSecret, sha256Hex, verifyJwt } from "./crypto.js";
import {
  MCP_TOOLS,
  addMonthsIso,
  defaultOpenMoneyV7Payload,
  formatCurrencyCents,
  loadDecryptedUserDatabase,
  saveDecryptedUserDatabase,
} from "./storage.js";
import { notifyDurableObjectSync } from "./sync.js";
import {
  INVEST_CLASS_LABELS_JS,
  INVEST_OP_LABELS_JS,
  SPLIT_CATEGORY_LABEL,
  addMonthsYMJs,
  computeAccountBalancesJs,
  computePortfolioJs,
  getEffectiveSplitsJs,
  invKeyForJs,
} from "./finance.js";
import {
  fetchTesouroMarketDataJs,
  searchCryptoMarketAssetsJs,
  searchYahooMarketAssetsJs,
} from "./routes/market.js";
import {
  computeAnnualTaxJs,
  computeIrpfAnnualReportJs,
  computeTaxOptimizationJs,
} from "./tax.js";
import {
  computePjProfitSummaryJs,
  computePjSimplesMonthJs,
  computePjSimplesYearJs,
} from "./simples.js";

export async function executeMcpTool(name, args, userId, permissions, env, tokenId) {
  if (name === "openmoney_get_financial_overview" || name === "openmoney_list_accounts") {
    const { db } = await loadDecryptedUserDatabase(env, userId);
    const brNow = new Date(Date.now() - 3 * 3600 * 1000);
    const defaultMonth = brNow.toISOString().slice(0, 7);
    const targetMonth = (args.month || defaultMonth).trim();

    const { realBalances, predBalances, allAccounts, txs } = computeAccountBalancesJs(
      db,
      targetMonth
    );
    const accounts = allAccounts.filter((a) => !a.inactive);

    let totalRealNetWorth = 0;
    let totalPredNetWorth = 0;
    const accountsSummary = accounts
      .map((a) => {
        const realBal = realBalances[a.id] || 0;
        const predBal = predBalances[a.id] || 0;
        totalRealNetWorth += realBal;
        totalPredNetWorth += predBal;
        const cur = a.currency || db.baseCurrency || "BRL";
        const isCard = a.type === "Cartão" || Boolean(a.card);
        let cardInfo = "";
        if (isCard && a.card) {
          cardInfo = ` [Fechamento: dia ${a.card.closeDay || "?"}, Vencimento: dia ${a.card.dueDay || "?"}]`;
        }
        return `- **${a.name}** (ID: \`${a.id}\`, Tipo: ${a.type || "Conta"}): **Saldo Atual do Dia (Conciliado): ${formatCurrencyCents(realBal, cur)}** | Saldo Previsto no Mês (${targetMonth}, inclui não conciliadas): ${formatCurrencyCents(predBal, cur)}${cardInfo}`;
      })
      .join("\n");

    let monthIncome = 0;
    let monthExpense = 0;
    let monthReconciledIncome = 0;
    let monthReconciledExpense = 0;
    for (const tx of txs) {
      if (
        tx.auto === true ||
        tx.xfer ||
        !tx.date ||
        !tx.date.startsWith(targetMonth)
      ) {
        continue;
      }
      for (const s of getEffectiveSplitsJs(tx)) {
        const amt = Number(s.amt || 0);
        if (amt > 0) {
          monthIncome += amt;
          if (tx.rec === true) monthReconciledIncome += amt;
        }
        if (amt < 0) {
          monthExpense += amt;
          if (tx.rec === true) monthReconciledExpense += amt;
        }
      }
    }
    const monthNet = monthIncome + monthExpense;

    const portfolio = computePortfolioJs(db);
    const baseCur = db.baseCurrency || "BRL";
    const consolidatedNetWorth = totalRealNetWorth + portfolio.totalMarketValueGrossCents;

    return (
      `### Resumo Financeiro OpenMoney (${targetMonth})\n\n` +
      `> **Nota de Saldo:** Quando o usuário perguntar o **saldo atual / saldo do dia** de uma conta, utilize SEMPRE o **Saldo Atual do Dia (Conciliado)**, que soma apenas o saldo inicial e as transações já conciliadas (\`rec: true\`). O **Saldo Previsto no Mês** inclui também lançamentos pendentes (não conciliados) até o fim de ${targetMonth}.\n\n` +
      `- **Caixa Líquido Atual (Conciliado):** ${formatCurrencyCents(totalRealNetWorth, baseCur)}\n` +
      `- **Carteira de Investimentos (Bruto):** ${formatCurrencyCents(portfolio.totalMarketValueGrossCents, baseCur)}\n` +
      `- **Patrimônio Consolidado (Caixa + Investimentos):** ${formatCurrencyCents(consolidatedNetWorth, baseCur)}\n` +
      `- **Caixa Previsto no Mês (com pendentes):** ${formatCurrencyCents(totalPredNetWorth, baseCur)}\n\n` +
      `#### Movimentação do Mês (${targetMonth}):\n` +
      `- **Receitas do Mês:** ${formatCurrencyCents(monthIncome, baseCur)} (Conciliadas: ${formatCurrencyCents(monthReconciledIncome, baseCur)})\n` +
      `- **Despesas do Mês:** ${formatCurrencyCents(monthExpense, baseCur)} (Conciliadas: ${formatCurrencyCents(monthReconciledExpense, baseCur)})\n` +
      `- **Resultado do Mês:** ${formatCurrencyCents(monthNet, baseCur)} (${monthNet >= 0 ? "Superávit" : "Déficit"})\n\n` +
      `#### Contas & Cartões Ativos:\n${accountsSummary || "Nenhuma conta cadastrada."}`
    );
  }

  if (name === "openmoney_list_transactions" || name === "openmoney_query_transactions") {
    const { db } = await loadDecryptedUserDatabase(env, userId);
    const txs = Array.isArray(db.txs) ? db.txs : [];
    const accounts = Array.isArray(db.accounts) ? db.accounts : [];
    const accMap = new Map(accounts.map((a) => [a.id, a]));

    let filtered = txs.filter((t) => t.auto !== true);

    if (args.startDate) {
      filtered = filtered.filter((t) => t.date && t.date >= args.startDate);
    }
    if (args.endDate) {
      filtered = filtered.filter((t) => t.date && t.date <= args.endDate);
    }
    if (args.accountId) {
      const targetId = String(args.accountId).toLowerCase();
      filtered = filtered.filter((t) => {
        if (t.acc === args.accountId) return true;
        const a = accMap.get(t.acc);
        return a && a.name.toLowerCase().includes(targetId);
      });
    }
    if (args.category) {
      const cat = String(args.category).toLowerCase();
      filtered = filtered.filter((t) =>
        getEffectiveSplitsJs(t).some(
          (s) => s.cat && s.cat.toLowerCase().includes(cat)
        )
      );
    }
    if (args.search) {
      const q = String(args.search).toLowerCase();
      filtered = filtered.filter(
        (t) =>
          (t.payee && t.payee.toLowerCase().includes(q)) ||
          (t.memo && t.memo.toLowerCase().includes(q)) ||
          (t.cat && t.cat.toLowerCase().includes(q)) ||
          (Array.isArray(t.splits) &&
            t.splits.some(
              (s) =>
                (s.cat && s.cat.toLowerCase().includes(q)) ||
                (s.memo && s.memo.toLowerCase().includes(q))
            ))
      );
    }
    if (args.onlyUnreconciled) {
      filtered = filtered.filter((t) => !t.rec);
    }

    filtered.sort((a, b) => (b.date || "").localeCompare(a.date || ""));

    const limit = Math.min(Math.max(1, Number(args.limit || 35)), 100);
    const sliced = filtered.slice(0, limit);

    if (sliced.length === 0) {
      return "Nenhuma transação encontrada com os filtros informados.";
    }

    const lines = sliced.map((t) => {
      const acc = accMap.get(t.acc);
      const accName = acc ? acc.name : t.acc;
      const cur = acc?.currency || db.baseCurrency || "BRL";
      const tagsStr =
        Array.isArray(t.tags) && t.tags.length > 0
          ? ` [${t.tags.map((tag) => "#" + tag).join(" ")}]`
          : "";
      const recStr = t.rec ? "✓ Conciliado" : "Pendente";
      const memoStr = t.memo ? ` — "${t.memo}"` : "";
      const hasSplits = Array.isArray(t.splits) && t.splits.length > 0;
      const catDisplay = hasSplits
        ? `${SPLIT_CATEGORY_LABEL} (${t.splits.map((s) => `${s.cat}: ${formatCurrencyCents(s.amt, cur)}`).join(" | ")})`
        : t.cat;
      return `- **${t.date}** | \`${t.id}\` | **${t.payee}** | ${formatCurrencyCents(t.amt, cur)} | ${catDisplay} | ${accName}${memoStr}${tagsStr} (${recStr})`;
    });

    return (
      `### Transações Encontradas (${sliced.length} de ${filtered.length}):\n\n` +
      lines.join("\n")
    );
  }

  if (name === "openmoney_get_cashflow_projection") {
    const { db } = await loadDecryptedUserDatabase(env, userId);
    const monthsCount = Math.min(Math.max(1, Number(args.monthsAhead || 3)), 12);
    const now = new Date();
    const currentY = now.getFullYear();
    const currentM = now.getMonth() + 1;

    const targetMonths = [];
    for (let i = 0; i < monthsCount; i++) {
      const d = new Date(Date.UTC(currentY, currentM - 1 + i, 1));
      targetMonths.push(d.toISOString().slice(0, 7));
    }

    const projection = targetMonths.map((m) => {
      let income = 0;
      let expense = 0;
      for (const t of db.txs || []) {
        if (t.auto === true || t.xfer || !t.date || !t.date.startsWith(m)) {
          continue;
        }
        for (const s of getEffectiveSplitsJs(t)) {
          const amt = Number(s.amt || 0);
          if (amt > 0) income += amt;
          if (amt < 0) expense += amt;
        }
      }
      return {
        month: m,
        income,
        expense,
        net: income + expense,
      };
    });

    let report = `### Projeção de Fluxo de Caixa (${monthsCount} meses)\n\n| Mês | Entradas Previstas | Saídas Previstas | Resultado Líquido |\n| :--- | :--- | :--- | :--- |\n`;
    for (const p of projection) {
      report += `| **${p.month}** | ${formatCurrencyCents(p.income, db.baseCurrency || "BRL")} | ${formatCurrencyCents(p.expense, db.baseCurrency || "BRL")} | ${formatCurrencyCents(p.net, db.baseCurrency || "BRL")} |\n`;
    }
    return report;
  }

  if (
    name === "openmoney_create_transaction" ||
    name === "openmoney_add_transaction"
  ) {
    if (permissions === "read_only") {
      throw new Error(
        "Token de acesso possui permissão apenas de leitura (read_only)."
      );
    }
    const { db, preferences } = await loadDecryptedUserDatabase(env, userId);
    const accounts = Array.isArray(db.accounts) ? db.accounts : [];
    const targetAcc =
      accounts.find(
        (a) =>
          a.id === args.accountId ||
          a.name.toLowerCase() === String(args.accountId).toLowerCase()
      ) || accounts[0];
    if (!targetAcc) throw new Error("Conta não encontrada.");

    const isXfer = Boolean(args.toAccountId);
    const toAcc = isXfer
      ? accounts.find(
          (a) =>
            a.id === args.toAccountId ||
            a.name.toLowerCase() === String(args.toAccountId).toLowerCase()
        )
      : null;
    if (isXfer && !toAcc) {
      throw new Error("Conta de destino para transferência não encontrada.");
    }

    const txId =
      "tx_" + Date.now() + "_" + Math.random().toString(36).slice(2, 7);
    const date = (args.date || new Date().toISOString().slice(0, 10)).trim();
    const payee = String(args.payee || "Lançamento").trim();

    // Tratamento robusto de valor: aceita amountCents (centavos) ou amount (em reais)
    let amt = 0;
    if (args.amountCents !== undefined && args.amountCents !== null) {
      amt = Number(args.amountCents);
    } else if (args.amount !== undefined && args.amount !== null) {
      amt = Math.round(Number(args.amount) * 100);
    }

    const typeHint = String(args.type || "").toLowerCase();
    if ((typeHint === "expense" || typeHint === "despesa") && amt > 0) {
      amt = -amt;
    } else if ((typeHint === "income" || typeHint === "receita") && amt < 0) {
      amt = Math.abs(amt);
    }

    const rawSplits = Array.isArray(args.splits) ? args.splits : null;
    if (isXfer && rawSplits && rawSplits.length > 0) {
      throw new Error("Transferências não suportam rateio em múltiplas categorias.");
    }

    let resolvedSplits = null;
    let cat = isXfer
      ? `Transferência: ${toAcc.name}`
      : String(args.category || "Outros").trim();

    if (!isXfer && rawSplits && rawSplits.length > 0) {
      const normalized = rawSplits
        .map((s) => {
          const sCat = String(s.category || s.cat || "").trim();
          let sAmt = 0;
          if (s.amountCents !== undefined && s.amountCents !== null) {
            sAmt = Math.round(Number(s.amountCents));
          } else if (s.amount !== undefined && s.amount !== null) {
            sAmt = Math.round(Number(s.amount) * 100);
          }
          const sMemo = s.memo ? String(s.memo).trim() : "";
          return { cat: sCat, amt: sAmt, ...(sMemo ? { memo: sMemo } : {}) };
        })
        .filter((s) => s.cat.length > 0);

      if (normalized.length > 0) {
        if (amt < 0 && normalized.every((s) => s.amt > 0)) {
          for (const s of normalized) s.amt = -s.amt;
        } else if (amt > 0 && normalized.every((s) => s.amt < 0)) {
          for (const s of normalized) s.amt = Math.abs(s.amt);
        }
        if (normalized.length === 1) {
          cat = normalized[0].cat;
          if (normalized[0].amt !== amt) {
            throw new Error(
              `Soma do rateio (${normalized[0].amt}) diverge do valor total (${amt}).`
            );
          }
        } else {
          const splitSum = normalized.reduce((acc, s) => acc + s.amt, 0);
          if (splitSum !== amt) {
            throw new Error(
              `Soma do rateio (${splitSum} centavos) diverge do valor total (${amt} centavos).`
            );
          }
          cat = SPLIT_CATEGORY_LABEL;
          resolvedSplits = normalized;
        }
      }
    }

    const memo = String(args.memo || "").trim();
    const tags = Array.isArray(args.tags)
      ? args.tags.map((t) => String(t).trim()).filter(Boolean)
      : null;
    const installments = Math.max(1, Number(args.installments || 1));

    if (!Array.isArray(db.txs)) db.txs = [];
    const syncChanges = [];

    function splitAmtJs(total, n) {
      const base = Math.trunc(total / n);
      const rem = total - base * n;
      const sign = rem >= 0 ? 1 : -1;
      const remAbs = Math.abs(rem);
      const arr = new Array(n).fill(base);
      for (let k = 0; k < remAbs; k++) arr[k] += sign;
      return arr;
    }

    if (isXfer) {
      const xid = "xfer_" + Date.now();
      const absAmt = Math.abs(amt);
      const tx1 = {
        id: txId,
        acc: targetAcc.id,
        date,
        payee: "Transferência",
        cat: `Transferência: ${toAcc.name}`,
        memo,
        amt: -absAmt,
        rec: false,
        xfer: xid,
        peer: toAcc.id,
      };
      const peerId =
        "tx_" + Date.now() + "_" + Math.random().toString(36).slice(2, 7);
      const tx2 = {
        id: peerId,
        acc: toAcc.id,
        date,
        payee: "Transferência",
        cat: `Transferência: ${targetAcc.name}`,
        memo,
        amt: absAmt,
        rec: false,
        xfer: xid,
        peer: targetAcc.id,
      };
      db.txs.push(tx1);
      db.txs.push(tx2);
      syncChanges.push({ coll: "txs", id: tx1.id, data: tx1, deleted: false });
      syncChanges.push({ coll: "txs", id: tx2.id, data: tx2, deleted: false });
    } else if (installments > 1) {
      const planId = "plan_" + Date.now();
      const instAmts = splitAmtJs(amt, installments);
      const perSplitParts = resolvedSplits
        ? resolvedSplits.map((s) => splitAmtJs(s.amt, installments))
        : null;
      for (let i = 0; i < installments; i++) {
        const instDate = addMonthsIso(date, i);
        const thisId =
          i === 0
            ? txId
            : "tx_" +
              Date.now() +
              "_" +
              i +
              "_" +
              Math.random().toString(36).slice(2, 6);
        let instSplits;
        if (perSplitParts && resolvedSplits) {
          instSplits = resolvedSplits.map((s, j) => ({
            cat: s.cat,
            amt: perSplitParts[j][i],
            ...(s.memo ? { memo: s.memo } : {}),
          }));
          const sSum = instSplits.reduce((acc, s) => acc + s.amt, 0);
          const diff = instAmts[i] - sSum;
          if (diff !== 0 && instSplits.length > 0) {
            let maxIdx = 0;
            for (let j = 1; j < instSplits.length; j++) {
              if (Math.abs(instSplits[j].amt) > Math.abs(instSplits[maxIdx].amt)) {
                maxIdx = j;
              }
            }
            instSplits[maxIdx].amt += diff;
          }
        }
        const instTx = {
          id: thisId,
          acc: targetAcc.id,
          date: instDate,
          payee: `${payee} (${i + 1}/${installments})`,
          cat,
          memo,
          amt: instAmts[i],
          rec: false,
          plan: planId,
          pn: i + 1,
          pt: installments,
          tags: tags ? [...tags] : null,
          ...(instSplits ? { splits: instSplits } : {}),
        };
        db.txs.push(instTx);
        syncChanges.push({
          coll: "txs",
          id: instTx.id,
          data: instTx,
          deleted: false,
        });
      }
    } else {
      const singleTx = {
        id: txId,
        acc: targetAcc.id,
        date,
        payee,
        cat,
        memo,
        amt,
        rec: false,
        tags,
        ...(resolvedSplits ? { splits: resolvedSplits } : {}),
      };
      db.txs.push(singleTx);
      syncChanges.push({
        coll: "txs",
        id: singleTx.id,
        data: singleTx,
        deleted: false,
      });
    }

    await saveDecryptedUserDatabase(
      env,
      userId,
      db,
      preferences,
      syncChanges
    );

    const typeLabel = isXfer
      ? "Transferência"
      : amt < 0
      ? "Despesa"
      : "Receita";
    const formattedAmt = formatCurrencyCents(
      amt,
      targetAcc.currency || db.baseCurrency || "BRL"
    );
    const logDesc =
      installments > 1
        ? `[MCP Remoto] ${typeLabel} parcelado (${installments}x): "${payee}" em ${targetAcc.name}, total: ${formattedAmt}`
        : `[MCP Remoto] ${typeLabel}: "${payee}" em ${targetAcc.name}, ${formattedAmt} (${cat})`;

    await env.DB.prepare(
      `INSERT INTO user_audit_logs (id, user_id, action, entity, target_id, summary, details, created_at)
       VALUES (?1, ?2, 'create', 'transaction', ?3, ?4, ?5, ?6)`
    )
      .bind(
        "log_" + Date.now() + "_" + Math.random().toString(36).slice(2, 7),
        userId,
        txId,
        logDesc,
        JSON.stringify({ source: "mcp_remote", tokenId }),
        new Date().toISOString()
      )
      .run()
      .catch(() => {});

    return `Lançamento criado com sucesso!\n- **ID**: \`${txId}\`\n- **Favorecido**: ${payee}\n- **Valor**: ${formattedAmt}\n- **Conta**: ${targetAcc.name}\n- **Data**: ${date}`;
  }

  if (name === "openmoney_update_transaction") {
    if (permissions === "read_only") {
      throw new Error(
        "Token de acesso possui permissão apenas de leitura (read_only)."
      );
    }
    const { db, preferences } = await loadDecryptedUserDatabase(env, userId);
    const txs = Array.isArray(db.txs) ? db.txs : [];
    const idx = txs.findIndex((t) => t.id === args.transactionId);
    if (idx === -1) {
      throw new Error(
        `Lançamento com ID ${args.transactionId} não encontrado.`
      );
    }

    const t = txs[idx];
    if (args.payee !== undefined) t.payee = String(args.payee).trim();
    if (args.category !== undefined) t.cat = String(args.category).trim();
    if (args.amountCents !== undefined && args.amountCents !== null) {
      t.amt = Number(args.amountCents);
    } else if (args.amount !== undefined && args.amount !== null) {
      t.amt = Math.round(Number(args.amount) * 100);
    }
    if (args.date !== undefined) t.date = String(args.date).trim();
    if (args.memo !== undefined) t.memo = String(args.memo).trim();
    if (Array.isArray(args.tags)) {
      t.tags = args.tags.map((tag) => String(tag).trim()).filter(Boolean);
    }
    if (Array.isArray(args.splits)) {
      if (t.xfer || t.peer) {
        throw new Error("Transferências não suportam rateio em múltiplas categorias.");
      }
      if (args.splits.length === 0) {
        delete t.splits;
        if (t.cat === SPLIT_CATEGORY_LABEL && args.category === undefined) {
          t.cat = "Outros";
        }
      } else {
        const normalized = args.splits
          .map((s) => {
            const sCat = String(s.category || s.cat || "").trim();
            let sAmt = 0;
            if (s.amountCents !== undefined && s.amountCents !== null) {
              sAmt = Math.round(Number(s.amountCents));
            } else if (s.amount !== undefined && s.amount !== null) {
              sAmt = Math.round(Number(s.amount) * 100);
            }
            const sMemo = s.memo ? String(s.memo).trim() : "";
            return { cat: sCat, amt: sAmt, ...(sMemo ? { memo: sMemo } : {}) };
          })
          .filter((s) => s.cat.length > 0);
        if (normalized.length === 1) {
          if (normalized[0].amt !== t.amt) {
            throw new Error(
              `Soma do rateio (${normalized[0].amt}) diverge do valor total (${t.amt}).`
            );
          }
          delete t.splits;
          t.cat = normalized[0].cat;
        } else if (normalized.length >= 2) {
          const splitSum = normalized.reduce((acc, s) => acc + s.amt, 0);
          if (splitSum !== t.amt) {
            throw new Error(
              `Soma do rateio (${splitSum} centavos) diverge do valor total (${t.amt} centavos).`
            );
          }
          t.splits = normalized;
          t.cat = SPLIT_CATEGORY_LABEL;
        }
      }
    } else if (args.category !== undefined && args.category !== SPLIT_CATEGORY_LABEL) {
      delete t.splits;
    }

    const syncChanges = [{ coll: "txs", id: t.id, data: t, deleted: false }];
    await saveDecryptedUserDatabase(
      env,
      userId,
      db,
      preferences,
      syncChanges
    );

    const cur = db.baseCurrency || "BRL";
    const logDesc = `[MCP Remoto] Lançamento alterado: "${t.payee}", ${formatCurrencyCents(t.amt, cur)} (${t.cat})`;
    await env.DB.prepare(
      `INSERT INTO user_audit_logs (id, user_id, action, entity, target_id, summary, details, created_at)
       VALUES (?1, ?2, 'update', 'transaction', ?3, ?4, ?5, ?6)`
    )
      .bind(
        "log_" + Date.now() + "_" + Math.random().toString(36).slice(2, 7),
        userId,
        t.id,
        logDesc,
        JSON.stringify({ source: "mcp_remote", tokenId }),
        new Date().toISOString()
      )
      .run()
      .catch(() => {});

    return `Lançamento atualizado com sucesso!\n- **ID**: \`${t.id}\`\n- **Favorecido**: ${t.payee}\n- **Valor**: ${formatCurrencyCents(t.amt, cur)}\n- **Categoria**: ${t.cat}\n- **Data**: ${t.date}`;
  }

  if (name === "openmoney_delete_transaction") {
    if (permissions === "read_only") {
      throw new Error(
        "Token de acesso possui permissão apenas de leitura (read_only)."
      );
    }
    const { db, preferences } = await loadDecryptedUserDatabase(env, userId);
    const txs = Array.isArray(db.txs) ? db.txs : [];
    const idx = txs.findIndex((t) => t.id === args.transactionId);
    if (idx === -1) {
      throw new Error(
        `Lançamento com ID ${args.transactionId} não encontrado.`
      );
    }

    const t = txs[idx];
    const removedTxIds = new Set([t.id]);
    txs.splice(idx, 1);
    const syncChanges = [{ coll: "txs", id: t.id, data: null, deleted: true }];
    if (t.xfer) {
      const peerIdx = txs.findIndex((x) => x.xfer === t.xfer);
      if (peerIdx !== -1) {
        const peer = txs[peerIdx];
        removedTxIds.add(peer.id);
        txs.splice(peerIdx, 1);
        syncChanges.push({
          coll: "txs",
          id: peer.id,
          data: null,
          deleted: true,
        });
      }
    }

    if (Array.isArray(db.investOps) && db.investOps.length > 0) {
      const INCOME_TYPES = new Set(["dividend", "jcp", "fiiYield", "interest"]);
      const keptOps = [];
      for (const op of db.investOps) {
        const linkedRemoved = op.linkedTxId && removedTxIds.has(op.linkedTxId);
        const taxRemoved = op.linkedTaxTxId && removedTxIds.has(op.linkedTaxTxId);
        if (linkedRemoved) {
          if (INCOME_TYPES.has(op.type) || op.isEstimated === true) {
            syncChanges.push({ coll: "investOps", id: op.id, data: null, deleted: true });
            if (op.linkedTaxTxId) {
              const taxIdx = txs.findIndex((x) => x.id === op.linkedTaxTxId);
              if (taxIdx !== -1) {
                txs.splice(taxIdx, 1);
                syncChanges.push({ coll: "txs", id: op.linkedTaxTxId, data: null, deleted: true });
              }
            }
            continue;
          }
          delete op.linkedTxId;
          if (taxRemoved) delete op.linkedTaxTxId;
          syncChanges.push({ coll: "investOps", id: op.id, data: op, deleted: false });
        } else if (taxRemoved) {
          delete op.linkedTaxTxId;
          syncChanges.push({ coll: "investOps", id: op.id, data: op, deleted: false });
        }
        keptOps.push(op);
      }
      db.investOps = keptOps;
    }

    await saveDecryptedUserDatabase(
      env,
      userId,
      db,
      preferences,
      syncChanges
    );

    const cur = db.baseCurrency || "BRL";
    const logDesc = `[MCP Remoto] Lançamento excluído: "${t.payee}", ${formatCurrencyCents(t.amt, cur)}`;
    await env.DB.prepare(
      `INSERT INTO user_audit_logs (id, user_id, action, entity, target_id, summary, details, created_at)
       VALUES (?1, ?2, 'delete', 'transaction', ?3, ?4, ?5, ?6)`
    )
      .bind(
        "log_" + Date.now() + "_" + Math.random().toString(36).slice(2, 7),
        userId,
        t.id,
        logDesc,
        JSON.stringify({ source: "mcp_remote", tokenId }),
        new Date().toISOString()
      )
      .run()
      .catch(() => {});

    return `Lançamento \`${t.id}\` ("${t.payee}") excluído com sucesso.`;
  }

  if (
    name === "openmoney_get_predictions_and_budgets" ||
    name === "openmoney_get_budget_status"
  ) {
    const { db } = await loadDecryptedUserDatabase(env, userId);
    const targetMonth = (
      args.month || new Date().toISOString().slice(0, 7)
    ).trim();
    const txs = Array.isArray(db.txs) ? db.txs : [];
    const budgetsMap = (db.budgets && typeof db.budgets === "object") ? db.budgets : {};
    const baseCur = db.baseCurrency || "BRL";

    const spentByExactCat = {};
    const predTxs = [];

    for (const t of txs) {
      if (
        !t.date ||
        !t.date.startsWith(targetMonth) ||
        t.auto === true ||
        t.xfer ||
        t.peer
      ) {
        continue;
      }
      const payee = String(t.payee || "").trim();
      const isPred =
        payee.startsWith("[Prev]") ||
        (t.memo && String(t.memo).includes("[Previsão base:"));
      if (isPred) {
        predTxs.push(t);
        continue;
      }
      for (const s of getEffectiveSplitsJs(t)) {
        const amt = Number(s.amt || 0);
        if (amt >= 0) continue; // Somente despesas incidem sobre limites de gastos

        const c = (s.cat || "Outros").trim();
        spentByExactCat[c] = (spentByExactCat[c] || 0) + Math.abs(amt);
      }
    }

    function computeSpentForPath(bPath) {
      let sum = 0;
      const isTop = !bPath.includes(" › ") && !bPath.includes(" > ");
      for (const [cName, spent] of Object.entries(spentByExactCat)) {
        if (cName === bPath) {
          sum += spent;
        } else if (
          isTop &&
          (cName.startsWith(`${bPath} › `) || cName.startsWith(`${bPath} > `))
        ) {
          sum += spent;
        }
      }
      return sum;
    }

    const budgetPaths = Object.keys(budgetsMap).filter(
      (k) => Number(budgetsMap[k] || 0) > 0
    );

    if (budgetPaths.length === 0 && predTxs.length === 0) {
      return `Nenhum limite de gastos (orçamento) ou previsão configurado para o mês de ${targetMonth}.\n\nPara definir limites mensais, acesse o menu "Limite de Gastos" no OpenMoney e configure os tetos das categorias desejadas.`;
    }

    let report = "";

    if (budgetPaths.length > 0) {
      report += `### Limite de Gastos / Orçamento (${targetMonth})\n\n`;
      report += `| Categoria | Teto Mensal | Gasto Atual | % Consumido | Saldo Restante | Status |\n`;
      report += `| :--- | :--- | :--- | :--- | :--- | :--- |\n`;

      budgetPaths.sort((a, b) => a.localeCompare(b, "pt-BR"));

      let totalPlanned = 0;
      let totalSpent = 0;

      // Consolidar totais no nível das categorias raiz para evitar dupla contagem
      const topNames = new Set(
        budgetPaths.map((bp) =>
          bp.includes(" › ")
            ? bp.split(" › ")[0].trim()
            : bp.includes(" > ")
            ? bp.split(" > ")[0].trim()
            : bp.trim()
        )
      );

      for (const top of topNames) {
        const directTopBudget = Number(budgetsMap[top] || 0);
        const subPaths = budgetPaths.filter(
          (bp) =>
            bp !== top &&
            (bp.startsWith(`${top} › `) || bp.startsWith(`${top} > `))
        );
        let effBudget = directTopBudget;
        if (effBudget === 0) {
          for (const sp of subPaths) effBudget += Number(budgetsMap[sp] || 0);
        }
        totalPlanned += effBudget;
        totalSpent += computeSpentForPath(top);
      }

      for (const bPath of budgetPaths) {
        const budget = Number(budgetsMap[bPath] || 0);
        const spent = computeSpentForPath(bPath);
        const pct = budget > 0 ? Math.round((spent / budget) * 100) : 0;
        const remaining = budget - spent;
        let status = "✅ No limite";
        if (pct > 100) {
          status = "⚠️ **Acima do Limite**";
        } else if (pct >= 80) {
          status = "⚡ Atenção (80%+)";
        }
        report += `| **${bPath}** | ${formatCurrencyCents(budget, baseCur)} | ${formatCurrencyCents(spent, baseCur)} | ${pct}% | ${formatCurrencyCents(remaining, baseCur)} | ${status} |\n`;
      }

      const grandRemaining = totalPlanned - totalSpent;
      const grandPct =
        totalPlanned > 0 ? Math.round((totalSpent / totalPlanned) * 100) : 0;
      report += `\n**Resumo Consolidado do Orçamento:**\n`;
      report += `- **Teto Total Planejado:** ${formatCurrencyCents(totalPlanned, baseCur)}\n`;
      report += `- **Total Gasto no Mês:** ${formatCurrencyCents(totalSpent, baseCur)} (${grandPct}% consumido)\n`;
      report += `- **Saldo Restante Geral:** ${formatCurrencyCents(grandRemaining, baseCur)}\n`;
    }

    if (predTxs.length > 0) {
      report += `\n### Previsões de Gastos (${targetMonth})\n\n`;
      report += `| Favorecido / Descrição | Categoria | Valor Previsto | Saldo Atual | Valor Abatido |\n`;
      report += `| :--- | :--- | :--- | :--- | :--- |\n`;
      for (const pt of predTxs) {
        const currentVal = Math.abs(Number(pt.amt || 0));
        let baseVal = currentVal;
        if (pt.memo && pt.memo.includes("[Previsão base:")) {
          const match = pt.memo.match(
            /\[Previsão base:\s*R?\$?\s*([0-9.,]+)\]/i
          );
          if (match && match[1]) {
            const raw = match[1].replace(/\./g, "").replace(",", ".");
            const parsed = Math.round(parseFloat(raw) * 100);
            if (!isNaN(parsed) && parsed > 0) baseVal = parsed;
          }
        }
        const deducted = Math.max(0, baseVal - currentVal);
        report += `| ${pt.payee || "Previsão"} | ${pt.cat || "—"} | ${formatCurrencyCents(baseVal, baseCur)} | ${formatCurrencyCents(currentVal, baseCur)} | ${formatCurrencyCents(deducted, baseCur)} |\n`;
      }
    }

    return report;
  }

  if (name === "openmoney_get_investments_overview") {
    const { db } = await loadDecryptedUserDatabase(env, userId);
    const accounts = Array.isArray(db.accounts) ? db.accounts : [];
    const baseCur = db.baseCurrency || "BRL";
    let accountFilterId = null;
    if (args.accountId) {
      const q = String(args.accountId).toLowerCase();
      const matched = accounts.find(
        (a) => a.id === args.accountId || a.name.toLowerCase().includes(q)
      );
      if (!matched) return `Conta/corretora não encontrada: "${args.accountId}".`;
      accountFilterId = matched.id;
    }

    const portfolio = computePortfolioJs(db, { accountFilterId });
    const brNow = new Date(Date.now() - 3 * 3600 * 1000);
    const { realBalances } = computeAccountBalancesJs(db, brNow.toISOString().slice(0, 7));
    let investCash = 0;
    for (const a of accounts) {
      if (accountFilterId) {
        if (a.id === accountFilterId) investCash += realBalances[a.id] || 0;
      } else if (a.type === "Investimento" && !a.inactive) {
        investCash += realBalances[a.id] || 0;
      }
    }

    const openPos = portfolio.positions.filter((p) => p.hasOpenPosition && !p.asset.inactive);
    let report = `### Visão Geral da Carteira de Investimentos (${portfolio.asOfIso})\n\n`;
    report += `- **Patrimônio em Investimentos (Caixa + Carteira Bruta):** ${formatCurrencyCents(investCash + portfolio.totalMarketValueGrossCents, baseCur)}\n`;
    report += `- **Caixa Livre em Corretoras:** ${formatCurrencyCents(investCash, baseCur)}\n`;
    report += `- **Aplicado (Custo):** ${formatCurrencyCents(portfolio.totalCostBasisCents, baseCur)}\n`;
    report += `- **Valor Atual Bruto:** ${formatCurrencyCents(portfolio.totalMarketValueGrossCents, baseCur)}\n`;
    report += `- **IR Estimado (RF/Previdência):** ${formatCurrencyCents(portfolio.totalEstimatedTaxCents, baseCur)} | **Líquido Estimado:** ${formatCurrencyCents(portfolio.totalMarketValueNetCents, baseCur)}\n`;
    report += `- **Rentabilidade Aberta (Bruta):** ${formatCurrencyCents(portfolio.totalUnrealizedPnlCents, baseCur)} (${portfolio.totalUnrealizedPnlPct.toFixed(2)}%)\n`;
    report += `- **Lucro Realizado + Proventos:** ${formatCurrencyCents(portfolio.totalRealizedPnlCents + portfolio.totalDividendsCents, baseCur)} (Realiz.: ${formatCurrencyCents(portfolio.totalRealizedPnlCents, baseCur)} | Prov.: ${formatCurrencyCents(portfolio.totalDividendsCents, baseCur)})\n`;
    const curYearStr = `${brNow.getUTCFullYear()}-`;
    const pgblIds = new Set(
      (Array.isArray(db.investAssets) ? db.investAssets : [])
        .filter((a) => !a.inactive && a.assetClass === "pension" && String(a.pensionType || "").toUpperCase() === "PGBL")
        .map((a) => a.id)
    );
    if (pgblIds.size > 0) {
      let pgblYearCents = 0;
      for (const o of Array.isArray(db.investOps) ? db.investOps : []) {
        if (!pgblIds.has(o.assetId)) continue;
        if (o.type !== "buy" && o.type !== "initialPosition") continue;
        if (String(o.date || "").startsWith(curYearStr)) pgblYearCents += Number(o.totalCents || 0);
      }
      report += `- **Aportes PGBL em ${brNow.getUTCFullYear()}:** ${formatCurrencyCents(pgblYearCents, baseCur)} *(dedutível até 12% da renda bruta tributável no IRPF)*\n`;
    }
    report += `\n`;

    const classEntries = Object.entries(portfolio.byClass).sort((a, b) => b[1] - a[1]);
    if (classEntries.length > 0 && portfolio.totalMarketValueGrossCents > 0) {
      report += `#### Alocação por Classe:\n`;
      for (const [cls, val] of classEntries) {
        const pct = (val / portfolio.totalMarketValueGrossCents) * 100;
        report += `- **${INVEST_CLASS_LABELS_JS[cls] || cls}:** ${formatCurrencyCents(val, baseCur)} (${pct.toFixed(1)}%)\n`;
      }
      report += `\n`;
    }

    // Insights automáticos
    const insights = [];
    if (openPos.length > 0 && portfolio.totalMarketValueGrossCents > 0) {
      const top = openPos[0];
      const topPct = (top.currentGrossValueCents / portfolio.totalMarketValueGrossCents) * 100;
      if (topPct >= 25) {
        insights.push(`**Concentração elevada:** \`${top.asset.ticker}\` representa **${topPct.toFixed(1)}%** da carteira.`);
      }
      const byPnl = [...openPos].sort((a, b) => b.unrealizedPnlPct - a.unrealizedPnlPct);
      const best = byPnl[0];
      const worst = byPnl[byPnl.length - 1];
      if (best && best.unrealizedPnlPct > 0) {
        insights.push(`**Maior alta:** \`${best.asset.ticker}\` com **+${best.unrealizedPnlPct.toFixed(2)}%** (${formatCurrencyCents(best.unrealizedPnlCents, best.asset.currency || baseCur)}).`);
      }
      if (worst && worst.unrealizedPnlPct < 0) {
        insights.push(`**Maior queda:** \`${worst.asset.ticker}\` com **${worst.unrealizedPnlPct.toFixed(2)}%** (${formatCurrencyCents(worst.unrealizedPnlCents, worst.asset.currency || baseCur)}).`);
      }
      for (const p of openPos) {
        if (p.asset.maturityDate) {
          const dMat = new Date(`${p.asset.maturityDate}T00:00:00Z`);
          const dNow = new Date(`${portfolio.asOfIso}T00:00:00Z`);
          const diffDays = Math.ceil((dMat.getTime() - dNow.getTime()) / 86400000);
          if (diffDays >= 0 && diffDays <= 90) {
            insights.push(`**Vencimento próximo:** \`${p.asset.ticker}\` vence em **${diffDays} dia(s)** (${p.asset.maturityDate}).`);
          }
        }
        if ((p.asset.assetClass === "fixedIncome" || p.asset.assetClass === "tesouro") && !p.asset.taxExempt) {
          for (const threshold of [181, 361, 721]) {
            const rem = threshold - p.daysHeld;
            if (rem > 0 && rem <= 30) {
              const nextRate = threshold === 181 ? "20,0%" : threshold === 361 ? "17,5%" : "15,0%";
              insights.push(`**Alíquota IR vai cair:** \`${p.asset.ticker}\` cai de ${p.irRatePct.toFixed(1)}% para **${nextRate}** em **${rem} dia(s)**.`);
              break;
            }
          }
        }
      }
    }
    if (insights.length > 0) {
      report += `#### Insights Automáticos:\n${insights.map((i) => `- ${i}`).join("\n")}\n`;
    }
    return report;
  }

  if (name === "openmoney_list_investment_positions") {
    const { db } = await loadDecryptedUserDatabase(env, userId);
    const accounts = Array.isArray(db.accounts) ? db.accounts : [];
    const baseCur = db.baseCurrency || "BRL";
    let accountFilterId = null;
    if (args.accountId) {
      const q = String(args.accountId).toLowerCase();
      const matched = accounts.find(
        (a) => a.id === args.accountId || a.name.toLowerCase().includes(q)
      );
      if (!matched) return `Conta/corretora não encontrada: "${args.accountId}".`;
      accountFilterId = matched.id;
    }

    const portfolio = computePortfolioJs(db, { accountFilterId });
    let list = portfolio.positions.filter((p) => !p.asset.inactive);
    if (!args.includeZero) list = list.filter((p) => p.hasOpenPosition);
    if (args.assetClass) {
      const cls = String(args.assetClass).toLowerCase();
      list = list.filter((p) => String(p.asset.assetClass || "").toLowerCase() === cls);
    }
    if (args.search) {
      const q = String(args.search).toLowerCase();
      list = list.filter(
        (p) =>
          String(p.asset.ticker || "").toLowerCase().includes(q) ||
          String(p.asset.name || "").toLowerCase().includes(q)
      );
    }
    if (list.length === 0) return "Nenhuma posição encontrada com os filtros informados.";

    const lines = list.map((p) => {
      const cur = p.asset.currency || baseCur;
      const irInfo = p.estimatedTaxCents > 0
        ? ` | Líq.: ${formatCurrencyCents(p.currentNetValueCents, cur)} (IR ${p.irRatePct.toFixed(1)}%)`
        : "";
      const pensionMeta = p.asset.assetClass === "pension"
        ? ` · ${String(p.asset.pensionType || "VGBL").toUpperCase()} ${String(p.asset.pensionTaxRegime || "regressivo").toLowerCase() === "progressivo" ? "Progressivo" : "Regressivo"}${p.asset.isCorporatePension ? " · Corp." : ""}`
        : (p.asset.assetClass === "fund"
            ? ` · ${p.asset.fundClassification || p.asset.subType || "Fundo"} (${p.asset.fundTaxRegime || "longoPrazo"})`
            : "");
      return `- **${p.asset.ticker}** (${INVEST_CLASS_LABELS_JS[p.asset.assetClass] || p.asset.assetClass}${pensionMeta}) | Qtde: ${p.currentQty} | PM Compra: ${formatCurrencyCents(p.avgBuyPriceCents, cur)} | Preço: ${formatCurrencyCents(p.currentUnitPriceCents, cur)} | Bruto: **${formatCurrencyCents(p.currentGrossValueCents, cur)}**${irInfo} | Rentab.: ${formatCurrencyCents(p.unrealizedPnlCents, cur)} (${p.unrealizedPnlPct.toFixed(2)}%) | Prov.: ${formatCurrencyCents(p.totalDividendsCents, cur)}`;
    });
    return `### Posições da Carteira (${list.length}):\n\n${lines.join("\n")}`;
  }

  if (name === "openmoney_list_investment_operations") {
    const { db } = await loadDecryptedUserDatabase(env, userId);
    const assets = Array.isArray(db.investAssets) ? db.investAssets : [];
    const accounts = Array.isArray(db.accounts) ? db.accounts : [];
    const assetMap = new Map(assets.map((a) => [a.id, a]));
    const accMap = new Map(accounts.map((a) => [a.id, a]));
    let ops = Array.isArray(db.investOps) ? [...db.investOps] : [];

    if (args.ticker) {
      const q = String(args.ticker).toLowerCase();
      ops = ops.filter((op) => {
        const a = assetMap.get(op.assetId);
        return a && (String(a.ticker || "").toLowerCase().includes(q) || String(a.name || "").toLowerCase().includes(q));
      });
    }
    if (args.type) {
      const tp = String(args.type).toLowerCase();
      ops = ops.filter((op) => String(op.type || "").toLowerCase() === tp);
    }
    if (args.accountId) {
      const q = String(args.accountId).toLowerCase();
      ops = ops.filter((op) => {
        if (op.accountId === args.accountId) return true;
        const acc = accMap.get(op.accountId);
        return acc && acc.name.toLowerCase().includes(q);
      });
    }
    if (args.startDate) ops = ops.filter((op) => op.date && op.date >= args.startDate);
    if (args.endDate) ops = ops.filter((op) => op.date && op.date <= args.endDate);

    ops.sort((a, b) => String(b.date || "").localeCompare(String(a.date || "")));
    const limit = Math.min(Math.max(1, Number(args.limit || 35)), 100);
    const sliced = ops.slice(0, limit);
    if (sliced.length === 0) return "Nenhuma operação encontrada com os filtros informados.";

    const lines = sliced.map((op) => {
      const a = assetMap.get(op.assetId);
      const acc = accMap.get(op.accountId);
      const cur = a?.currency || db.baseCurrency || "BRL";
      const taxStr = op.taxCents > 0 ? ` | IR: ${formatCurrencyCents(op.taxCents, cur)}` : "";
      const estTag = op.isEstimated ? " [PREVISÃO]" : "";
      const memoStr = op.memo ? ` — "${op.memo}"` : "";
      return `- **${op.date}** | ${INVEST_OP_LABELS_JS[op.type] || op.type}${estTag} | **${a?.ticker || op.assetId}** | Qtde: ${op.quantity} × ${formatCurrencyCents(op.unitPriceCents, cur)} = **${formatCurrencyCents(op.totalCents, cur)}**${taxStr} | ${acc?.name || op.accountId}${memoStr}`;
    });
    return `### Operações de Investimentos (${sliced.length} de ${ops.length}):\n\n${lines.join("\n")}`;
  }

  if (name === "openmoney_search_market_assets") {
    const q = String(args.query || "").trim();
    const assetClass = String(args.assetClass || "stock").trim().toLowerCase();
    const rawLimit = Number(args.limit || 15);
    const limit =
      Number.isFinite(rawLimit) && rawLimit > 0
        ? Math.min(30, Math.floor(rawLimit))
        : 15;
    const foldAccents = (s) =>
      String(s || "")
        .toLowerCase()
        .replace(/[áàâãä]/g, "a")
        .replace(/[éèêë]/g, "e")
        .replace(/[íìîï]/g, "i")
        .replace(/[óòôõö]/g, "o")
        .replace(/[úùûü]/g, "u")
        .replace(/ç/g, "c");

    if (assetClass === "tesouro") {
      const { catalog } = await fetchTesouroMarketDataJs();
      const qNorm = foldAccents(q);
      const filtered = (
        qNorm
          ? catalog.filter(
              (c) =>
                foldAccents(c.title).includes(qNorm) ||
                foldAccents(c.tipo).includes(qNorm) ||
                c.maturityDate.includes(qNorm)
            )
          : catalog
      ).slice(0, limit);
      if (filtered.length === 0) {
        return `Nenhum título do Tesouro Direto encontrado para "${q}".`;
      }
      const lines = filtered.map((c) => {
        const rateStr = c.rateCompra ? ` | Taxa: ${c.rateCompra.toFixed(2)}%` : "";
        return `- **${c.title}** | Venc.: ${c.maturityDate} | Indexador: ${c.indexer}${rateStr} | PU Venda: R$ ${c.puVenda.toFixed(2)} (Ref: ${c.dataBase})`;
      });
      return `### Títulos do Tesouro Direto (${filtered.length}):\n\n${lines.join("\n")}`;
    }

    if (assetClass === "crypto") {
      const items = await searchCryptoMarketAssetsJs(q, limit);
      if (items.length === 0) {
        return `Nenhuma criptomoeda encontrada para "${q}".`;
      }
      const lines = items.map(
        (c) => `- **${c.ticker}** — ${c.name} (${c.source})`
      );
      return `### Criptomoedas (${items.length}):\n\n${lines.join("\n")}`;
    }

    if (assetClass === "fund" || assetClass === "pension") {
      try {
        const cvmRes = await fetch(
          "https://raw.githubusercontent.com/FSF77/openmoney-new/funds-data/funds_cvm.json",
          {
            signal: AbortSignal.timeout(8000),
            headers: { "User-Agent": "OpenMoney-Worker/1.0" },
          }
        );
        if (!cvmRes.ok) {
          return "Catálogo CVM temporariamente indisponível.";
        }
        const cvmJson = await cvmRes.json();
        const rawFunds = Array.isArray(cvmJson?.funds) ? cvmJson.funds : [];
        const qNorm = foldAccents(q);
        const qDigits = q.replace(/\D/g, "");
        const isPrev = (fName) =>
          /\b(prev|previd|previdenc\w*|pgbl|vgbl|aposent\w*)\b/.test(
            foldAccents(fName)
          );
        const matches = [];
        for (const f of rawFunds) {
          if (!Array.isArray(f) || f.length < 6) continue;
          const cnpj = String(f[0] || "");
          const fName = String(f[1] || "");
          if (qDigits && cnpj.includes(qDigits)) {
            matches.push(f);
          } else if (qNorm) {
            const tokens = qNorm.split(/\s+/).filter(Boolean);
            const hay = `${foldAccents(fName)} ${foldAccents(f[2])}`;
            if (tokens.every((t) => hay.includes(t))) matches.push(f);
          } else if (assetClass === "pension" && isPrev(fName)) {
            matches.push(f);
          } else if (assetClass === "fund" && !qNorm && !qDigits) {
            matches.push(f);
          }
          if (matches.length >= limit * 3) break;
        }
        if (assetClass === "pension") {
          matches.sort((a, b) => (isPrev(b[1]) ? 1 : 0) - (isPrev(a[1]) ? 1 : 0));
        }
        const sliced = matches.slice(0, limit);
        if (sliced.length === 0) {
          return `Nenhum fundo encontrado na CVM para "${q}".`;
        }
        const fmtCnpj = (d) =>
          d.length === 14
            ? `${d.slice(0, 2)}.${d.slice(2, 5)}.${d.slice(5, 8)}/${d.slice(8, 12)}-${d.slice(12, 14)}`
            : d;
        const lines = sliced.map((f) => {
          const qv = Number(f[4] || 0);
          const qStr = qv > 0 ? ` | Cota: ${qv.toFixed(6)} (${f[5]})` : "";
          return `- **${f[1]}** | CNPJ: \`${fmtCnpj(String(f[0]))}\` | ${f[2]} | Regime: ${f[3]}${qStr}`;
        });
        return `### Fundos CVM (${sliced.length}):\n\n${lines.join("\n")}`;
      } catch (_) {
        return "Erro ao consultar catálogo CVM.";
      }
    }

    if (q.length < 2) {
      return "Informe pelo menos 2 caracteres em `query` para buscar Ações, FIIs, ETFs ou BDRs.";
    }
    const items = await searchYahooMarketAssetsJs(q, assetClass, limit);
    if (items.length === 0) {
      return `Nenhum ativo encontrado para "${q}" (${assetClass}).`;
    }
    const lines = items.map(
      (c) => `- **${c.ticker}** — ${c.name} (${c.exchange} · ${c.currency})`
    );
    return `### Ativos Encontrados (${items.length}):\n\n${lines.join("\n")}`;
  }

  if (name === "openmoney_create_investment_operation") {
    if (permissions === "read_only") {
      throw new Error("Token de acesso possui permissão apenas de leitura (read_only).");
    }
    const { db, preferences } = await loadDecryptedUserDatabase(env, userId);
    const assets = Array.isArray(db.investAssets) ? db.investAssets : [];
    const accounts = Array.isArray(db.accounts) ? db.accounts : [];
    const qAsset = String(args.asset || "").trim().toLowerCase();
    const asset = assets.find(
      (a) =>
        a.id === args.asset ||
        String(a.ticker || "").toLowerCase() === qAsset ||
        String(a.name || "").toLowerCase().includes(qAsset)
    );
    if (!asset) throw new Error(`Ativo não encontrado: "${args.asset}".`);

    const targetAcc = args.accountId
      ? accounts.find(
          (a) =>
            a.id === args.accountId ||
            a.name.toLowerCase() === String(args.accountId).toLowerCase()
        )
      : accounts.find((a) => a.id === asset.accountId);
    if (!targetAcc) throw new Error("Conta/corretora não encontrada.");

    const opType = String(args.type || "buy").trim();
    const qty = Number(args.quantity || 0);
    const unitCents = Math.round(Number(args.unitPrice || 0) * 100);
    const feesCents = Math.round(Number(args.fees || 0) * 100);
    const taxCents = Math.round(Number(args.tax || 0) * 100);
    if (qty <= 0 || unitCents < 0) throw new Error("Quantidade e preço unitário inválidos.");

    const date = (args.date || new Date().toISOString().slice(0, 10)).trim();
    const memo = String(args.memo || "").trim();
    const totalCents =
      opType === "buy"
        ? Math.round(qty * unitCents) + feesCents
        : opType === "sell"
        ? Math.max(0, Math.round(qty * unitCents) - feesCents)
        : Math.round(qty * unitCents);

    const opId = "inv_" + Date.now().toString(36) + "_" + Math.random().toString(36).slice(2, 7);
    const op = {
      id: opId,
      assetId: asset.id,
      accountId: targetAcc.id,
      type: opType,
      date,
      quantity: qty,
      unitPriceCents: unitCents,
      ...(feesCents ? { feesCents } : {}),
      ...(taxCents ? { taxCents } : {}),
      totalCents,
      ...(memo ? { memo } : {}),
      createdAt: Date.now() / 1000,
    };

    if (!Array.isArray(db.investOps)) db.investOps = [];
    if (!Array.isArray(db.txs)) db.txs = [];
    const syncChanges = [];
    const affectCash = args.affectAccountCash !== false;
    const isIncome = opType === "dividend" || opType === "jcp" || opType === "fiiYield";
    const isOut = opType === "buy";
    const today = new Date().toISOString().slice(0, 10);

    if (affectCash && totalCents > 0 && (isOut || isIncome || opType === "sell" || opType === "amortization")) {
      const cat = isIncome
        ? (preferences?.investDividendCategory || "Investimentos (+) › Dividendos")
        : isOut
        ? "Transferência (-)"
        : "Transferência (+)";
      const txId = "tx_" + Date.now() + "_" + Math.random().toString(36).slice(2, 7);
      const tx = {
        id: txId,
        acc: targetAcc.id,
        date,
        payee: `${INVEST_OP_LABELS_JS[opType] || opType} ${asset.ticker}`,
        cat,
        memo: memo || `Carteira: ${INVEST_OP_LABELS_JS[opType] || opType} de ${asset.ticker}`,
        amt: isOut ? -Math.abs(totalCents) : Math.abs(totalCents),
        rec: date <= today,
        investOpId: opId,
      };
      db.txs.push(tx);
      op.linkedTxId = txId;
      syncChanges.push({ coll: "txs", id: tx.id, data: tx, deleted: false });

      if (opType === "sell" && taxCents > 0) {
        const irCat = preferences?.investIrCategory || "Investimentos (-) › IR";
        const taxTxId = "tx_" + Date.now() + "_" + Math.random().toString(36).slice(2, 7);
        const taxTx = {
          id: taxTxId,
          acc: targetAcc.id,
          date,
          payee: `IR Resgate ${asset.ticker}`,
          cat: irCat,
          memo: `IR retido na fonte · Venda ${asset.ticker}`,
          amt: -Math.abs(taxCents),
          rec: date <= today,
          investOpId: opId,
        };
        db.txs.push(taxTx);
        op.linkedTaxTxId = taxTxId;
        syncChanges.push({ coll: "txs", id: taxTx.id, data: taxTx, deleted: false });
      }
    }

    db.investOps.push(op);
    syncChanges.push({ coll: "investOps", id: op.id, data: op, deleted: false });
    if (asset.assetClass === "pension" && asset.currentPriceCents != null) {
      if (opType === "buy" || opType === "initialPosition") {
        asset.currentPriceCents = Number(asset.currentPriceCents) + totalCents;
        asset.priceUpdatedAt = new Date().toISOString();
        syncChanges.push({ coll: "investAssets", id: asset.id, data: asset, deleted: false });
      } else if (opType === "sell") {
        asset.currentPriceCents = Math.max(0, Number(asset.currentPriceCents) - (totalCents + taxCents));
        asset.priceUpdatedAt = new Date().toISOString();
        syncChanges.push({ coll: "investAssets", id: asset.id, data: asset, deleted: false });
      }
    }
    await saveDecryptedUserDatabase(env, userId, db, preferences, syncChanges);

    return `Operação registrada: **${INVEST_OP_LABELS_JS[opType] || opType}** de **${qty} ${asset.ticker}** em **${date}** (${formatCurrencyCents(totalCents, asset.currency || db.baseCurrency || "BRL")}) na conta **${targetAcc.name}**.`;
  }

  if (name === "openmoney_get_tax_monthly_darf") {
    const { db } = await loadDecryptedUserDatabase(env, userId);
    const brNow = new Date(Date.now() - 3 * 3600 * 1000);
    const targetYear =
      Number(args.year) ||
      (args.monthYM ? Number(String(args.monthYM).slice(0, 4)) : brNow.getUTCFullYear());
    const res = computeAnnualTaxJs(db, targetYear, {
      businessScope: args.businessScope,
    });
    const filteredMonths = args.monthYM
      ? res.months.filter((m) => m.monthYM === String(args.monthYM).trim())
      : res.months;
    const lines = [`**Apuração Mensal DARF (${targetYear})**`];
    for (const m of filteredMonths) {
      const hasActivity =
        m.sales.length > 0 ||
        m.totalDarfPayableCents > 0 ||
        m.darf6015CarryOutCents > 0;
      if (!args.monthYM && !hasActivity) continue;
      lines.push(
        `- **${m.monthYM}** (${m.status.toUpperCase()}) · DARF 6015: ${formatCurrencyCents(m.darf6015PayableCents, "BRL")} · DARF 4600: ${formatCurrencyCents(m.darf4600PayableCents, "BRL")} · Vencimento: ${m.darf6015DueDateIso}`
      );
    }
    if (lines.length === 1) {
      lines.push("Nenhuma operação de venda registrada no período.");
    }
    lines.push("", "```json", JSON.stringify({ months: filteredMonths, foreign: res.foreign }, null, 2), "```");
    return lines.join("\n");
  }

  if (name === "openmoney_get_tax_optimization") {
    const { db } = await loadDecryptedUserDatabase(env, userId);
    const report = computeTaxOptimizationJs(db, args.asOfDate, {
      businessScope: args.businessScope,
    });
    const lines = [
      `**Otimizador Fiscal (${report.monthYM})**`,
      `- Margem isenta Ações BR (R$ 20k): **${formatCurrencyCents(report.stocksExemptionRemainingCents, "BRL")}** restantes`,
      `- Margem isenta Cripto BR (R$ 35k): **${formatCurrencyCents(report.cryptoExemptionRemainingCents, "BRL")}** restantes`,
      `- PGBL 12% (${report.pgbl.year}): teto **${formatCurrencyCents(report.pgbl.maxDeductible12PctCents, "BRL")}**, aportado **${formatCurrencyCents(report.pgbl.pgblContributedOwnCents, "BRL")}**, economia est. **${formatCurrencyCents(report.pgbl.estimatedTaxSavingsCents, "BRL")}**`,
      "",
      "```json",
      JSON.stringify(report, null, 2),
      "```",
    ];
    return lines.join("\n");
  }

  if (name === "openmoney_get_irpf_annual_report") {
    const { db } = await loadDecryptedUserDatabase(env, userId);
    const brNow = new Date(Date.now() - 3 * 3600 * 1000);
    const targetYear = Number(args.year) || brNow.getUTCFullYear();
    const report = computeIrpfAnnualReportJs(db, targetYear, {
      businessScope: args.businessScope,
    });
    return [
      `**Espelho Anual IRPF ${targetYear} (Escopo: ${report.businessScope})**`,
      `- Contas em 31/12: ${report.accounts.length}`,
      `- Investimentos (custo de aquisição) em 31/12: ${report.assets.length}`,
      `- Rendimentos Tributáveis: ${report.taxableIncomes.length} · Isentos: ${report.exemptIncomes.length} · Dedutíveis: ${report.deductiblePayments.length}`,
      "",
      "```json",
      JSON.stringify(report, null, 2),
      "```",
    ].join("\n");
  }

  if (name === "openmoney_get_pj_simples_summary") {
    const { db } = await loadDecryptedUserDatabase(env, userId);
    const brNow = new Date(Date.now() - 3 * 3600 * 1000);
    const currentYM = brNow.toISOString().slice(0, 7);
    const targetYM = (args.monthYM || currentYM).trim();
    const targetYear = Number(args.year) || Number(targetYM.slice(0, 4)) || brNow.getUTCFullYear();
    const enabled = Boolean(db?.pjProfile?.enabled);
    const monthSummary = computePjSimplesMonthJs(db, targetYM);
    const yearSummary = computePjSimplesYearJs(db, targetYear);
    const profitSummary = computePjProfitSummaryJs(db, targetYear, targetYM);
    const windowStart = monthSummary.window12Months[0]?.monthYM || "";
    const windowEnd = monthSummary.window12Months[monthSummary.window12Months.length - 1]?.monthYM || "";
    const windowRuleNote = monthSummary.usesLag2027Window
      ? " (Regra 2027 — CGSN 190/2026: 12M anteriores ao mês anterior)"
      : "";
    return [
      `**Simples Nacional (PJ) — Competência ${targetYM}**${enabled ? "" : " *(Modo Empresa desativado nesta base)*"}`,
      `- Faturamento Bruto do Mês (NFs): ${formatCurrencyCents(monthSummary.totalMonthRevenueCents, "BRL")} (${monthSummary.invoiceCount} NF(s))`,
      `- Janela 12M (${windowStart} a ${windowEnd})${windowRuleNote}`,
      `- RBT12 (A — janela 12M): ${formatCurrencyCents(monthSummary.effectiveRbt12Cents, "BRL")}`,
      `- Folha/Pró-labore 12M (FS12): ${formatCurrencyCents(monthSummary.fs12Cents, "BRL")}`,
      `- Fator R: ${(monthSummary.fatorR * 100).toFixed(2)}% (${monthSummary.qualifiesFatorR ? ">= 28% -> Anexo III" : "< 28% -> Anexo V"})`,
      `- Alíquota Efetiva Anexo III: ${(monthSummary.anexo3EffectiveRate * 100).toFixed(2)}% (Faixa ${monthSummary.anexo3Bracket.bracket}) | Anexo V: ${(monthSummary.anexo5EffectiveRate * 100).toFixed(2)}% (Faixa ${monthSummary.anexo5Bracket.bracket})`,
      `- DAS Calculado: ${formatCurrencyCents(monthSummary.totalDasCents, "BRL")} (Vencimento: ${monthSummary.dueDate} · Status: ${monthSummary.dasStatus})`,
      `- Pró-labore recomendado neste mês para garantir 28% em ${monthSummary.nextMonthSimulation.nextMonthYM}: ${formatCurrencyCents(monthSummary.nextMonthSimulation.recommendedPayrollInCurrentMonthCents, "BRL")}`,
      `- Lucros Distribuídos (${targetYM} / ${targetYear}): ${formatCurrencyCents(profitSummary.monthTotalDistributedCents, "BRL")} / ${formatCurrencyCents(profitSummary.yearTotalDistributedCents, "BRL")} (Margem est. disponível: ${formatCurrencyCents(profitSummary.estimatedAvailableMarginCents, "BRL")})`,
      `- Totais ${targetYear}: Faturamento ${formatCurrencyCents(yearSummary.annualGrossRevenueCents, "BRL")} · DAS Calculado ${formatCurrencyCents(yearSummary.annualDasCalculatedCents, "BRL")} · DAS Pago ${formatCurrencyCents(yearSummary.annualDasPaidCents, "BRL")}`,
      "",
      "```json",
      JSON.stringify({ enabled, monthSummary, profitSummary, yearTotals: { year: targetYear, annualGrossRevenueCents: yearSummary.annualGrossRevenueCents, annualPayrollCents: yearSummary.annualPayrollCents, annualDasCalculatedCents: yearSummary.annualDasCalculatedCents, annualDasPaidCents: yearSummary.annualDasPaidCents } }, null, 2),
      "```",
    ].join("\n");
  }

  if (name === "openmoney_upsert_pj_invoice") {
    if (permissions === "read_only") {
      throw new Error("Token de acesso possui permissão apenas de leitura (read_only).");
    }
    const { db, preferences } = await loadDecryptedUserDatabase(env, userId);
    if (!Array.isArray(db.pjInvoices)) db.pjInvoices = [];
    if (!db.pjProfile || typeof db.pjProfile !== "object") {
      db.pjProfile = { enabled: true };
    } else if (!db.pjProfile.enabled) {
      db.pjProfile.enabled = true;
    }

    const issueDate = String(args.issueDate || new Date().toISOString().slice(0, 10)).trim();
    const competenceYM = String(args.competenceYM || issueDate.slice(0, 7)).trim().slice(0, 7);
    const invId = args.id ? String(args.id).trim() : `nf_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 7)}`;
    const amountCents = Math.max(0, Math.round(Number(args.amountCents || 0)));
    const annexMode = ["anexo3", "anexo5FatorR", "anexo5Pure"].includes(String(args.annexMode || ""))
      ? String(args.annexMode)
      : (db.pjProfile.defaultAnnexMode || "anexo3");

    const syncChanges = [{ coll: "meta", id: "pjProfile", data: db.pjProfile }];
    const existingIdx = db.pjInvoices.findIndex((i) => i && i.id === invId);
    const existing = existingIdx >= 0 ? db.pjInvoices[existingIdx] : null;
    const linkedTxIds = Array.isArray(existing?.linkedTxIds) ? [...existing.linkedTxIds] : [];

    if (args.createReceivableTx === true && !args.canceled && amountCents > 0) {
      const accounts = Array.isArray(db.accounts) ? db.accounts : [];
      const targetAcc =
        accounts.find((a) => a.id === args.accountId || a.name.toLowerCase() === String(args.accountId || "").toLowerCase()) ||
        accounts[0];
      if (targetAcc) {
        const txId = `tx_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`;
        const tx = {
          id: txId,
          acc: targetAcc.id,
          date: (args.expectedReceiptDate || issueDate).trim(),
          payee: String(args.clientName || "Cliente").trim(),
          cat: "Outras Rendas › Prestação de Serviços",
          memo: `NF ${String(args.number || "").trim()}${args.description ? ` — ${String(args.description).trim()}` : ""}`,
          amt: amountCents,
          rec: false,
          createdAt: Date.now() / 1000,
        };
        if (!Array.isArray(db.txs)) db.txs = [];
        db.txs.push(tx);
        linkedTxIds.push(txId);
        syncChanges.push({ coll: "txs", id: txId, data: tx });
      }
    }

    const record = {
      id: invId,
      number: String(args.number || "").trim(),
      issueDate,
      competenceYM,
      clientName: String(args.clientName || "").trim(),
      ...(args.description ? { description: String(args.description).trim() } : {}),
      amountCents,
      annexMode,
      ...(args.expectedReceiptDate ? { expectedReceiptDate: String(args.expectedReceiptDate).trim() } : {}),
      ...(args.canceled === true ? { canceled: true } : {}),
      ...(linkedTxIds.length > 0 ? { linkedTxIds } : {}),
      createdAt: existing?.createdAt || Date.now() / 1000,
    };

    if (existingIdx >= 0) db.pjInvoices[existingIdx] = record;
    else db.pjInvoices.push(record);
    syncChanges.push({ coll: "pjInvoices", id: invId, data: record });

    await saveDecryptedUserDatabase(env, userId, db, preferences, {
      syncChanges,
      auditEntry: {
        action: existingIdx >= 0 ? "update" : "create",
        entity: "transaction",
        targetId: invId,
        summary: `[MCP Remoto] ${existingIdx >= 0 ? "Atualizou" : "Registrou"} NF ${record.number} (${competenceYM}) — ${formatCurrencyCents(amountCents, "BRL")}`,
      },
    });

    return `✓ NF ${record.number} (${competenceYM}) salva com sucesso: ${formatCurrencyCents(amountCents, "BRL")} [${annexMode}] (ID: \`${invId}\`).`;
  }

  if (name === "openmoney_upsert_pj_payroll") {
    if (permissions === "read_only") {
      throw new Error("Token de acesso possui permissão apenas de leitura (read_only).");
    }
    const { db, preferences } = await loadDecryptedUserDatabase(env, userId);
    if (!Array.isArray(db.pjPayrolls)) db.pjPayrolls = [];
    const monthYM = String(args.monthYM || "").trim().slice(0, 7);
    if (!/^\d{4}-\d{2}$/.test(monthYM)) {
      throw new Error("monthYM inválido. Use o formato YYYY-MM.");
    }
    const payId = `pay_${monthYM}`;
    const record = {
      id: payId,
      monthYM,
      proLaboreGrossCents: Math.max(0, Math.round(Number(args.proLaboreGrossCents || 0))),
      ...(Number(args.salariesGrossCents || 0) > 0 ? { salariesGrossCents: Math.round(Number(args.salariesGrossCents)) } : {}),
      ...(Number(args.fgtsAndCppCents || 0) > 0 ? { fgtsAndCppCents: Math.round(Number(args.fgtsAndCppCents)) } : {}),
      ...(args.memo ? { memo: String(args.memo).trim() } : {}),
    };
    const idx = db.pjPayrolls.findIndex((p) => p && (p.id === payId || p.monthYM === monthYM));
    if (idx >= 0) db.pjPayrolls[idx] = record;
    else db.pjPayrolls.push(record);

    await saveDecryptedUserDatabase(env, userId, db, preferences, {
      syncChanges: [{ coll: "pjPayrolls", id: payId, data: record }],
      auditEntry: {
        action: idx >= 0 ? "update" : "create",
        entity: "transaction",
        targetId: payId,
        summary: `[MCP Remoto] Registrou Pró-labore/Folha (${monthYM}) — ${formatCurrencyCents(record.proLaboreGrossCents, "BRL")}`,
      },
    });

    return `✓ Pró-labore/Folha de ${monthYM} salvo com sucesso: ${formatCurrencyCents(record.proLaboreGrossCents, "BRL")} (ID: \`${payId}\`).`;
  }

  throw new Error(`Ferramenta desconhecida: ${name}`);
}

export async function handleJsonRpcRequest(body, auth, env, origin, sessionId = null) {
  if (Array.isArray(body)) {
    const results = [];
    for (const item of body) {
      const res = await handleJsonRpcRequest(item, auth, env, origin, sessionId);
      if (res) results.push(res);
    }
    return results.length > 0 ? results : null;
  }

  if (!body || typeof body !== "object") {
    return {
      jsonrpc: "2.0",
      id: null,
      error: { code: -32700, message: "Parse error" },
    };
  }

  const { id, method, params } = body;

  if (method === "initialize") {
    const requestedVersion = params?.protocolVersion;
    const negotiatedVersion =
      typeof requestedVersion === "string" && /^202\d-\d{2}-\d{2}$/.test(requestedVersion)
        ? requestedVersion
        : "2025-03-26";
    return {
      jsonrpc: "2.0",
      id,
      result: {
        protocolVersion: negotiatedVersion,
        serverInfo: {
          name: "openmoney-cloud",
          version: "2.6.0",
        },
        capabilities: {
          tools: {
            listChanged: false,
          },
        },
      },
    };
  }

  if ((typeof method === "string" && method.startsWith("notifications/")) || id === undefined) {
    return null;
  }

  if (method === "resources/list") {
    return { jsonrpc: "2.0", id, result: { resources: [] } };
  }

  if (method === "resources/templates/list") {
    return { jsonrpc: "2.0", id, result: { resourceTemplates: [] } };
  }

  if (method === "prompts/list") {
    return { jsonrpc: "2.0", id, result: { prompts: [] } };
  }

  if (method === "logging/setLevel") {
    return { jsonrpc: "2.0", id, result: {} };
  }

  if (method === "tools/list") {
    return {
      jsonrpc: "2.0",
      id,
      result: {
        tools: MCP_TOOLS,
      },
    };
  }

  if (method === "tools/call") {
    const toolName = params?.name;
    const toolArgs = params?.arguments || {};
    try {
      const textResult = await executeMcpTool(
        toolName,
        toolArgs,
        auth.userId,
        auth.permissions,
        env,
        auth.tokenId
      );
      return {
        jsonrpc: "2.0",
        id,
        result: {
          content: [
            {
              type: "text",
              text: String(textResult),
            },
          ],
          isError: false,
        },
      };
    } catch (e) {
      return {
        jsonrpc: "2.0",
        id,
        result: {
          content: [
            {
              type: "text",
              text: `Erro ao executar ${toolName}: ${e && e.message ? e.message : String(e)}`,
            },
          ],
          isError: true,
        },
      };
    }
  }

  if (method === "ping") {
    return {
      jsonrpc: "2.0",
      id,
      result: {},
    };
  }

  return {
    jsonrpc: "2.0",
    id,
    error: {
      code: -32601,
      message: `Método não suportado: ${method}`,
    },
  };
}

export async function authenticateRequest(request, env) {
  let token = "";
  const auth = request.headers.get("Authorization") || "";
  if (auth.startsWith("Bearer ")) {
    token = auth.slice(7).trim();
  } else {
    try {
      const url = new URL(request.url);
      token = (url.searchParams.get("token") || "").trim();
    } catch (_) {}
  }
  if (!token) return null;

  // 1. Personal Access Token para MCP / APIs Externas (opm_live_...)
  if (token.startsWith("opm_live_")) {
    try {
      const tokenHash = await sha256Hex(token);
      const row = await env.DB.prepare(
        `SELECT id, user_id, name, permissions FROM user_api_tokens WHERE token_hash = ?1`
      )
        .bind(tokenHash)
        .first();

      if (row) {
        // Atualiza last_used_at sem bloquear
        env.DB.prepare(
          `UPDATE user_api_tokens SET last_used_at = ?1 WHERE id = ?2`
        )
          .bind(new Date().toISOString(), row.id)
          .run()
          .catch(() => {});

        return {
          sub: String(row.user_id),
          isApiToken: true,
          tokenId: row.id,
          tokenName: row.name,
          permissions: row.permissions || "read_write",
        };
      }
    } catch (e) {
      console.error("[authenticateRequest] Erro ao validar token MCP:", e);
    }
    return null;
  }

  // 2. JWT padrão de sessão do usuário no app
  return verifyJwt(token, env);
}

export function getOpenApiSpec() {
  return {
    openapi: "3.0.3",
    info: {
      title: "OpenMoney API & AI Actions",
      version: "2.5.3",
      description: "API e Ações de Inteligência Artificial do OpenMoney para ChatGPT Actions, Gemini Extensions, MCP e conectores externos.",
      contact: {
        name: "OpenMoney",
        url: "https://openmoney.app.br",
      },
    },
    servers: [
      {
        url: "https://openmoney.app.br",
        description: "Servidor Oficial de Produção OpenMoney",
      },
    ],
    paths: {
      "/api/v1/tools/get_financial_overview": {
        get: {
          summary: "Obter visão geral e saldos financeiros",
          description: "Retorna o patrimônio líquido total, saldos detalhados de todas as contas e cartões de crédito e o resumo de receitas/despesas do mês.",
          operationId: "getFinancialOverview",
          parameters: [
            {
              name: "month",
              in: "query",
              required: false,
              description: "Mês de referência no formato YYYY-MM (ex: '2026-11'). Se omitido, utiliza o mês atual.",
              schema: { type: "string", example: "2026-11" },
            },
          ],
          responses: {
            "200": {
              description: "Visão financeira detalhada com saldos e resumo",
              content: {
                "application/json": {
                  schema: {
                    type: "object",
                    properties: {
                      ok: { type: "boolean" },
                      result: { type: "string" },
                    },
                  },
                },
              },
            },
          },
          security: [{ OAuth2: ["read_write"] }, { BearerAuth: [] }],
        },
      },
      "/api/v1/tools/list_accounts": {
        get: {
          summary: "Listar contas bancárias e cartões",
          description: "Lista todas as contas financeiras (corrente, poupança, investimento, carteira) e cartões de crédito cadastrados com seus respectivos IDs.",
          operationId: "listAccounts",
          responses: {
            "200": {
              description: "Lista de contas e cartões",
              content: {
                "application/json": {
                  schema: {
                    type: "object",
                    properties: {
                      ok: { type: "boolean" },
                      result: { type: "string" },
                    },
                  },
                },
              },
            },
          },
          security: [{ OAuth2: ["read_write"] }, { BearerAuth: [] }],
        },
      },
      "/api/v1/tools/list_categories": {
        get: {
          summary: "Listar categorias financeiras",
          description: "Lista todas as categorias e subcategorias de despesas e receitas cadastradas.",
          operationId: "listCategories",
          responses: {
            "200": {
              description: "Lista de categorias disponíveis",
              content: {
                "application/json": {
                  schema: {
                    type: "object",
                    properties: {
                      ok: { type: "boolean" },
                      result: { type: "string" },
                    },
                  },
                },
              },
            },
          },
          security: [{ OAuth2: ["read_write"] }, { BearerAuth: [] }],
        },
      },
      "/api/v1/tools/query_transactions": {
        post: {
          summary: "Consultar lançamentos com filtros",
          description: "Pesquisa transações financeiras filtrando por intervalo de datas, conta, categoria ou busca textual na descrição.",
          operationId: "queryTransactions",
          requestBody: {
            required: true,
            content: {
              "application/json": {
                schema: {
                  type: "object",
                  properties: {
                    start_date: { type: "string", description: "Data inicial no formato YYYY-MM-DD", example: "2026-11-01" },
                    end_date: { type: "string", description: "Data final no formato YYYY-MM-DD", example: "2026-11-30" },
                    search: { type: "string", description: "Termo de busca textual na descrição do lançamento" },
                    account_id: { type: "string", description: "ID da conta para filtrar lançamentos" },
                    category_id: { type: "string", description: "ID da categoria para filtrar lançamentos" },
                    limit: { type: "integer", description: "Limite de registros retornados (padrão 50)", default: 50 },
                  },
                },
              },
            },
          },
          responses: {
            "200": {
              description: "Lançamentos encontrados",
              content: {
                "application/json": {
                  schema: {
                    type: "object",
                    properties: {
                      ok: { type: "boolean" },
                      result: { type: "string" },
                    },
                  },
                },
              },
            },
          },
          security: [{ OAuth2: ["read_write"] }, { BearerAuth: [] }],
        },
      },
      "/api/v1/tools/create_transaction": {
        post: {
          summary: "Criar novo lançamento financeiro",
          description: "Registra uma nova despesa ou receita no OpenMoney com registro automático no log de auditoria.",
          operationId: "createTransaction",
          requestBody: {
            required: true,
            content: {
              "application/json": {
                schema: {
                  type: "object",
                  required: ["description", "amount", "account_id"],
                  properties: {
                    description: { type: "string", description: "Descrição do lançamento", example: "Almoço Restaurante" },
                    amount: { type: "number", description: "Valor monetário positivo (ex: 45.50)", example: 45.5 },
                    type: { type: "string", enum: ["expense", "income"], default: "expense", description: "Tipo: 'expense' (despesa) ou 'income' (receita)" },
                    account_id: { type: "string", description: "ID da conta ou cartão onde ocorreu o lançamento" },
                    category_id: { type: "string", description: "ID da categoria ou subcategoria (opcional)" },
                    date: { type: "string", description: "Data no formato YYYY-MM-DD. Se omitido, usa a data atual.", example: "2026-11-22" },
                    notes: { type: "string", description: "Observações adicionais (opcional)" },
                  },
                },
              },
            },
          },
          responses: {
            "200": {
              description: "Transação criada com sucesso",
              content: {
                "application/json": {
                  schema: {
                    type: "object",
                    properties: {
                      ok: { type: "boolean" },
                      result: { type: "string" },
                    },
                  },
                },
              },
            },
          },
          security: [{ OAuth2: ["read_write"] }, { BearerAuth: [] }],
        },
      },
      "/api/v1/tools/update_transaction": {
        post: {
          summary: "Editar lançamento existente",
          description: "Atualiza os campos de um lançamento existente com registro no log de auditoria.",
          operationId: "updateTransaction",
          requestBody: {
            required: true,
            content: {
              "application/json": {
                schema: {
                  type: "object",
                  required: ["transaction_id"],
                  properties: {
                    transaction_id: { type: "string", description: "ID único da transação a ser modificada" },
                    description: { type: "string", description: "Nova descrição" },
                    amount: { type: "number", description: "Novo valor monetário positivo" },
                    category_id: { type: "string", description: "Novo ID da categoria" },
                    date: { type: "string", description: "Nova data no formato YYYY-MM-DD" },
                    notes: { type: "string", description: "Novas observações" },
                  },
                },
              },
            },
          },
          responses: {
            "200": {
              description: "Transação atualizada com sucesso",
              content: {
                "application/json": {
                  schema: {
                    type: "object",
                    properties: {
                      ok: { type: "boolean" },
                      result: { type: "string" },
                    },
                  },
                },
              },
            },
          },
          security: [{ OAuth2: ["read_write"] }, { BearerAuth: [] }],
        },
      },
      "/api/v1/tools/delete_transaction": {
        post: {
          summary: "Excluir lançamento financeiro",
          description: "Exclui uma transação existente com registro no log de auditoria.",
          operationId: "deleteTransaction",
          requestBody: {
            required: true,
            content: {
              "application/json": {
                schema: {
                  type: "object",
                  required: ["transaction_id"],
                  properties: {
                    transaction_id: { type: "string", description: "ID único da transação a ser excluída" },
                  },
                },
              },
            },
          },
          responses: {
            "200": {
              description: "Transação excluída com sucesso",
              content: {
                "application/json": {
                  schema: {
                    type: "object",
                    properties: {
                      ok: { type: "boolean" },
                      result: { type: "string" },
                    },
                  },
                },
              },
            },
          },
          security: [{ OAuth2: ["read_write"] }, { BearerAuth: [] }],
        },
      },
      "/api/v1/tools/get_credit_card_invoices": {
        get: {
          summary: "Consultar faturas de cartões de crédito",
          description: "Retorna faturas abertas e fechadas de todos os cartões de crédito, com datas de vencimento, fechamento e lançamentos vinculados.",
          operationId: "getCreditCardInvoices",
          parameters: [
            {
              name: "account_id",
              in: "query",
              required: false,
              description: "ID específico do cartão de crédito (opcional)",
              schema: { type: "string" },
            },
            {
              name: "month",
              in: "query",
              required: false,
              description: "Mês da fatura no formato YYYY-MM (opcional)",
              schema: { type: "string" },
            },
          ],
          responses: {
            "200": {
              description: "Informações das faturas",
              content: {
                "application/json": {
                  schema: {
                    type: "object",
                    properties: {
                      ok: { type: "boolean" },
                      result: { type: "string" },
                    },
                  },
                },
              },
            },
          },
          security: [{ OAuth2: ["read_write"] }, { BearerAuth: [] }],
        },
      },
    },
    components: {
      securitySchemes: {
        OAuth2: {
          type: "oauth2",
          description: "Fluxo de Autorização OAuth 2.0 padrão para ChatGPT Actions e Gemini",
          flows: {
            authorizationCode: {
              authorizationUrl: "https://openmoney.app.br/api/oauth/authorize",
              tokenUrl: "https://openmoney.app.br/api/oauth/token",
              scopes: {
                read_write: "Acesso de leitura e escrita às finanças no OpenMoney",
              },
            },
          },
        },
        BearerAuth: {
          type: "http",
          scheme: "bearer",
          bearerFormat: "opm_live_token",
          description: "Token de Acesso Pessoal gerado no OpenMoney (ex: opm_live_...)",
        },
      },
    },
  };
}

export function getOAuthProtectedResourceMetadata(url, resourcePath = "/api/mcp") {
  const cleanPath = resourcePath.startsWith("/") ? resourcePath : `/${resourcePath}`;
  return {
    resource: `${url.origin}${cleanPath}`,
    authorization_servers: [url.origin],
    bearer_methods_supported: ["header"],
    scopes_supported: ["read_write", "read_only", "offline_access"],
    resource_documentation: `${url.origin}`,
  };
}

export function getOAuthAuthorizationServerMetadata(url) {
  return {
    issuer: url.origin,
    authorization_endpoint: `${url.origin}/api/oauth/authorize`,
    token_endpoint: `${url.origin}/api/oauth/token`,
    registration_endpoint: `${url.origin}/api/oauth/register`,
    userinfo_endpoint: `${url.origin}/api/oauth/userinfo`,
    jwks_uri: `${url.origin}/api/oauth/jwks`,
    response_types_supported: ["code"],
    response_modes_supported: ["query"],
    grant_types_supported: ["authorization_code", "refresh_token"],
    subject_types_supported: ["public"],
    id_token_signing_alg_values_supported: ["RS256", "HS256"],
    token_endpoint_auth_methods_supported: [
      "none",
      "client_secret_post",
      "client_secret_basic",
    ],
    code_challenge_methods_supported: ["S256"],
    scopes_supported: ["read_write", "read_only", "offline_access"],
    authorization_response_iss_parameter_supported: true,
    client_id_metadata_document_supported: true,
    service_documentation: `${url.origin}`,
  };
}

export async function logMcpDiagnostic(env, request, path, status, note = "") {
  if (!env || !env.DB) return;
  try {
    const ua = (request.headers.get("User-Agent") || "").slice(0, 180);
    await env.DB.prepare(
      `INSERT INTO mcp_debug_logs (created_at, method, path, status, user_agent, note) VALUES (?1, ?2, ?3, ?4, ?5, ?6)`
    )
      .bind(new Date().toISOString(), request.method, path, status, ua, String(note || "").slice(0, 400))
      .run();
  } catch (_) {}
}

export function formatOAuthClientDisplayName(clientId) {
  if (!clientId) return "Assistente de IA";
  const str = String(clientId).trim();
  if (str.startsWith("opm_c_")) {
    try {
      const parts = str.split("_");
      if (parts.length >= 4) {
        const b64 = parts
          .slice(2, parts.length - 1)
          .join("_")
          .replace(/-/g, "+")
          .replace(/_/g, "/");
        const pad = b64.length % 4 === 0 ? "" : "=".repeat(4 - (b64.length % 4));
        const bytes = Uint8Array.from(atob(b64 + pad), (c) => c.charCodeAt(0));
        const decoded = new TextDecoder().decode(bytes).trim();
        if (decoded) return decoded;
      }
    } catch (_) {}
  }
  if (str.startsWith("https://") || str.startsWith("http://")) {
    try {
      const u = new URL(str);
      if (u.hostname.includes("chatgpt") || u.hostname.includes("openai")) return "ChatGPT";
      if (u.hostname.includes("claude") || u.hostname.includes("anthropic")) return "Claude";
      if (u.hostname.includes("google") || u.hostname.includes("gemini")) return "Gemini";
      return u.hostname;
    } catch (_) {}
  }
  return str;
}

export function renderOAuthConsentHtml({
  clientId,
  redirectUri,
  state,
  scope,
  codeChallenge = "",
  codeChallengeMethod = "S256",
  error = "",
  email = "",
}) {
  const rawClient = String(clientId || "ChatGPT / Claude / Gemini");
  const displayClient = formatOAuthClientDisplayName(rawClient);
  const safeClientDisplay = displayClient
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  const safeClientId = rawClient
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  const safeEmail = String(email || "")
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  const safeRedirect = String(redirectUri || "")
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  const safeState = String(state || "")
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  const safeScope = String(scope || "read_write")
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  const safeCodeChallenge = String(codeChallenge || "")
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  const safeCodeChallengeMethod = String(codeChallengeMethod || "S256")
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

  const errorBanner = error
    ? `<div style="background: rgba(239, 68, 68, 0.15); border: 1px solid rgba(239, 68, 68, 0.4); color: #fca5a5; padding: 12px 16px; border-radius: 8px; margin-bottom: 20px; font-size: 14px;">
        ⚠️ ${error}
       </div>`
    : "";

  return `<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Autorizar Conexão — OpenMoney</title>
  <link rel="icon" type="image/png" href="/favicon.png">
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      background: #090d16;
      color: #f1f5f9;
      font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif;
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      padding: 20px;
    }
    .card {
      background: #111827;
      border: 1px solid rgba(255, 255, 255, 0.1);
      border-radius: 16px;
      padding: 32px;
      width: 100%;
      max-width: 440px;
      box-shadow: 0 20px 40px rgba(0, 0, 0, 0.4);
    }
    .brand {
      display: flex;
      align-items: center;
      gap: 12px;
      margin-bottom: 24px;
    }
    .logo-badge {
      background: linear-gradient(135deg, #10b981 0%, #059669 100%);
      width: 44px;
      height: 44px;
      border-radius: 12px;
      display: flex;
      align-items: center;
      justify-content: center;
      box-shadow: 0 4px 12px rgba(16, 185, 129, 0.3);
    }
    .brand-title {
      font-size: 20px;
      font-weight: 700;
      color: #fff;
      letter-spacing: -0.5px;
    }
    .brand-sub {
      font-size: 12px;
      color: #94a3b8;
    }
    h2 {
      font-size: 18px;
      font-weight: 600;
      margin-bottom: 8px;
      color: #f8fafc;
    }
    .desc {
      font-size: 13.5px;
      color: #94a3b8;
      line-height: 1.5;
      margin-bottom: 20px;
    }
    .client-tag {
      color: #34d399;
      font-weight: 600;
    }
    .permissions {
      background: rgba(255, 255, 255, 0.03);
      border: 1px solid rgba(255, 255, 255, 0.08);
      border-radius: 10px;
      padding: 14px;
      margin-bottom: 24px;
    }
    .permissions-title {
      font-size: 12px;
      text-transform: uppercase;
      font-weight: 700;
      color: #64748b;
      margin-bottom: 8px;
      letter-spacing: 0.5px;
    }
    .perm-item {
      display: flex;
      align-items: flex-start;
      gap: 8px;
      font-size: 13px;
      color: #cbd5e1;
      margin-bottom: 6px;
    }
    .perm-item:last-child { margin-bottom: 0; }
    .perm-icon { color: #10b981; font-weight: bold; }
    .form-group {
      margin-bottom: 16px;
    }
    label {
      display: block;
      font-size: 13px;
      font-weight: 500;
      color: #cbd5e1;
      margin-bottom: 6px;
    }
    input[type="email"], input[type="password"] {
      width: 100%;
      background: #1e293b;
      border: 1px solid rgba(255, 255, 255, 0.12);
      border-radius: 8px;
      padding: 12px 14px;
      color: #fff;
      font-size: 14px;
      outline: none;
      transition: border-color 0.2s;
    }
    input[type="email"]:focus, input[type="password"]:focus {
      border-color: #10b981;
    }
    .btn-submit {
      width: 100%;
      background: #10b981;
      color: #064e3b;
      border: none;
      border-radius: 8px;
      padding: 12px;
      font-size: 15px;
      font-weight: 600;
      cursor: pointer;
      transition: background 0.2s, transform 0.1s;
      margin-top: 8px;
    }
    .btn-submit:hover {
      background: #34d399;
    }
    .btn-submit:active {
      transform: scale(0.99);
    }
    .footer-note {
      text-align: center;
      font-size: 11.5px;
      color: #64748b;
      margin-top: 18px;
    }
  </style>
</head>
<body>
  <div class="card">
    <div class="brand">
      <div class="logo-badge">
        <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round">
          <circle cx="12" cy="12" r="10"></circle>
          <path d="M16 8h-6a2 2 0 1 0 0 4h4a2 2 0 1 1 0 4H8"></path>
          <path d="M12 6v2m0 8v2"></path>
        </svg>
      </div>
      <div>
        <div class="brand-title">OpenMoney Cloud</div>
        <div class="brand-sub">Conector Oficial de IA (MCP / OAuth 2.1)</div>
      </div>
    </div>

    ${errorBanner}

    <h2>Autorizar Conexão</h2>
    <p class="desc">O assistente <span class="client-tag">${safeClientDisplay}</span> está solicitando acesso para interagir com suas finanças pessoais no OpenMoney.</p>

    <div class="permissions">
      <div class="permissions-title">Permissões Solicitadas:</div>
      <div class="perm-item">
        <span class="perm-icon">✓</span>
        <span>Consultar saldos, faturas e lançamentos financeiros</span>
      </div>
      <div class="perm-item">
        <span class="perm-icon">✓</span>
        <span>Criar, editar ou excluir lançamentos autorizados</span>
      </div>
      <div class="perm-item">
        <span class="perm-icon">✓</span>
        <span>Todas as ações geram logs no Histórico de Auditoria</span>
      </div>
    </div>

    <form method="POST" action="/api/oauth/authorize">
      <input type="hidden" name="client_id" value="${safeClientId}">
      <input type="hidden" name="redirect_uri" value="${safeRedirect}">
      <input type="hidden" name="state" value="${safeState}">
      <input type="hidden" name="scope" value="${safeScope}">
      <input type="hidden" name="code_challenge" value="${safeCodeChallenge}">
      <input type="hidden" name="code_challenge_method" value="${safeCodeChallengeMethod}">

      <div class="form-group">
        <label for="email">Seu E-mail no OpenMoney</label>
        <input type="email" id="email" name="email" value="${safeEmail}" required placeholder="seu@email.com" autocomplete="username">
      </div>

      <div class="form-group">
        <label for="password">Sua Senha</label>
        <input type="password" id="password" name="password" required placeholder="••••••••" autocomplete="current-password">
      </div>

      <button type="submit" class="btn-submit">Autorizar e Conectar</button>
    </form>

    <div class="footer-note">
      🔒 Criptografia ponta a ponta. Você pode revogar o acesso a qualquer momento nas Configurações do OpenMoney.
    </div>
  </div>
</body>
</html>`;
}
