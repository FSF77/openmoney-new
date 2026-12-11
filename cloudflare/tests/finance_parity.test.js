import test from "node:test";
import assert from "node:assert/strict";
import {
  addMonthsYMJs,
  businessDaysAnbimaJs,
  computeAccountBalancesJs,
  invKeyForJs,
  regressiveIrRateJs,
} from "../api/finance.js";

test("invKeyForJs computes due-month competence including dueDay <= closeDay rollover", () => {
  const card = { closeDay: 23, dueDay: 3 };
  assert.equal(invKeyForJs(card, "2026-09-20"), "2026-10");
  assert.equal(invKeyForJs(card, "2026-09-24"), "2026-11");

  const sameMonthCard = { closeDay: 5, dueDay: 15 };
  assert.equal(invKeyForJs(sameMonthCard, "2026-09-04"), "2026-09");
  assert.equal(invKeyForJs(sameMonthCard, "2026-09-06"), "2026-10");
});

test("addMonthsYMJs handles year boundaries", () => {
  assert.equal(addMonthsYMJs("2026-12", 1), "2027-01");
  assert.equal(addMonthsYMJs("2026-01", -1), "2025-12");
});

test("computeAccountBalancesJs separates reconciled vs predicted balances", () => {
  const db = {
    accounts: [{ id: "a1", name: "Conta", type: "Corrente", opening: 100000 }],
    txs: [
      { id: "t1", acc: "a1", date: "2026-12-01", amt: -25000, rec: true },
      { id: "t2", acc: "a1", date: "2026-12-20", amt: -10000, rec: false },
    ],
  };

  const { realBalances, predBalances } = computeAccountBalancesJs(db, "2026-12");
  assert.equal(realBalances.a1, 75000);
  assert.equal(predBalances.a1, 65000);
});

test("regressiveIrRateJs follows Brazilian fixed income tax brackets", () => {
  assert.equal(regressiveIrRateJs(180, false), 22.5);
  assert.equal(regressiveIrRateJs(181, false), 20.0);
  assert.equal(regressiveIrRateJs(361, false), 17.5);
  assert.equal(regressiveIrRateJs(721, false), 15.0);
  assert.equal(regressiveIrRateJs(100, true), 0);
});

test("businessDaysAnbimaJs skips weekends and national holidays (e.g. Tiradentes)", () => {
  const cache = new Map();
  // 2026-04-20 (segunda) a 2026-04-22 (quarta): 21/04 é Tiradentes (terça) -> 1 dia útil
  assert.equal(businessDaysAnbimaJs("2026-04-20", "2026-04-22", cache), 1);
});
