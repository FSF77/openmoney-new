// Auto-extracted from functions/api/[[route]].js
export const SPLIT_CATEGORY_LABEL = "Múltiplas categorias";

export function getEffectiveSplitsJs(tx) {
  if (tx && Array.isArray(tx.splits) && tx.splits.length > 0) {
    return tx.splits.map((s) => ({
      cat: String(s.cat || "Outros").trim(),
      amt: Number(s.amt || 0),
      memo: s.memo ? String(s.memo).trim() : "",
    }));
  }
  return [
    {
      cat: String(tx?.cat || "Outros").trim(),
      amt: Number(tx?.amt || 0),
      memo: tx?.memo ? String(tx.memo).trim() : "",
    },
  ];
}

export function addMonthsYMJs(ym, delta) {
  const parts = String(ym || "").split("-");
  const y = Number(parts[0]) || new Date().getUTCFullYear();
  const m = Number(parts[1]) || 1;
  const total = y * 12 + (m - 1) + delta;
  const ny = Math.floor(total / 12);
  const nm = (total % 12) + 1;
  return `${String(ny).padStart(4, "0")}-${String(nm).padStart(2, "0")}`;
}

export function invKeyForJs(card, dateStr) {
  const parts = String(dateStr || "").split("-");
  if (parts.length !== 3) {
    return String(dateStr || "").slice(0, 7);
  }
  const y = Number(parts[0]) || new Date().getUTCFullYear();
  const m = Number(parts[1]) || 1;
  const d = Number(parts[2]) || 1;
  const closeDay = Number(card?.closeDay || 1);
  const dueDay = Number(card?.dueDay || 10);
  const k = `${String(y).padStart(4, "0")}-${String(m).padStart(2, "0")}`;
  const closeMonth = d > closeDay ? addMonthsYMJs(k, 1) : k;
  return dueDay <= closeDay ? addMonthsYMJs(closeMonth, 1) : closeMonth;
}

export function computeAccountBalancesJs(db, targetMonth) {
  const allAccounts = Array.isArray(db.accounts) ? db.accounts : [];
  const txs = Array.isArray(db.txs) ? db.txs : [];
  const endOfMonth = `${targetMonth}-31`;

  const realBalances = {};
  const predBalances = {};
  const cardAccounts = {};
  for (const acc of allAccounts) {
    const opening = Number(acc.opening || 0);
    realBalances[acc.id] = opening;
    predBalances[acc.id] = opening;
    if ((acc.type === "Cartão" || acc.card) && acc.card) {
      cardAccounts[acc.id] = acc;
    }
  }

  for (const tx of txs) {
    if (realBalances[tx.acc] === undefined) continue;
    const amt = Number(tx.amt || 0);

    // 1. Saldo Atual / Real (Conciliado): considera APENAS transações conciliadas (tx.rec === true)
    if (tx.rec === true) {
      realBalances[tx.acc] += amt;
    }

    // 2. Saldo Previsto no Mês: considera conciliadas + pendentes até o fim de targetMonth
    const cardAcc = cardAccounts[tx.acc];
    if (cardAcc) {
      if (tx.auto !== true || tx.rec === true) {
        const ik = tx.ik || tx.inv || invKeyForJs(cardAcc.card, tx.date);
        if (ik && ik <= targetMonth) {
          predBalances[tx.acc] += amt;
        }
      }
    } else {
      if (tx.rec === true || (tx.date && tx.date <= endOfMonth)) {
        predBalances[tx.acc] += amt;
      }
    }
  }

  return { realBalances, predBalances, allAccounts, txs };
}

export const INVEST_CLASS_LABELS_JS = {
  stock: "Ações",
  fii: "FIIs",
  etf: "ETFs",
  bdr: "BDRs",
  fixedIncome: "Renda Fixa",
  tesouro: "Tesouro Direto",
  pension: "Previdência",
  fund: "Fundos",
  crypto: "Criptomoedas",
  other: "Outros",
};

export const INVEST_OP_LABELS_JS = {
  buy: "Compra",
  sell: "Venda",
  dividend: "Dividendo",
  jcp: "JCP",
  fiiYield: "Rendimento",
  amortization: "Amortização",
  split: "Desdobramento",
  inplit: "Grupamento",
  bonus: "Bonificação",
  initialPosition: "Posição Inicial",
  comeCotas: "Come-cotas",
};

