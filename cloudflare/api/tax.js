import {
  computePortfolioJs,
  getEffectiveSplitsJs,
  isAnbimaBusinessDayJs,
  regressiveIrRateJs,
  pensionRegressiveIrRateJs,
} from "./finance.js";
import { formatCurrencyCents } from "./storage.js";

export const STOCK_MONTHLY_EXEMPTION_CENTS = 2000000; // R$ 20.000,00
export const CRYPTO_MONTHLY_EXEMPTION_CENTS = 3500000; // R$ 35.000,00
export const MIN_DARF_CENTS = 1000; // R$ 10,00

function removeDiacriticsJs(str) {
  return String(str || "")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "");
}

export function isPjAccountJs(acc) {
  if (!acc || !acc.business) return false;
  const b = String(acc.business).trim().toUpperCase();
  return b.length > 0 && b !== "PF";
}

export function isAccountInScopeJs(acc, businessScope) {
  if (String(businessScope || "ALL").toUpperCase() === "ALL") return true;
  if (!acc) return true;
  return !isPjAccountJs(acc);
}

export function isForeignCustodyJs(asset, acc) {
  if (asset?.isForeignCustody === true) return true;
  if (acc?.isForeignCustody === true) return true;
  const cur = String(asset?.currency || "BRL").trim().toUpperCase();
  const cls = String(asset?.assetClass || "stock");
  return cur !== "BRL" && cls !== "bdr";
}

export function effectiveIrpfTagJs(cat) {
  if (!cat) return "none";
  if (cat.irpfTag && String(cat.irpfTag).trim() !== "") {
    return String(cat.irpfTag).trim();
  }
  const p = cat.parent ? String(cat.parent).trim() : "";
  const n = cat.name ? String(cat.name).trim() : "";
  const fullPath = p ? `${p} › ${n}` : n;
  const norm = removeDiacriticsJs(fullPath).toLowerCase();
  if (cat.type === "Receita") {
    if (norm.includes("pro-labore") || norm.includes("prolabore") || norm.includes("salario")) {
      return "taxableIncome";
    }
    if (norm.includes("distribuicao de lucros") || norm.includes("dividendo")) {
      return "exemptIncome";
    }
    return "none";
  }
  if (
    norm.includes("plano de saude") ||
    norm.includes("medicos") ||
    norm.includes("medico") ||
    norm.includes("terapeutas") ||
    norm.includes("terapeuta") ||
    norm.includes("dentista") ||
    norm.includes("hospital") ||
    norm.includes("exame")
  ) {
    return "health";
  }
  if (
    norm.includes("educacao") ||
    norm.includes("faculdade") ||
    norm.includes("escola") ||
    norm.includes("pos-graduacao")
  ) {
    return "education";
  }
  if (norm.includes("pensao alimenticia")) return "alimony";
  if (norm.includes("inss") || norm.includes("previdencia oficial")) return "inss";
  if (norm.includes("doacao") || norm.includes("doacoes")) return "donation";
  return "none";
}

export function darfDueDateForMonthJs(monthYM) {
  const parts = String(monthYM || "").split("-");
  const y = Number(parts[0]) || new Date().getUTCFullYear();
  const m = Number(parts[1]) || 1;
  const nextMonth = m === 12 ? 1 : m + 1;
  const nextYear = m === 12 ? y + 1 : y;
  // último dia do mês seguinte em UTC
  let dt = new Date(Date.UTC(nextYear, nextMonth, 0));
  const cache = new Map();
  while (!isAnbimaBusinessDayJs(dt, cache)) {
    dt = new Date(dt.getTime() - 86400000);
  }
  return dt.toISOString().slice(0, 10);
}

export function gcapRatePctJs(taxableProfitCents) {
  if (taxableProfitCents <= 0) return 0;
  if (taxableProfitCents <= 500000000) return 15.0;
  if (taxableProfitCents <= 1000000000) return 17.5;
  if (taxableProfitCents <= 3000000000) return 20.0;
  return 22.5;
}

function isRvDayTradeEligibleJs(asset, acc) {
  if (isForeignCustodyJs(asset, acc)) return false;
  return ["stock", "fii", "etf", "bdr", "crypto"].includes(asset.assetClass);
}

function poolForAssetJs(asset, acc, isDayTrade) {
  if (isForeignCustodyJs(asset, acc)) return "foreign";
  if (asset.assetClass === "crypto") return "cryptoNational";
  if (asset.assetClass === "fii") return "fii";
  if (isDayTrade) return "dayTrade";
  return "commonSwing";
}

function settlePoolJs({
  pool,
  grossSalesCents,
  realizedPnlCents,
  taxableInputPnlCents,
  exemptProfitCents,
  lossCarryInCents,
  ratePct,
  irrfCents,
  isExemptMonth,
  exemptionLimitCents,
}) {
  let lossCompensated = 0;
  let taxableBase = 0;
  let lossCarryOut = lossCarryInCents;

  if (taxableInputPnlCents > 0) {
    lossCompensated = Math.min(taxableInputPnlCents, lossCarryInCents);
    taxableBase = taxableInputPnlCents - lossCompensated;
    lossCarryOut = lossCarryInCents - lossCompensated;
  } else if (taxableInputPnlCents < 0) {
    lossCarryOut = lossCarryInCents + Math.abs(taxableInputPnlCents);
  }

  const grossTax = taxableBase > 0 ? Math.round(taxableBase * (ratePct / 100)) : 0;
  const netTax = Math.max(0, grossTax - irrfCents);

  return {
    pool,
    grossSalesCents,
    realizedPnlCents,
    exemptProfitCents,
    lossCarryInCents,
    lossCompensatedCents: lossCompensated,
    taxableBaseCents: taxableBase,
    irRatePct: ratePct,
    grossTaxCents: grossTax,
    irrfCents,
    netTaxCents: netTax,
    lossCarryOutCents: lossCarryOut,
    isExemptMonth,
    exemptionLimitCents,
  };
}

