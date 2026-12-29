import 'dart:math';
import '../models/openmoney_models.dart';
import 'investment_engine.dart';
import 'tax_darf_engine.dart';

class IrpfAnnualReportEngine {
  static const int educationAnnualLimitCents = 356150; // R$ 3.561,50
  static const int bankAccountThresholdCents = 14000; // R$ 140,00
  static const int assetThresholdCents = 100000; // R$ 1.000,00

  static IrpfAnnualReport generate({
    required Database db,
    required int year,
    String? businessScope,
  }) {
    final profile = db.taxProfile ?? TaxProfile();
    final scope = (businessScope ?? profile.businessScope).toUpperCase();
    final accById = {for (final a in db.accounts) a.id: a};
    final catByPath = {for (final c in db.cats) c.path: c};
    final warnings = <String>[];

    final prevEnd = '${year - 1}-12-31';
    final yearEnd = '$year-12-31';
    final yearPrefix = '$year-';

    // 1. Bens e Direitos: Saldos Bancários em 31/12/(Ano-1) e 31/12/Ano
    final irpfAccounts = <IrpfAccountEntry>[];
    for (final acc in db.accounts) {
      if (acc.type == kCardType) continue;
      if (!TaxDarfEngine.isAccountInScope(acc, scope)) continue;

      int balPrev = acc.opening;
      int balYear = acc.opening;
      for (final tx in db.txs) {
        if (tx.acc != acc.id || !tx.rec) continue;
        if (tx.date.compareTo(prevEnd) <= 0) {
          balPrev += tx.amt;
        }
        if (tx.date.compareTo(yearEnd) <= 0) {
          balYear += tx.amt;
        }
      }

      // Converte para BRL se conta em moeda estrangeira
      final cur = acc.effectiveCurrency;
      final balPrevBrl = cur == 'BRL'
          ? balPrev
          : convertCents(balPrev,
              fromCurrency: cur, toCurrency: 'BRL', rates: db.rates);
      final balYearBrl = cur == 'BRL'
          ? balYear
          : convertCents(balYear,
              fromCurrency: cur, toCurrency: 'BRL', rates: db.rates);

      if (balPrevBrl == 0 && balYearBrl == 0) continue;

      final (group, code) = _rfbCodeForAccount(acc);
      final bankInfo = [
        if (acc.bankCode != null && acc.bankCode!.trim().isNotEmpty)
          'Banco ${acc.bankCode!.trim()}',
        if (acc.agency != null && acc.agency!.trim().isNotEmpty)
          'Ag. ${acc.agency!.trim()}',
        if (acc.accountNumber != null && acc.accountNumber!.trim().isNotEmpty)
          'Conta ${acc.accountNumber!.trim()}',
      ].join(' · ');

      final disc =
          'Saldo em ${acc.type.toLowerCase()} "${acc.name}"'
          '${bankInfo.isNotEmpty ? " ($bankInfo)" : ""}'
          '${cur != 'BRL' ? " em $cur" : ""}.';

      irpfAccounts.add(IrpfAccountEntry(
        accountId: acc.id,
        name: acc.name,
        type: acc.type,
        rfbGroup: group,
        rfbCode: code,
        bankCode: acc.bankCode ?? '',
        agency: acc.agency ?? '',
        accountNumber: acc.accountNumber ?? '',
        balancePrevYearCents: balPrevBrl,
        balanceYearCents: balYearBrl,
        discrimination: disc,
        aboveReportingThreshold:
            max(balPrevBrl, balYearBrl) >= bankAccountThresholdCents,
      ));
    }

    // 2. Bens e Direitos: Investimentos em 31/12 pelo CUSTO DE AQUISIÇÃO
    final irpfAssets = <IrpfAssetEntry>[];
    for (final asset in db.investAssets) {
      final acc = accById[asset.accountId];
      if (!TaxDarfEngine.isAccountInScope(acc, scope)) continue;

      // PGBL não vai em Bens e Direitos (vai em Pagamentos Efetuados - Código 36)
      if (asset.isPension &&
          (asset.pensionType ?? 'VGBL').toUpperCase() == 'PGBL') {
        continue;
      }

      final opsPrev = db.investOps
          .where((o) =>
              o.assetId == asset.id &&
              !o.isEstimated &&
              o.date.compareTo(prevEnd) <= 0)
          .toList();
      final opsYear = db.investOps
          .where((o) =>
              o.assetId == asset.id &&
              !o.isEstimated &&
              o.date.compareTo(yearEnd) <= 0)
          .toList();

      final posPrev = InvestmentEngine.computeAssetPosition(
        asset,
        opsPrev,
        indicators: db.investIndicators,
        asOfDateIso: prevEnd,
      );
      final posYear = InvestmentEngine.computeAssetPosition(
        asset,
        opsYear,
        indicators: db.investIndicators,
        asOfDateIso: yearEnd,
      );

      final costPrev = posPrev.hasOpenPosition ? posPrev.currentCostBasisCents : 0;
      final costYear = posYear.hasOpenPosition ? posYear.currentCostBasisCents : 0;
      final qtyPrev = posPrev.hasOpenPosition ? posPrev.currentQty : 0.0;
      final qtyYear = posYear.hasOpenPosition ? posYear.currentQty : 0.0;

      if (costPrev == 0 && costYear == 0) continue;

      final isForeign = asset.effectiveIsForeignCustody(
        accountIsForeign: acc?.isForeignCustody == true,
      );
      final (group, code) = _rfbCodeForAsset(asset);
      final cnpj = (asset.cnpj ?? '').trim();
      final accName = acc?.name ?? 'Corretora';

      if (cnpj.isEmpty &&
          !isForeign &&
          (asset.assetClass == InvestAssetClass.fii ||
              asset.assetClass == InvestAssetClass.fund ||
              asset.assetClass == InvestAssetClass.pension ||
              asset.assetClass == InvestAssetClass.stock ||
              asset.assetClass == InvestAssetClass.etf ||
              asset.assetClass == InvestAssetClass.bdr ||
              asset.assetClass == InvestAssetClass.fixedIncome)) {
        warnings.add(
            'Ativo ${asset.displayCode} (${asset.name}) sem CNPJ cadastrado para o IRPF — preencha ao editar o ativo.');
      }

      final qtyStr = formatInvestQty(qtyYear, asset.assetClass);
      final avgStr = formatCurrency(posYear.avgBuyPriceCents, asset.currency);
      final disc = asset.isFixedIncome
          ? '${asset.name} (${asset.indexerSummary}) sob custódia de $accName. '
              'Custo de aquisição: ${formatCurrency(costYear, asset.currency)}.'
          : '$qtyStr ${asset.assetClass.shortLabel.toLowerCase()} de ${asset.displayCode} (${asset.name}) '
              '${cnpj.isNotEmpty ? "CNPJ $cnpj " : ""}'
              'custodiados em $accName, preço médio $avgStr.';

      irpfAssets.add(IrpfAssetEntry(
        assetId: asset.id,
        ticker: asset.displayCode,
        name: asset.name,
        assetClass: asset.assetClass,
        accountName: accName,
        cnpj: cnpj,
        rfbGroup: group,
        rfbCode: code,
        qtyPrevYear: qtyPrev,
        costPrevYearCents: costPrev,
        qtyYear: qtyYear,
        costYearCents: costYear,
        avgPriceYearCents: posYear.avgBuyPriceCents,
        discrimination: disc,
        isForeign: isForeign,
      ));
    }

    // 3. Apuração Mensal de Renda Variável & Exterior
    final taxYearRes = TaxDarfEngine.computeYear(
      db: db,
      year: year,
      businessScope: scope,
    );

    // 4. Rendimentos Tributáveis, Isentos, Exclusivos e Pagamentos Dedutíveis (via txs + investOps)
    final Map<String, ({String cat, String source, int total, int count})>
        taxableMap = {};
    final Map<String, ({String code, String cat, String source, String cnpj, int total, int count})>
        exemptMap = {};
    final Map<String, ({String code, String cat, String source, String cnpj, int total, int tax, int count})>
        exclusiveMap = {};
    final Map<String, ({IrpfCategoryTag tag, String cat, String payee, String cnpj, int total, int count})>
        deductibleMap = {};
    final Map<String, ({String cat, String payee, int total, int count})>
        donationMap = {};

    for (final tx in db.txs) {
      if (!tx.rec || !tx.date.startsWith(yearPrefix)) continue;
      if (tx.xfer != null || tx.peer != null) continue;
      final acc = accById[tx.acc];
      if (!TaxDarfEngine.isAccountInScope(acc, scope)) continue;

      final payee = tx.payee.trim().isNotEmpty ? tx.payee.trim() : 'Não informado';
      for (final s in tx.effectiveSplits) {
        final cat = catByPath[s.cat];
        final tag = cat?.effectiveIrpfTag ?? IrpfCategoryTag.none;

        if (s.amt > 0) {
          if (tag == IrpfCategoryTag.taxableIncome) {
            final k = '${s.cat}::$payee';
            final cur = taxableMap[k];
            taxableMap[k] = (
              cat: s.cat,
              source: payee,
              total: (cur?.total ?? 0) + s.amt,
              count: (cur?.count ?? 0) + 1,
            );
          } else if (tag == IrpfCategoryTag.exemptIncome) {
            final k = '09::${s.cat}::$payee';
            final cur = exemptMap[k];
            exemptMap[k] = (
              code: '09',
              cat: 'Lucros e Dividendos Recebidos (${s.cat})',
              source: payee,
              cnpj: '',
              total: (cur?.total ?? 0) + s.amt,
              count: (cur?.count ?? 0) + 1,
            );
          }
        } else if (s.amt < 0 && tag.isDeductibleExpense) {
          final k = '${tag.name}::${s.cat}::$payee';
          final cur = deductibleMap[k];
          deductibleMap[k] = (
            tag: tag,
            cat: s.cat,
            payee: payee,
            cnpj: '',
            total: (cur?.total ?? 0) + s.amt.abs(),
            count: (cur?.count ?? 0) + 1,
          );
        } else if (s.amt < 0 && tag == IrpfCategoryTag.donation) {
          final k = 'donation::${s.cat}::$payee';
          final cur = donationMap[k];
          donationMap[k] = (
            cat: s.cat,
            payee: payee,
            total: (cur?.total ?? 0) + s.amt.abs(),
            count: (cur?.count ?? 0) + 1,
          );
        }
      }
    }

    // Proventos de Investimentos & Aportes PGBL no ano
    final assetById = {for (final a in db.investAssets) a.id: a};
    for (final op in db.investOps) {
      if (op.isEstimated || !op.date.startsWith(yearPrefix)) continue;
      final asset = assetById[op.assetId];
      if (asset == null) continue;
      final acc = accById[op.accountId] ?? accById[asset.accountId];
      if (!TaxDarfEngine.isAccountInScope(acc, scope)) continue;

      final isForeign = asset.effectiveIsForeignCustody(
        accountIsForeign: acc?.isForeignCustody == true,
      );
      if (isForeign) continue; // Tratado na ficha Exterior

      final cnpj = (asset.cnpj ?? '').trim();
      final source = '${asset.displayCode} (${asset.name})';

      if (op.type == InvestOpType.dividend) {
        final k = '09::${asset.id}';
        final cur = exemptMap[k];
        exemptMap[k] = (
          code: '09',
          cat: 'Lucros e Dividendos (Ações)',
          source: source,
          cnpj: cnpj,
          total: (cur?.total ?? 0) + op.totalCents,
          count: (cur?.count ?? 0) + 1,
        );
      } else if (op.type == InvestOpType.fiiYield) {
        final k = '26::${asset.id}';
        final cur = exemptMap[k];
        exemptMap[k] = (
          code: '26',
          cat: 'Rendimentos de FIIs / FIAGROs',
          source: source,
          cnpj: cnpj,
          total: (cur?.total ?? 0) + op.totalCents,
          count: (cur?.count ?? 0) + 1,
        );
      } else if (op.type == InvestOpType.jcp) {
        final k = '10::${asset.id}';
        final cur = exclusiveMap[k];
        exclusiveMap[k] = (
          code: '10',
          cat: 'Juros sobre Capital Próprio (JCP)',
          source: source,
          cnpj: cnpj,
          total: (cur?.total ?? 0) + max(0, op.totalCents - op.taxCents),
          tax: (cur?.tax ?? 0) + op.taxCents,
          count: (cur?.count ?? 0) + 1,
        );
      } else if (op.type == InvestOpType.buy &&
          asset.isPension &&
          (asset.pensionType ?? 'VGBL').toUpperCase() == 'PGBL' &&
          !asset.isCorporatePension) {
        final k = 'pgbl::${asset.id}';
        final cur = deductibleMap[k];
        deductibleMap[k] = (
          tag: IrpfCategoryTag.pgbl,
          cat: 'Previdência Complementar (PGBL)',
          payee: asset.name,
          cnpj: cnpj,
          total: (cur?.total ?? 0) + op.totalCents,
          count: (cur?.count ?? 0) + 1,
        );
      }
    }

    // Replay cronológico para resgates de Renda Fixa, Tesouro, Fundos e Previdência VGBL
    final rfCostStates = <String, ({double qty, int costCents})>{};
    final sortedAllOps = db.investOps
        .where((o) => !o.isEstimated && o.date.compareTo(yearEnd) <= 0)
        .toList()
      ..sort((a, b) {
        final dc = a.date.compareTo(b.date);
        if (dc != 0) return dc;
        return a.createdAt.compareTo(b.createdAt);
      });

    for (final op in sortedAllOps) {
      final asset = assetById[op.assetId];
      if (asset == null) continue;
      if (!asset.isFixedIncome && !asset.isFund && !asset.isPension) continue;
      final acc = accById[op.accountId] ?? accById[asset.accountId];
      if (!TaxDarfEngine.isAccountInScope(acc, scope)) continue;
      final isForeign = asset.effectiveIsForeignCustody(
        accountIsForeign: acc?.isForeignCustody == true,
      );
      if (isForeign) continue;

      final st = rfCostStates[asset.id] ?? (qty: 0.0, costCents: 0);
      if (op.type == InvestOpType.buy || op.type == InvestOpType.initialPosition) {
        if (op.quantity <= 0) continue;
        final opCost = op.totalCents > 0
            ? op.totalCents
            : ((op.quantity * op.unitPriceCents).round() + op.feesCents);
        rfCostStates[asset.id] = (
          qty: st.qty + op.quantity,
          costCents: st.costCents + opCost,
        );
      } else if (op.type == InvestOpType.amortization) {
        rfCostStates[asset.id] = (
          qty: st.qty,
          costCents: max(0, st.costCents - op.totalCents),
        );
      } else if (op.type == InvestOpType.comeCotas) {
        final newQty = max(0.0, st.qty - op.quantity);
        rfCostStates[asset.id] = (
          qty: newQty,
          costCents: newQty <= 1e-8 ? 0 : st.costCents,
        );
      } else if (op.type == InvestOpType.sell && op.quantity > 0) {
        final netProceeds = op.totalCents > 0
            ? op.totalCents
            : max(0, (op.quantity * op.unitPriceCents).round() - op.feesCents);
        final soldQty = min(op.quantity, st.qty);
        final costSold = st.qty > 1e-8
            ? (st.costCents * (soldQty / st.qty)).round()
            : st.costCents;
        final remQty = max(0.0, st.qty - op.quantity);
        final remCost = max(0, st.costCents - costSold);
        rfCostStates[asset.id] = remQty <= 1e-8
            ? (qty: 0.0, costCents: 0)
            : (qty: remQty, costCents: remCost);

        if (!op.date.startsWith(yearPrefix)) continue;

        final cnpj = (asset.cnpj ?? '').trim();
        final source = '${asset.displayCode} (${asset.name})';
        final isExemptRf = (asset.isFixedIncome && asset.taxExempt) ||
            (asset.isFund && asset.fundTaxRegime == 'isento');

        if (isExemptRf) {
          final profit = netProceeds - costSold;
          if (profit > 0) {
            final k = '12::${asset.id}';
            final cur = exemptMap[k];
            exemptMap[k] = (
              code: '12',
              cat: 'Rendimentos de LCI, LCA, CRI, CRA e Títulos Isentos',
              source: source,
              cnpj: cnpj,
              total: (cur?.total ?? 0) + profit,
              count: (cur?.count ?? 0) + 1,
            );
          }
        } else if (!asset.isPension ||
            (asset.pensionType ?? 'VGBL').toUpperCase() == 'VGBL') {
          final netProfit = netProceeds - op.taxCents - costSold;
          if (netProfit > 0) {
            final k = '06::${asset.id}';
            final cur = exclusiveMap[k];
            exclusiveMap[k] = (
              code: '06',
              cat: 'Rendimentos de Aplicações Financeiras (RF / Fundos / VGBL)',
              source: source,
              cnpj: cnpj,
              total: (cur?.total ?? 0) + netProfit,
              tax: (cur?.tax ?? 0) + op.taxCents,
              count: (cur?.count ?? 0) + 1,
            );
          }
        }
      }
    }

    // Soma lucros isentos mensais de Ações (<= 20k) e Cripto (<= 35k)
    int exemptStocksYear = 0;
    int exemptCryptoYear = 0;
    for (final m in taxYearRes.months) {
      exemptStocksYear += m.pools[TaxPoolKind.commonSwing]?.exemptProfitCents ?? 0;
      exemptCryptoYear +=
          m.pools[TaxPoolKind.cryptoNational]?.exemptProfitCents ?? 0;
    }
    if (exemptStocksYear > 0) {
      exemptMap['20::stocks'] = (
        code: '20',
        cat: 'Ganhos Líquidos em Ações (Vendas <= R\$ 20 mil/mês)',
        source: 'Operações Comuns B3',
        cnpj: '',
        total: exemptStocksYear,
        count: 1,
      );
    }
    if (exemptCryptoYear > 0) {
      exemptMap['05::crypto'] = (
        code: '05',
        cat: 'Ganho de Capital em Criptoativos (Vendas <= R\$ 35 mil/mês)',
        source: 'Exchanges Nacionais',
        cnpj: '',
        total: exemptCryptoYear,
        count: 1,
      );
    }

    final taxableIncomes = taxableMap.values
        .map((v) => IrpfIncomeEntry(
              rfbCode: '',
              categoryLabel: v.cat,
              sourceName: v.source,
              cnpj: '',
              totalCents: v.total,
              taxWithheldCents: 0,
              count: v.count,
            ))
        .toList()
      ..sort((a, b) => b.totalCents.compareTo(a.totalCents));

    final exemptIncomes = exemptMap.values
        .map((v) => IrpfIncomeEntry(
              rfbCode: v.code,
              categoryLabel: v.cat,
              sourceName: v.source,
              cnpj: v.cnpj,
              totalCents: v.total,
              taxWithheldCents: 0,
              count: v.count,
            ))
        .toList()
      ..sort((a, b) => b.totalCents.compareTo(a.totalCents));

    final exclusiveIncomes = exclusiveMap.values
        .map((v) => IrpfIncomeEntry(
              rfbCode: v.code,
              categoryLabel: v.cat,
              sourceName: v.source,
              cnpj: v.cnpj,
              totalCents: v.total,
              taxWithheldCents: v.tax,
              count: v.count,
            ))
        .toList()
      ..sort((a, b) => b.totalCents.compareTo(a.totalCents));

    final deductiblePayments = deductibleMap.values.map((v) {
      final limit =
          v.tag == IrpfCategoryTag.education ? educationAnnualLimitCents : null;
      return IrpfDeductiblePaymentEntry(
        tag: v.tag,
        rfbCode: v.tag.rfbCode,
        categoryPath: v.cat,
        payee: v.payee,
        cnpj: v.cnpj,
        totalCents: v.total,
        count: v.count,
        annualLimitCents: limit,
        exceedsLimit: limit != null && v.total > limit,
      );
    }).toList()
      ..sort((a, b) => b.totalCents.compareTo(a.totalCents));

    final donations = donationMap.values
        .map((v) => IrpfDeductiblePaymentEntry(
              tag: IrpfCategoryTag.donation,
              rfbCode: '80',
              categoryPath: v.cat,
              payee: v.payee,
              cnpj: '',
              totalCents: v.total,
              count: v.count,
              exceedsLimit: false,
            ))
        .toList()
      ..sort((a, b) => b.totalCents.compareTo(a.totalCents));

    return IrpfAnnualReport(
      year: year,
      businessScope: scope,
      accounts: irpfAccounts,
      assets: irpfAssets,
      taxableIncomes: taxableIncomes,
      exemptIncomes: exemptIncomes,
      exclusiveIncomes: exclusiveIncomes,
      deductiblePayments: deductiblePayments,
      donations: donations,
      monthlyVariableIncome: taxYearRes.months,
      foreignSummary: taxYearRes.foreign,
      warnings: warnings,
    );
  }

