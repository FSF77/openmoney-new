import 'dart:math';
import '../models/openmoney_models.dart';
import 'investment_engine.dart';
import 'tax_darf_engine.dart';

class TaxOptimizerEngine {
  static TaxOptimizationReport analyze({
    required Database db,
    String? asOfDateIso,
    String? businessScope,
  }) {
    final effDate = asOfDateIso ?? todayISO();
    final parsedDate = dateFromISO(effDate);
    final year = parsedDate.year;
    final monthYM = '${parsedDate.year.toString().padLeft(4, '0')}-${pad2(parsedDate.month)}';
    final profile = db.taxProfile ?? TaxProfile();
    final scope = (businessScope ?? profile.businessScope).toUpperCase();
    final accById = {for (final a in db.accounts) a.id: a};

    final monthSummary = TaxDarfEngine.computeMonth(
      db: db,
      monthYM: monthYM,
      businessScope: scope,
    );

    final commonPool = monthSummary.pools[TaxPoolKind.commonSwing];
    final cryptoPool = monthSummary.pools[TaxPoolKind.cryptoNational];
    final fiiPool = monthSummary.pools[TaxPoolKind.fii];

    // Vendas de ações BR no mês (apenas InvestAssetClass.stock nacional)
    final stocksSoldMonthCents = monthSummary.sales
        .where((s) =>
            s.pool == TaxPoolKind.commonSwing &&
            s.assetClass == InvestAssetClass.stock)
        .fold<int>(0, (sum, s) => sum + s.grossProceedsCents);
    final stocksExemptionRemaining =
        max(0, TaxDarfEngine.stockMonthlyExemptionCents - stocksSoldMonthCents);

    final cryptoSoldMonthCents = cryptoPool?.grossSalesCents ?? 0;
    final cryptoExemptionRemaining =
        max(0, TaxDarfEngine.cryptoMonthlyExemptionCents - cryptoSoldMonthCents);

    // Otimizador PGBL 12%
    final pgblSummary = _computePgblSummary(
      db: db,
      year: year,
      scope: scope,
      profile: profile,
      accById: accById,
    );

    final alerts = <TaxOptimizationAlert>[];

    // 1. Alerta de PGBL 12%
    if (pgblSummary.taxableIncomeCents > 0 &&
        pgblSummary.remainingGapCents > 50000) {
      final isEndOfYear = parsedDate.month >= 10;
      alerts.add(TaxOptimizationAlert(
        id: 'pgbl_gap_$year',
        severity:
            isEndOfYear ? TaxAlertSeverity.warning : TaxAlertSeverity.info,
        kind: TaxAlertKind.pgbl,
        title: isEndOfYear
            ? 'Reta final: aproveite seu teto dedutível de PGBL ($year)'
            : 'Espaço dedutível disponível em PGBL ($year)',
        detail:
            'Sua renda tributável acumulada no ano é ${brl(pgblSummary.taxableIncomeCents)} '
            '(teto PGBL 12%: ${brl(pgblSummary.maxDeductible12PctCents)}). '
            'Você já aportou ${brl(pgblSummary.pgblContributedOwnCents)}; '
            'aportando mais ${brl(pgblSummary.remainingGapCents)} até 31/12, você pode '
            'economizar até ${brl(pgblSummary.estimatedTaxSavingsCents)} no IRPF (alíquota ${pgblSummary.marginalIrRatePct.toStringAsFixed(1)}%).',
        estimatedSavingsCents: pgblSummary.estimatedTaxSavingsCents,
        aiPrompt:
            'Analise meu espaço restante de ${brl(pgblSummary.remainingGapCents)} para PGBL em $year '
            'e simule quanto preciso aportar por mês até dezembro.',
      ));
    }

    // Calcula posições atuais para Step-Up, Tax-Loss Harvesting e Queda de Alíquota
    final scopedAssets = db.investAssets.where((a) {
      if (a.inactive) return false;
      final acc = accById[a.accountId];
      return TaxDarfEngine.isAccountInScope(acc, scope);
    }).toList();

    final portfolio = InvestmentEngine.computePortfolio(
      Database(
        accounts: db.accounts,
        investAssets: scopedAssets,
        investOps: db.investOps,
        investIndicators: db.investIndicators,
        rates: db.rates,
        baseCurrency: db.baseCurrency,
      ),
      asOfDateIso: effDate,
    );

    // 2. Realização Isenta (Step-Up de Preço Médio) em Ações BR
    if (stocksExemptionRemaining > 50000) {
      final profitableStocks = portfolio.positions.where((p) {
        if (!p.hasOpenPosition) return false;
        final acc = accById[p.asset.accountId];
        final isForeign = p.asset.effectiveIsForeignCustody(
          accountIsForeign: acc?.isForeignCustody == true,
        );
        return !isForeign &&
            p.asset.assetClass == InvestAssetClass.stock &&
            p.unrealizedPnlCents > 10000;
      }).toList()
        ..sort((a, b) => b.unrealizedPnlCents.compareTo(a.unrealizedPnlCents));

      if (profitableStocks.isNotEmpty) {
        final topNames = profitableStocks
            .take(3)
            .map((p) => '${p.asset.displayCode} (+${brl(p.unrealizedPnlCents)})')
            .join(', ');
        final potentialGain = profitableStocks
            .where((p) => p.currentGrossValueCents <= stocksExemptionRemaining)
            .fold<int>(0, (s, p) => s + p.unrealizedPnlCents);
        final estSavings = (potentialGain * 0.15).round();
        alerts.add(TaxOptimizationAlert(
          id: 'step_up_stocks_$monthYM',
          severity: TaxAlertSeverity.positive,
          kind: TaxAlertKind.stepUp,
          title:
              'Margem isenta de ${brl(stocksExemptionRemaining)} em Ações BR neste mês',
          detail:
              'Você vendeu ${brl(stocksSoldMonthCents)} de R\$ 20.000,00 em ações neste mês. '
              'Posições com lucro ($topNames) podem ser vendidas e recompradas em pregão distinto '
              'para elevar o preço médio sem pagar 15% de IR.',
          estimatedSavingsCents: estSavings,
          aiPrompt:
              'Quais ações da minha carteira fazem mais sentido vender dentro da margem isenta de '
              '${brl(stocksExemptionRemaining)} neste mês para subir o preço médio?',
        ));
      }
    } else if (stocksSoldMonthCents > TaxDarfEngine.stockMonthlyExemptionCents) {
      alerts.add(TaxOptimizationAlert(
        id: 'exemption_20k_exceeded_$monthYM',
        severity: TaxAlertSeverity.warning,
        kind: TaxAlertKind.exemption20k,
        title: 'Teto mensal de isenção (R\$ 20 mil) ultrapassado em Ações',
        detail:
            'Suas vendas de ações BR somam ${brl(stocksSoldMonthCents)} em $monthYM. '
            'Os lucros deste mês estão sujeitos à alíquota de 15% (DARF 6015).',
        aiPrompt:
            'Minhas vendas de ações passaram de R\$ 20 mil em $monthYM. Como ficou meu DARF 6015?',
      ));
    }

    // 3. Tax-Loss Harvesting (se há imposto devido no mês na cesta Comum ou FIIs)
    if ((commonPool?.netTaxCents ?? 0) > 1000) {
      final losingCommon = portfolio.positions.where((p) {
        if (!p.hasOpenPosition) return false;
        final acc = accById[p.asset.accountId];
        final isForeign = p.asset.effectiveIsForeignCustody(
          accountIsForeign: acc?.isForeignCustody == true,
        );
        final isCommonClass = p.asset.assetClass == InvestAssetClass.stock ||
            p.asset.assetClass == InvestAssetClass.etf ||
            p.asset.assetClass == InvestAssetClass.bdr;
        return !isForeign && isCommonClass && p.unrealizedPnlCents < -10000;
      }).toList()
        ..sort((a, b) => a.unrealizedPnlCents.compareTo(b.unrealizedPnlCents));

      if (losingCommon.isNotEmpty) {
        final top = losingCommon.first;
        final estSavings = min(
          commonPool!.netTaxCents,
          (top.unrealizedPnlCents.abs() * 0.15).round(),
        );
        alerts.add(TaxOptimizationAlert(
          id: 'tlh_common_$monthYM',
          severity: TaxAlertSeverity.warning,
          kind: TaxAlertKind.taxLossHarvesting,
          title: 'Tax-Loss Harvesting: abata o DARF comum de $monthYM',
          detail:
              'Você tem ${brl(commonPool.netTaxCents)} de IR na cesta comum neste mês. '
              'Realizar prejuízo em ${top.asset.displayCode} (${brl(top.unrealizedPnlCents)}) '
              'pode economizar até ${brl(estSavings)} de DARF.',
          estimatedSavingsCents: estSavings,
          aiPrompt:
              'Explique como funciona o Tax-Loss Harvesting com ${top.asset.displayCode} para abater '
              'meu DARF de $monthYM.',
        ));
      }
    }

    if ((fiiPool?.netTaxCents ?? 0) > 1000) {
      final losingFiis = portfolio.positions.where((p) {
        if (!p.hasOpenPosition) return false;
        return p.asset.assetClass == InvestAssetClass.fii &&
            p.unrealizedPnlCents < -10000;
      }).toList()
        ..sort((a, b) => a.unrealizedPnlCents.compareTo(b.unrealizedPnlCents));

      if (losingFiis.isNotEmpty) {
        final top = losingFiis.first;
        final estSavings = min(
          fiiPool!.netTaxCents,
          (top.unrealizedPnlCents.abs() * 0.20).round(),
        );
        alerts.add(TaxOptimizationAlert(
          id: 'tlh_fii_$monthYM',
          severity: TaxAlertSeverity.warning,
          kind: TaxAlertKind.taxLossHarvesting,
          title: 'Tax-Loss Harvesting em FIIs para abater DARF de $monthYM',
          detail:
              'Você tem ${brl(fiiPool.netTaxCents)} de IR em FIIs neste mês. '
              '${top.asset.displayCode} acumula prejuízo de ${brl(top.unrealizedPnlCents)}, '
              'podendo reduzir o imposto em até ${brl(estSavings)}.',
          estimatedSavingsCents: estSavings,
          aiPrompt:
              'Posso usar o prejuízo de ${top.asset.displayCode} para reduzir meu DARF de FIIs em $monthYM?',
        ));
      }
    }

    // 4. Radar de Queda de Alíquota Regressiva (<= 30 dias)
    for (final p in portfolio.positions) {
      if (!p.hasOpenPosition) continue;
      if (p.asset.taxExempt) continue;
      if (!p.asset.isFixedIncome && !p.asset.isFund && !p.asset.isPension) {
        continue;
      }
      final thresholds = p.asset.isPension
          ? ((p.asset.pensionTaxRegime ?? 'regressivo') == 'regressivo'
              ? const [731, 1461, 2191, 2921, 3651]
              : const <int>[])
          : (p.asset.isFund && p.asset.fundTaxRegime == 'curtoPrazo')
              ? const [181]
              : (p.asset.isFund &&
                      (p.asset.fundTaxRegime == 'acoes' ||
                          p.asset.fundTaxRegime == 'isento'))
                  ? const <int>[]
                  : const [181, 361, 721];

      for (final th in thresholds) {
        final daysLeft = th - p.daysHeld;
        if (daysLeft > 0 && daysLeft <= 30) {
          final nextRate = p.asset.isPension
              ? InvestmentEngine.pensionRegressiveIrRate(th)
              : InvestmentEngine.regressiveIrRate(th);
          if (nextRate < p.irRatePct) {
            alerts.add(TaxOptimizationAlert(
              id: 'rate_drop_${p.asset.id}_$th',
              severity: TaxAlertSeverity.info,
              kind: TaxAlertKind.rateDrop,
              title:
                  '${p.asset.displayCode}: alíquota de IR cai em $daysLeft ${daysLeft == 1 ? "dia" : "dias"}',
              detail:
                  'Aguardando $daysLeft dias antes de resgatar, o IR sobre o rendimento cai de '
                  '${p.irRatePct.toStringAsFixed(1)}% para ${nextRate.toStringAsFixed(1)}%.',
              aiPrompt:
                  'Vale a pena esperar $daysLeft dias para resgatar ${p.asset.displayCode} e pagar ${nextRate.toStringAsFixed(1)}% de IR?',
            ));
          }
          break;
        }
      }
    }

    return TaxOptimizationReport(
      asOfDateIso: effDate,
      monthYM: monthYM,
      stocksSoldMonthCents: stocksSoldMonthCents,
      stocksExemptionRemainingCents: stocksExemptionRemaining,
      cryptoSoldMonthCents: cryptoSoldMonthCents,
      cryptoExemptionRemainingCents: cryptoExemptionRemaining,
      pgbl: pgblSummary,
      alerts: alerts,
    );
  }

