import test from "node:test";
import assert from "node:assert/strict";
import {
  addMonthsYMJs,
  computePjProfitSummaryJs,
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

test("Regra 2027 (LC 214/2025 · CGSN 190/2026): janela [PA-13..PA-2], simulador PA+2 e abertura 28%", () => {
  const hist = {};
  for (let i = 0; i < 12; i++) {
    const ym = addMonthsYMJs("2025-12", i);
    hist[ym] = { monthYM: ym, grossRevenueCents: 2000000, payrollGrossCents: 600000 };
  }
  hist["2026-12"] = { monthYM: "2026-12", grossRevenueCents: 6000000, payrollGrossCents: 0 };

  const db = {
    pjProfile: { enabled: true, monthlyHistory: hist },
    pjInvoices: [
      { id: "nf_27", number: "1", issueDate: "2027-01-10", competenceYM: "2027-01", clientName: "A", amountCents: 2000000, annexMode: "anexo5FatorR" },
    ],
  };

  const dec26 = computePjSimplesMonthJs(db, "2026-12", "2026-12-15");
  assert.equal(dec26.usesLag2027Window, false);
  assert.equal(dec26.window12Months[0].monthYM, "2025-12");
  assert.equal(dec26.window12Months[11].monthYM, "2026-11");
  assert.equal(dec26.nextMonthSimulation.nextMonthYM, "2027-02");

  const jan27 = computePjSimplesMonthJs(db, "2027-01", "2027-01-15");
  assert.equal(jan27.usesLag2027Window, true);
  assert.equal(jan27.window12Months[0].monthYM, "2025-12");
  assert.equal(jan27.window12Months[11].monthYM, "2026-11");
  assert.equal(jan27.effectiveRbt12Cents, 24000000);
  assert.equal(jan27.fs12Cents, 7200000);
  assert.equal(jan27.qualifiesFatorR, true);
  assert.equal(jan27.nextMonthSimulation.nextMonthYM, "2027-03");
  assert.equal(jan27.nextMonthSimulation.nextRbt12Cents, 28000000);
  assert.equal(jan27.nextMonthSimulation.prior11PayrollCents, 6000000);

  const fev27 = computePjSimplesMonthJs(db, "2027-02", "2027-02-15");
  assert.equal(fev27.window12Months[0].monthYM, "2026-01");
  assert.equal(fev27.window12Months[11].monthYM, "2026-12");
  assert.equal(fev27.effectiveRbt12Cents, 28000000);
  assert.equal(fev27.fs12Cents, 6600000);
  assert.equal(fev27.qualifiesFatorR, false);

  const startupDb = {
    pjProfile: { enabled: true, openingDate: "2027-01-05" },
    pjInvoices: [
      { id: "nf_s1", number: "1", issueDate: "2027-01-15", competenceYM: "2027-01", clientName: "S", amountCents: 1000000, annexMode: "anexo5FatorR" },
    ],
  };
  const m1 = computePjSimplesMonthJs(startupDb, "2027-01", "2027-01-20");
  const m2 = computePjSimplesMonthJs(startupDb, "2027-02", "2027-02-20");
  assert.equal(m1.fatorR, 0.28);
  assert.equal(m1.qualifiesFatorR, true);
  assert.equal(m2.fatorR, 0.28);
  assert.equal(m2.qualifiesFatorR, true);
  assert.equal(m2.effectiveRbt12Cents, 12000000);
});

test("Paridade JS Lucros & Sócios: alerta > 50k/mês, margem líquida estimada e Sync v2", () => {
  const payload = { accounts: [], cats: [], txs: [], recs: [] };
  applySyncChangesToSnapshot(payload, {}, [
    {
      coll: "pjProfitDistributions",
      id: "luc_1",
      data: {
        id: "luc_1",
        paymentDate: "2026-03-25",
        competenceYM: "2026-03",
        partnerName: "Fabiano",
        amountCents: 5500000,
        isAnticipation: true,
        linkedTxId: "tx_luc_1",
      },
    },
  ]);
  assert.equal(payload.pjProfitDistributions.length, 1);

  payload.pjProfile = {
    enabled: true,
    defaultInssCategory: "Impostos › INSS",
    defaultIrrfCategory: "Impostos › IRRF",
  };
  payload.pjInvoices = [
    { id: "nf1", number: "1", issueDate: "2026-03-05", competenceYM: "2026-03", clientName: "C", amountCents: 10000000, annexMode: "anexo3" },
  ];
  payload.txs = [
    { id: "tx_op", acc: "a1", date: "2026-03-10", payee: "Aluguel", cat: "Despesas Gerais", amt: -1000000, rec: true },
    { id: "tx_rend", acc: "a1", date: "2026-03-15", payee: "CDB", cat: "Rendimentos Financeiros", amt: 29831, rec: true },
    { id: "tx_hist_das", acc: "a1", date: "2026-01-20", payee: "Receita Federal — DAS", cat: "Impostos e Taxas", amt: -500000, rec: true },
    { id: "tx_hist_irrf", acc: "a1", date: "2026-01-20", payee: "Receita Federal — IRRF", cat: "Impostos › IRRF", amt: -120000, rec: true },
    { id: "tx_inv_buy", acc: "a1", date: "2026-10-09", payee: "Aplicação CDB", cat: "Transferência (-)", amt: -100000, rec: true },
    { id: "tx_inv_sell", acc: "a1", date: "2026-10-20", payee: "Resgate CDB", cat: "Transferência (+)", amt: 50000, rec: true },
    { id: "tx_luc_1", acc: "a1", date: "2026-03-25", payee: "Fabiano", cat: "Distribuição de Lucros", amt: -5500000, rec: true },
  ];

  const profit = computePjProfitSummaryJs(payload, 2026, "2026-03");
  assert.equal(profit.monthTotalDistributedCents, 5500000);
  assert.deepEqual(profit.exceededMonthly50kPartners, ["Fabiano"]);
  assert.equal(profit.estimatedOperatingExpensesCents, 1000000);
  assert.equal(profit.estimatedNetProfitCents, 8429831);
  assert.equal(profit.estimatedAvailableMarginCents, 2929831);
  assert.equal(profit.presumed32ProfitLimitCents, 2600000);
});
