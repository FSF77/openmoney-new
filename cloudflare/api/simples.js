import { getEffectiveSplitsJs, isAnbimaBusinessDayJs } from "./finance.js";

export const SUBLIMIT_CENTS_JS = 360000000; // R$ 3.600.000,00
export const SIMPLES_LIMIT_CENTS_JS = 480000000; // R$ 4.800.000,00

export const ANEXO_3_BRACKETS_JS = [
  { bracket: 1, minRbt12Cents: 0, maxRbt12Cents: 18000000, nominalRatePct: 6.0, deductionCents: 0 },
  { bracket: 2, minRbt12Cents: 18000001, maxRbt12Cents: 36000000, nominalRatePct: 11.2, deductionCents: 936000 },
  { bracket: 3, minRbt12Cents: 36000001, maxRbt12Cents: 72000000, nominalRatePct: 13.5, deductionCents: 1764000 },
  { bracket: 4, minRbt12Cents: 72000001, maxRbt12Cents: 180000000, nominalRatePct: 16.0, deductionCents: 3564000 },
  { bracket: 5, minRbt12Cents: 180000001, maxRbt12Cents: 360000000, nominalRatePct: 21.0, deductionCents: 12564000 },
  { bracket: 6, minRbt12Cents: 360000001, maxRbt12Cents: 480000000, nominalRatePct: 33.0, deductionCents: 64800000 },
];

export const ANEXO_5_BRACKETS_JS = [
  { bracket: 1, minRbt12Cents: 0, maxRbt12Cents: 18000000, nominalRatePct: 15.5, deductionCents: 0 },
  { bracket: 2, minRbt12Cents: 18000001, maxRbt12Cents: 36000000, nominalRatePct: 18.0, deductionCents: 450000 },
  { bracket: 3, minRbt12Cents: 36000001, maxRbt12Cents: 72000000, nominalRatePct: 19.5, deductionCents: 990000 },
  { bracket: 4, minRbt12Cents: 72000001, maxRbt12Cents: 180000000, nominalRatePct: 20.5, deductionCents: 1710000 },
  { bracket: 5, minRbt12Cents: 180000001, maxRbt12Cents: 360000000, nominalRatePct: 23.0, deductionCents: 6210000 },
  { bracket: 6, minRbt12Cents: 360000001, maxRbt12Cents: 480000000, nominalRatePct: 30.5, deductionCents: 54000000 },
];

export function addMonthsYMJs(ym, deltaMonths) {
  const parts = String(ym || "").split("-");
  const y = Number(parts[0]) || new Date().getUTCFullYear();
  const m = Number(parts[1]) || 1;
  const totalMonths = y * 12 + (m - 1) + deltaMonths;
  const newY = Math.floor(totalMonths / 12);
  const newM = (totalMonths % 12) + 1;
  return `${String(newY).padStart(4, "0")}-${String(newM).padStart(2, "0")}`;
}

function monthsBetweenYMJs(fromYM, toYM) {
  const p1 = String(fromYM || "").split("-");
  const p2 = String(toYM || "").split("-");
  if (p1.length < 2 || p2.length < 2) return 999;
  return (Number(p2[0]) - Number(p1[0])) * 12 + (Number(p2[1]) - Number(p1[1]));
}

export function dasDueDateForMonthJs(monthYM) {
  const nextYM = addMonthsYMJs(monthYM, 1);
  const parts = nextYM.split("-");
  const y = Number(parts[0]) || new Date().getUTCFullYear();
  const m = Number(parts[1]) || 1;
  let dt = new Date(Date.UTC(y, m - 1, 20));
  const cache = new Map();
  while (!isAnbimaBusinessDayJs(dt, cache)) {
    dt = new Date(dt.getTime() + 86400000);
  }
  return dt.toISOString().slice(0, 10);
}

export function findSimplesBracketJs(table, rbt12Cents) {
  const rbt = Math.max(0, Number(rbt12Cents || 0));
  for (const b of table) {
    if (rbt <= b.maxRbt12Cents) return b;
  }
  return table[table.length - 1];
}

