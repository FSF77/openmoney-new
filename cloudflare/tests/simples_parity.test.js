import test from "node:test";
import assert from "node:assert/strict";
import {
  computePjSimplesMonthJs,
  computePjSimplesYearJs,
  dasDueDateForMonthJs,
} from "../api/simples.js";
import { applySyncChangesToSnapshot } from "../api/sync.js";
import { MCP_TOOLS } from "../api/storage.js";

test("MCP_TOOLS inclui as 3 ferramentas do Simples Nacional (PJ)", () => {
  const names = new Set(MCP_TOOLS.map((t) => t.name));
  assert.ok(names.has("openmoney_get_pj_simples_summary"));
  assert.ok(names.has("openmoney_upsert_pj_invoice"));
  assert.ok(names.has("openmoney_upsert_pj_payroll"));
});

test("Sync v2 aplica e remove pjProfile, pjInvoices, pjPayrolls e pjDasRecords", () => {
  const payload = { accounts: [], cats: [], txs: [], recs: [] };
  applySyncChangesToSnapshot(payload, {}, [
    {
      coll: "meta",
      id: "pjProfile",
      data: { enabled: true, companyName: "Tech LTDA" },
    },
    {
      coll: "pjInvoices",
      id: "nf_1",
      data: { id: "nf_1", number: "10", issueDate: "2026-03-10", competenceYM: "2026-03", clientName: "ACME", amountCents: 1000000, annexMode: "anexo3" },
    },
    {
      coll: "pjPayrolls",
      id: "pay_2026-03",
      data: { id: "pay_2026-03", monthYM: "2026-03", proLaboreGrossCents: 300000 },
    },
    {
      coll: "pjDasRecords",
      id: "das_2026-03",
      data: { id: "das_2026-03", monthYM: "2026-03", calculatedAmountCents: 60000, paidAmountCents: 60000, dueDate: "2026-04-20", paidDate: "2026-04-18" },
    },
  ]);

  assert.equal(payload.pjProfile.enabled, true);
  assert.equal(payload.pjInvoices.length, 1);
  assert.equal(payload.pjPayrolls.length, 1);
  assert.equal(payload.pjDasRecords.length, 1);

  applySyncChangesToSnapshot(payload, {}, [
    { coll: "pjInvoices", id: "nf_1", deleted: true, data: null },
  ]);
  assert.equal(payload.pjInvoices.length, 0);
});

test("Paridade JS Simples Nacional: Anexo III Faixas 2 e 3, Fator R 28% e vencimento ANBIMA", () => {
  const hist2 = {};
  for (let m = 1; m <= 12; m++) {
    const ym = `2025-${String(m).padStart(2, "0")}`;
    hist2[ym] = { monthYM: ym, grossRevenueCents: 2000000, payrollGrossCents: 0 };
  }
  const dbFaixa2 = {
    pjProfile: { enabled: true, monthlyHistory: hist2 },
    pjInvoices: [
      { id: "nf1", number: "101", issueDate: "2026-01-10", competenceYM: "2026-01", clientName: "A", amountCents: 2000000, annexMode: "anexo3" },
    ],
  };
  const sFaixa2 = computePjSimplesMonthJs(dbFaixa2, "2026-01", "2026-01-15");
  assert.equal(sFaixa2.effectiveRbt12Cents, 24000000);
  assert.equal(sFaixa2.totalDasCents, 146000);

  const hist3 = {};
  for (let m = 1; m <= 12; m++) {
    const ym = `2025-${String(m).padStart(2, "0")}`;
    hist3[ym] = { monthYM: ym, grossRevenueCents: 4000000, payrollGrossCents: 0 };
  }
  const dbFaixa3 = {
    pjProfile: { enabled: true, monthlyHistory: hist3 },
    pjInvoices: [
      { id: "nf2", number: "201", issueDate: "2026-01-20", competenceYM: "2026-01", clientName: "B", amountCents: 4000000, annexMode: "anexo3" },
    ],
  };
  const sFaixa3 = computePjSimplesMonthJs(dbFaixa3, "2026-01", "2026-01-25");
  assert.equal(sFaixa3.effectiveRbt12Cents, 48000000);
  assert.equal(sFaixa3.totalDasCents, 393000);

  const histFr = {};
  for (let m = 1; m <= 12; m++) {
    const ym = `2025-${String(m).padStart(2, "0")}`;
    histFr[ym] = { monthYM: ym, grossRevenueCents: 2500000, payrollGrossCents: 700000 };
  }
  const dbFr = {
    pjProfile: { enabled: true, monthlyHistory: histFr },
    pjInvoices: [
      { id: "nf3", number: "301", issueDate: "2026-01-12", competenceYM: "2026-01", clientName: "C", amountCents: 1000000, annexMode: "anexo5FatorR" },
      { id: "nf4", number: "302", issueDate: "2026-01-14", competenceYM: "2026-01", clientName: "D", amountCents: 1000000, annexMode: "anexo5Pure" },
    ],
  };
  const sFr = computePjSimplesMonthJs(dbFr, "2026-01", "2026-01-15");
  assert.equal(sFr.qualifiesFatorR, true);
  assert.equal(sFr.dasAnexo5FatorRCents, 80800);
  assert.equal(sFr.dasAnexo5PureCents, 165000);

  const yr = computePjSimplesYearJs(dbFr, 2026, "2026-01-15");
  assert.equal(yr.annualGrossRevenueCents, 2000000);
  assert.equal(dasDueDateForMonthJs("2026-11"), "2026-12-21");
  assert.equal(dasDueDateForMonthJs("2026-10"), "2026-11-23");
});