export function easterSundayJs(year) {
  const a = year % 19;
  const b = Math.floor(year / 100);
  const c = year % 100;
  const d = Math.floor(b / 4);
  const e = b % 4;
  const f = Math.floor((b + 8) / 25);
  const g = Math.floor((b - f + 1) / 3);
  const h = (19 * a + b - d - g + 15) % 30;
  const i = Math.floor(c / 4);
  const k = c % 4;
  const l = (32 + 2 * e + 2 * i - h - k) % 7;
  const m = Math.floor((a + 11 * h + 22 * l) / 451);
  const month = Math.floor((h + l - 7 * m + 114) / 31);
  const day = ((h + l - 7 * m + 114) % 31) + 1;
  return new Date(Date.UTC(year, month - 1, day));
}

export function anbimaHolidaysForYearJs(year) {
  const fmt = (dt) => dt.toISOString().slice(0, 10);
  const addDays = (dt, n) => new Date(dt.getTime() + n * 86400000);
  const easter = easterSundayJs(year);
  const set = new Set([
    `${year}-01-01`,
    `${year}-04-21`,
    `${year}-05-01`,
    `${year}-09-07`,
    `${year}-10-12`,
    `${year}-11-02`,
    `${year}-11-15`,
    `${year}-12-25`,
    fmt(addDays(easter, -48)),
    fmt(addDays(easter, -47)),
    fmt(addDays(easter, -2)),
    fmt(addDays(easter, 60)),
  ]);
  if (year >= 2024) set.add(`${year}-11-20`);
  return set;
}

export function isAnbimaBusinessDayJs(dt, cache) {
  const wd = dt.getUTCDay();
  if (wd === 0 || wd === 6) return false;
  const y = dt.getUTCFullYear();
  if (!cache.has(y)) cache.set(y, anbimaHolidaysForYearJs(y));
  return !cache.get(y).has(dt.toISOString().slice(0, 10));
}

export function businessDaysAnbimaJs(startIso, endIso, cache) {
  const s = new Date(`${startIso}T00:00:00Z`);
  const e = new Date(`${endIso}T00:00:00Z`);
  if (Number.isNaN(s.getTime()) || Number.isNaN(e.getTime()) || s >= e) return 0;
  let count = 0;
  for (let t = s.getTime(); t < e.getTime(); t += 86400000) {
    if (isAnbimaBusinessDayJs(new Date(t), cache)) count++;
  }
  return count;
}

export function regressiveIrRateJs(daysHeld, taxExempt) {
  if (taxExempt) return 0;
  if (daysHeld <= 180) return 22.5;
  if (daysHeld <= 360) return 20.0;
  if (daysHeld <= 720) return 17.5;
  return 15.0;
}

export function pensionRegressiveIrRateJs(daysHeld) {
  if (daysHeld <= 730) return 35.0;
  if (daysHeld <= 1460) return 30.0;
  if (daysHeld <= 2190) return 25.0;
  if (daysHeld <= 2920) return 20.0;
  if (daysHeld <= 3650) return 15.0;
  return 10.0;
}

export function pensionIrRateJs(daysHeld, taxRegime) {
  if (String(taxRegime || "regressivo").trim().toLowerCase() === "progressivo") {
    return 15.0;
  }
  return pensionRegressiveIrRateJs(daysHeld);
}

const IOF_TABLE_JS = [
  96, 93, 90, 86, 83, 80, 76, 73, 70, 66,
  63, 60, 56, 53, 50, 46, 43, 40, 36, 33,
  30, 26, 23, 20, 16, 13, 10, 6, 3,
];

export function iofRegressiveRateJs(daysHeld) {
  if (daysHeld <= 0 || daysHeld >= 30) return 0.0;
  return IOF_TABLE_JS[daysHeld - 1];
}

export function fundIrRateJs(daysHeld, taxRegime) {
  switch (String(taxRegime || "longoPrazo").trim()) {
    case "isento":
      return 0.0;
    case "acoes":
      return 15.0;
    case "curtoPrazo":
      return daysHeld <= 180 ? 22.5 : 20.0;
    default:
      return regressiveIrRateJs(daysHeld, false);
  }
}