export function computeSimplesEffectiveRateJs(table, rbt12Cents) {
  const b = findSimplesBracketJs(table, rbt12Cents);
  if (rbt12Cents <= 0 || b.deductionCents === 0) {
    return b.nominalRatePct / 100.0;
  }
  const rate = ((rbt12Cents * (b.nominalRatePct / 100.0)) - b.deductionCents) / rbt12Cents;
  return Math.max(0.0, rate);
}

function monthRevenueForJs(db, ym) {
  const invs = Array.isArray(db?.pjInvoices) ? db.pjInvoices : [];
  const active = invs.filter((i) => i && !i.canceled && i.competenceYM === ym);
  if (active.length > 0) {
    const sum = active.reduce((s, i) => s + Math.max(0, Number(i.amountCents ?? i.grossAmountCents ?? 0)), 0);
    return { revenueCents: sum, fromInvoices: true };
  }
  const hist = db?.pjProfile?.monthlyHistory?.[ym]?.grossRevenueCents || 0;
  return { revenueCents: Math.max(0, Number(hist)), fromInvoices: false };
}

function monthPayrollForJs(db, ym) {
  const pays = Array.isArray(db?.pjPayrolls) ? db.pjPayrolls : [];
  const found = pays.find((p) => p && p.monthYM === ym);
  if (found) {
    const sum =
      Math.max(0, Number(found.proLaboreGrossCents || 0)) +
      Math.max(0, Number(found.salariesGrossCents || 0)) +
      Math.max(0, Number(found.fgtsAndCppCents || 0));
    return { payrollCents: sum, fromRecord: true };
  }
  const hist = db?.pjProfile?.monthlyHistory?.[ym]?.payrollGrossCents || 0;
  return { payrollCents: Math.max(0, Number(hist)), fromRecord: false };
}

export function isLag2027WindowJs(monthYM) {
  return String(monthYM || "").trim() >= "2027-01";
}

export function windowOffsetsForMonthJs(monthYM) {
  return isLag2027WindowJs(monthYM)
    ? { startOffset: -13, endOffset: -2 }
    : { startOffset: -12, endOffset: -1 };
}

