import test from "node:test";
import assert from "node:assert/strict";
import {
  computeAnnualTaxJs,
  computeIrpfAnnualReportJs,
  computeTaxOptimizationJs,
} from "../api/tax.js";
import { applySyncChangesToSnapshot } from "../api/sync.js";
import { MCP_TOOLS } from "../api/storage.js";

test("MCP_TOOLS inclui as 3 novas ferramentas fiscais", () => {
  const names = new Set(MCP_TOOLS.map((t) => t.name));
  assert.ok(names.has("openmoney_get_tax_monthly_darf"));
  assert.ok(names.has("openmoney_get_tax_optimization"));
  assert.ok(names.has("openmoney_get_irpf_annual_report"));
});

test("Sync v2 aplica taxProfile e taxDarfs no snapshot", () => {
  const payload = { accounts: [], cats: [], txs: [], recs: [] };
  applySyncChangesToSnapshot(payload, {}, [
    {
      coll: "meta",
      id: "taxProfile",
      data: { initialLossCommonCents: 150000, businessScope: "PF" },
    },
    {
      coll: "taxDarfs",
      id: "darf1",
      data: { id: "darf1", monthYM: "2026-03", code: "6015", amountCents: 12000 },
    },
  ]);

  assert.equal(payload.taxProfile.initialLossCommonCents, 150000);
  assert.equal(payload.taxDarfs.length, 1);
  assert.equal(payload.taxDarfs[0].code, "6015");
});

test("Paridade fiscal JS: isenção 20k, DARF 6015, PGBL 12% e Espelho IRPF", () => {
  const db = {
    accounts: [
      { id: "pf1", name: "Conta PF", type: "Corrente", opening: 100000 },
      { id: "pj1", name: "Conta PJ", type: "Corrente", opening: 900000, business: "PJ" },
      { id: "inv1", name: "Corretora", type: "Investimento", opening: 0 },
    ],
    cats: [
      { name: "Pró-labore", parent: "Renda", type: "Receita" },
      { name: "Médicos", parent: "Saúde", type: "Despesa" },
      { name: "Doações", parent: "Família", type: "Despesa" },
    ],
    txs: [
      { id: "t1", acc: "pf1", date: "2026-02-01", payee: "Empresa", cat: "Renda › Pró-labore", amt: 10000000, rec: true },
      { id: "t2", acc: "pf1", date: "2026-03-01", payee: "Clinica", cat: "Saúde › Médicos", amt: -50000, rec: true },
      { id: "t3", acc: "pf1", date: "2026-05-01", payee: "Filha", cat: "Família › Doações", amt: -250000, rec: true },
    ],
    taxProfile: { initialLossCommonCents: 200000, marginalIrRatePct: 27.5, businessScope: "PF" },
    investAssets: [
      { id: "vale3", ticker: "VALE3", name: "Vale", assetClass: "stock", accountId: "inv1" },
      { id: "pgbl1", ticker: "PGBL", name: "PGBL", assetClass: "pension", pensionType: "PGBL", accountId: "inv1" },
    ],
    investOps: [
      { id: "o1", assetId: "vale3", accountId: "inv1", type: "buy", date: "2026-01-05", quantity: 1000, unitPriceCents: 2000, totalCents: 2000000 },
      { id: "o2", assetId: "vale3", accountId: "inv1", type: "sell", date: "2026-03-10", quantity: 1000, unitPriceCents: 3000, totalCents: 3000000, irrfCents: 150 },
      { id: "o3", assetId: "pgbl1", accountId: "inv1", type: "buy", date: "2026-04-01", quantity: 1, unitPriceCents: 400000, totalCents: 400000 },
    ],
  };

  const annual = computeAnnualTaxJs(db, 2026);
  const mar = annual.months.find((m) => m.monthYM === "2026-03");
  assert.equal(mar.darf6015PayableCents, 119850);
  assert.equal(mar.darf6015DueDateIso, "2026-04-30");

  const opt = computeTaxOptimizationJs(db, "2026-06-15");
  assert.equal(opt.pgbl.maxDeductible12PctCents, 1200000);
  assert.equal(opt.pgbl.remainingGapCents, 800000);
  assert.equal(opt.pgbl.estimatedTaxSavingsCents, 220000);

  const irpf = computeIrpfAnnualReportJs(db, 2026, { businessScope: "PF" });
  assert.equal(irpf.accounts.length, 1);
  assert.equal(irpf.accounts[0].accountId, "pf1");
  assert.equal(irpf.deductiblePayments.length, 1);
  assert.equal(irpf.donations.length, 1);
  assert.equal(irpf.donations[0].rfbCode, "80");

  const irpfAll = computeIrpfAnnualReportJs(db, 2026, { businessScope: "ALL" });
  assert.equal(irpfAll.accounts.length, 2);
});