export function computeAnnualTaxJs(db, year, options = {}) {
  const profile = db?.taxProfile || {};
  const scope = String(options.businessScope || profile.businessScope || "ALL").toUpperCase();
  const accounts = Array.isArray(db?.accounts) ? db.accounts : [];
  const assets = Array.isArray(db?.investAssets) ? db.investAssets : [];
  const allOps = Array.isArray(db?.investOps) ? db.investOps : [];
  const darfs = Array.isArray(db?.taxDarfs) ? db.taxDarfs : [];

  const accById = new Map(accounts.map((a) => [a.id, a]));
  const assetById = new Map(assets.map((a) => [a.id, a]));
  const maxDate = `${year}-12-31`;

  const ops = allOps
    .filter((op) => {
      if (!op || op.isEstimated) return false;
      if (String(op.date || "") > maxDate) return false;
      const asset = assetById.get(op.assetId);
      if (!asset) return false;
      const acc = accById.get(op.accountId) || accById.get(asset.accountId);
      return isAccountInScopeJs(acc, scope);
    })
    .sort((a, b) => {
      const dc = String(a.date || "").localeCompare(String(b.date || ""));
      if (dc !== 0) return dc;
      return (Number(a.createdAt) || 0) - (Number(b.createdAt) || 0);
    });

  const lotStates = new Map();
  const saleEvents = [];
  let foreignDividendsYearCents = 0;
  let foreignTaxPaidYearCents = 0;

  let idx = 0;
  while (idx < ops.length) {
    const currentDate = ops[idx].date;
    let endIdx = idx;
    while (endIdx < ops.length && ops[endIdx].date === currentDate) {
      endIdx++;
    }
    const dayOps = ops.slice(idx, endIdx);
    idx = endIdx;

    const byAssetAcc = new Map();
    for (const op of dayOps) {
      const k = `${op.assetId}::${op.accountId}`;
      if (!byAssetAcc.has(k)) byAssetAcc.set(k, []);
      byAssetAcc.get(k).push(op);
    }

    for (const group of byAssetAcc.values()) {
      const first = group[0];
      const asset = assetById.get(first.assetId);
      const acc = accById.get(first.accountId) || accById.get(asset.accountId);
      const isForeign = isForeignCustodyJs(asset, acc);
      if (!lotStates.has(asset.id)) {
        lotStates.set(asset.id, { qty: 0, costBasisCents: 0 });
      }
      const state = lotStates.get(asset.id);

      const buys = group.filter((o) => o.type === "buy" && Number(o.quantity) > 0 && !o.isDayTrade);
      const sells = group.filter((o) => o.type === "sell" && Number(o.quantity) > 0);
      const canAutoDt =
        isRvDayTradeEligibleJs(asset, acc) &&
        asset.assetClass !== "fii" &&
        asset.assetClass !== "crypto";

      const totalDayBuyQty = buys.reduce((s, o) => s + Number(o.quantity), 0);
      const totalDayBuyCostCents = buys.reduce(
        (s, o) =>
          s +
          (Number(o.totalCents) > 0
            ? Number(o.totalCents)
            : Math.round(Number(o.quantity) * Number(o.unitPriceCents)) + (Number(o.feesCents) || 0)),
        0
      );
      const nonDtSells = sells.filter((o) => !o.isDayTrade);
      const totalDaySellQty = nonDtSells.reduce((s, o) => s + Number(o.quantity), 0);

      const autoDtQty =
        canAutoDt && totalDayBuyQty > 1e-8 && totalDaySellQty > 1e-8
          ? Math.min(totalDayBuyQty, totalDaySellQty)
          : 0;

      const applySingleOp = (op) => {
        const qty = Number(op.quantity) || 0;
        const unit = Number(op.unitPriceCents) || 0;
        const fees = Number(op.feesCents) || 0;
        const tot = Number(op.totalCents) || 0;
        if (op.type === "buy" || op.type === "initialPosition") {
          if (qty <= 0) return;
          if (op.isDayTrade && op.type === "buy") return;
          const cost = tot > 0 ? tot : Math.round(qty * unit) + fees;
          state.qty += qty;
          state.costBasisCents += cost;
        } else if (op.type === "sell") {
          if (qty <= 0) return;
          const grossProceeds = Math.round(qty * unit);
          const netProceeds = tot > 0 ? tot : Math.max(0, grossProceeds - fees);
          let costBasisSold = 0;
          if (op.isDayTrade) {
            const avg = state.qty > 1e-8 ? Math.round(state.costBasisCents / state.qty) : 0;
            costBasisSold = Math.round(avg * qty);
          } else {
            const soldQty = Math.min(qty, state.qty);
            costBasisSold =
              state.qty > 1e-8
                ? Math.round(state.costBasisCents * (soldQty / state.qty))
                : state.costBasisCents;
            state.qty = Math.max(0, state.qty - qty);
            state.costBasisCents = Math.max(0, state.costBasisCents - costBasisSold);
            if (state.qty <= 1e-8) {
              state.qty = 0;
              state.costBasisCents = 0;
            }
          }
          if (isRvDayTradeEligibleJs(asset, acc) || isForeign) {
            const pool = poolForAssetJs(asset, acc, Boolean(op.isDayTrade));
            saleEvents.push({
              monthYM: String(op.date).slice(0, 7),
              isStockBr: asset.assetClass === "stock" && !isForeign && !op.isDayTrade,
              detail: {
                opId: op.id,
                date: op.date,
                assetId: asset.id,
                ticker: asset.ticker || asset.name,
                assetName: asset.name,
                assetClass: asset.assetClass,
                accountId: op.accountId,
                pool,
                quantity: qty,
                grossProceedsCents: grossProceeds,
                netProceedsCents: netProceeds,
                costBasisCents: costBasisSold,
                pnlCents: netProceeds - costBasisSold,
                irrfCents: Number(op.irrfCents) > 0 ? Number(op.irrfCents) : Number(op.taxCents) || 0,
                isDayTrade: Boolean(op.isDayTrade),
                isExempt: false,
              },
            });
          }
        } else if (op.type === "amortization") {
          state.costBasisCents = Math.max(0, state.costBasisCents - tot);
        } else if (op.type === "split" && qty > 0 && state.qty > 1e-8) {
          state.qty *= qty;
        } else if (op.type === "inplit" && qty > 0 && state.qty > 1e-8) {
          state.qty /= qty;
        } else if (op.type === "bonus" && qty > 0) {
          state.qty += qty;
          state.costBasisCents += tot;
        } else if (op.type === "comeCotas" && qty > 0) {
          state.qty = Math.max(0, state.qty - qty);
          if (state.qty <= 1e-8) {
            state.qty = 0;
            state.costBasisCents = 0;
          }
        } else if (
          (op.type === "dividend" || op.type === "jcp" || op.type === "fiiYield") &&
          isForeign &&
          String(op.date || "").startsWith(`${year}-`)
        ) {
          foreignDividendsYearCents += tot;
          foreignTaxPaidYearCents += Number(op.taxCents) || 0;
        }
      };

      if (autoDtQty > 1e-8) {
        const dtCostCents = Math.round(totalDayBuyCostCents * (autoDtQty / totalDayBuyQty));
        const totalDaySellNet = nonDtSells.reduce(
          (s, o) =>
            s +
            (Number(o.totalCents) > 0
              ? Number(o.totalCents)
              : Math.max(0, Math.round(Number(o.quantity) * Number(o.unitPriceCents)) - (Number(o.feesCents) || 0))),
          0
        );
        const totalDaySellGross = nonDtSells.reduce(
          (s, o) => s + Math.round(Number(o.quantity) * Number(o.unitPriceCents)),
          0
        );
        const totalDayIrrf = nonDtSells.reduce((s, o) => s + (Number(o.irrfCents) || 0), 0);

        const dtNet = Math.round(totalDaySellNet * (autoDtQty / totalDaySellQty));
        const dtGross = Math.round(totalDaySellGross * (autoDtQty / totalDaySellQty));
        const dtIrrf = Math.round(totalDayIrrf * (autoDtQty / totalDaySellQty));

        saleEvents.push({
          monthYM: currentDate.slice(0, 7),
          isStockBr: false,
          detail: {
            opId: nonDtSells[0].id,
            date: currentDate,
            assetId: asset.id,
            ticker: asset.ticker || asset.name,
            assetName: asset.name,
            assetClass: asset.assetClass,
            accountId: first.accountId,
            pool: "dayTrade",
            quantity: autoDtQty,
            grossProceedsCents: dtGross,
            netProceedsCents: dtNet,
            costBasisCents: dtCostCents,
            pnlCents: dtNet - dtCostCents,
            irrfCents: dtIrrf,
            isDayTrade: true,
            isExempt: false,
          },
        });

        const remBuyQty = totalDayBuyQty - autoDtQty;
        if (remBuyQty > 1e-8) {
          state.qty += remBuyQty;
          state.costBasisCents += totalDayBuyCostCents - dtCostCents;
        }

        const remSellQty = totalDaySellQty - autoDtQty;
        if (remSellQty > 1e-8) {
          const remNet = totalDaySellNet - dtNet;
          const remGross = totalDaySellGross - dtGross;
          const remIrrf = totalDayIrrf - dtIrrf;
          const soldQty = Math.min(remSellQty, state.qty);
          const costSold =
            state.qty > 1e-8
              ? Math.round(state.costBasisCents * (soldQty / state.qty))
              : state.costBasisCents;
          const pool = poolForAssetJs(asset, acc, false);
          saleEvents.push({
            monthYM: currentDate.slice(0, 7),
            isStockBr: asset.assetClass === "stock" && !isForeign,
            detail: {
              opId: nonDtSells[nonDtSells.length - 1].id,
              date: currentDate,
              assetId: asset.id,
              ticker: asset.ticker || asset.name,
              assetName: asset.name,
              assetClass: asset.assetClass,
              accountId: first.accountId,
              pool,
              quantity: remSellQty,
              grossProceedsCents: remGross,
              netProceedsCents: remNet,
              costBasisCents: costSold,
              pnlCents: remNet - costSold,
              irrfCents: remIrrf,
              isDayTrade: false,
              isExempt: false,
            },
          });
          state.qty = Math.max(0, state.qty - remSellQty);
          state.costBasisCents = Math.max(0, state.costBasisCents - costSold);
          if (state.qty <= 1e-8) {
            state.qty = 0;
            state.costBasisCents = 0;
          }
        }

        for (const op of group) {
          if ((op.type === "buy" || op.type === "sell") && !op.isDayTrade) continue;
          applySingleOp(op);
        }
      } else {
        for (const op of group) {
          applySingleOp(op);
        }
      }
    }
  }

  const eventsByMonth = new Map();
  for (const ev of saleEvents) {
    if (!eventsByMonth.has(ev.monthYM)) eventsByMonth.set(ev.monthYM, []);
    eventsByMonth.get(ev.monthYM).push(ev);
  }

  const monthSet = new Set(eventsByMonth.keys());
  for (let m = 1; m <= 12; m++) {
    monthSet.add(`${year}-${String(m).padStart(2, "0")}`);
  }
  const allMonths = Array.from(monthSet).sort();

  let lossCommon = Number(profile.initialLossCommonCents) || 0;
  let lossDayTrade = Number(profile.initialLossDayTradeCents) || 0;
  let lossFii = Number(profile.initialLossFiiCents) || 0;
  const lossForeignInit = Number(profile.initialLossForeignCents) || 0;

  let darf6015Carry = 0;
  let darf4600Carry = 0;
  const foreignByYear = new Map();
  const darfsByMonth = new Map();
  for (const d of darfs) {
    if (!darfsByMonth.has(d.monthYM)) darfsByMonth.set(d.monthYM, []);
    darfsByMonth.get(d.monthYM).push(d);
  }

  const months = [];

  for (const ym of allMonths) {
    const evs = eventsByMonth.get(ym) || [];
    const evYear = Number(ym.slice(0, 4)) || year;

    const commonEvs = evs.filter((e) => e.detail.pool === "commonSwing");
    const stockBrEvs = commonEvs.filter((e) => e.isStockBr);
    const otherCommonEvs = commonEvs.filter((e) => !e.isStockBr);

    const stockBrGross = stockBrEvs.reduce((s, e) => s + e.detail.grossProceedsCents, 0);
    const stockBrPnl = stockBrEvs.reduce((s, e) => s + e.detail.pnlCents, 0);
    const otherCommonGross = otherCommonEvs.reduce((s, e) => s + e.detail.grossProceedsCents, 0);
    const otherCommonPnl = otherCommonEvs.reduce((s, e) => s + e.detail.pnlCents, 0);

    const isStockBrExempt = stockBrEvs.length > 0 && stockBrGross <= STOCK_MONTHLY_EXEMPTION_CENTS;
    let commonExemptProfit = 0;
    let commonTaxableInputPnl = otherCommonPnl;
    if (isStockBrExempt) {
      if (stockBrPnl > 0) commonExemptProfit = stockBrPnl;
      else commonTaxableInputPnl += stockBrPnl;
    } else {
      commonTaxableInputPnl += stockBrPnl;
    }

    const commonIrrf = commonEvs.reduce((s, e) => s + e.detail.irrfCents, 0);
    const commonRes = settlePoolJs({
      pool: "commonSwing",
      grossSalesCents: stockBrGross + otherCommonGross,
      realizedPnlCents: stockBrPnl + otherCommonPnl,
      taxableInputPnlCents: commonTaxableInputPnl,
      exemptProfitCents: commonExemptProfit,
      lossCarryInCents: lossCommon,
      ratePct: 15.0,
      irrfCents: commonIrrf,
      isExemptMonth: isStockBrExempt && commonTaxableInputPnl <= 0,
      exemptionLimitCents: STOCK_MONTHLY_EXEMPTION_CENTS,
    });
    lossCommon = commonRes.lossCarryOutCents;

    const dtEvs = evs.filter((e) => e.detail.pool === "dayTrade");
    const dtRes = settlePoolJs({
      pool: "dayTrade",
      grossSalesCents: dtEvs.reduce((s, e) => s + e.detail.grossProceedsCents, 0),
      realizedPnlCents: dtEvs.reduce((s, e) => s + e.detail.pnlCents, 0),
      taxableInputPnlCents: dtEvs.reduce((s, e) => s + e.detail.pnlCents, 0),
      exemptProfitCents: 0,
      lossCarryInCents: lossDayTrade,
      ratePct: 20.0,
      irrfCents: dtEvs.reduce((s, e) => s + e.detail.irrfCents, 0),
      isExemptMonth: false,
      exemptionLimitCents: 0,
    });
    lossDayTrade = dtRes.lossCarryOutCents;

    const fiiEvs = evs.filter((e) => e.detail.pool === "fii");
    const fiiRes = settlePoolJs({
      pool: "fii",
      grossSalesCents: fiiEvs.reduce((s, e) => s + e.detail.grossProceedsCents, 0),
      realizedPnlCents: fiiEvs.reduce((s, e) => s + e.detail.pnlCents, 0),
      taxableInputPnlCents: fiiEvs.reduce((s, e) => s + e.detail.pnlCents, 0),
      exemptProfitCents: 0,
      lossCarryInCents: lossFii,
      ratePct: 20.0,
      irrfCents: fiiEvs.reduce((s, e) => s + e.detail.irrfCents, 0),
      isExemptMonth: false,
      exemptionLimitCents: 0,
    });
    lossFii = fiiRes.lossCarryOutCents;

    const cryptoEvs = evs.filter((e) => e.detail.pool === "cryptoNational");
    const cryptoGross = cryptoEvs.reduce((s, e) => s + e.detail.grossProceedsCents, 0);
    const cryptoPnl = cryptoEvs.reduce((s, e) => s + e.detail.pnlCents, 0);
    const isCryptoExempt = cryptoEvs.length > 0 && cryptoGross <= CRYPTO_MONTHLY_EXEMPTION_CENTS;
    const cryptoExemptProfit = isCryptoExempt && cryptoPnl > 0 ? cryptoPnl : 0;
    const cryptoTaxableBase = !isCryptoExempt && cryptoPnl > 0 ? cryptoPnl : 0;
    const cryptoRate = gcapRatePctJs(cryptoTaxableBase);
    const cryptoTax = Math.round(cryptoTaxableBase * (cryptoRate / 100));
    const cryptoRes = {
      pool: "cryptoNational",
      grossSalesCents: cryptoGross,
      realizedPnlCents: cryptoPnl,
      exemptProfitCents: cryptoExemptProfit,
      lossCarryInCents: 0,
      lossCompensatedCents: 0,
      taxableBaseCents: cryptoTaxableBase,
      irRatePct: cryptoRate,
      grossTaxCents: cryptoTax,
      irrfCents: 0,
      netTaxCents: cryptoTax,
      lossCarryOutCents: 0,
      isExemptMonth: isCryptoExempt,
      exemptionLimitCents: CRYPTO_MONTHLY_EXEMPTION_CENTS,
    };

    const foreignEvs = evs.filter((e) => e.detail.pool === "foreign");
    const foreignPnl = foreignEvs.reduce((s, e) => s + e.detail.pnlCents, 0);
    const foreignTax = foreignEvs.reduce((s, e) => s + e.detail.irrfCents, 0);
    if (foreignPnl !== 0 || foreignTax !== 0) {
      const prev = foreignByYear.get(evYear) || { gains: 0, losses: 0, taxPaid: 0 };
      foreignByYear.set(evYear, {
        gains: prev.gains + (foreignPnl > 0 ? foreignPnl : 0),
        losses: prev.losses + (foreignPnl < 0 ? Math.abs(foreignPnl) : 0),
        taxPaid: prev.taxPaid + foreignTax,
      });
    }

    const d6015Computed = commonRes.netTaxCents + dtRes.netTaxCents + fiiRes.netTaxCents;
    const d6015CarryIn = darf6015Carry;
    const d6015Total = d6015Computed + d6015CarryIn;
    const d6015Payable = d6015Total > 0 && d6015Total < MIN_DARF_CENTS ? 0 : d6015Total;
    const d6015CarryOut = d6015Total > 0 && d6015Total < MIN_DARF_CENTS ? d6015Total : 0;
    darf6015Carry = d6015CarryOut;

    const d4600Computed = cryptoRes.netTaxCents;
    const d4600CarryIn = darf4600Carry;
    const d4600Total = d4600Computed + d4600CarryIn;
    const d4600Payable = d4600Total > 0 && d4600Total < MIN_DARF_CENTS ? 0 : d4600Total;
    const d4600CarryOut = d4600Total > 0 && d4600Total < MIN_DARF_CENTS ? d4600Total : 0;
    darf4600Carry = d4600CarryOut;

    if (evYear === year) {
      const dueDate = darfDueDateForMonthJs(ym);
      const paid = darfsByMonth.get(ym) || [];
      const totalPayable = d6015Payable + d4600Payable;
      const totalPaid = paid.reduce((s, r) => s + (Number(r.amountCents) || 0), 0);
      let status = "exempt";
      if (totalPayable > 0 && totalPaid >= totalPayable) status = "paid";
      else if (totalPayable > 0) status = "due";
      else if (d6015CarryOut > 0 || d4600CarryOut > 0) status = "accumulated";
      else if (
        commonRes.realizedPnlCents < 0 ||
        dtRes.realizedPnlCents < 0 ||
        fiiRes.realizedPnlCents < 0 ||
        cryptoRes.realizedPnlCents < 0
      ) {
        status = "loss";
      }

      months.push({
        monthYM: ym,
        pools: {
          commonSwing: commonRes,
          dayTrade: dtRes,
          fii: fiiRes,
          cryptoNational: cryptoRes,
        },
        sales: evs.map((e) => ({
          ...e.detail,
          isExempt:
            (e.isStockBr && isStockBrExempt && e.detail.pnlCents > 0) ||
            (e.detail.pool === "cryptoNational" && isCryptoExempt && e.detail.pnlCents > 0),
        })),
        darf6015ComputedCents: d6015Computed,
        darf6015CarryInCents: d6015CarryIn,
        darf6015PayableCents: d6015Payable,
        darf6015CarryOutCents: d6015CarryOut,
        darf6015DueDateIso: dueDate,
        darf4600ComputedCents: d4600Computed,
        darf4600CarryInCents: d4600CarryIn,
        darf4600PayableCents: d4600Payable,
        darf4600CarryOutCents: d4600CarryOut,
        darf4600DueDateIso: dueDate,
        totalDarfPayableCents: totalPayable,
        totalPaidCents: totalPaid,
        paidRecords: paid,
        status,
      });
    }
  }

  let curForeignLoss = lossForeignInit;
  let foreignSummary = {
    year,
    totalGainsCents: 0,
    totalLossesCents: 0,
    dividendsCents: foreignDividendsYearCents,
    foreignTaxPaidCents: foreignTaxPaidYearCents,
    lossCarryInCents: curForeignLoss,
    taxableBaseCents: 0,
    taxDue15PctCents: 0,
    lossCarryOutCents: curForeignLoss,
  };
  const fyYears = Array.from(new Set([...foreignByYear.keys(), year])).sort((a, b) => a - b);
  for (const y of fyYears) {
    const fy = foreignByYear.get(y) || { gains: 0, losses: 0, taxPaid: 0 };
    const divs = y === year ? foreignDividendsYearCents : 0;
    const taxPaid = y === year ? foreignTaxPaidYearCents : fy.taxPaid;
    const netResult = fy.gains + divs - fy.losses;
    const carryIn = curForeignLoss;
    let taxableBase = 0;
    let carryOut = 0;
    if (netResult > 0) {
      const comp = Math.min(netResult, carryIn);
      taxableBase = netResult - comp;
      carryOut = carryIn - comp;
    } else {
      carryOut = carryIn + Math.abs(netResult);
    }
    const taxDue = Math.max(0, Math.round(taxableBase * 0.15) - taxPaid);
    curForeignLoss = carryOut;
    if (y === year) {
      foreignSummary = {
        year,
        totalGainsCents: fy.gains,
        totalLossesCents: fy.losses,
        dividendsCents: divs,
        foreignTaxPaidCents: taxPaid,
        lossCarryInCents: carryIn,
        taxableBaseCents: taxableBase,
        taxDue15PctCents: taxDue,
        lossCarryOutCents: carryOut,
      };
    }
  }

  return { months, foreign: foreignSummary };
}

