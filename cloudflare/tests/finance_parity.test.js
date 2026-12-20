import test from "node:test";
import assert from "node:assert/strict";
import {
  addMonthsYMJs,
  businessDaysAnbimaJs,
  computeAccountBalancesJs,
  computePortfolioJs,
  fundIrRateJs,
  invKeyForJs,
  iofRegressiveRateJs,
  pensionIrRateJs,
  pensionRegressiveIrRateJs,
  regressiveIrRateJs,
} from "../api/finance.js";
import {
  normalizeYahooSearchQuotesJs,
  parseTesouroCsvCatalogJs,
} from "../api/routes/market.js";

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

test("pensionRegressiveIrRateJs and computePortfolioJs handle PGBL/VGBL FIFO IR and exclude isEstimated dividends", () => {
  assert.equal(pensionRegressiveIrRateJs(365), 35.0);
  assert.equal(pensionRegressiveIrRateJs(1000), 30.0);
  assert.equal(pensionRegressiveIrRateJs(1800), 25.0);
  assert.equal(pensionRegressiveIrRateJs(2500), 20.0);
  assert.equal(pensionRegressiveIrRateJs(3200), 15.0);
  assert.equal(pensionRegressiveIrRateJs(4000), 10.0);
  assert.equal(pensionIrRateJs(365, "progressivo"), 15.0);

  const db = {
    baseCurrency: "BRL",
    investAssets: [
      {
        id: "vgbl1",
        ticker: "VGBL-ITAU",
        name: "Prev VGBL",
        assetClass: "pension",
        accountId: "a1",
        pensionType: "VGBL",
        pensionTaxRegime: "regressivo",
        currentPriceCents: 1200000,
      },
      {
        id: "pgbl1",
        ticker: "PGBL-CORP",
        name: "Prev PGBL",
        assetClass: "pension",
        accountId: "a1",
        pensionType: "PGBL",
        pensionTaxRegime: "regressivo",
        isCorporatePension: true,
        currentPriceCents: 1050000,
      },
      {
        id: "mxrf1",
        ticker: "MXRF11",
        name: "Maxi Renda",
        assetClass: "fii",
        accountId: "a1",
        currentPriceCents: 950,
      },
    ],
    investOps: [
      { id: "o1", assetId: "vgbl1", accountId: "a1", type: "initialPosition", date: "2020-01-01", quantity: 1, unitPriceCents: 1000000, totalCents: 1000000 },
      { id: "o2", assetId: "pgbl1", accountId: "a1", type: "buy", date: "2026-06-01", quantity: 1, unitPriceCents: 1000000, totalCents: 1000000 },
      { id: "o3", assetId: "mxrf1", accountId: "a1", type: "buy", date: "2026-10-01", quantity: 100, unitPriceCents: 950, totalCents: 95000 },
      { id: "o4", assetId: "mxrf1", accountId: "a1", type: "fiiYield", date: "2026-12-14", quantity: 100, unitPriceCents: 10, totalCents: 950, isEstimated: false },
      { id: "o5", assetId: "mxrf1", accountId: "a1", type: "fiiYield", date: "2027-01-14", quantity: 100, unitPriceCents: 10, totalCents: 950, isEstimated: true },
    ],
  };

  const p = computePortfolioJs(db, { asOfIsoOverride: "2026-12-18" });
  const vgblPos = p.positions.find((x) => x.asset.id === "vgbl1");
  const pgblPos = p.positions.find((x) => x.asset.id === "pgbl1");
  const mxrfPos = p.positions.find((x) => x.asset.id === "mxrf1");

  // VGBL: 20% sobre lucro de R$ 2.000 = R$ 400
  assert.equal(vgblPos.estimatedTaxCents, 40000);
  // PGBL: 35% sobre valor bruto total de R$ 10.500 = R$ 3.675
  assert.equal(pgblPos.estimatedTaxCents, 367500);
  // Proventos realizados ignoram isEstimated: true
  assert.equal(mxrfPos.totalDividendsCents, 950);
  assert.equal(p.totalDividendsCents, 950);
});