export function computePjSimplesMonthJs(db, monthYM, todayIso = null) {
  const today = todayIso || new Date(Date.now() - 3 * 3600 * 1000).toISOString().slice(0, 10);
  const profile = db?.pjProfile || {};
  const txs = Array.isArray(db?.txs) ? db.txs : [];
  const txById = new Map(txs.map((t) => [t.id, t]));

  const usesLag2027Window = isLag2027WindowJs(monthYM);
  const { startOffset, endOffset } = windowOffsetsForMonthJs(monthYM);
  const window12Months = [];
  let rawRbt12Cents = 0;
  let fs12Cents = 0;
  for (let offset = startOffset; offset <= endOffset; offset++) {
    const ym = addMonthsYMJs(monthYM, offset);
    const rev = monthRevenueForJs(db, ym);
    const pay = monthPayrollForJs(db, ym);
    rawRbt12Cents += rev.revenueCents;
    fs12Cents += pay.payrollCents;
    window12Months.push({
      monthYM: ym,
      revenueCents: rev.revenueCents,
      payrollCents: pay.payrollCents,
      revenueFromInvoices: rev.fromInvoices,
      payrollFromRecords: pay.fromRecord,
    });
  }

  const invs = (Array.isArray(db?.pjInvoices) ? db.pjInvoices : [])
    .filter((i) => i && i.competenceYM === monthYM)
    .sort((a, b) => String(a.issueDate || "").localeCompare(String(b.issueDate || "")));

  let revAnexo3Cents = 0;
  let revAnexo5FatorRCents = 0;
  let revAnexo5PureCents = 0;
  let cashReceivedForInvoicesCents = 0;
  let pendingReceivablesCents = 0;

  const activeInvs = invs.filter((i) => !i.canceled);
  if (activeInvs.length > 0) {
    for (const inv of activeInvs) {
      const amt = Math.max(0, Number(inv.amountCents ?? inv.grossAmountCents ?? 0));
      const mode = String(inv.annexMode || "anexo3");
      if (mode === "anexo5FatorR") revAnexo5FatorRCents += amt;
      else if (mode === "anexo5Pure") revAnexo5PureCents += amt;
      else revAnexo3Cents += amt;

      let reconciled = 0;
      for (const tid of Array.isArray(inv.linkedTxIds) ? inv.linkedTxIds : []) {
        const tx = txById.get(tid);
        if (tx && Number(tx.amt || 0) > 0 && tx.rec === true) {
          reconciled += Number(tx.amt || 0);
        }
      }
      cashReceivedForInvoicesCents += reconciled;
      pendingReceivablesCents += Math.max(0, amt - reconciled);
    }
  } else {
    const histRev = Math.max(0, Number(profile?.monthlyHistory?.[monthYM]?.grossRevenueCents || 0));
    if (histRev > 0) {
      const defMode = String(profile.defaultAnnexMode || "anexo3");
      if (defMode === "anexo5FatorR") revAnexo5FatorRCents = histRev;
      else if (defMode === "anexo5Pure") revAnexo5PureCents = histRev;
      else revAnexo3Cents = histRev;
    }
  }

  const totalMonthRevenueCents = revAnexo3Cents + revAnexo5FatorRCents + revAnexo5PureCents;
  const currentMonthPayrollCents = monthPayrollForJs(db, monthYM).payrollCents;

  let effectiveRbt12Cents = rawRbt12Cents;
  let isProportionalized = false;
  let isStartupFixedFatorR = false;
  if (profile.openingDate && String(profile.openingDate).length >= 7) {
    const openingYM = String(profile.openingDate).slice(0, 7);
    const activeMonthsPrior = monthsBetweenYMJs(openingYM, monthYM);
    if (usesLag2027Window) {
      if (activeMonthsPrior === 0 || activeMonthsPrior === 1) {
        isStartupFixedFatorR = true;
        if (activeMonthsPrior === 0) {
          effectiveRbt12Cents = totalMonthRevFallback(totalMonthRevenueCents) * 12;
        } else {
          const openingMonthRev = monthRevenueForJs(db, openingYM).revenueCents;
          effectiveRbt12Cents = (openingMonthRev > 0 ? openingMonthRev : totalMonthRevFallback(totalMonthRevenueCents)) * 12;
        }
        isProportionalized = true;
      } else if (activeMonthsPrior >= 2 && activeMonthsPrior <= 12) {
        const activeMonthsInWindow = activeMonthsPrior - 1;
        const sumOpening = window12Months
          .filter((w) => w.monthYM >= openingYM)
          .reduce((s, w) => s + w.revenueCents, 0);
        effectiveRbt12Cents = Math.round((sumOpening / activeMonthsInWindow) * 12);
        isProportionalized = true;
      }
    } else if (activeMonthsPrior === 0) {
      effectiveRbt12Cents = totalMonthRevFallback(totalMonthRevenueCents) * 12;
      isProportionalized = true;
    } else if (activeMonthsPrior > 0 && activeMonthsPrior < 12) {
      const sumOpening = window12Months
        .filter((w) => w.monthYM >= openingYM)
        .reduce((s, w) => s + w.revenueCents, 0);
      effectiveRbt12Cents = Math.round((sumOpening / activeMonthsPrior) * 12);
      isProportionalized = true;
    }
  }

  const fatorR = isStartupFixedFatorR
    ? 0.28
    : effectiveRbt12Cents > 0
      ? fs12Cents / effectiveRbt12Cents
      : (fs12Cents > 0 ? 1.0 : 0.0);
  const qualifiesFatorR = isStartupFixedFatorR
    ? true
    : effectiveRbt12Cents > 0
      ? fs12Cents * 100 >= effectiveRbt12Cents * 28
      : fs12Cents > 0;

  const anexo3Bracket = findSimplesBracketJs(ANEXO_3_BRACKETS_JS, effectiveRbt12Cents);
  const anexo5Bracket = findSimplesBracketJs(ANEXO_5_BRACKETS_JS, effectiveRbt12Cents);
  const anexo3EffectiveRate = computeSimplesEffectiveRateJs(ANEXO_3_BRACKETS_JS, effectiveRbt12Cents);
  const anexo5EffectiveRate = computeSimplesEffectiveRateJs(ANEXO_5_BRACKETS_JS, effectiveRbt12Cents);

  const dasAnexo3Cents = Math.round(revAnexo3Cents * anexo3EffectiveRate);
  const dasAnexo5FatorRCents = Math.round(
    revAnexo5FatorRCents * (qualifiesFatorR ? anexo3EffectiveRate : anexo5EffectiveRate)
  );
  const dasAnexo5PureCents = Math.round(revAnexo5PureCents * anexo5EffectiveRate);
  const totalDasCents = dasAnexo3Cents + dasAnexo5FatorRCents + dasAnexo5PureCents;

  const dueDate = dasDueDateForMonthJs(monthYM);
  const dasRec = (Array.isArray(db?.pjDasRecords) ? db.pjDasRecords : []).find(
    (d) => d && d.monthYM === monthYM
  ) || null;
  let dasStatus = "pending";
  if (dasRec && dasRec.paidDate) dasStatus = "paid";
  else if (totalMonthRevenueCents <= 0 && totalDasCents <= 0) dasStatus = "noRevenue";
  else if (dueDate < today) dasStatus = "overdue";

  const nextYM = addMonthsYMJs(monthYM, 1);
  const nextMonthYM = isLag2027WindowJs(nextYM) ? addMonthsYMJs(monthYM, 2) : nextYM;
  let prior11Rev = 0;
  let prior11Pay = 0;
  for (let offset = -11; offset <= -1; offset++) {
    const ym = addMonthsYMJs(monthYM, offset);
    prior11Rev += monthRevenueForJs(db, ym).revenueCents;
    prior11Pay += monthPayrollForJs(db, ym).payrollCents;
  }
  const nextRbt12Cents = prior11Rev + totalMonthRevenueCents;
  const requiredTotalFs12Cents = nextRbt12Cents > 0 ? Math.floor((nextRbt12Cents * 28 + 99) / 100) : 0;
  const recommendedPayrollInCurrentMonthCents = Math.max(0, requiredTotalFs12Cents - prior11Pay);
  const additionalPayrollNeededCents = Math.max(0, recommendedPayrollInCurrentMonthCents - currentMonthPayrollCents);

  return {
    monthYM,
    usesLag2027Window,
    window12Months,
    rawRbt12Cents,
    effectiveRbt12Cents,
    isProportionalized,
    fs12Cents,
    fatorR,
    qualifiesFatorR,
    anexo3Bracket,
    anexo5Bracket,
    anexo3EffectiveRate,
    anexo5EffectiveRate,
    revenueAnexo3Cents: revAnexo3Cents,
    revenueAnexo5FatorRCents: revAnexo5FatorRCents,
    revenueAnexo5PureCents: revAnexo5PureCents,
    totalMonthRevenueCents,
    currentMonthPayrollCents,
    dasAnexo3Cents,
    dasAnexo5FatorRCents,
    dasAnexo5PureCents,
    totalDasCents,
    dueDate,
    dasRecord: dasRec,
    dasStatus,
    invoiceCount: activeInvs.length,
    cashReceivedForInvoicesCents,
    pendingReceivablesCents,
    exceededSublimit: effectiveRbt12Cents > SUBLIMIT_CENTS_JS,
    exceededSimplesLimit: effectiveRbt12Cents > SIMPLES_LIMIT_CENTS_JS,
    nextMonthSimulation: {
      nextMonthYM,
      nextRbt12Cents,
      prior11PayrollCents: prior11Pay,
      currentMonthPayrollCents,
      requiredTotalFs12Cents,
      recommendedPayrollInCurrentMonthCents,
      additionalPayrollNeededCents,
    },
  };
}