export function computeTaxOptimizationJs(db, asOfDateIso, options = {}) {
  const effDate = asOfDateIso || new Date().toISOString().slice(0, 10);
  const year = Number(effDate.slice(0, 4)) || new Date().getUTCFullYear();
  const monthYM = effDate.slice(0, 7);
  const profile = db?.taxProfile || {};
  const scope = String(options.businessScope || profile.businessScope || "ALL").toUpperCase();
  const accounts = Array.isArray(db?.accounts) ? db.accounts : [];
  const accById = new Map(accounts.map((a) => [a.id, a]));
  const cats = Array.isArray(db?.cats) ? db.cats : [];
  const catMap = new Map();
  for (const c of cats) {
    const p = c.parent ? String(c.parent).trim() : "";
    const n = c.name ? String(c.name).trim() : "";
    catMap.set(p ? `${p} › ${n}` : n, c);
  }

  const annual = computeAnnualTaxJs(db, year, { businessScope: scope });
  const monthSum = annual.months.find((m) => m.monthYM === monthYM) || annual.months[0];

  const stocksSoldMonthCents = (monthSum?.sales || [])
    .filter((s) => s.pool === "commonSwing" && s.assetClass === "stock")
    .reduce((sum, s) => sum + s.grossProceedsCents, 0);
  const stocksExemptionRemainingCents = Math.max(
    0,
    STOCK_MONTHLY_EXEMPTION_CENTS - stocksSoldMonthCents
  );
  const cryptoSoldMonthCents = monthSum?.pools?.cryptoNational?.grossSalesCents || 0;
  const cryptoExemptionRemainingCents = Math.max(
    0,
    CRYPTO_MONTHLY_EXEMPTION_CENTS - cryptoSoldMonthCents
  );

  // PGBL 12%
  let autoTaxableIncome = 0;
  const prefix = `${year}-`;
  for (const tx of Array.isArray(db?.txs) ? db.txs : []) {
    if (!tx.rec || Number(tx.amt) <= 0) continue;
    if (!String(tx.date || "").startsWith(prefix)) continue;
    if (tx.xfer || tx.peer) continue;
    if (!isAccountInScopeJs(accById.get(tx.acc), scope)) continue;
    for (const s of getEffectiveSplitsJs(tx)) {
      if (Number(s.amt) <= 0) continue;
      const cat = catMap.get(s.cat);
      if (effectiveIrpfTagJs(cat) === "taxableIncome") {
        autoTaxableIncome += Number(s.amt);
      }
    }
  }
  const taxableIncomeCents =
    profile.annualTaxableIncomeOverrideCents != null
      ? Number(profile.annualTaxableIncomeOverrideCents)
      : autoTaxableIncome;
  const maxDeductible12PctCents = Math.round(taxableIncomeCents * 0.12);

  const pgblAssets = new Map();
  for (const a of Array.isArray(db?.investAssets) ? db.investAssets : []) {
    if (
      a.assetClass === "pension" &&
      String(a.pensionType || "VGBL").toUpperCase() === "PGBL" &&
      isAccountInScopeJs(accById.get(a.accountId), scope)
    ) {
      pgblAssets.set(a.id, a);
    }
  }
  let pgblOwn = 0;
  let pgblCorp = 0;
  for (const op of Array.isArray(db?.investOps) ? db.investOps : []) {
    if (op.isEstimated || op.type !== "buy" || !String(op.date || "").startsWith(prefix)) continue;
    const a = pgblAssets.get(op.assetId);
    if (!a) continue;
    if (a.isCorporatePension) pgblCorp += Number(op.totalCents) || 0;
    else pgblOwn += Number(op.totalCents) || 0;
  }
  const remainingGapCents = Math.max(0, maxDeductible12PctCents - pgblOwn);
  const marginalRate = Number(profile.marginalIrRatePct ?? 27.5);
  const estimatedTaxSavingsCents = Math.round(remainingGapCents * (marginalRate / 100));

  const alerts = [];
  if (taxableIncomeCents > 0 && remainingGapCents > 50000) {
    alerts.push({
      id: `pgbl_gap_${year}`,
      kind: "pgbl",
      title: `Espaço dedutível em PGBL (${year})`,
      detail: `Renda tributável ${formatCurrencyCents(taxableIncomeCents, "BRL")}; gap PGBL ${formatCurrencyCents(remainingGapCents, "BRL")}; economia estimada ${formatCurrencyCents(estimatedTaxSavingsCents, "BRL")}.`,
      estimatedSavingsCents: estimatedTaxSavingsCents,
    });
  }

  // Queda de alíquota regressiva <= 30 dias
  const scopedAssets = (Array.isArray(db?.investAssets) ? db.investAssets : []).filter(
    (a) => !a.inactive && isAccountInScopeJs(accById.get(a.accountId), scope)
  );
  const portfolio = computePortfolioJs(
    scopedAssets,
    db?.investOps || [],
    db?.investIndicators || {},
    effDate
  );
  for (const p of portfolio.positions) {
    if (!p.hasOpenPosition || p.asset.taxExempt) continue;
    const cls = p.asset.assetClass;
    if (!["fixedIncome", "tesouro", "fund", "pension"].includes(cls)) continue;
    const thresholds =
      cls === "pension"
        ? (p.asset.pensionTaxRegime || "regressivo") === "regressivo"
          ? [731, 1461, 2191, 2921, 3651]
          : []
        : cls === "fund" && p.asset.fundTaxRegime === "curtoPrazo"
        ? [181]
        : [181, 361, 721];
    for (const th of thresholds) {
      const daysLeft = th - p.daysHeld;
      if (daysLeft > 0 && daysLeft <= 30) {
        const nextRate =
          cls === "pension"
            ? pensionRegressiveIrRateJs(th)
            : regressiveIrRateJs(th, false);
        if (nextRate < p.irRatePct) {
          alerts.push({
            id: `rate_drop_${p.asset.id}_${th}`,
            kind: "rateDrop",
            title: `${p.asset.ticker || p.asset.name}: IR cai em ${daysLeft} dia(s)`,
            detail: `De ${p.irRatePct}% para ${nextRate}%.`,
            estimatedSavingsCents: 0,
          });
        }
        break;
      }
    }
  }

  return {
    asOfDateIso: effDate,
    monthYM,
    stocksSoldMonthCents,
    stocksExemptionRemainingCents,
    cryptoSoldMonthCents,
    cryptoExemptionRemainingCents,
    pgbl: {
      year,
      taxableIncomeCents,
      maxDeductible12PctCents,
      pgblContributedOwnCents: pgblOwn,
      pgblContributedCorpCents: pgblCorp,
      remainingGapCents,
      estimatedTaxSavingsCents,
      marginalIrRatePct: marginalRate,
    },
    alerts,
  };
}