  static (String group, String code) _rfbCodeForAccount(Account acc) {
    if (acc.type == 'Poupança') return ('06', '02');
    if (acc.type == 'Dinheiro') return ('06', '99');
    if (isSavingsOrReserveAccountType(acc.type)) return ('06', '99');
    return ('06', '01');
  }

  static (String group, String code) _rfbCodeForAsset(InvestAsset asset) {
    switch (asset.assetClass) {
      case InvestAssetClass.stock:
        return ('03', '01');
      case InvestAssetClass.fii:
        return ('07', '03');
      case InvestAssetClass.etf:
        return ('07', '09');
      case InvestAssetClass.bdr:
        return ('04', '04');
      case InvestAssetClass.tesouro:
        return ('04', '02');
      case InvestAssetClass.fixedIncome:
        return asset.taxExempt ? ('04', '03') : ('04', '02');
      case InvestAssetClass.fund:
        return ('07', '01');
      case InvestAssetClass.pension:
        return ('99', '06'); // VGBL
      case InvestAssetClass.crypto:
        final t = asset.ticker.trim().toUpperCase();
        if (t == 'BTC' || t == 'BITCOIN') return ('08', '01');
        if (t == 'USDT' || t == 'USDC' || t == 'FDUSD') return ('08', '03');
        return ('08', '02');
      case InvestAssetClass.other:
        return ('99', '99');
    }
  }
}