function totalMonthRevFallback(v) {
  return Math.max(0, Number(v || 0));
}

export function computePjSimplesYearJs(db, year, todayIso = null) {
  const months = [];
  let annualGrossRevenueCents = 0;
  let annualCashReceivedFromInvoicesCents = 0;
  let annualPayrollCents = 0;
  let annualDasCalculatedCents = 0;
  let annualDasPaidCents = 0;

  for (let m = 1; m <= 12; m++) {
    const ym = `${year}-${String(m).padStart(2, "0")}`;
    const s = computePjSimplesMonthJs(db, ym, todayIso);
    months.push(s);
    annualGrossRevenueCents += s.totalMonthRevenueCents;
    annualCashReceivedFromInvoicesCents += s.cashReceivedForInvoicesCents;
    annualPayrollCents += s.currentMonthPayrollCents;
    annualDasCalculatedCents += s.totalDasCents;
    if (s.dasRecord && s.dasRecord.paidDate) {
      annualDasPaidCents += Math.max(0, Number(s.dasRecord.paidAmountCents || 0));
    }
  }

  return {
    year,
    months,
    annualGrossRevenueCents,
    annualCashReceivedFromInvoicesCents,
    annualPayrollCents,
    annualDasCalculatedCents,
    annualDasPaidCents,
  };
}

