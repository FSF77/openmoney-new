import 'dart:math';
import '../models/openmoney_models.dart';
import 'investment_engine.dart';

class _AssetLotState {
  double qty = 0.0;
  int costBasisCents = 0;

  int get avgPriceCents =>
      qty > 1e-8 ? (costBasisCents / qty).round() : 0;
}

class _MutableSaleEvent {
  final String monthYM;
  final TaxSaleDetail detail;
  final bool isStockBr;

  _MutableSaleEvent({
    required this.monthYM,
    required this.detail,
    required this.isStockBr,
  });
}

class TaxDarfEngine {
  static const int stockMonthlyExemptionCents = 2000000; // R$ 20.000,00
  static const int cryptoMonthlyExemptionCents = 3500000; // R$ 35.000,00
  static const int minDarfCents = 1000; // R$ 10,00

  static bool isAccountInScope(Account? acc, String businessScope) {
    if (businessScope.toUpperCase() == 'ALL') return true;
    if (acc == null) return true;
    return !acc.isPjAccount;
  }

  static bool _isRvDayTradeEligible(
    InvestAsset asset, {
    required bool accountIsForeign,
  }) {
    if (asset.effectiveIsForeignCustody(accountIsForeign: accountIsForeign)) {
      return false;
    }
    return asset.assetClass == InvestAssetClass.stock ||
        asset.assetClass == InvestAssetClass.fii ||
        asset.assetClass == InvestAssetClass.etf ||
        asset.assetClass == InvestAssetClass.bdr ||
        asset.assetClass == InvestAssetClass.crypto;
  }

  static TaxPoolKind _poolForAsset(
    InvestAsset asset, {
    required bool accountIsForeign,
    required bool isDayTrade,
  }) {
    if (asset.effectiveIsForeignCustody(accountIsForeign: accountIsForeign)) {
      return TaxPoolKind.foreign;
    }
    if (asset.assetClass == InvestAssetClass.crypto) {
      return TaxPoolKind.cryptoNational;
    }
    if (asset.assetClass == InvestAssetClass.fii) {
      return TaxPoolKind.fii;
    }
    if (isDayTrade) {
      return TaxPoolKind.dayTrade;
    }
    return TaxPoolKind.commonSwing;
  }