export function computeIrpfAnnualReportJs(db, year, options = {}) {
  const profile = db?.taxProfile || {};
  const scope = String(options.businessScope || profile.businessScope || "ALL").toUpperCase();
  const accounts = Array.isArray(db?.accounts) ? db.accounts : [];
  const txs = Array.isArray(db?.txs) ? db.txs : [];
  const assets = Array.isArray(db?.investAssets) ? db.investAssets : [];
  const ops = Array.isArray(db?.investOps) ? db.investOps : [];
  const cats = Array.isArray(db?.cats) ? db.cats : [];

  const accById = new Map(accounts.map((a) => [a.id, a]));
  const catMap = new Map();
  for (const c of cats) {
    const p = c.parent ? String(c.parent).trim() : "";
    const n = c.name ? String(c.name).trim() : "";
    catMap.set(p ? `${p} › ${n}` : n, c);
  }

  const prevEnd = `${year - 1}-12-31`;
  const yearEnd = `${year}-12-31`;
  const yearPrefix = `${year}-`;

  const irpfAccounts = [];
  for (const acc of accounts) {
    if (acc.type === "Cartão de crédito" || acc.type === "Cartão") continue;
    if (!isAccountInScopeJs(acc, scope)) continue;
    let balPrev = Number(acc.opening) || 0;
    let balYear = Number(acc.opening) || 0;
    for (const tx of txs) {
      if (tx.acc !== acc.id || !tx.rec) continue;
      if (tx.date <= prevEnd) balPrev += Number(tx.amt) || 0;
      if (tx.date <= yearEnd) balYear += Number(tx.amt) || 0;
    }
    if (balPrev === 0 && balYear === 0) continue;
    const code = acc.type === "Poupança" ? "02" : acc.type === "Corrente" || acc.type === "Investimento" ? "01" : "99";
    irpfAccounts.push({
      accountId: acc.id,
      name: acc.name,
      type: acc.type,
      rfbGroup: "06",
      rfbCode: code,
      balancePrevYearCents: balPrev,
      balanceYearCents: balYear,
    });
  }

  const scopedAssets = assets.filter(
    (a) =>
      isAccountInScopeJs(accById.get(a.accountId), scope) &&
      !(a.assetClass === "pension" && String(a.pensionType || "VGBL").toUpperCase() === "PGBL")
  );
  const prevPortfolio = computePortfolioJs(
    scopedAssets,
    ops.filter((o) => !o.isEstimated && o.date <= prevEnd),
    db?.investIndicators || {},
    prevEnd
  );
  const yearPortfolio = computePortfolioJs(
    scopedAssets,
    ops.filter((o) => !o.isEstimated && o.date <= yearEnd),
    db?.investIndicators || {},
    yearEnd
  );
  const prevByAsset = new Map(prevPortfolio.positions.map((p) => [p.asset.id, p]));
  const yearByAsset = new Map(yearPortfolio.positions.map((p) => [p.asset.id, p]));

  const irpfAssets = [];
  for (const a of scopedAssets) {
    const pPrev = prevByAsset.get(a.id);
    const pYear = yearByAsset.get(a.id);
    const costPrev = pPrev?.hasOpenPosition ? pPrev.currentCostBasisCents : 0;
    const costYear = pYear?.hasOpenPosition ? pYear.currentCostBasisCents : 0;
    if (costPrev === 0 && costYear === 0) continue;
    irpfAssets.push({
      assetId: a.id,
      ticker: a.ticker || a.name,
      name: a.name,
      assetClass: a.assetClass,
      cnpj: a.cnpj || "",
      costPrevYearCents: costPrev,
      costYearCents: costYear,
    });
  }

  const annualTax = computeAnnualTaxJs(db, year, { businessScope: scope });

  const taxableIncomes = [];
  const exemptIncomes = [];
  const exclusiveIncomes = [];
  const deductiblePayments = [];
  const donations = [];

  for (const tx of txs) {
    if (!tx.rec || !String(tx.date || "").startsWith(yearPrefix)) continue;
    if (tx.xfer || tx.peer) continue;
    if (!isAccountInScopeJs(accById.get(tx.acc), scope)) continue;
    for (const s of getEffectiveSplitsJs(tx)) {
      const tag = effectiveIrpfTagJs(catMap.get(s.cat));
      const amt = Number(s.amt) || 0;
      if (amt > 0 && tag === "taxableIncome") {
        taxableIncomes.push({ sourceName: tx.payee || "Não informado", categoryLabel: s.cat, totalCents: amt });
      } else if (amt > 0 && tag === "exemptIncome") {
        exemptIncomes.push({ rfbCode: "09", sourceName: tx.payee || "Não informado", categoryLabel: s.cat, totalCents: amt });
      } else if (amt < 0 && ["health", "education", "alimony", "inss"].includes(tag)) {
        deductiblePayments.push({ tag, payee: tx.payee || "Não informado", categoryPath: s.cat, totalCents: Math.abs(amt) });
      } else if (amt < 0 && tag === "donation") {
        donations.push({ rfbCode: "80", payee: tx.payee || "Não informado", categoryPath: s.cat, totalCents: Math.abs(amt) });
      }
    }
  }

  // Replay cronológico para resgates de Renda Fixa, Tesouro, Fundos e VGBL
  const assetById = new Map(assets.map((a) => [a.id, a]));
  const rfStates = new Map();
  const sortedRfOps = ops
    .filter((o) => !o.isEstimated && String(o.date || "") <= yearEnd)
    .sort((a, b) => {
      const dc = String(a.date || "").localeCompare(String(b.date || ""));
      if (dc !== 0) return dc;
      return (Number(a.createdAt) || 0) - (Number(b.createdAt) || 0);
    });

  for (const op of sortedRfOps) {
    const asset = assetById.get(op.assetId);
    if (!asset) continue;
    if (!["fixedIncome", "tesouro", "fund", "pension"].includes(asset.assetClass)) continue;
    const acc = accById.get(op.accountId) || accById.get(asset.accountId);
    if (!isAccountInScopeJs(acc, scope)) continue;
    if (isForeignCustodyJs(asset, acc)) continue;

    const st = rfStates.get(asset.id) || { qty: 0, costCents: 0 };
    const qty = Number(op.quantity) || 0;
    const tot = Number(op.totalCents) || 0;
    const unit = Number(op.unitPriceCents) || 0;
    const fees = Number(op.feesCents) || 0;
    const tax = Number(op.taxCents) || 0;

    if (op.type === "buy" || op.type === "initialPosition") {
      if (qty <= 0) continue;
      const opCost = tot > 0 ? tot : Math.round(qty * unit) + fees;
      rfStates.set(asset.id, { qty: st.qty + qty, costCents: st.costCents + opCost });
    } else if (op.type === "amortization") {
      rfStates.set(asset.id, { qty: st.qty, costCents: Math.max(0, st.costCents - tot) });
    } else if (op.type === "comeCotas") {
      const newQty = Math.max(0, st.qty - qty);
      rfStates.set(asset.id, { qty: newQty, costCents: newQty <= 1e-8 ? 0 : st.costCents });
    } else if (op.type === "sell" && qty > 0) {
      const netProceeds = tot > 0 ? tot : Math.max(0, Math.round(qty * unit) - fees);
      const soldQty = Math.min(qty, st.qty);
      const costSold =
        st.qty > 1e-8 ? Math.round(st.costCents * (soldQty / st.qty)) : st.costCents;
      const remQty = Math.max(0, st.qty - qty);
      const remCost = Math.max(0, st.costCents - costSold);
      rfStates.set(
        asset.id,
        remQty <= 1e-8 ? { qty: 0, costCents: 0 } : { qty: remQty, costCents: remCost }
      );

      if (!String(op.date || "").startsWith(yearPrefix)) continue;
      const source = `${asset.ticker || asset.name} (${asset.name})`;
      const isExemptRf =
        ((asset.assetClass === "fixedIncome" || asset.assetClass === "tesouro") &&
          Boolean(asset.taxExempt)) ||
        (asset.assetClass === "fund" && asset.fundTaxRegime === "isento");

      if (isExemptRf) {
        const profit = netProceeds - costSold;
        if (profit > 0) {
          exemptIncomes.push({
            rfbCode: "12",
            sourceName: source,
            categoryLabel: "Rendimentos de LCI, LCA, CRI, CRA e Títulos Isentos",
            totalCents: profit,
          });
        }
      } else if (
        asset.assetClass !== "pension" ||
        String(asset.pensionType || "VGBL").toUpperCase() === "VGBL"
      ) {
        const netProfit = netProceeds - tax - costSold;
        if (netProfit > 0) {
          exclusiveIncomes.push({
            rfbCode: "06",
            sourceName: source,
            categoryLabel: "Rendimentos de Aplicações Financeiras (RF / Fundos / VGBL)",
            totalCents: netProfit,
            taxWithheldCents: tax,
          });
        }
      }
    }
  }

  return {
    year,
    businessScope: scope,
    accounts: irpfAccounts,
    assets: irpfAssets,
    taxableIncomes,
    exemptIncomes,
    exclusiveIncomes,
    deductiblePayments,
    donations,
    monthlyVariableIncome: annualTax.months,
    foreignSummary: annualTax.foreign,
  };
}