  static PgblOptimizationSummary _computePgblSummary({
    required Database db,
    required int year,
    required String scope,
    required TaxProfile profile,
    required Map<String, Account> accById,
  }) {
    final catByPath = {for (final c in db.cats) c.path: c};
    final prefix = '$year-';

    int autoTaxableIncomeCents = 0;
    for (final tx in db.txs) {
      if (!tx.rec) continue;
      if (!tx.date.startsWith(prefix)) continue;
      if (tx.xfer != null || tx.peer != null) continue;
      final acc = accById[tx.acc];
      if (!TaxDarfEngine.isAccountInScope(acc, scope)) continue;
      for (final s in tx.effectiveSplits) {
        if (s.amt <= 0) continue;
        final cat = catByPath[s.cat];
        if (cat != null && cat.effectiveIrpfTag == IrpfCategoryTag.taxableIncome) {
          autoTaxableIncomeCents += s.amt;
        }
      }
    }

    final isManual = profile.annualTaxableIncomeOverrideCents != null;
    final taxableIncomeCents =
        profile.annualTaxableIncomeOverrideCents ?? autoTaxableIncomeCents;
    final maxDeductible = (taxableIncomeCents * 0.12).round();

    final pgblAssetIds = <String, InvestAsset>{
      for (final a in db.investAssets)
        if (a.isPension &&
            (a.pensionType ?? 'VGBL').toUpperCase() == 'PGBL' &&
            TaxDarfEngine.isAccountInScope(accById[a.accountId], scope))
          a.id: a,
    };

    int ownCents = 0;
    int corpCents = 0;
    for (final op in db.investOps) {
      if (op.isEstimated) continue;
      if (!op.date.startsWith(prefix)) continue;
      if (op.type != InvestOpType.buy) continue;
      final asset = pgblAssetIds[op.assetId];
      if (asset == null) continue;
      if (asset.isCorporatePension) {
        corpCents += op.totalCents;
      } else {
        ownCents += op.totalCents;
      }
    }

    final gap = max(0, maxDeductible - ownCents);
    final estSavings = (gap * (profile.marginalIrRatePct / 100.0)).round();

    return PgblOptimizationSummary(
      year: year,
      taxableIncomeCents: taxableIncomeCents,
      isManualIncome: isManual,
      maxDeductible12PctCents: maxDeductible,
      pgblContributedOwnCents: ownCents,
      pgblContributedCorpCents: corpCents,
      remainingGapCents: gap,
      estimatedTaxSavingsCents: estSavings,
      marginalIrRatePct: profile.marginalIrRatePct,
    );
  }
}