  /// Último dia útil bancário (ANBIMA) do mês seguinte à competência YYYY-MM.
  static String darfDueDateForMonth(String monthYM) {
    final parts = monthYM.split('-');
    final y = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 1) : 1;
    final nextMonth = m == 12 ? 1 : m + 1;
    final nextYear = m == 12 ? y + 1 : y;
    var day = DateTime(nextYear, nextMonth + 1, 0); // último dia do mês seguinte
    while (!InvestmentEngine.isAnbimaBusinessDay(day)) {
      day = day.subtract(const Duration(days: 1));
    }
    return isoFromDate(day);
  }

  /// Alíquota progressiva de GCAP para Cripto Nacional quando vendas > R$ 35k.
  static double gcapRatePct(int taxableProfitCents) {
    if (taxableProfitCents <= 0) return 0.0;
    if (taxableProfitCents <= 500000000) return 15.0; // até R$ 5M
    if (taxableProfitCents <= 1000000000) return 17.5; // até R$ 10M
    if (taxableProfitCents <= 3000000000) return 20.0; // até R$ 30M
    return 22.5;
  }

  static ({
    List<MonthlyTaxSummary> months,
    IrpfForeignAnnualSummary foreign,
  }) computeYear({
    required Database db,
    required int year,
    String? businessScope,
  }) {
    final profile = db.taxProfile ?? TaxProfile();
    final scope = (businessScope ?? profile.businessScope).toUpperCase();
    final accById = {for (final a in db.accounts) a.id: a};
    final assetById = {for (final a in db.investAssets) a.id: a};

    final maxDate = '$year-12-31';

    // Filtra operações dentro do escopo até 31/12/year
    final ops = db.investOps.where((op) {
      if (op.isEstimated) return false;
      if (op.date.compareTo(maxDate) > 0) return false;
      final asset = assetById[op.assetId];
      if (asset == null) return false;
      final acc = accById[op.accountId] ?? accById[asset.accountId];
      return isAccountInScope(acc, scope);
    }).toList()
      ..sort((a, b) {
        final dc = a.date.compareTo(b.date);
        if (dc != 0) return dc;
        return a.createdAt.compareTo(b.createdAt);
      });

    // Estado de custódia por ativo
    final lotStates = <String, _AssetLotState>{};
    final saleEvents = <_MutableSaleEvent>[];

    // Dividendos e imposto retido no exterior no ano selecionado
    int foreignDividendsYearCents = 0;
    int foreignTaxPaidYearCents = 0;

    // Agrupamento por dia (date) para detectar Day Trade automaticamente
    int idx = 0;
    while (idx < ops.length) {
      final currentDate = ops[idx].date;
      int endIdx = idx;
      while (endIdx < ops.length && ops[endIdx].date == currentDate) {
        endIdx++;
      }
      final dayOps = ops.sublist(idx, endIdx);
      idx = endIdx;

      // Agrupa por (assetId, accountId) dentro do mesmo dia
      final Map<String, List<InvestOperation>> byAssetAcc = {};
      for (final op in dayOps) {
        final k = '${op.assetId}::${op.accountId}';
        (byAssetAcc[k] ??= []).add(op);
      }

      for (final group in byAssetAcc.values) {
        final first = group.first;
        final asset = assetById[first.assetId]!;
        final acc = accById[first.accountId] ?? accById[asset.accountId];
        final isForeignAcc = acc?.isForeignCustody == true;
        final isForeign =
            asset.effectiveIsForeignCustody(accountIsForeign: isForeignAcc);
        final state = lotStates.putIfAbsent(asset.id, () => _AssetLotState());

        final buys = group
            .where((o) =>
                o.type == InvestOpType.buy &&
                o.quantity > 0 &&
                !o.isDayTrade)
            .toList();
        final sells = group
            .where((o) => o.type == InvestOpType.sell && o.quantity > 0)
            .toList();

        final canAutoDt =
            _isRvDayTradeEligible(asset, accountIsForeign: isForeignAcc) &&
                asset.assetClass != InvestAssetClass.fii &&
                asset.assetClass != InvestAssetClass.crypto;

        final double totalDayBuyQty =
            buys.fold<double>(0.0, (s, o) => s + o.quantity);
        final int totalDayBuyCostCents = buys.fold<int>(
          0,
          (s, o) =>
              s +
              (o.totalCents > 0
                  ? o.totalCents
                  : ((o.quantity * o.unitPriceCents).round() + o.feesCents)),
        );
        final double totalDaySellQty =
            sells.where((o) => !o.isDayTrade).fold<double>(
                  0.0,
                  (s, o) => s + o.quantity,
                );

        final double autoDtQty =
            (canAutoDt && totalDayBuyQty > 1e-8 && totalDaySellQty > 1e-8)
                ? min(totalDayBuyQty, totalDaySellQty)
                : 0.0;

        if (autoDtQty > 1e-8) {
          // 1) Processa parcela casada de Day Trade no dia
          final int dtCostCents =
              (totalDayBuyCostCents * (autoDtQty / totalDayBuyQty)).round();
          final int totalDaySellNetCents = sells
              .where((o) => !o.isDayTrade)
              .fold<int>(
                  0,
                  (s, o) =>
                      s +
                      (o.totalCents > 0
                          ? o.totalCents
                          : max(
                              0,
                              (o.quantity * o.unitPriceCents).round() -
                                  o.feesCents)));
          final int totalDaySellGrossCents = sells
              .where((o) => !o.isDayTrade)
              .fold<int>(
                  0, (s, o) => s + (o.quantity * o.unitPriceCents).round());
          final int totalDayIrrfCents = sells
              .where((o) => !o.isDayTrade)
              .fold<int>(0, (s, o) => s + o.irrfCents);

          final dtNetProceeds =
              (totalDaySellNetCents * (autoDtQty / totalDaySellQty)).round();
          final dtGrossProceeds =
              (totalDaySellGrossCents * (autoDtQty / totalDaySellQty)).round();
          final dtIrrf =
              (totalDayIrrfCents * (autoDtQty / totalDaySellQty)).round();

          saleEvents.add(_MutableSaleEvent(
            monthYM: currentDate.substring(0, 7),
            isStockBr: false,
            detail: TaxSaleDetail(
              opId: sells.first.id,
              date: currentDate,
              assetId: asset.id,
              ticker: asset.displayCode,
              assetName: asset.name,
              assetClass: asset.assetClass,
              accountId: first.accountId,
              pool: TaxPoolKind.dayTrade,
              quantity: autoDtQty,
              grossProceedsCents: dtGrossProceeds,
              netProceedsCents: dtNetProceeds,
              costBasisCents: dtCostCents,
              pnlCents: dtNetProceeds - dtCostCents,
              irrfCents: dtIrrf,
              isDayTrade: true,
              isExempt: false,
            ),
          ));

          // Excedente de compra vai para custódia normal
          final remBuyQty = totalDayBuyQty - autoDtQty;
          if (remBuyQty > 1e-8) {
            final remBuyCost = totalDayBuyCostCents - dtCostCents;
            state.qty += remBuyQty;
            state.costBasisCents += remBuyCost;
          }

          // Excedente de venda vai para Swing Trade usando custo médio da custódia
          final remSellQty = totalDaySellQty - autoDtQty;
          if (remSellQty > 1e-8) {
            final remNetProceeds = totalDaySellNetCents - dtNetProceeds;
            final remGrossProceeds = totalDaySellGrossCents - dtGrossProceeds;
            final remIrrf = totalDayIrrfCents - dtIrrf;
            final soldQty = min(remSellQty, state.qty);
            final costSold = state.qty > 1e-8
                ? (state.costBasisCents * (soldQty / state.qty)).round()
                : state.costBasisCents;
            final rateMultiplier =
                asset.currency != 'BRL' && !isForeign ? 1.0 : 1.0;
            final pool = _poolForAsset(
              asset,
              accountIsForeign: isForeignAcc,
              isDayTrade: false,
            );
            saleEvents.add(_MutableSaleEvent(
              monthYM: currentDate.substring(0, 7),
              isStockBr:
                  asset.assetClass == InvestAssetClass.stock && !isForeign,
              detail: TaxSaleDetail(
                opId: sells.last.id,
                date: currentDate,
                assetId: asset.id,
                ticker: asset.displayCode,
                assetName: asset.name,
                assetClass: asset.assetClass,
                accountId: first.accountId,
                pool: pool,
                quantity: remSellQty,
                grossProceedsCents: (remGrossProceeds * rateMultiplier).round(),
                netProceedsCents: (remNetProceeds * rateMultiplier).round(),
                costBasisCents: costSold,
                pnlCents: remNetProceeds - costSold,
                irrfCents: remIrrf,
                isDayTrade: false,
                isExempt: false,
              ),
            ));
            state.qty = max(0.0, state.qty - remSellQty);
            state.costBasisCents = max(0, state.costBasisCents - costSold);
            if (state.qty <= 1e-8) {
              state.qty = 0.0;
              state.costBasisCents = 0;
            }
          }

          // Processa demais operações do grupo (dividendos, splits, vendas marcadas manualmente etc.)
          for (final op in group) {
            if ((op.type == InvestOpType.buy || op.type == InvestOpType.sell) &&
                !op.isDayTrade) {
              continue;
            }
            _applySingleNonMatchedOp(
              op: op,
              asset: asset,
              state: state,
              isForeign: isForeign,
              isForeignAcc: isForeignAcc,
              year: year,
              saleEvents: saleEvents,
              onForeignIncome: (div, tax) {
                foreignDividendsYearCents += div;
                foreignTaxPaidYearCents += tax;
              },
            );
          }
        } else {
          // Sem Day Trade automático casado neste dia/ativo/conta: processa na ordem
          for (final op in group) {
            _applySingleNonMatchedOp(
              op: op,
              asset: asset,
              state: state,
              isForeign: isForeign,
              isForeignAcc: isForeignAcc,
              year: year,
              saleEvents: saleEvents,
              onForeignIncome: (div, tax) {
                foreignDividendsYearCents += div;
                foreignTaxPaidYearCents += tax;
              },
            );
          }
        }
      }
    }

    // Consolidação mês a mês desde o primeiro mês com evento (ou Janeiro do ano) até Dezembro do ano
    final eventsByMonth = <String, List<_MutableSaleEvent>>{};
    for (final ev in saleEvents) {
      (eventsByMonth[ev.monthYM] ??= []).add(ev);
    }

    final allMonths = <String>{
      ...eventsByMonth.keys,
      for (int m = 1; m <= 12; m++) '$year-${pad2(m)}',
    }.toList()
      ..sort();

    int lossCommon = profile.initialLossCommonCents;
    int lossDayTrade = profile.initialLossDayTradeCents;
    int lossFii = profile.initialLossFiiCents;
    int lossForeign = profile.initialLossForeignCents;

    int darf6015Carry = 0;
    int darf4600Carry = 0;

    // Acumulado anual de exterior para cada ano encontrado
    final Map<int, ({int gains, int losses, int taxPaid})> foreignByYear = {};

    final darfsByMonth = <String, List<TaxDarfRecord>>{};
    for (final d in db.taxDarfs) {
      (darfsByMonth[d.monthYM] ??= []).add(d);
    }

    final resultMonths = <MonthlyTaxSummary>[];

    for (final ym in allMonths) {
      final evs = eventsByMonth[ym] ?? const <_MutableSaleEvent>[];
      final evYear = int.tryParse(ym.substring(0, 4)) ?? year;

      // 1. Common Swing (Ações BR + ETFs + BDRs)
      final commonEvs =
          evs.where((e) => e.detail.pool == TaxPoolKind.commonSwing).toList();
      final stockBrEvs = commonEvs.where((e) => e.isStockBr).toList();
      final otherCommonEvs = commonEvs.where((e) => !e.isStockBr).toList();

      final int stockBrGross =
          stockBrEvs.fold<int>(0, (s, e) => s + e.detail.grossProceedsCents);
      final int stockBrPnl =
          stockBrEvs.fold<int>(0, (s, e) => s + e.detail.pnlCents);
      final int otherCommonGross =
          otherCommonEvs.fold<int>(0, (s, e) => s + e.detail.grossProceedsCents);
      final int otherCommonPnl =
          otherCommonEvs.fold<int>(0, (s, e) => s + e.detail.pnlCents);

      final bool isStockBrExempt =
          stockBrEvs.isNotEmpty && stockBrGross <= stockMonthlyExemptionCents;

      int commonExemptProfit = 0;
      int commonTaxableInputPnl = otherCommonPnl;
      if (isStockBrExempt) {
        if (stockBrPnl > 0) {
          commonExemptProfit = stockBrPnl;
        } else {
          // Prejuízo em ações no mês isento ainda pode compor prejuízo acumulado
          commonTaxableInputPnl += stockBrPnl;
        }
      } else {
        commonTaxableInputPnl += stockBrPnl;
      }

      final int commonIrrf =
          commonEvs.fold<int>(0, (s, e) => s + e.detail.irrfCents);
      final commonRes = _settlePool(
        pool: TaxPoolKind.commonSwing,
        grossSalesCents: stockBrGross + otherCommonGross,
        realizedPnlCents: stockBrPnl + otherCommonPnl,
        taxableInputPnlCents: commonTaxableInputPnl,
        exemptProfitCents: commonExemptProfit,
        lossCarryInCents: lossCommon,
        ratePct: 15.0,
        irrfCents: commonIrrf,
        isExemptMonth: isStockBrExempt && commonTaxableInputPnl <= 0,
        exemptionLimitCents: stockMonthlyExemptionCents,
      );
      lossCommon = commonRes.lossCarryOutCents;

      // 2. Day Trade
      final dtEvs =
          evs.where((e) => e.detail.pool == TaxPoolKind.dayTrade).toList();
      final int dtGross =
          dtEvs.fold<int>(0, (s, e) => s + e.detail.grossProceedsCents);
      final int dtPnl = dtEvs.fold<int>(0, (s, e) => s + e.detail.pnlCents);
      final int dtIrrf = dtEvs.fold<int>(0, (s, e) => s + e.detail.irrfCents);
      final dtRes = _settlePool(
        pool: TaxPoolKind.dayTrade,
        grossSalesCents: dtGross,
        realizedPnlCents: dtPnl,
        taxableInputPnlCents: dtPnl,
        exemptProfitCents: 0,
        lossCarryInCents: lossDayTrade,
        ratePct: 20.0,
        irrfCents: dtIrrf,
        isExemptMonth: false,
        exemptionLimitCents: 0,
      );
      lossDayTrade = dtRes.lossCarryOutCents;

      // 3. FIIs / FIAGROs
      final fiiEvs =
          evs.where((e) => e.detail.pool == TaxPoolKind.fii).toList();
      final int fiiGross =
          fiiEvs.fold<int>(0, (s, e) => s + e.detail.grossProceedsCents);
      final int fiiPnl = fiiEvs.fold<int>(0, (s, e) => s + e.detail.pnlCents);
      final int fiiIrrf = fiiEvs.fold<int>(0, (s, e) => s + e.detail.irrfCents);
      final fiiRes = _settlePool(
        pool: TaxPoolKind.fii,
        grossSalesCents: fiiGross,
        realizedPnlCents: fiiPnl,
        taxableInputPnlCents: fiiPnl,
        exemptProfitCents: 0,
        lossCarryInCents: lossFii,
        ratePct: 20.0,
        irrfCents: fiiIrrf,
        isExemptMonth: false,
        exemptionLimitCents: 0,
      );
      lossFii = fiiRes.lossCarryOutCents;

      // 4. Cripto Nacional (DARF 4600)
      final cryptoEvs =
          evs.where((e) => e.detail.pool == TaxPoolKind.cryptoNational).toList();
      final int cryptoGross =
          cryptoEvs.fold<int>(0, (s, e) => s + e.detail.grossProceedsCents);
      final int cryptoPnl =
          cryptoEvs.fold<int>(0, (s, e) => s + e.detail.pnlCents);
      final bool isCryptoExempt =
          cryptoEvs.isNotEmpty && cryptoGross <= cryptoMonthlyExemptionCents;
      final int cryptoExemptProfit =
          (isCryptoExempt && cryptoPnl > 0) ? cryptoPnl : 0;
      final int cryptoTaxableBase =
          (!isCryptoExempt && cryptoPnl > 0) ? cryptoPnl : 0;
      final double cryptoRate = gcapRatePct(cryptoTaxableBase);
      final int cryptoTax =
          (cryptoTaxableBase * (cryptoRate / 100.0)).round();
      final cryptoRes = TaxPoolMonthResult(
        pool: TaxPoolKind.cryptoNational,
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
        exemptionLimitCents: cryptoMonthlyExemptionCents,
      );

      // 5. Exterior (apenas registro mensal informativo; tributação anual)
      final foreignEvs =
          evs.where((e) => e.detail.pool == TaxPoolKind.foreign).toList();
      final int foreignGross =
          foreignEvs.fold<int>(0, (s, e) => s + e.detail.grossProceedsCents);
      final int foreignPnl =
          foreignEvs.fold<int>(0, (s, e) => s + e.detail.pnlCents);
      final int foreignTax =
          foreignEvs.fold<int>(0, (s, e) => s + e.detail.irrfCents);
      if (foreignPnl != 0 || foreignTax != 0) {
        final prev = foreignByYear[evYear] ?? (gains: 0, losses: 0, taxPaid: 0);
        foreignByYear[evYear] = (
          gains: prev.gains + (foreignPnl > 0 ? foreignPnl : 0),
          losses: prev.losses + (foreignPnl < 0 ? foreignPnl.abs() : 0),
          taxPaid: prev.taxPaid + foreignTax,
        );
      }
      final foreignRes = TaxPoolMonthResult(
        pool: TaxPoolKind.foreign,
        grossSalesCents: foreignGross,
        realizedPnlCents: foreignPnl,
        exemptProfitCents: 0,
        lossCarryInCents: 0,
        lossCompensatedCents: 0,
        taxableBaseCents: 0,
        irRatePct: 15.0,
        grossTaxCents: 0,
        irrfCents: foreignTax,
        netTaxCents: 0,
        lossCarryOutCents: 0,
        isExemptMonth: false,
        exemptionLimitCents: 0,
      );

      // Consolida DARF 6015 (Bolsa/FIIs) com regra < R$ 10,00
      final int d6015Computed =
          commonRes.netTaxCents + dtRes.netTaxCents + fiiRes.netTaxCents;
      final int d6015CarryIn = darf6015Carry;
      final int d6015Total = d6015Computed + d6015CarryIn;
      final int d6015Payable;
      final int d6015CarryOut;
      if (d6015Total > 0 && d6015Total < minDarfCents) {
        d6015Payable = 0;
        d6015CarryOut = d6015Total;
      } else {
        d6015Payable = d6015Total;
        d6015CarryOut = 0;
      }
      darf6015Carry = d6015CarryOut;

      // Consolida DARF 4600 (Cripto) com regra < R$ 10,00
      final int d4600Computed = cryptoRes.netTaxCents;
      final int d4600CarryIn = darf4600Carry;
      final int d4600Total = d4600Computed + d4600CarryIn;
      final int d4600Payable;
      final int d4600CarryOut;
      if (d4600Total > 0 && d4600Total < minDarfCents) {
        d4600Payable = 0;
        d4600CarryOut = d4600Total;
      } else {
        d4600Payable = d4600Total;
        d4600CarryOut = 0;
      }
      darf4600Carry = d4600CarryOut;

      if (evYear == year) {
        final dueDate = darfDueDateForMonth(ym);
        final paid = darfsByMonth[ym] ?? const <TaxDarfRecord>[];
        final totalPayable = d6015Payable + d4600Payable;
        final totalPaid = paid.fold<int>(0, (s, r) => s + r.amountCents);

        final MonthlyTaxStatus status;
        if (totalPayable > 0 && totalPaid >= totalPayable) {
          status = MonthlyTaxStatus.paid;
        } else if (totalPayable > 0) {
          status = MonthlyTaxStatus.due;
        } else if (d6015CarryOut > 0 || d4600CarryOut > 0) {
          status = MonthlyTaxStatus.accumulated;
        } else if (commonRes.realizedPnlCents < 0 ||
            dtRes.realizedPnlCents < 0 ||
            fiiRes.realizedPnlCents < 0 ||
            cryptoRes.realizedPnlCents < 0) {
          status = MonthlyTaxStatus.loss;
        } else {
          status = MonthlyTaxStatus.exempt;
        }

        // Marca quais vendas de ações BR saíram isentas
        final details = evs.map((e) {
          if (e.isStockBr && isStockBrExempt && e.detail.pnlCents > 0) {
            return TaxSaleDetail(
              opId: e.detail.opId,
              date: e.detail.date,
              assetId: e.detail.assetId,
              ticker: e.detail.ticker,
              assetName: e.detail.assetName,
              assetClass: e.detail.assetClass,
              accountId: e.detail.accountId,
              pool: e.detail.pool,
              quantity: e.detail.quantity,
              grossProceedsCents: e.detail.grossProceedsCents,
              netProceedsCents: e.detail.netProceedsCents,
              costBasisCents: e.detail.costBasisCents,
              pnlCents: e.detail.pnlCents,
              irrfCents: e.detail.irrfCents,
              isDayTrade: e.detail.isDayTrade,
              isExempt: true,
            );
          }
          if (e.detail.pool == TaxPoolKind.cryptoNational &&
              isCryptoExempt &&
              e.detail.pnlCents > 0) {
            return TaxSaleDetail(
              opId: e.detail.opId,
              date: e.detail.date,
              assetId: e.detail.assetId,
              ticker: e.detail.ticker,
              assetName: e.detail.assetName,
              assetClass: e.detail.assetClass,
              accountId: e.detail.accountId,
              pool: e.detail.pool,
              quantity: e.detail.quantity,
              grossProceedsCents: e.detail.grossProceedsCents,
              netProceedsCents: e.detail.netProceedsCents,
              costBasisCents: e.detail.costBasisCents,
              pnlCents: e.detail.pnlCents,
              irrfCents: e.detail.irrfCents,
              isDayTrade: e.detail.isDayTrade,
              isExempt: true,
            );
          }
          return e.detail;
        }).toList();

        resultMonths.add(MonthlyTaxSummary(
          monthYM: ym,
          pools: {
            TaxPoolKind.commonSwing: commonRes,
            TaxPoolKind.dayTrade: dtRes,
            TaxPoolKind.fii: fiiRes,
            TaxPoolKind.cryptoNational: cryptoRes,
            TaxPoolKind.foreign: foreignRes,
          },
          sales: details,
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
          paidRecords: paid,
          status: status,
        ));
      }
    }

    // Consolidação Anual Exterior (Lei 14.754/2023)
    int curForeignLossCarry = lossForeign;
    IrpfForeignAnnualSummary? yearForeignSummary;
    final sortedYears = foreignByYear.keys.toList()..sort();
    if (!sortedYears.contains(year)) {
      sortedYears.add(year);
      sortedYears.sort();
    }
    for (final y in sortedYears) {
      final fy = foreignByYear[y] ?? (gains: 0, losses: 0, taxPaid: 0);
      final divs = (y == year) ? foreignDividendsYearCents : 0;
      final taxPaid = (y == year) ? foreignTaxPaidYearCents : fy.taxPaid;
      final netResult = (fy.gains + divs) - fy.losses;
      final carryIn = curForeignLossCarry;
      int taxableBase = 0;
      int carryOut = 0;
      if (netResult > 0) {
        final comp = min(netResult, carryIn);
        taxableBase = netResult - comp;
        carryOut = carryIn - comp;
      } else {
        carryOut = carryIn + netResult.abs();
      }
      final tax15 = (taxableBase * 0.15).round();
      final taxDue = max(0, tax15 - taxPaid);
      curForeignLossCarry = carryOut;
      if (y == year) {
        yearForeignSummary = IrpfForeignAnnualSummary(
          year: year,
          totalGainsCents: fy.gains,
          totalLossesCents: fy.losses,
          dividendsCents: divs,
          foreignTaxPaidCents: taxPaid,
          lossCarryInCents: carryIn,
          taxableBaseCents: taxableBase,
          taxDue15PctCents: taxDue,
          lossCarryOutCents: carryOut,
        );
      }
    }

    return (
      months: resultMonths,
      foreign: yearForeignSummary ??
          IrpfForeignAnnualSummary(
            year: year,
            totalGainsCents: 0,
            totalLossesCents: 0,
            dividendsCents: foreignDividendsYearCents,
            foreignTaxPaidCents: foreignTaxPaidYearCents,
            lossCarryInCents: curForeignLossCarry,
            taxableBaseCents: 0,
            taxDue15PctCents: 0,
            lossCarryOutCents: curForeignLossCarry,
          ),
    );
  }

  static MonthlyTaxSummary computeMonth({
    required Database db,
    required String monthYM,
    String? businessScope,
  }) {
    final year = int.tryParse(monthYM.split('-').first) ?? DateTime.now().year;
    final res = computeYear(
      db: db,
      year: year,
      businessScope: businessScope,
    );
    return res.months.firstWhere(
      (m) => m.monthYM == monthYM,
      orElse: () => res.months.first,
    );
  }

  static void _applySingleNonMatchedOp({
    required InvestOperation op,
    required InvestAsset asset,
    required _AssetLotState state,
    required bool isForeign,
    required bool isForeignAcc,
    required int year,
    required List<_MutableSaleEvent> saleEvents,
    required void Function(int divCents, int taxCents) onForeignIncome,
  }) {
    switch (op.type) {
      case InvestOpType.buy:
      case InvestOpType.initialPosition:
        if (op.quantity <= 0) break;
        final opCost = op.totalCents > 0
            ? op.totalCents
            : ((op.quantity * op.unitPriceCents).round() + op.feesCents);
        if (op.isDayTrade && op.type == InvestOpType.buy) {
          // Compra marcada manualmente como Day Trade não altera custódia de longo prazo
          break;
        }
        state.qty += op.quantity;
        state.costBasisCents += opCost;
        break;

      case InvestOpType.sell:
        if (op.quantity <= 0) break;
        final grossProceeds = (op.quantity * op.unitPriceCents).round();
        final netProceeds = op.totalCents > 0
            ? op.totalCents
            : max(0, grossProceeds - op.feesCents);

        final int costBasisSold;
        if (op.isDayTrade) {
          costBasisSold =
              state.qty > 1e-8 ? (state.avgPriceCents * op.quantity).round() : 0;
        } else {
          final soldQty = min(op.quantity, state.qty);
          costBasisSold = state.qty > 1e-8
              ? (state.costBasisCents * (soldQty / state.qty)).round()
              : state.costBasisCents;
          state.qty = max(0.0, state.qty - op.quantity);
          state.costBasisCents = max(0, state.costBasisCents - costBasisSold);
          if (state.qty <= 1e-8) {
            state.qty = 0.0;
            state.costBasisCents = 0;
          }
        }

        // Apenas classes de Renda Variável / Cripto / Exterior entram na apuração de DARF/DAA RV
        if (_isRvDayTradeEligible(asset, accountIsForeign: isForeignAcc) ||
            isForeign) {
          final pool = _poolForAsset(
            asset,
            accountIsForeign: isForeignAcc,
            isDayTrade: op.isDayTrade,
          );
          saleEvents.add(_MutableSaleEvent(
            monthYM: op.date.substring(0, 7),
            isStockBr: asset.assetClass == InvestAssetClass.stock &&
                !isForeign &&
                !op.isDayTrade,
            detail: TaxSaleDetail(
              opId: op.id,
              date: op.date,
              assetId: asset.id,
              ticker: asset.displayCode,
              assetName: asset.name,
              assetClass: asset.assetClass,
              accountId: op.accountId,
              pool: pool,
              quantity: op.quantity,
              grossProceedsCents: grossProceeds,
              netProceedsCents: netProceeds,
              costBasisCents: costBasisSold,
              pnlCents: netProceeds - costBasisSold,
              irrfCents: op.irrfCents > 0 ? op.irrfCents : op.taxCents,
              isDayTrade: op.isDayTrade,
              isExempt: false,
            ),
          ));
        }
        break;

      case InvestOpType.amortization:
        state.costBasisCents = max(0, state.costBasisCents - op.totalCents);
        break;

      case InvestOpType.split:
        if (op.quantity > 0 && state.qty > 1e-8) {
          state.qty *= op.quantity;
        }
        break;

      case InvestOpType.inplit:
        if (op.quantity > 0 && state.qty > 1e-8) {
          state.qty /= op.quantity;
        }
        break;

      case InvestOpType.bonus:
        if (op.quantity > 0) {
          state.qty += op.quantity;
          state.costBasisCents += op.totalCents;
        }
        break;

      case InvestOpType.comeCotas:
        if (op.quantity > 0) {
          state.qty = max(0.0, state.qty - op.quantity);
          if (state.qty <= 1e-8) {
            state.qty = 0.0;
            state.costBasisCents = 0;
          }
        }
        break;

      case InvestOpType.dividend:
      case InvestOpType.jcp:
      case InvestOpType.fiiYield:
        if (isForeign && op.date.startsWith('$year-')) {
          onForeignIncome(op.totalCents, op.taxCents);
        }
        break;
    }
  }

  static TaxPoolMonthResult _settlePool({
    required TaxPoolKind pool,
    required int grossSalesCents,
    required int realizedPnlCents,
    required int taxableInputPnlCents,
    required int exemptProfitCents,
    required int lossCarryInCents,
    required double ratePct,
    required int irrfCents,
    required bool isExemptMonth,
    required int exemptionLimitCents,
  }) {
    int lossCompensated = 0;
    int taxableBase = 0;
    int lossCarryOut = lossCarryInCents;

    if (taxableInputPnlCents > 0) {
      lossCompensated = min(taxableInputPnlCents, lossCarryInCents);
      taxableBase = taxableInputPnlCents - lossCompensated;
      lossCarryOut = lossCarryInCents - lossCompensated;
    } else if (taxableInputPnlCents < 0) {
      lossCarryOut = lossCarryInCents + taxableInputPnlCents.abs();
    }

    final grossTax =
        taxableBase > 0 ? (taxableBase * (ratePct / 100.0)).round() : 0;
    final netTax = max(0, grossTax - irrfCents);

    return TaxPoolMonthResult(
      pool: pool,
      grossSalesCents: grossSalesCents,
      realizedPnlCents: realizedPnlCents,
      exemptProfitCents: exemptProfitCents,
      lossCarryInCents: lossCarryInCents,
      lossCompensatedCents: lossCompensated,
      taxableBaseCents: taxableBase,
      irRatePct: ratePct,
      grossTaxCents: grossTax,
      irrfCents: irrfCents,
      netTaxCents: netTax,
      lossCarryOutCents: lossCarryOut,
      isExemptMonth: isExemptMonth,
      exemptionLimitCents: exemptionLimitCents,
    );
  }
}