export const PROFIT_MONTHLY_EXEMPT_LIMIT_CENTS_JS = 5000000;

function stripDiacriticsJs(value) {
  return String(value || "")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "");
}

function isTransferTransactionJs(t) {
  if (!t) return true;
  if (t.auto === true || t.xfer != null) return true;
  const trimmed = String(t.cat || "").trim();
  if (!trimmed) return false;
  if (trimmed.startsWith("xfer:")) return true;
  const norm = stripDiacriticsJs(trimmed).toLowerCase();
  if (
    norm.startsWith("transferencia") ||
    norm.startsWith("transf:") ||
    norm.startsWith("transf.") ||
    norm === "transf"
  ) {
    return true;
  }
  const parts = trimmed.split(/[›:/]/);
  if (parts.length > 0) {
    const firstNorm = stripDiacriticsJs(parts[0].trim()).toLowerCase();
    if (
      firstNorm === "transferencia" ||
      firstNorm === "transf" ||
      firstNorm === "transfer"
    ) {
      return true;
    }
  }
  return false;
}

export function computePjProfitSummaryJs(db, year, selectedMonthYM) {
  const yearPrefix = `${year}-`;
  const yearSummary = computePjSimplesYearJs(db, year);
  const profile = db?.pjProfile || {};
  const profitCat = String(profile.defaultProfitDistributionCategory || "Distribuição de Lucros").trim();
  const billingCat = String(profile.defaultBillingCategory || "Outras Rendas › Prestação de Serviços").trim();
  const proLaboreCat = String(profile.defaultProLaboreCategory || "Pró-labore").trim();
  const dasCat = String(profile.defaultDasCategory || "Impostos e Taxas").trim();
  const inssCat = String(profile.defaultInssCategory || "Impostos e Taxas").trim();
  const irrfCat = String(profile.defaultIrrfCategory || profile.defaultInssCategory || "Impostos e Taxas").trim();

  const invoiceLinkedTxIds = new Set();
  for (const inv of Array.isArray(db?.pjInvoices) ? db.pjInvoices : []) {
    for (const tid of Array.isArray(inv?.linkedTxIds) ? inv.linkedTxIds : []) {
      if (tid) invoiceLinkedTxIds.add(tid);
    }
  }

  const excludedTxIds = new Set();
  for (const d of Array.isArray(db?.pjDasRecords) ? db.pjDasRecords : []) {
    if (d?.linkedTxId) excludedTxIds.add(d.linkedTxId);
  }
  for (const p of Array.isArray(db?.pjPayrolls) ? db.pjPayrolls : []) {
    if (p?.proLaboreTxId) excludedTxIds.add(p.proLaboreTxId);
    if (p?.inssTxId) excludedTxIds.add(p.inssTxId);
    if (p?.irrfTxId) excludedTxIds.add(p.irrfTxId);
    for (const tid of Array.isArray(p?.linkedTxIds) ? p.linkedTxIds : []) {
      if (tid) excludedTxIds.add(tid);
    }
  }
  for (const l of Array.isArray(db?.pjProfitDistributions) ? db.pjProfitDistributions : []) {
    if (l?.linkedTxId) excludedTxIds.add(l.linkedTxId);
  }

  let monthTotalDistributedCents = 0;
  let yearTotalDistributedCents = 0;
  let yearAnticipationsCents = 0;
  let yearClosedProfitsCents = 0;
  const monthByPartnerCents = {};
  const yearByPartnerCents = {};
  const monthlyDistributedCents = {};

  for (const rec of Array.isArray(db?.pjProfitDistributions) ? db.pjProfitDistributions : []) {
    if (!rec) continue;
    const pDate = String(rec.paymentDate || "").trim();
    const pYM = pDate.length >= 7 ? pDate.slice(0, 7) : String(rec.competenceYM || "");
    const partner = String(rec.partnerName || "").trim() || "Sócio";
    const amt = Math.max(0, Number(rec.amountCents || 0));
    if (pYM.startsWith(yearPrefix)) {
      yearTotalDistributedCents += amt;
      if (rec.isAnticipation !== false) yearAnticipationsCents += amt;
      else yearClosedProfitsCents += amt;
      yearByPartnerCents[partner] = (yearByPartnerCents[partner] || 0) + amt;
      monthlyDistributedCents[pYM] = (monthlyDistributedCents[pYM] || 0) + amt;
    }
    if (pYM === selectedMonthYM) {
      monthTotalDistributedCents += amt;
      monthByPartnerCents[partner] = (monthByPartnerCents[partner] || 0) + amt;
    }
  }

  const exceededMonthly50kPartners = Object.entries(monthByPartnerCents)
    .filter(([, val]) => val > PROFIT_MONTHLY_EXEMPT_LIMIT_CENTS_JS)
    .map(([name]) => name)
    .sort();

  let estimatedOperatingExpensesCents = 0;
  let otherFinancialIncomeCents = 0;
  for (const t of Array.isArray(db?.txs) ? db.txs : []) {
    if (!t || isTransferTransactionJs(t)) continue;
    if (!String(t.date || "").startsWith(yearPrefix)) continue;
    const lowerText = `${t.payee || ""} ${t.memo || ""}`.toLowerCase();
    for (const s of getEffectiveSplitsJs(t)) {
      const amt = Number(s.amt || 0);
      if (amt > 0) {
        if (!invoiceLinkedTxIds.has(t.id) && (!billingCat || s.cat !== billingCat)) {
          otherFinancialIncomeCents += amt;
        }
        continue;
      }
      if (amt >= 0) continue;
      if (excludedTxIds.has(t.id)) continue;
      if (profitCat && s.cat === profitCat) continue;
      if (proLaboreCat && s.cat === proLaboreCat) continue;
      if (dasCat && s.cat === dasCat) {
        if (dasCat !== "Impostos e Taxas" ||
            lowerText.includes("das") ||
            lowerText.includes("simples") ||
            lowerText.includes("pgdas")) {
          continue;
        }
      }
      if (inssCat && s.cat === inssCat) {
        if (inssCat !== "Impostos e Taxas" ||
            lowerText.includes("inss") ||
            lowerText.includes("gps") ||
            lowerText.includes("irrf") ||
            lowerText.includes("pro-labore") ||
            lowerText.includes("pró-labore") ||
            lowerText.includes("darf")) {
          continue;
        }
      }
      if (irrfCat && s.cat === irrfCat) {
        if (irrfCat !== "Impostos e Taxas" ||
            lowerText.includes("irrf") ||
            lowerText.includes("darf") ||
            lowerText.includes("pro-labore") ||
            lowerText.includes("pró-labore")) {
          continue;
        }
      }
      estimatedOperatingExpensesCents += Math.abs(amt);
    }
  }

  let annualDasEffectiveCents = 0;
  for (const m of yearSummary.months) {
    annualDasEffectiveCents += m.dasRecord?.paidDate
      ? Math.max(0, Number(m.dasRecord.paidAmountCents || 0))
      : m.totalDasCents;
  }

  const estimatedNetProfitCents =
    yearSummary.annualGrossRevenueCents +
    otherFinancialIncomeCents -
    annualDasEffectiveCents -
    yearSummary.annualPayrollCents -
    estimatedOperatingExpensesCents;
  const estimatedAvailableMarginCents = estimatedNetProfitCents - yearTotalDistributedCents;
  const presumed32ProfitLimitCents = Math.max(
    0,
    Math.round(yearSummary.annualGrossRevenueCents * 0.32) - annualDasEffectiveCents
  );

  return {
    year,
    selectedMonthYM,
    monthTotalDistributedCents,
    yearTotalDistributedCents,
    yearAnticipationsCents,
    yearClosedProfitsCents,
    monthByPartnerCents,
    yearByPartnerCents,
    exceededMonthly50kPartners,
    estimatedOperatingExpensesCents,
    estimatedNetProfitCents,
    estimatedAvailableMarginCents,
    presumed32ProfitLimitCents,
    monthlyDistributedCents,
  };
}