test("iofRegressiveRateJs, fundIrRateJs, comeCotas and exact quotaValue in computePortfolioJs", () => {
  assert.equal(iofRegressiveRateJs(1), 96);
  assert.equal(iofRegressiveRateJs(15), 50);
  assert.equal(iofRegressiveRateJs(30), 0);
  assert.equal(fundIrRateJs(100, "curtoPrazo"), 22.5);
  assert.equal(fundIrRateJs(200, "curtoPrazo"), 20.0);
  assert.equal(fundIrRateJs(100, "acoes"), 15.0);

  const db = {
    baseCurrency: "BRL",
    investAssets: [
      {
        id: "f1",
        ticker: "FUNDO-LP",
        name: "Fundo Teste LP",
        assetClass: "fund",
        accountId: "a1",
        fundClassification: "Multimercado",
        fundTaxRegime: "longoPrazo",
        quotaValue: 12.0,
      },
    ],
    investOps: [
      { id: "o1", assetId: "f1", accountId: "a1", type: "buy", date: "2026-01-01", quantity: 100.0, unitPriceCents: 1000, totalCents: 100000 },
      { id: "o2", assetId: "f1", accountId: "a1", type: "comeCotas", date: "2026-05-29", quantity: 5.0, unitPriceCents: 1100, totalCents: 0 },
    ],
  };

  const p = computePortfolioJs(db, { asOfIsoOverride: "2026-12-20" });
  const pos = p.positions[0];
  assert.equal(pos.currentQty, 95.0);
  assert.equal(pos.currentGrossValueCents, 114000); // 95 * 12,00
  // Lucro = 1140 - 1000 = 140; 353 dias (181-360d) -> 20% = 28,00 (2800 cents)
  assert.equal(pos.estimatedTaxCents, 2800);
});

test("parseTesouroCsvCatalogJs and normalizeYahooSearchQuotesJs preserve bonds and normalize tickers", () => {
  const csv = [
    "Tipo Titulo;Data Vencimento;Data Base;Taxa Compra Manha;Taxa Venda Manha;PU Compra Manha;PU Venda Manha;PU Base Manha",
    "Tesouro IPCA+;15/05/2029;18/12/2026;7,45;7,57;4068,96;4050,12;4050,12",
    "Tesouro Selic;01/03/2029;18/12/2026;0,10;0,11;18150,00;18140,00;18140,00",
  ].join("\n");
  const { bonds, catalog } = parseTesouroCsvCatalogJs(csv);
  assert.equal(bonds["ipca:2029"].puVenda, 4050.12);
  assert.equal(catalog.length, 2);
  assert.equal(catalog[0].title, "Tesouro Selic 2029");
  assert.equal(catalog[1].maturityDate, "2029-05-15");

  const y = normalizeYahooSearchQuotesJs(
    [
      { symbol: "^BVSP", quoteType: "INDEX", shortname: "IBOV" },
      { symbol: "PETR4.SA", quoteType: "EQUITY", longname: "Petrobras PN" },
      { symbol: "IVVB11.SA", quoteType: "ETF", longname: "iShares S&P 500" },
    ],
    "etf"
  );
  assert.equal(y.length, 2);
  assert.equal(y[0].ticker, "IVVB11");
  assert.equal(y[0].currency, "BRL");
  assert.equal(y[0].exchange, "B3");
});

test("computePortfolioJs calculates Tesouro FIFO IR lot-by-lot across distinct tax brackets", () => {
  const db = {
    baseCurrency: "BRL",
    investAssets: [
      {
        id: "t2040",
        ticker: "TESOURO IPCA+ 2040",
        name: "Tesouro IPCA+ 2040",
        assetClass: "tesouro",
        accountId: "a1",
        indexer: "ipca",
        currentPriceCents: 200000,
      },
    ],
    investOps: [
      { id: "o1", assetId: "t2040", accountId: "a1", type: "buy", date: "2024-01-10", quantity: 1.0, unitPriceCents: 180000, totalCents: 180000 },
      { id: "o2", assetId: "t2040", accountId: "a1", type: "buy", date: "2026-10-01", quantity: 1.0, unitPriceCents: 180000, totalCents: 180000 },
    ],
  };

  const p = computePortfolioJs(db, { asOfIsoOverride: "2026-12-20" });
  assert.equal(p.positions[0].currentGrossValueCents, 400000);
  // 200,00 * 15% (3000) + 200,00 * 22,5% (4500) = 7500 cents
  assert.equal(p.positions[0].estimatedTaxCents, 7500);
});

