import test from "node:test";
import assert from "node:assert/strict";
import { SPLIT_CATEGORY_LABEL, getEffectiveSplitsJs } from "../api/finance.js";
import { MCP_TOOLS, saveDecryptedUserDatabase } from "../api/storage.js";
import { executeMcpTool } from "../api/mcp.js";
import { computeIrpfAnnualReportJs } from "../api/tax.js";
import { computePjProfitSummaryJs } from "../api/simples.js";
import { MockD1Database } from "./mock_d1.js";

test("MCP_TOOLS inclui splits em create e update", () => {
  const createTool = MCP_TOOLS.find((t) => t.name === "openmoney_create_transaction");
  const updateTool = MCP_TOOLS.find((t) => t.name === "openmoney_update_transaction");
  assert.ok(createTool.inputSchema.properties.splits);
  assert.ok(updateTool.inputSchema.properties.splits);
});

test("MCP create, update, list e budget contabilizam splits corretamente", async () => {
  const env = { DB: new MockD1Database(), MASTER_SECRET: "test-secret-123" };
  const userId = "user-split-1";
  const initialDb = {
    v: 7,
    baseCurrency: "BRL",
    accounts: [{ id: "a1", name: "Conta Corrente", type: "Corrente", opening: 100000 }],
    cats: [
      { name: "Alimentação", type: "Despesa" },
      { name: "Casa", type: "Despesa" },
      { name: "Outros", type: "Despesa" },
    ],
    txs: [],
    budgets: { Alimentação: 50000 },
  };
  await saveDecryptedUserDatabase(env, userId, initialDb, {}, []);

  // Soma divergente deve falhar
  await assert.rejects(
    () =>
      executeMcpTool(
        "openmoney_create_transaction",
        {
          date: "2026-11-10",
          accountId: "a1",
          payee: "Mercado",
          amountCents: -30000,
          splits: [
            { category: "Alimentação", amountCents: -10000 },
            { category: "Casa", amountCents: -10000 },
          ],
        },
        userId,
        "read_write",
        env,
        "tok1"
      ),
    /diverge/
  );

  // Criação válida com rateio
  const createRes = await executeMcpTool(
    "openmoney_create_transaction",
    {
      date: "2026-11-10",
      accountId: "a1",
      payee: "Supermercado",
      amountCents: -35000,
      splits: [
        { category: "Alimentação", amountCents: -25000, memo: "Hortifruti" },
        { category: "Casa", amountCents: -10000 },
      ],
    },
    userId,
    "read_write",
    env,
    "tok1"
  );
  assert.match(createRes, /Lançamento criado com sucesso/);

  // Filtro por categoria de uma fatia encontra o lançamento
  const listRes = await executeMcpTool(
    "openmoney_list_transactions",
    { category: "Casa" },
    userId,
    "read_write",
    env,
    "tok1"
  );
  assert.match(listRes, /Supermercado/);
  assert.match(listRes, /Múltiplas categorias/);

  // Budget contabiliza apenas a fatia de Alimentação (R$ 250,00 de R$ 500,00 = 50%)
  const budgetRes = await executeMcpTool(
    "openmoney_get_budget_status",
    { month: "2026-11" },
    userId,
    "read_write",
    env,
    "tok1"
  );
  assert.match(budgetRes, /50%/);
});

test("Paridade JS: getEffectiveSplitsJs, IRPF e PJ Simples com splits", () => {
  const db = {
    v: 7,
    baseCurrency: "BRL",
    accounts: [
      { id: "a1", name: "PF", type: "Corrente", opening: 0 },
      { id: "pj1", name: "PJ", type: "Corrente", opening: 0, business: "PJ" },
    ],
    cats: [
      { name: "Salário", type: "Receita", irpfTag: "taxableIncome" },
      { name: "INSS", type: "Despesa", irpfTag: "inss" },
      { name: "Saúde", type: "Despesa", irpfTag: "health" },
      { name: "Outros", type: "Despesa" },
    ],
    txs: [
      {
        id: "t1",
        acc: "a1",
        date: "2026-06-05",
        payee: "Empresa ABC",
        cat: SPLIT_CATEGORY_LABEL,
        amt: 850000,
        rec: true,
        splits: [
          { cat: "Salário", amt: 1000000 },
          { cat: "INSS", amt: -150000 },
        ],
      },
      {
        id: "t2",
        acc: "pj1",
        date: "2026-06-10",
        payee: "Fornecedor",
        cat: SPLIT_CATEGORY_LABEL,
        amt: -20000,
        rec: true,
        splits: [
          { cat: "Saúde", amt: -12000 },
          { cat: "Outros", amt: -8000 },
        ],
      },
    ],
  };

  assert.equal(getEffectiveSplitsJs(db.txs[0]).length, 2);
  const irpf = computeIrpfAnnualReportJs(db, 2026, { businessScope: "PF" });
  assert.equal(irpf.taxableIncomes[0].totalCents, 1000000);
  assert.equal(irpf.deductiblePayments[0].totalCents, 150000);

  const pj = computePjProfitSummaryJs(db, 2026, "2026-06");
  assert.equal(pj.estimatedNetProfitCents, 830000);
});

test("MCP openmoney_delete_transaction sincroniza investOps (remove provento e desvincula compra)", async () => {
  const env = { DB: new MockD1Database(), MASTER_SECRET: "test-secret-123" };
  const userId = "user-invest-del-1";
  const initialDb = {
    v: 7,
    baseCurrency: "BRL",
    accounts: [{ id: "xp", name: "XP", type: "Investimento", opening: 100000 }],
    cats: [
      { name: "Investimentos (+) › Dividendos", type: "Receita" },
      { name: "Transferência (-)", type: "Despesa" },
    ],
    txs: [
      { id: "tx_buy", acc: "xp", date: "2026-01-10", payee: "Compra MXRF11", cat: "Transferência (-)", amt: -95000, rec: true, investOpId: "op_buy" },
      { id: "tx_div", acc: "xp", date: "2026-02-15", payee: "Rendimento FII MXRF11", cat: "Investimentos (+) › Dividendos", amt: 1000, rec: false, investOpId: "op_div" },
    ],
    investAssets: [{ id: "mxrf", ticker: "MXRF11", name: "Maxi Renda", assetClass: "fii", accountId: "xp" }],
    investOps: [
      { id: "op_buy", assetId: "mxrf", accountId: "xp", type: "buy", date: "2026-01-10", quantity: 100, unitPriceCents: 950, totalCents: 95000, linkedTxId: "tx_buy" },
      { id: "op_div", assetId: "mxrf", accountId: "xp", type: "fiiYield", date: "2026-02-15", quantity: 100, unitPriceCents: 10, totalCents: 1000, linkedTxId: "tx_div", isEstimated: false },
    ],
  };

  await saveDecryptedUserDatabase(env, userId, initialDb, {}, []);

  // Excluir provento remove investOp
  await executeMcpTool("openmoney_delete_transaction", { transactionId: "tx_div" }, userId, "read_write", env, "tok1");
  // Excluir compra mantém investOp sem linkedTxId
  await executeMcpTool("openmoney_delete_transaction", { transactionId: "tx_buy" }, userId, "read_write", env, "tok1");

  const { loadDecryptedUserDatabase } = await import("../api/storage.js");
  const { db: afterDb } = await loadDecryptedUserDatabase(env, userId);
  assert.equal(afterDb.txs.length, 0);
  assert.equal(afterDb.investOps.length, 1);
  assert.equal(afterDb.investOps[0].id, "op_buy");
  assert.equal(afterDb.investOps[0].linkedTxId, undefined);
});