export function computePortfolioJs(db, { accountFilterId = null, asOfIsoOverride = null } = {}) {
  const assets = Array.isArray(db.investAssets) ? db.investAssets : [];
  const allOps = Array.isArray(db.investOps) ? db.investOps : [];
  const ind = db.investIndicators || {
    cdiAnnual: 11.15,
    selicAnnual: 11.25,
    ipca12m: 4.5,
    cdiDailySeries: {},
  };
  const cdiSeries = ind.cdiDailySeries || {};
  const rates = db.rates || {};
  const baseCur = db.baseCurrency || "BRL";
  const brNow = new Date(Date.now() - 3 * 3600 * 1000);
  const asOfIso = asOfIsoOverride || brNow.toISOString().slice(0, 10);
  const holidayCache = new Map();

  const conv = (cents, cur) => {
    const c = String(cur || baseCur).toUpperCase();
    const b = String(baseCur).toUpperCase();
    if (c === b) return cents;
    const fromRate = c === "BRL" ? 1 : Number(rates[c]?.rate || rates[c] || 1);
    const toRate = b === "BRL" ? 1 : Number(rates[b]?.rate || rates[b] || 1);
    if (!fromRate || !toRate) return cents;
    return Math.round((cents * fromRate) / toRate);
  };

  const opsByAsset = new Map();
  const assetsWithAnyOp = new Set();
  for (const op of allOps) {
    assetsWithAnyOp.add(op.assetId);
    if (accountFilterId && op.accountId !== accountFilterId) continue;
    if (!opsByAsset.has(op.assetId)) opsByAsset.set(op.assetId, []);
    opsByAsset.get(op.assetId).push(op);
  }

  const positions = [];
  let totalCost = 0;
  let totalGross = 0;
  let totalTax = 0;
  let totalNet = 0;
  let totalRealized = 0;
  let totalDivs = 0;
  const byClass = {};
  const byAccount = {};

  for (const asset of assets) {
    const ops = [...(opsByAsset.get(asset.id) || [])].sort((a, b) => {
      const dc = String(a.date || "").localeCompare(String(b.date || ""));
      return dc !== 0 ? dc : Number(a.createdAt || 0) - Number(b.createdAt || 0);
    });
    if (accountFilterId) {
      const isEmptyOwned = !assetsWithAnyOp.has(asset.id) && asset.accountId === accountFilterId;
      if (ops.length === 0 && !isEmptyOwned) continue;
    }

    let currentQty = 0;
    let currentCost = 0;
    let avgBuy = 0;
    let totalSoldQty = 0;
    let totalSoldNet = 0;
    let avgSell = 0;
    let realizedPnl = 0;
    let totalDivsAsset = 0;
    const rfLots = [];
    const isFixed = asset.assetClass === "fixedIncome" || asset.assetClass === "tesouro";
    const isPension = asset.assetClass === "pension";
    const isFund = asset.assetClass === "fund";

    for (const op of ops) {
      const qty = Number(op.quantity || 0);
      const unit = Number(op.unitPriceCents || 0);
      const fees = Number(op.feesCents || 0);
      const tax = Number(op.taxCents || 0);
      const tot = Number(op.totalCents || 0);
      switch (op.type) {
        case "buy":
        case "initialPosition": {
          if (qty <= 0) break;
          const opCost = tot > 0 ? tot : Math.round(qty * unit) + fees;
          currentQty += qty;
          currentCost += opCost;
          if (currentQty > 1e-8) avgBuy = Math.round(currentCost / currentQty);
          if (isFixed || isPension || isFund) rfLots.push({ date: op.date || asOfIso, costCents: opCost });
          break;
        }
        case "sell": {
          if (qty <= 0) break;
          const netProc = tot > 0 ? tot : Math.max(0, Math.round(qty * unit) - fees);
          const soldQty = Math.min(qty, currentQty);
          const costSold =
            currentQty > 1e-8
              ? Math.round(currentCost * (soldQty / currentQty))
              : currentCost;
          realizedPnl += netProc - tax - costSold;
          currentQty = Math.max(0, currentQty - soldQty);
          currentCost = Math.max(0, currentCost - costSold);
          totalSoldQty += qty;
          totalSoldNet += netProc;
          if (totalSoldQty > 1e-8) avgSell = Math.round(totalSoldNet / totalSoldQty);
          if (currentQty <= 1e-8) {
            currentQty = 0;
            currentCost = 0;
            rfLots.length = 0;
          } else {
            avgBuy = Math.round(currentCost / currentQty);
            if ((isFixed || isPension || isFund) && rfLots.length > 0) {
              let rem = costSold;
              while (rem > 0 && rfLots.length > 0) {
                if (rfLots[0].costCents <= rem) {
                  rem -= rfLots[0].costCents;
                  rfLots.shift();
                } else {
                  rfLots[0].costCents -= rem;
                  rem = 0;
                }
              }
            }
          }
          break;
        }
        case "amortization":
          currentCost = Math.max(0, currentCost - tot);
          if (currentQty > 1e-8) avgBuy = Math.round(currentCost / currentQty);
          break;
        case "dividend":
        case "jcp":
        case "fiiYield":
          if (!op.isEstimated) totalDivsAsset += tot;
          break;
        case "split":
          if (qty > 0 && currentQty > 1e-8) {
            currentQty *= qty;
            avgBuy = Math.round(currentCost / currentQty);
          }
          break;
        case "inplit":
          if (qty > 0 && currentQty > 1e-8) {
            currentQty /= qty;
            avgBuy = Math.round(currentCost / currentQty);
          }
          break;
        case "bonus":
          if (qty > 0) {
            currentQty += qty;
            currentCost += tot;
            if (currentQty > 1e-8) avgBuy = Math.round(currentCost / currentQty);
          }
          break;
        case "comeCotas":
          if (qty > 0) {
            currentQty = Math.max(0, currentQty - qty);
            if (currentQty <= 1e-8) {
              currentQty = 0;
              currentCost = 0;
              rfLots.length = 0;
            } else {
              avgBuy = Math.round(currentCost / currentQty);
            }
          }
          break;
      }
    }

    let unitPrice = asset.currentPriceCents != null ? Number(asset.currentPriceCents) : avgBuy;
    let grossVal = 0;
    let estTax = 0;
    let daysHeld = 0;
    let irRate = 0;

    if (currentQty > 1e-8) {
      if (isFixed) {
        const oldestIso = rfLots.length > 0 ? rfLots[0].date : (ops[0]?.date || asOfIso);
        const useUnitPrice =
          (asset.manualPrice && asset.currentPriceCents != null) ||
          (asset.currentPriceCents != null && !asset.manualPrice && asset.assetClass === "tesouro");

        if (useUnitPrice) {
          unitPrice = Number(asset.currentPriceCents);
          grossVal = Math.round(currentQty * unitPrice);
        }

        const idx = asset.indexer || "cdi";
        const rPct = Number(asset.ratePct ?? (idx === "cdi" ? 100 : idx === "prefixado" ? 10 : 0));
        let annual = 0;
        if (idx === "cdi") annual = (Number(ind.cdiAnnual || 11.15) / 100) * (rPct / 100);
        else if (idx === "selic") annual = (Number(ind.selicAnnual || 11.25) + rPct) / 100;
        else if (idx === "ipca") annual = (1 + Number(ind.ipca12m || 4.5) / 100) * (1 + rPct / 100) - 1;
        else annual = rPct / 100;

        const calcFactor = (lotIso) => {
          if (idx === "cdi" && Object.keys(cdiSeries).length > 0) {
            const s = new Date(`${lotIso}T00:00:00Z`);
            const e = new Date(`${asOfIso}T00:00:00Z`);
            if (s >= e) return 1;
            const pct = rPct / 100;
            const fallback = Math.pow(1 + Math.max(-0.99, annual), 1 / 252);
            let fac = 1;
            for (let t = s.getTime(); t < e.getTime(); t += 86400000) {
              const dt = new Date(t);
              const iso = dt.toISOString().slice(0, 10);
              if (cdiSeries[iso] != null) {
                fac *= 1 + (Number(cdiSeries[iso]) / 100) * pct;
              } else if (isAnbimaBusinessDayJs(dt, holidayCache)) {
                fac *= fallback;
              }
            }
            return fac;
          }
          const bd = businessDaysAnbimaJs(lotIso, asOfIso, holidayCache);
          return Math.pow(1 + Math.max(-0.99, annual), bd / 252);
        };

        if (rfLots.length > 0) {
          const totalLotCost = rfLots.reduce((s, l) => s + l.costCents, 0);
          let sumGross = 0;
          let sumTax = 0;
          let sumProfit = 0;
          let oldestDays = 0;
          const d2 = new Date(`${asOfIso}T00:00:00Z`);
          for (const lot of rfLots) {
            const d1 = new Date(`${lot.date}T00:00:00Z`);
            const lotDays = Math.max(0, Math.floor((d2.getTime() - d1.getTime()) / 86400000));
            if (lotDays > oldestDays) oldestDays = lotDays;
            let lotGross = 0;
            if (useUnitPrice) {
              const share =
                totalLotCost > 0 ? lot.costCents / totalLotCost : 1 / rfLots.length;
              lotGross = grossVal * share;
            } else {
              lotGross = lot.costCents * calcFactor(lot.date);
              sumGross += lotGross;
            }
            const lotProfit = Math.max(0, lotGross - lot.costCents);
            if (lotProfit > 0) {
              const lotRate = regressiveIrRateJs(lotDays, Boolean(asset.taxExempt));
              sumTax += lotProfit * (lotRate / 100);
              sumProfit += lotProfit;
            }
          }
          if (!useUnitPrice) {
            grossVal = Math.round(sumGross);
            unitPrice = Math.round(grossVal / currentQty);
          }
          daysHeld = oldestDays;
          estTax = Math.round(sumTax);
          irRate =
            sumProfit > 0
              ? Math.round((sumTax / sumProfit) * 10000) / 100
              : regressiveIrRateJs(oldestDays, Boolean(asset.taxExempt));
        } else {
          const d1 = new Date(`${oldestIso}T00:00:00Z`);
          const d2 = new Date(`${asOfIso}T00:00:00Z`);
          daysHeld = Math.max(0, Math.floor((d2.getTime() - d1.getTime()) / 86400000));
          irRate = regressiveIrRateJs(daysHeld, Boolean(asset.taxExempt));
          if (!useUnitPrice) {
            grossVal = Math.round(currentCost * calcFactor(oldestIso));
            unitPrice = Math.round(grossVal / currentQty);
          }
          const grossProfit = grossVal - currentCost;
          if (grossProfit > 0 && irRate > 0) {
            estTax = Math.round(grossProfit * (irRate / 100));
          }
        }
      } else if (isPension) {
        grossVal = asset.currentPriceCents != null ? Number(asset.currentPriceCents) : currentCost;
        unitPrice = currentQty > 1e-8 ? Math.round(grossVal / currentQty) : grossVal;
        const isPgbl = String(asset.pensionType || "VGBL").trim().toUpperCase() === "PGBL";
        const d2 = new Date(`${asOfIso}T00:00:00Z`);
        if (rfLots.length > 0) {
          const totalLotCost = rfLots.reduce((s, l) => s + l.costCents, 0);
          let taxSum = 0;
          let totalBase = 0;
          let oldestDays = 0;
          for (const lot of rfLots) {
            const d1 = new Date(`${lot.date}T00:00:00Z`);
            const lotDays = Math.max(0, Math.floor((d2.getTime() - d1.getTime()) / 86400000));
            if (lotDays > oldestDays) oldestDays = lotDays;
            const share = totalLotCost > 0 ? lot.costCents / totalLotCost : 1 / rfLots.length;
            const lotGross = grossVal * share;
            const lotBase = isPgbl ? lotGross : Math.max(0, lotGross - lot.costCents);
            const rate = pensionIrRateJs(lotDays, asset.pensionTaxRegime);
            totalBase += lotBase;
            taxSum += lotBase * (rate / 100);
          }
          daysHeld = oldestDays;
          estTax = Math.round(taxSum);
          irRate = totalBase > 0 ? (taxSum / totalBase) * 100 : pensionIrRateJs(oldestDays, asset.pensionTaxRegime);
        } else {
          const oldestIso = ops[0]?.date || asOfIso;
          const d1 = new Date(`${oldestIso}T00:00:00Z`);
          daysHeld = Math.max(0, Math.floor((d2.getTime() - d1.getTime()) / 86400000));
          irRate = pensionIrRateJs(daysHeld, asset.pensionTaxRegime);
          const taxBase = isPgbl ? grossVal : Math.max(0, grossVal - currentCost);
          if (taxBase > 0 && irRate > 0) estTax = Math.round(taxBase * (irRate / 100));
        }
      } else if (isFund) {
        const effQuota = asset.quotaValue != null
          ? Number(asset.quotaValue)
          : ((asset.currentPriceCents != null ? Number(asset.currentPriceCents) : avgBuy) / 100);
        unitPrice = Math.round(effQuota * 100);
        grossVal = Math.round(currentQty * effQuota * 100);
        const d2 = new Date(`${asOfIso}T00:00:00Z`);
        if (rfLots.length > 0) {
          const totalLotCost = rfLots.reduce((s, l) => s + l.costCents, 0);
          let taxSum = 0;
          let totalProfit = 0;
          let oldestDays = 0;
          for (const lot of rfLots) {
            const d1 = new Date(`${lot.date}T00:00:00Z`);
            const lotDays = Math.max(0, Math.floor((d2.getTime() - d1.getTime()) / 86400000));
            if (lotDays > oldestDays) oldestDays = lotDays;
            const share = totalLotCost > 0 ? lot.costCents / totalLotCost : 1 / rfLots.length;
            const lotGross = grossVal * share;
            const lotProfit = Math.max(0, lotGross - lot.costCents);
            const lotIof = lotProfit * (iofRegressiveRateJs(lotDays) / 100);
            const lotIr = (lotProfit - lotIof) * (fundIrRateJs(lotDays, asset.fundTaxRegime) / 100);
            totalProfit += lotProfit;
            taxSum += lotIof + lotIr;
          }
          daysHeld = oldestDays;
          estTax = Math.round(taxSum);
          irRate = totalProfit > 0 ? (taxSum / totalProfit) * 100 : fundIrRateJs(oldestDays, asset.fundTaxRegime);
        } else {
          const oldestIso = ops[0]?.date || asOfIso;
          const d1 = new Date(`${oldestIso}T00:00:00Z`);
          daysHeld = Math.max(0, Math.floor((d2.getTime() - d1.getTime()) / 86400000));
          const lotProfit = Math.max(0, grossVal - currentCost);
          const lotIof = lotProfit * (iofRegressiveRateJs(daysHeld) / 100);
          irRate = fundIrRateJs(daysHeld, asset.fundTaxRegime);
          const lotIr = (lotProfit - lotIof) * (irRate / 100);
          estTax = Math.round(lotIof + lotIr);
        }
      } else {
        grossVal = Math.round(currentQty * unitPrice);
      }
    }

    const netVal = grossVal - estTax;
    const unrealizedPnl = currentQty > 1e-8 ? grossVal - currentCost : 0;
    const unrealizedPct = currentCost > 0 ? (unrealizedPnl / currentCost) * 100 : 0;
    const yocPct = currentCost > 0 ? (totalDivsAsset / currentCost) * 100 : 0;

    positions.push({
      asset,
      hasOpenPosition: currentQty > 1e-8,
      currentQty,
      currentCostBasisCents: currentCost,
      avgBuyPriceCents: avgBuy,
      avgSellPriceCents: avgSell,
      currentUnitPriceCents: unitPrice,
      currentGrossValueCents: grossVal,
      estimatedTaxCents: estTax,
      currentNetValueCents: netVal,
      unrealizedPnlCents: unrealizedPnl,
      unrealizedPnlPct: unrealizedPct,
      realizedPnlCents: realizedPnl,
      totalDividendsCents: totalDivsAsset,
      yieldOnCostPct: yocPct,
      daysHeld,
      irRatePct: irRate,
    });

    const cur = asset.currency || baseCur;
    const grossConv = conv(grossVal, cur);
    totalCost += conv(currentCost, cur);
    totalGross += grossConv;
    totalTax += conv(estTax, cur);
    totalNet += conv(netVal, cur);
    totalRealized += conv(realizedPnl, cur);
    totalDivs += conv(totalDivsAsset, cur);

    if (currentQty > 1e-8) {
      byClass[asset.assetClass] = (byClass[asset.assetClass] || 0) + grossConv;
      const accKey = accountFilterId || asset.accountId || "outros";
      byAccount[accKey] = (byAccount[accKey] || 0) + grossConv;
    }
  }

  positions.sort((a, b) => {
    if (a.hasOpenPosition !== b.hasOpenPosition) return a.hasOpenPosition ? -1 : 1;
    return b.currentGrossValueCents - a.currentGrossValueCents;
  });

  const totalUnrealized = totalGross - totalCost;
  const totalUnrealizedPct = totalCost > 0 ? (totalUnrealized / totalCost) * 100 : 0;
  return {
    positions,
    totalCostBasisCents: totalCost,
    totalMarketValueGrossCents: totalGross,
    totalEstimatedTaxCents: totalTax,
    totalMarketValueNetCents: totalNet,
    totalUnrealizedPnlCents: totalUnrealized,
    totalUnrealizedPnlPct: totalUnrealizedPct,
    totalRealizedPnlCents: totalRealized,
    totalDividendsCents: totalDivs,
    byClass,
    byAccount,
    asOfIso,
  };
}