test("computePortfolioJs deducts proportional cost basis on partial sells (CPTS11 & KNCR11 parity)", () => {
  const db = {
    baseCurrency: "BRL",
    investAssets: [
      { id: "cpts11", ticker: "CPTS11", name: "CPTS11", assetClass: "fii", accountId: "a1" },
      { id: "kncr11", ticker: "KNCR11", name: "KNCR11", assetClass: "fii", accountId: "a1" },
    ],
    investOps: [
      { id: "c1", assetId: "cpts11", accountId: "a1", type: "buy", date: "2025-01-01", quantity: 10, unitPriceCents: 756, feesCents: 3, totalCents: 7563 },
      { id: "c2", assetId: "cpts11", accountId: "a1", type: "buy", date: "2025-01-02", quantity: 20, unitPriceCents: 760, feesCents: 5, totalCents: 15205 },
      { id: "c3", assetId: "cpts11", accountId: "a1", type: "buy", date: "2025-01-03", quantity: 20, unitPriceCents: 748, feesCents: 5, totalCents: 14965 },
      { id: "c4", assetId: "cpts11", accountId: "a1", type: "buy", date: "2025-01-04", quantity: 150, unitPriceCents: 767, feesCents: 38, totalCents: 115088 },
      { id: "c5", assetId: "cpts11", accountId: "a1", type: "buy", date: "2025-01-05", quantity: 800, unitPriceCents: 805, feesCents: 209, totalCents: 644209 },
      { id: "c6", assetId: "cpts11", accountId: "a1", type: "buy", date: "2025-01-06", quantity: 500, unitPriceCents: 802, feesCents: 130, totalCents: 401130 },
      { id: "c7", assetId: "cpts11", accountId: "a1", type: "buy", date: "2025-01-07", quantity: 500, unitPriceCents: 764, feesCents: 124, totalCents: 382124 },
      { id: "c8", assetId: "cpts11", accountId: "a1", type: "sell", date: "2025-02-01", quantity: 327, unitPriceCents: 791, feesCents: 81, totalCents: 258576 },
      { id: "c9", assetId: "cpts11", accountId: "a1", type: "sell", date: "2025-02-02", quantity: 373, unitPriceCents: 792, feesCents: 93, totalCents: 295323 },
      { id: "k1", assetId: "kncr11", accountId: "a1", type: "buy", date: "2025-09-25", quantity: 1, unitPriceCents: 10498, feesCents: 4, totalCents: 10502 },
      { id: "k2", assetId: "kncr11", accountId: "a1", type: "buy", date: "2025-09-29", quantity: 4, unitPriceCents: 10483, feesCents: 14, totalCents: 41946 },
      { id: "k3", assetId: "kncr11", accountId: "a1", type: "buy", date: "2025-12-29", quantity: 10, unitPriceCents: 10773, feesCents: 35, totalCents: 107765 },
      { id: "k4", assetId: "kncr11", accountId: "a1", type: "buy", date: "2026-01-07", quantity: 6, unitPriceCents: 10535, feesCents: 20, totalCents: 63230 },
      { id: "k5", assetId: "kncr11", accountId: "a1", type: "buy", date: "2026-01-07", quantity: 29, unitPriceCents: 10536, feesCents: 100, totalCents: 305644 },
      { id: "k6", assetId: "kncr11", accountId: "a1", type: "buy", date: "2026-01-29", quantity: 10, unitPriceCents: 10673, feesCents: 34, totalCents: 106764 },
      { id: "k7", assetId: "kncr11", accountId: "a1", type: "buy", date: "2026-01-29", quantity: 10, unitPriceCents: 10674, feesCents: 35, totalCents: 106775 },
      { id: "k8", assetId: "kncr11", accountId: "a1", type: "buy", date: "2026-01-30", quantity: 40, unitPriceCents: 10689, feesCents: 139, totalCents: 427699 },
      { id: "k9", assetId: "kncr11", accountId: "a1", type: "buy", date: "2026-02-13", quantity: 2, unitPriceCents: 10577, feesCents: 7, totalCents: 21161 },
      { id: "k10", assetId: "kncr11", accountId: "a1", type: "buy", date: "2026-03-02", quantity: 8, unitPriceCents: 10639, feesCents: 28, totalCents: 85140 },
      { id: "k11", assetId: "kncr11", accountId: "a1", type: "buy", date: "2026-03-06", quantity: 10, unitPriceCents: 10600, feesCents: 35, totalCents: 106035 },
      { id: "k12", assetId: "kncr11", accountId: "a1", type: "buy", date: "2026-04-06", quantity: 22, unitPriceCents: 10563, feesCents: 75, totalCents: 232461 },
      { id: "k13", assetId: "kncr11", accountId: "a1", type: "buy", date: "2026-04-06", quantity: 28, unitPriceCents: 10564, feesCents: 96, totalCents: 295888 },
      { id: "k14", assetId: "kncr11", accountId: "a1", type: "sell", date: "2026-10-13", quantity: 4, unitPriceCents: 10579, feesCents: 13, totalCents: 42303 },
      { id: "k15", assetId: "kncr11", accountId: "a1", type: "sell", date: "2026-10-13", quantity: 76, unitPriceCents: 10580, feesCents: 253, totalCents: 803827 },
    ],
  };

  const p = computePortfolioJs(db, { asOfIsoOverride: "2026-12-20" });
  const cptsPos = p.positions.find((x) => x.asset.id === "cpts11");
  const kncrPos = p.positions.find((x) => x.asset.id === "kncr11");
  assert.equal(cptsPos.currentCostBasisCents, 1027185);
  assert.equal(kncrPos.currentCostBasisCents, 1061672);
});
