import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/analytics_engine.dart';
import 'package:openmoney/services/cash_flow_engine.dart';
import 'package:openmoney/services/cvm_fund_catalog_service.dart';
import 'package:openmoney/services/financial_insights_engine.dart';
import 'package:openmoney/services/investment_engine.dart';
import 'package:openmoney/services/investment_insights_engine.dart';
import 'package:openmoney/services/investment_quote_service.dart';
import 'package:openmoney/store/money_store.dart';

void main() {
  group('InvestmentEngine - Preço Médio de Compra e Venda', () {
    test('Compra múltipla com taxas calcula PM ponderado em centavos', () {
      final asset = InvestAsset(
        id: 'petr',
        ticker: 'PETR4',
        name: 'Petrobras PN',
        assetClass: InvestAssetClass.stock,
        accountId: 'inv1',
        currentPriceCents: 3800,
      );

      final ops = [
        InvestOperation(
          assetId: 'petr',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: '2026-01-10',
          quantity: 100,
          unitPriceCents: 3000,
          feesCents: 1000, // R$ 10,00 de taxa -> total 301000
        ),
        InvestOperation(
          assetId: 'petr',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: '2026-02-10',
          quantity: 100,
          unitPriceCents: 3400,
          feesCents: 1000, // total 341000
        ),
      ];

      final pos = InvestmentEngine.computeAssetPosition(asset, ops);
      expect(pos.currentQty, 200);
      expect(pos.currentCostBasisCents, 642000);
      expect(pos.avgBuyPriceCents, 3210); // R$ 32,10
      expect(pos.currentNetValueCents, 760000); // 200 * 38,00
      expect(pos.unrealizedPnlCents, 118000);
    });

    test('Venda parcial preserva PM de compra e calcula PM de venda e lucro realizado', () {
      final asset = InvestAsset(
        id: 'hglg',
        ticker: 'HGLG11',
        name: 'CSHG Logística',
        assetClass: InvestAssetClass.fii,
        accountId: 'inv1',
        currentPriceCents: 16000,
      );

      final ops = [
        InvestOperation(
          assetId: 'hglg',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: '2026-01-05',
          quantity: 100,
          unitPriceCents: 15000, // R$ 150,00 -> 1500000
        ),
        InvestOperation(
          assetId: 'hglg',
          accountId: 'inv1',
          type: InvestOpType.sell,
          date: '2026-03-05',
          quantity: 40,
          unitPriceCents: 17000,
          feesCents: 0, // R$ 6.800,00 líquido
        ),
        InvestOperation(
          assetId: 'hglg',
          accountId: 'inv1',
          type: InvestOpType.fiiYield,
          date: '2026-03-15',
          quantity: 1,
          unitPriceCents: 6600,
          totalCents: 6600,
        ),
      ];

      final pos = InvestmentEngine.computeAssetPosition(asset, ops);
      expect(pos.currentQty, 60);
      expect(pos.avgBuyPriceCents, 15000); // PM compra NÃO altera na venda!
      expect(pos.avgSellPriceCents, 17000); // PM venda
      expect(pos.realizedPnlCents, 80000); // 40 * (170 - 150) = R$ 800,00
      expect(pos.currentCostBasisCents, 900000);
      expect(pos.totalDividendsCents, 6600);
    });

    test('Amortização reduz PM e Split/Inplit ajustam quantidade preservando custo', () {
      final asset = InvestAsset(
        id: 'xpml',
        ticker: 'XPML11',
        name: 'XP Malls',
        assetClass: InvestAssetClass.fii,
        accountId: 'inv1',
      );
      final ops = [
        InvestOperation(
          assetId: 'xpml',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: '2026-01-01',
          quantity: 10,
          unitPriceCents: 10000, // 100.000
        ),
        InvestOperation(
          assetId: 'xpml',
          accountId: 'inv1',
          type: InvestOpType.amortization,
          date: '2026-02-01',
          quantity: 1,
          unitPriceCents: 10000,
          totalCents: 10000, // reduz custo para 90.000 -> PM 9.000
        ),
        InvestOperation(
          assetId: 'xpml',
          accountId: 'inv1',
          type: InvestOpType.split,
          date: '2026-03-01',
          quantity: 10, // 1:10 -> 100 cotas, PM 900
          unitPriceCents: 0,
          totalCents: 0,
        ),
      ];
      final pos = InvestmentEngine.computeAssetPosition(asset, ops);
      expect(pos.currentQty, 100);
      expect(pos.currentCostBasisCents, 90000);
      expect(pos.avgBuyPriceCents, 900);
    });

    test('Criptomoeda suporta 8 casas decimais na quantidade mantendo centavos inteiros', () {
      final btc = InvestAsset(
        id: 'btc',
        ticker: 'BTC',
        name: 'Bitcoin',
        assetClass: InvestAssetClass.crypto,
        accountId: 'inv1',
        currentPriceCents: 50000000, // R$ 500.000,00
      );
      final ops = [
        InvestOperation(
          assetId: 'btc',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: '2026-01-10',
          quantity: 0.00452100,
          unitPriceCents: 40000000, // R$ 400.000,00 -> ~180840 centavos
        ),
      ];
      final pos = InvestmentEngine.computeAssetPosition(btc, ops);
      expect(formatInvestQty(pos.currentQty, InvestAssetClass.crypto), '0,004521');
      expect(pos.currentGrossValueCents, (0.004521 * 50000000).round());
      expect(pos.unrealizedPnlCents, greaterThan(0));
    });

    test('Renda Fixa aplica IR regressivo no CDB e isenção na LCI', () {
      final indicators = MarketIndicators(cdiAnnual: 12.0);
      final cdb = InvestAsset(
        id: 'cdb1',
        ticker: 'CDB 110% CDI',
        name: 'CDB Banco X',
        assetClass: InvestAssetClass.fixedIncome,
        subType: 'CDB',
        accountId: 'inv1',
        indexer: InvestFixedIncomeIndexer.cdi,
        ratePct: 110.0,
        taxExempt: false,
      );
      final lci = InvestAsset(
        id: 'lci1',
        ticker: 'LCI 95% CDI',
        name: 'LCI Banco Y',
        assetClass: InvestAssetClass.fixedIncome,
        subType: 'LCI',
        accountId: 'inv1',
        indexer: InvestFixedIncomeIndexer.cdi,
        ratePct: 95.0,
        taxExempt: true,
      );

      final cdbOps = [
        InvestOperation(
          assetId: 'cdb1',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: '2026-01-01',
          quantity: 1,
          unitPriceCents: 1000000, // R$ 10.000,00
        ),
      ];
      final lciOps = [
        InvestOperation(
          assetId: 'lci1',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: '2026-01-01',
          quantity: 1,
          unitPriceCents: 1000000,
        ),
      ];

      final cdbPos = InvestmentEngine.computeAssetPosition(
        cdb,
        cdbOps,
        indicators: indicators,
        asOfDateIso: '2026-06-01', // ~151 dias -> IR 22.5%
      );
      final lciPos = InvestmentEngine.computeAssetPosition(
        lci,
        lciOps,
        indicators: indicators,
        asOfDateIso: '2026-06-01',
      );

      expect(cdbPos.irRatePct, 22.5);
      expect(cdbPos.estimatedTaxCents, greaterThan(0));
      expect(lciPos.irRatePct, 0.0);
      expect(lciPos.estimatedTaxCents, 0);
    });
  });

  group('MoneyStore - Integração Caixa Transferência (-) / (+) e Saldo Atualizado', () {
    test('Compra e venda geram Transferência (-) / (+) excluídas dos relatórios', () {
      final store = MoneyStore();
      final invAcc = Account(
        id: 'inv_acc',
        name: 'XP Investimentos',
        type: 'Investimento',
        opening: 1000000, // R$ 10.000,00 em caixa
      );
      store.db = Database(accounts: [invAcc]);

      final asset = InvestAsset(
        id: 'vale3',
        ticker: 'VALE3',
        name: 'Vale ON',
        assetClass: InvestAssetClass.stock,
        accountId: 'inv_acc',
        currentPriceCents: 7000, // R$ 70,00
      );
      store.addOrUpdateInvestAsset(asset);

      store.addInvestOperation(
        InvestOperation(
          assetId: 'vale3',
          accountId: 'inv_acc',
          type: InvestOpType.buy,
          date: todayISO(),
          quantity: 100,
          unitPriceCents: 6000, // R$ 6.000,00
        ),
        affectAccountCash: true,
      );

      // Caixa livre caiu para R$ 4.000,00
      expect(store.balance(invAcc), 400000);
      // Saldo atualizado da conta = R$ 4.000 (caixa) + R$ 7.000 (100 * 70) = R$ 11.000
      expect(store.accountTotalBalance(invAcc), 1100000);

      // Transação gerada é reconhecida como transferência e excluída de gastos
      final linkedTx = store.db.txs.first;
      expect(linkedTx.cat, 'Transferência (-)');
      expect(isTransferTransaction(linkedTx), isTrue);

      // Provento usa categoria configurável padrão 'Investimentos (+) › Dividendos'
      store.addInvestOperation(
        InvestOperation(
          assetId: 'vale3',
          accountId: 'inv_acc',
          type: InvestOpType.dividend,
          date: todayISO(),
          quantity: 1,
          unitPriceCents: 25000,
          totalCents: 25000,
        ),
        affectAccountCash: true,
      );
      expect(store.db.txs.last.cat, 'Investimentos (+) › Dividendos');
      expect(store.balance(invAcc), 425000);
    });

    test('updateInvestOperation atualiza operação e transação vinculada no caixa', () {
      final store = MoneyStore();
      final invAcc = Account(
        id: 'inv_acc',
        name: 'Corretora Cripto',
        type: 'Investimento',
        opening: 100000, // R$ 1.000,00
      );
      store.db = Database(accounts: [invAcc]);

      final usdc = InvestAsset(
        id: 'usdc',
        ticker: 'USDC',
        name: 'USD Coin',
        assetClass: InvestAssetClass.crypto,
        accountId: 'inv_acc',
        currentPriceCents: 560,
      );
      store.addOrUpdateInvestAsset(usdc);

      final op = InvestOperation(
        id: 'op_usdc_1',
        assetId: 'usdc',
        accountId: 'inv_acc',
        type: InvestOpType.buy,
        date: todayISO(),
        quantity: 10.036,
        unitPriceCents: 556,
        totalCents: 5584, // R$ 55,84 exato
      );
      store.addInvestOperation(op, affectAccountCash: true);

      expect(store.balance(invAcc), 100000 - 5584);
      expect(store.db.txs.length, 1);
      expect(store.db.txs.first.amt, -5584);

      // Edita para R$ 60,00
      store.updateInvestOperation(
        op.copyWith(quantity: 10.7, totalCents: 6000),
        affectAccountCash: true,
      );
      expect(store.balance(invAcc), 100000 - 6000);
      expect(store.db.txs.first.amt, -6000);

      // Edita desmarcando movimentação de caixa -> remove transação vinculada
      store.updateInvestOperation(
        op.copyWith(quantity: 10.7, totalCents: 6000),
        affectAccountCash: false,
      );
      expect(store.db.txs, isEmpty);
      expect(store.balance(invAcc), 100000);
    });

    test('Editar conta do ativo migra operações e transações vinculadas no caixa', () {
      final store = MoneyStore();
      final acc1 = Account(
        id: 'inv1',
        name: 'Corretora A',
        type: 'Investimento',
        opening: 50000,
      );
      final acc2 = Account(
        id: 'inv2',
        name: 'Corretora B',
        type: 'Investimento',
        opening: 50000,
      );
      store.db = Database(accounts: [acc1, acc2]);

      final asset = InvestAsset(
        id: 'ast_mig',
        ticker: 'BBAS3',
        name: 'Banco do Brasil',
        assetClass: InvestAssetClass.stock,
        accountId: 'inv1',
        currentPriceCents: 2800,
      );
      store.addOrUpdateInvestAsset(asset);

      store.addInvestOperation(
        InvestOperation(
          id: 'op_mig',
          assetId: 'ast_mig',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: todayISO(),
          quantity: 10,
          unitPriceCents: 2500,
          totalCents: 25000,
        ),
        affectAccountCash: true,
      );

      expect(store.balance(acc1), 25000);
      expect(store.balance(acc2), 50000);

      // Edita o ativo mudando de Corretora A -> Corretora B
      store.addOrUpdateInvestAsset(asset.copyWith(accountId: 'inv2'));

      expect(store.db.investOps.first.accountId, 'inv2');
      expect(store.db.txs.first.acc, 'inv2');
      expect(store.balance(acc1), 50000); // restaurado
      expect(store.balance(acc2), 25000); // debitado na nova conta
      expect(store.accountTotalBalance(acc2), 53000); // 25000 caixa + 28000 ativos
    });

    test('Mesmo ativo comprado em duas corretoras consolida global e separa por corretora', () {
      final store = MoneyStore();
      final xp = Account(id: 'xp', name: 'XP', type: 'Investimento', opening: 0);
      final rico = Account(id: 'rico', name: 'Rico', type: 'Investimento', opening: 0);
      store.db = Database(accounts: [xp, rico]);

      final petr = InvestAsset(
        id: 'petr4',
        ticker: 'PETR4',
        name: 'Petrobras',
        assetClass: InvestAssetClass.stock,
        accountId: 'xp',
        currentPriceCents: 4000,
      );
      store.addOrUpdateInvestAsset(petr);

      store.addInvestOperation(
        InvestOperation(
          assetId: 'petr4',
          accountId: 'xp',
          type: InvestOpType.initialPosition,
          date: '2026-01-10',
          quantity: 100,
          unitPriceCents: 3000,
        ),
        affectAccountCash: false,
      );
      store.addInvestOperation(
        InvestOperation(
          assetId: 'petr4',
          accountId: 'rico',
          type: InvestOpType.initialPosition,
          date: '2026-02-10',
          quantity: 50,
          unitPriceCents: 3600,
        ),
        affectAccountCash: false,
      );

      final xpSummary = store.portfolioSummary(accountId: 'xp');
      final ricoSummary = store.portfolioSummary(accountId: 'rico');
      final globalSummary = store.portfolioSummary();

      expect(xpSummary.positions.single.currentQty, 100);
      expect(xpSummary.totalMarketValueNetCents, 400000);
      expect(ricoSummary.positions.single.currentQty, 50);
      expect(ricoSummary.totalMarketValueNetCents, 200000);
      expect(globalSummary.positions.single.currentQty, 150);
      expect(globalSummary.positions.single.avgBuyPriceCents, 3200);
      expect(store.accountTotalBalance(rico), 200000);
    });

    test('InvestmentQuoteService parseBinancePriceJson, CoinGecko e normalização cripto', () {
      expect(
        InvestmentQuoteService.parseBinancePriceJson(
            '{"symbol":"USDCBRL","price":"5.78500000"}'),
        closeTo(5.785, 1e-6),
      );
      expect(
        InvestmentQuoteService.parseCoinbasePriceJson(
            '{"data":{"base":"BTC","currency":"BRL","amount":"542100.50"}}'),
        closeTo(542100.50, 1e-6),
      );
      expect(
        InvestmentQuoteService.parseMercadoBitcoinPriceJson(
            '{"ticker":{"last":"541990.00"}}'),
        closeTo(541990.00, 1e-6),
      );
      final bcbSeries = InvestmentQuoteService.parseBcbDailySeriesJson(
        '[{"data":"08/10/2026","valor":"0.055131"},{"data":"09/10/2026","valor":"0.055131"}]',
      );
      expect(bcbSeries['2026-10-08'], closeTo(0.055131, 1e-8));
      expect(bcbSeries['2026-10-09'], closeTo(0.055131, 1e-8));
      final cg = InvestmentQuoteService.parseCoinGeckoPricesJson(
        '{"bitcoin":{"brl":540123.45,"usd":93500},"usd-coin":{"brl":5.79,"usd":1.0}}',
      );
      expect(cg['bitcoin']?['brl'], 540123.45);
      expect(cg['usd-coin']?['brl'], 5.79);

      expect(InvestmentQuoteService.normalizedCryptoBase('BITCOIN'), 'BTC');
      expect(InvestmentQuoteService.normalizedCryptoBase('usdc-brl'), 'USDC');
      expect(
        InvestmentQuoteService.yahooSymbolFor(InvestAsset(
          ticker: 'BITCOIN',
          name: 'Bitcoin',
          assetClass: InvestAssetClass.crypto,
          accountId: 'inv1',
        )),
        'BTC-BRL',
      );
    });

    test('estimateSellIr calcula IR regressivo FIFO nas 4 faixas e gera lançamento de IR no resgate', () {
      final cdb = InvestAsset(
        id: 'cdb_ir',
        ticker: 'CDB 110% CDI',
        name: 'CDB Banco X',
        assetClass: InvestAssetClass.fixedIncome,
        subType: 'CDB',
        accountId: 'inv1',
        taxExempt: false,
      );
      final buyOp = InvestOperation(
        id: 'buy_cdb',
        assetId: 'cdb_ir',
        accountId: 'inv1',
        type: InvestOpType.buy,
        date: '2025-01-01',
        quantity: 1,
        unitPriceCents: 1000000, // R$ 10.000,00
        totalCents: 1000000,
      );

      // <= 180 dias -> 22.5% sobre R$ 1.000,00 de lucro = R$ 225,00
      final e180 = InvestmentEngine.estimateSellIr(
        asset: cdb,
        priorOps: [buyOp],
        sellDateIso: '2025-05-01', // 120 dias
        sellQty: 1,
        grossSellCents: 1100000,
      );
      expect(e180.irCents, 22500);
      expect(e180.effectiveRatePct, closeTo(22.5, 0.1));

      // 181-360 dias -> 20.0% = R$ 200,00
      final e360 = InvestmentEngine.estimateSellIr(
        asset: cdb,
        priorOps: [buyOp],
        sellDateIso: '2025-09-01', // 243 dias
        sellQty: 1,
        grossSellCents: 1100000,
      );
      expect(e360.irCents, 20000);

      // 361-720 dias -> 17.5% = R$ 175,00
      final e720 = InvestmentEngine.estimateSellIr(
        asset: cdb,
        priorOps: [buyOp],
        sellDateIso: '2026-03-01', // 424 dias
        sellQty: 1,
        grossSellCents: 1100000,
      );
      expect(e720.irCents, 17500);

      // > 720 dias -> 15.0% = R$ 150,00
      final eOver = InvestmentEngine.estimateSellIr(
        asset: cdb,
        priorOps: [buyOp],
        sellDateIso: '2027-02-01', // 761 dias
        sellQty: 1,
        grossSellCents: 1100000,
      );
      expect(eOver.irCents, 15000);

      // MoneyStore: venda cria Transferência (+) bruto e Investimentos (-) › IR negativo
      final store = MoneyStore();
      final invAcc = Account(
        id: 'inv1',
        name: 'Corretora',
        type: 'Investimento',
        opening: 1000000,
      );
      store.db = Database(accounts: [invAcc]);
      store.addOrUpdateInvestAsset(cdb);
      store.addInvestOperation(buyOp, affectAccountCash: true);
      expect(store.balance(invAcc), 0);

      final sellOp = InvestOperation(
        id: 'sell_cdb',
        assetId: 'cdb_ir',
        accountId: 'inv1',
        type: InvestOpType.sell,
        date: '2026-03-01',
        quantity: 1,
        unitPriceCents: 1100000,
        taxCents: 17500,
        totalCents: 1100000,
      );
      store.addInvestOperation(sellOp, affectAccountCash: true);

      // Saldo líquido recebido = R$ 11.000 - R$ 175 IR = R$ 10.825,00
      expect(store.balance(invAcc), 1082500);
      final irTx = store.db.txs.where((t) => t.cat == 'Investimentos (-) › IR').toList();
      expect(irTx.length, 1);
      expect(irTx.first.amt, -17500);

      // Excluir a venda remove tanto Transferência (+) quanto o lançamento de IR
      store.deleteInvestOperation('sell_cdb');
      expect(store.db.txs.where((t) => t.cat == 'Investimentos (-) › IR'), isEmpty);
      expect(store.balance(invAcc), 0);

      // ensureCategoryPath cria pai e filha automaticamente se não existir
      expect(store.allCategoryPaths('Despesa').contains('Investimentos (-) › IR'), isTrue);

      // InvestAsset.inactive preserva no round-trip JSON
      final inactiveCdb = cdb.copyWith(inactive: true);
      final roundTrip = InvestAsset.fromJson(inactiveCdb.toJson());
      expect(roundTrip.inactive, isTrue);
    });

    test('AnalyticsEngine inclui valor atualizado da carteira no Patrimônio Líquido', () {
      final store = MoneyStore();
      final invAcc = Account(
        id: 'inv1',
        name: 'Corretora',
        type: 'Investimento',
        opening: 1000000, // R$ 10.000,00
      );
      store.db = Database(accounts: [invAcc]);

      final petr = InvestAsset(
        id: 'petr4',
        ticker: 'PETR4',
        name: 'Petrobras',
        assetClass: InvestAssetClass.stock,
        accountId: 'inv1',
        currentPriceCents: 4200, // R$ 42,00
      );
      store.addOrUpdateInvestAsset(petr);
      store.addInvestOperation(
        InvestOperation(
          id: 'buy_petr',
          assetId: 'petr4',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: todayISO(),
          quantity: 100,
          unitPriceCents: 4000, // R$ 4.000,00 aplicados -> R$ 6.000 caixa
          totalCents: 400000,
        ),
        affectAccountCash: true,
      );

      final curYM = todayISO().substring(0, 7);
      final snap = AnalyticsEngine.compute(
        store,
        AnalyticsFilter(fromYM: curYM, toYM: curYM, isAllTime: true),
      );
      // Caixa R$ 6.000 + Carteira R$ 4.200 = R$ 10.200,00
      expect(snap.cashNetWorth, 600000);
      expect(snap.investmentsNetWorth, 420000);
      expect(snap.netWorth, 1020000);
    });

    test('Calendário ANBIMA exclui fins de semana, feriados móveis e 20/11 >= 2024', () {
      // Páscoa de 2026 é 05/04/2026: Carnaval 16-17/02, Sexta Santa 03/04, Corpus Christi 04/06
      expect(InvestmentEngine.easterSunday(2026), DateTime(2026, 4, 5));
      expect(InvestmentEngine.isAnbimaBusinessDay(DateTime(2026, 2, 16)), isFalse);
      expect(InvestmentEngine.isAnbimaBusinessDay(DateTime(2026, 2, 17)), isFalse);
      expect(InvestmentEngine.isAnbimaBusinessDay(DateTime(2026, 4, 3)), isFalse);
      expect(InvestmentEngine.isAnbimaBusinessDay(DateTime(2026, 6, 4)), isFalse);
      expect(InvestmentEngine.isAnbimaBusinessDay(DateTime(2026, 11, 20)), isFalse);
      // 20/11/2023 (segunda) ainda não era feriado nacional
      expect(InvestmentEngine.isAnbimaBusinessDay(DateTime(2023, 11, 20)), isTrue);
      // 29/12/2025 -> 26/11/2026 possui exatamente 227 dias úteis ANBIMA
      expect(
        InvestmentEngine.businessDaysAnbima(
          DateTime(2025, 12, 29),
          DateTime(2026, 11, 26),
        ),
        227,
      );
    });

    test('CDB Prefixado 14,38% a.a. usa dias úteis ANBIMA e exibe bruto como principal', () {
      final cdbPre = InvestAsset(
        id: 'cdb_pre',
        ticker: 'CDB PRE 14,38%',
        name: 'CDB Prefixado',
        assetClass: InvestAssetClass.fixedIncome,
        subType: 'CDB',
        accountId: 'inv1',
        indexer: InvestFixedIncomeIndexer.prefixado,
        ratePct: 14.38,
      );
      final ops = [
        InvestOperation(
          assetId: 'cdb_pre',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: '2025-12-29',
          quantity: 1,
          unitPriceCents: 500000,
          totalCents: 500000,
        ),
      ];
      final pos = InvestmentEngine.computeAssetPosition(
        cdbPre,
        ops,
        asOfDateIso: '2026-11-26',
      );
      // 332 dias corridos -> alíquota regressiva 20%
      expect(pos.daysHeld, 332);
      expect(pos.irRatePct, 20.0);
      expect(pos.currentGrossValueCents, inInclusiveRange(564200, 564500));
      expect(pos.estimatedTaxCents,
          ((pos.currentGrossValueCents - 500000) * 0.20).round());
      expect(pos.currentNetValueCents,
          pos.currentGrossValueCents - pos.estimatedTaxCents);
      expect(pos.unrealizedPnlCents, pos.currentGrossValueCents - 500000);
    });

    test('CDB Pós-fixado acumula histórico diário do CDI e usa fallback quando falta data', () {
      final indicators = MarketIndicators(
        cdiAnnual: 14.90,
        cdiDailySeries: {
          '2026-10-08': 0.055131,
          '2026-10-09': 0.055131,
          // 10 e 11 são sábado/domingo; 12/10 é feriado; 13/10 com taxa maior
          '2026-10-13': 0.060000,
        },
      );
      final cdbCdi = InvestAsset(
        id: 'cdb_cdi',
        ticker: 'CDB 100% CDI',
        name: 'CDB Pós-fixado',
        assetClass: InvestAssetClass.fixedIncome,
        subType: 'CDB',
        accountId: 'inv1',
        indexer: InvestFixedIncomeIndexer.cdi,
        ratePct: 100.0,
      );
      final ops = [
        InvestOperation(
          assetId: 'cdb_cdi',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: '2026-10-08',
          quantity: 1,
          unitPriceCents: 500000,
          totalCents: 500000,
        ),
      ];
      // Até 15/10: 08, 09, 13 (da série) + 14 (fallback dia útil)
      final pos = InvestmentEngine.computeAssetPosition(
        cdbCdi,
        ops,
        indicators: indicators,
        asOfDateIso: '2026-10-15',
      );
      expect(pos.currentGrossValueCents, greaterThan(501100));
      expect(pos.currentGrossValueCents, lessThan(501200));
    });

    test('tesouroBondKeyForAsset normaliza títulos com taxa e parseTesouroTransparenteCsv extrai PU Venda', () {
      InvestAsset makeTesouro(String ticker, {String name = '', String? mat}) =>
          InvestAsset(
            ticker: ticker,
            name: name.isEmpty ? ticker : name,
            assetClass: InvestAssetClass.tesouro,
            accountId: 'inv1',
            maturityDate: mat,
          );

      expect(
        InvestmentQuoteService.tesouroBondKeyForAsset(
          makeTesouro('TESOURO IPCA+ 2029 / IPCA + 7,89%'),
        ),
        'ipca:2029',
      );
      expect(
        InvestmentQuoteService.tesouroBondKeyForAsset(
          makeTesouro('TESOURO IPCA+ 2040 / IPCA + 6,91%'),
        ),
        'ipca:2040',
      );
      expect(
        InvestmentQuoteService.tesouroBondKeyForAsset(
          makeTesouro('TESOURO IPCA+ 2040 / IPCA + 7,11%'),
        ),
        'ipca:2040',
      );
      expect(
        InvestmentQuoteService.tesouroBondKeyForAsset(
          makeTesouro('Tesouro Direto Prefixado 2032'),
        ),
        'prefixado:2032',
      );
      expect(
        InvestmentQuoteService.tesouroBondKeyForAsset(
          makeTesouro('Tesouro Direto IPCA+ 2050'),
        ),
        'ipca:2050',
      );
      expect(
        InvestmentQuoteService.tesouroBondKeyForAsset(
          makeTesouro('Tesouro IPCA+ com Juros Semestrais 2035'),
        ),
        'ipca_juros:2035',
      );
      expect(
        InvestmentQuoteService.tesouroBondKeyForAsset(
          makeTesouro('Tesouro Selic 2029'),
        ),
        'selic:2029',
      );
      expect(
        InvestmentQuoteService.tesouroBondKeyForAsset(
          makeTesouro('Tesouro Renda+ 2030'),
        ),
        'renda_mais:2030',
      );

      const csvSample =
          'Tipo Titulo;Data Vencimento;Data Base;Taxa Compra Manha;Taxa Venda Manha;PU Compra Manha;PU Venda Manha;PU Base Manha\n'
          'Tesouro IPCA+;15/05/2029;24/11/2026;7,50;7,62;4000,00;3980,00;3980,00\n'
          'Tesouro IPCA+;15/05/2029;25/11/2026;7,45;7,57;4010,85;3998,28;3998,28\n'
          'Tesouro Prefixado;01/01/2032;25/11/2026;15,27;15,39;486,69;483,85;483,85\n'
          'Tesouro IPCA+;15/08/2050;25/11/2026;7,57;7,69;855,83;833,28;833,28\n'
          'Tesouro Renda+ Aposentadoria Extra;15/12/2049;25/11/2026;7,40;7,52;150,10;145,20;145,20\n'
          'Linha truncada pelo Range';

      final parsed =
          InvestmentQuoteService.parseTesouroTransparenteCsv(csvSample);
      expect(parsed['ipca:2029']?.puVenda, closeTo(3998.28, 1e-6));
      expect(parsed['ipca:2029']?.dataBaseIso, '2026-11-25');
      expect(parsed['prefixado:2032']?.puVenda, closeTo(483.85, 1e-6));
      expect(parsed['ipca:2050']?.puVenda, closeTo(833.28, 1e-6));
      expect(parsed['renda_mais:2049']?.puVenda, closeTo(145.20, 1e-6));
      expect(parsed['renda_mais:2030']?.puVenda, closeTo(145.20, 1e-6));
    });

    test('parseB3FiiDividendsJson, openQtyByAccountOnDate e syncAndScheduleFiiDividends sem duplicar', () async {
      const sampleJson = '''
      {
        "cashDividends": [
          {
            "assetIssued": "BRBTLGCTF000",
            "paymentDate": "25/11/2026",
            "rate": "0,81000000000",
            "relatedTo": "Outubro-2026/2026",
            "approvedOn": "13/11/2026",
            "isinCode": "BRBTLGCTF000",
            "label": "RENDIMENTO",
            "lastDatePrior": "13/11/2026"
          },
          {
            "assetIssued": "BRBTLGR29M15",
            "paymentDate": "25/11/2026",
            "rate": "0,55738698200",
            "relatedTo": "Outubro-2026/2026",
            "approvedOn": "13/11/2026",
            "isinCode": "BRBTLGR29M15",
            "label": "RENDIMENTO",
            "lastDatePrior": "13/11/2026"
          }
        ]
      }
      ''';
      final events =
          InvestmentQuoteService.parseB3FiiDividendsJson('BTLG11', sampleJson);
      expect(events.length, 1); // Ignora recibo BRBTLGR29M15
      expect(events.single.paymentDateIso, '2026-11-25');
      expect(events.single.lastDatePriorIso, '2026-11-13');
      expect(events.single.ratePerQuota, closeTo(0.81, 1e-6));

      // Também aceita JSON duplamente encodado (string JSON retornada pela API B3)
      final doubleEncodedEvents =
          InvestmentQuoteService.parseB3FiiDividendsJson(
        'BTLG11',
        jsonEncode(sampleJson),
      );
      expect(doubleEncodedEvents.length, 1);
      expect(doubleEncodedEvents.single.paymentDateIso, '2026-11-25');
      expect(doubleEncodedEvents.single.ratePerQuota, closeTo(0.81, 1e-6));

      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'xp', name: 'XP', type: 'Investimento', opening: 0),
        ],
      );
      final btlg = InvestAsset(
        id: 'btlg',
        ticker: 'BTLG11',
        name: 'BTG Pactual Logística',
        assetClass: InvestAssetClass.fii,
        accountId: 'xp',
      );
      store.addOrUpdateInvestAsset(btlg);
      store.addInvestOperation(
        InvestOperation(
          id: 'buy_before',
          assetId: 'btlg',
          accountId: 'xp',
          type: InvestOpType.buy,
          date: '2026-11-10',
          quantity: 100,
          unitPriceCents: 10000,
          totalCents: 1000000,
        ),
        affectAccountCash: false,
      );
      // Compra após Data-Com (13/11) não deve entrar no cálculo do dividendo
      store.addInvestOperation(
        InvestOperation(
          id: 'buy_after',
          assetId: 'btlg',
          accountId: 'xp',
          type: InvestOpType.buy,
          date: '2026-11-18',
          quantity: 50,
          unitPriceCents: 10000,
          totalCents: 500000,
        ),
        affectAccountCash: false,
      );

      final qtyOnCom = InvestmentEngine.openQtyByAccountOnDate(
        assetId: 'btlg',
        ops: store.db.investOps,
        asOfDateIso: '2026-11-13',
      );
      expect(qtyOnCom['xp'], 100);

      final futurePay = DateTime.now().add(const Duration(days: 5));
      final futurePayIso =
          '${futurePay.year}-${futurePay.month.toString().padLeft(2, '0')}-${futurePay.day.toString().padLeft(2, '0')}';

      final res1 = await store.syncAndScheduleFiiDividends(
        preloadedEvents: {
          'btlg': [
            FiiDividendEvent(
              ticker: 'BTLG11',
              paymentDateIso: futurePayIso,
              lastDatePriorIso: '2026-11-13',
              ratePerQuota: 0.81,
              label: 'RENDIMENTO',
              relatedTo: 'Outubro-2026/2026',
              isinCode: 'BRBTLGCTF000',
            ),
          ],
        },
      );
      expect(res1.scheduledCount, 1);
      expect(res1.queriedAssetsCount, 1);
      expect(res1.assetsWithB3DataCount, 1);
      expect(res1.noQtyOnComDateCount, 0);
      expect(store.investDividendCategory, 'Investimentos (+) › Dividendos');
      final divOp = store.db.investOps
          .firstWhere((o) => o.type == InvestOpType.fiiYield);
      expect(divOp.totalCents, 8100); // 100 cotas * 0,81
      final divTx = store.db.txs.firstWhere((t) => t.id == divOp.linkedTxId);
      expect(divTx.cat, 'Investimentos (+) › Dividendos');
      expect(divTx.rec, isFalse);

      // Segunda execução deduplica e não agenda novamente
      final res2 = await store.syncAndScheduleFiiDividends(
        preloadedEvents: {
          'btlg': [
            FiiDividendEvent(
              ticker: 'BTLG11',
              paymentDateIso: futurePayIso,
              lastDatePriorIso: '2026-11-13',
              ratePerQuota: 0.81,
              label: 'RENDIMENTO',
              relatedTo: 'Outubro-2026/2026',
              isinCode: 'BRBTLGCTF000',
            ),
          ],
        },
      );
      expect(res2.scheduledCount, 0);
      expect(res2.skippedCount, 1);

      // Evento cuja Data-Com é anterior à posição inicial contabiliza em noQtyOnComDateCount
      final resBeforeCom = await store.syncAndScheduleFiiDividends(
        preloadedEvents: {
          'btlg': [
            FiiDividendEvent(
              ticker: 'BTLG11',
              paymentDateIso: futurePayIso,
              lastDatePriorIso: '2026-10-31',
              ratePerQuota: 0.78,
              label: 'RENDIMENTO',
              relatedTo: 'Setembro-2026/2026',
              isinCode: 'BRBTLGCTF000',
            ),
          ],
        },
      );
      expect(resBeforeCom.scheduledCount, 0);
      expect(resBeforeCom.assetsWithB3DataCount, 1);
      expect(resBeforeCom.noQtyOnComDateCount, 1);
    });

    test('parseB3StockDividendsJson filtra ISIN da ação e agenda Dividendo + JCP (15% IR) na mesma data', () async {
      const sampleStockJson = '''
      [
        {
          "code": "PETR",
          "cashDividends": [
            {
              "assetIssued": "BRPETRACNOR9",
              "paymentDate": "21/12/2026",
              "rate": "0,50000000000",
              "relatedTo": "Anual/2026",
              "approvedOn": "06/08/2026",
              "isinCode": "BRPETRACNOR9",
              "label": "DIVIDENDO",
              "lastDatePrior": "21/08/2026"
            },
            {
              "assetIssued": "BRPETRACNPR6",
              "paymentDate": "21/12/2026",
              "rate": "0,50000000000",
              "relatedTo": "Anual/2026",
              "approvedOn": "06/08/2026",
              "isinCode": "BRPETRACNPR6",
              "label": "DIVIDENDO",
              "lastDatePrior": "21/08/2026"
            },
            {
              "assetIssued": "BRPETRACNPR6",
              "paymentDate": "21/12/2026",
              "rate": "0,20000000000",
              "relatedTo": "Anual/2026",
              "approvedOn": "06/08/2026",
              "isinCode": "BRPETRACNPR6",
              "label": "JRS CAP PROPRIO",
              "lastDatePrior": "21/08/2026"
            }
          ]
        }
      ]
      ''';
      final parsedPetr4 = InvestmentQuoteService.parseB3StockDividendsJson(
        'PETR4',
        sampleStockJson,
      );
      expect(parsedPetr4.length, 2); // Apenas BRPETRACNPR6 (PN), ignora ACNOR (ON)
      expect(parsedPetr4.where((e) => e.isDividend).length, 1);
      expect(parsedPetr4.where((e) => e.isJcp).length, 1);

      final parsedPetr4Double =
          InvestmentQuoteService.parseB3StockDividendsJson(
        'PETR4',
        jsonEncode(sampleStockJson),
      );
      expect(parsedPetr4Double.length, 2);
      expect(parsedPetr4Double.where((e) => e.isDividend).length, 1);
      expect(parsedPetr4Double.where((e) => e.isJcp).length, 1);

      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'xp', name: 'XP', type: 'Investimento', opening: 0),
        ],
      );
      final petr4 = InvestAsset(
        id: 'petr4',
        ticker: 'PETR4',
        name: 'Petrobras PN',
        assetClass: InvestAssetClass.stock,
        accountId: 'xp',
      );
      store.addOrUpdateInvestAsset(petr4);
      store.addInvestOperation(
        InvestOperation(
          id: 'buy_petr4',
          assetId: 'petr4',
          accountId: 'xp',
          type: InvestOpType.buy,
          date: '2026-08-10',
          quantity: 100,
          unitPriceCents: 3800,
          totalCents: 380000,
        ),
        affectAccountCash: false,
      );

      final futurePay = DateTime.now().add(const Duration(days: 10));
      final futurePayIso =
          '${futurePay.year}-${futurePay.month.toString().padLeft(2, '0')}-${futurePay.day.toString().padLeft(2, '0')}';

      final res = await store.syncAndScheduleFiiDividends(
        preloadedEvents: {
          'petr4': [
            FiiDividendEvent(
              ticker: 'PETR4',
              paymentDateIso: futurePayIso,
              lastDatePriorIso: '2026-08-21',
              ratePerQuota: 0.50,
              label: 'DIVIDENDO',
              relatedTo: 'Anual/2026',
              isinCode: 'BRPETRACNPR6',
            ),
            FiiDividendEvent(
              ticker: 'PETR4',
              paymentDateIso: futurePayIso,
              lastDatePriorIso: '2026-08-21',
              ratePerQuota: 0.20,
              label: 'JRS CAP PROPRIO',
              relatedTo: 'Anual/2026',
              isinCode: 'BRPETRACNPR6',
            ),
          ],
        },
      );
      expect(res.scheduledCount, 2);
      final divOp = store.db.investOps
          .firstWhere((o) => o.type == InvestOpType.dividend);
      final jcpOp =
          store.db.investOps.firstWhere((o) => o.type == InvestOpType.jcp);
      expect(divOp.totalCents, 5000); // 100 * 0,50
      expect(jcpOp.taxCents, 300); // 15% de R$ 20,00 = R$ 3,00
      expect(jcpOp.totalCents, 1700); // R$ 17,00 líquido na conta
      expect(res.fallbackAssetsCount, 0);
    });

    test('parseFundamentusFiiDividendsHtml e parseFundamentusStockDividendsHtml fazem fallback e preenchem source', () async {
      const fiiHtml = '''
      <table>
        <thead><tr><th>Data-Com</th><th>Tipo</th><th>Pagamento</th><th>Valor</th></tr></thead>
        <tbody>
          <tr><td>30/11/2026</td><td>Rendimento</td><td>14/12/2026</td><td>0,10</td></tr>
          <tr><td>30/10/2026</td><td>Rendimento</td><td>16/11/2026</td><td>0,10</td></tr>
        </tbody>
      </table>
      ''';
      final fiiEvents =
          InvestmentQuoteService.parseFundamentusFiiDividendsHtml('MXRF11', fiiHtml);
      expect(fiiEvents.length, 2);
      expect(fiiEvents.first.paymentDateIso, '2026-12-14');
      expect(fiiEvents.first.lastDatePriorIso, '2026-11-30');
      expect(fiiEvents.first.ratePerQuota, closeTo(0.10, 1e-6));
      expect(fiiEvents.first.source, 'Fundamentus');

      const stockHtml = '''
      <table>
        <thead><tr><th>Data-Com</th><th>Valor</th><th>Tipo</th><th>Pagamento</th><th>Por quantas</th></tr></thead>
        <tbody>
          <tr><td>07/12/2026</td><td>2,4208</td><td>DIVIDENDO</td><td>23/12/2026</td><td>2</td></tr>
          <tr><td>21/08/2026</td><td>0,2025</td><td>JRS CAP PROPRIO</td><td>21/12/2026</td><td>1</td></tr>
        </tbody>
        <tbody>
          <tr><td>2026</td><td>2,6233</td></tr>
        </tbody>
      </table>
      ''';
      final stockEvents =
          InvestmentQuoteService.parseFundamentusStockDividendsHtml('PETR4', stockHtml);
      expect(stockEvents.length, 2);
      expect(stockEvents.first.paymentDateIso, '2026-12-23');
      expect(stockEvents.first.ratePerQuota, closeTo(1.2104, 1e-6));
      expect(stockEvents.first.source, 'Fundamentus');
      expect(stockEvents.last.isJcp, isTrue);

      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'xp', name: 'XP', type: 'Investimento', opening: 0),
        ],
      );
      store.addOrUpdateInvestAsset(InvestAsset(
        id: 'mxrf',
        ticker: 'MXRF11',
        name: 'Maxi Renda',
        assetClass: InvestAssetClass.fii,
        accountId: 'xp',
      ));
      store.addInvestOperation(
        InvestOperation(
          id: 'buy_mxrf',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.buy,
          date: '2026-10-01',
          quantity: 100,
          unitPriceCents: 950,
          totalCents: 95000,
        ),
        affectAccountCash: false,
      );

      final futurePay = DateTime.now().add(const Duration(days: 5));
      final futurePayIso =
          '${futurePay.year}-${futurePay.month.toString().padLeft(2, '0')}-${futurePay.day.toString().padLeft(2, '0')}';

      final res = await store.syncAndScheduleFiiDividends(
        preloadedEvents: {
          'mxrf': [
            FiiDividendEvent(
              ticker: 'MXRF11',
              paymentDateIso: futurePayIso,
              lastDatePriorIso: '2026-11-30',
              ratePerQuota: 0.10,
              label: 'RENDIMENTO',
              relatedTo: '',
              isinCode: '',
              source: 'Fundamentus',
            ),
          ],
        },
      );
      expect(res.scheduledCount, 1);
      expect(res.fallbackAssetsCount, 1);
      final op = store.db.investOps.firstWhere((o) => o.type == InvestOpType.fiiYield);
      expect(op.memo, startsWith('Fundamentus '));
    });

    test('Provisionamento mensal de proventos projeta FIIs até Dez/(ano+1), promove para oficial e recalcula em compras/vendas', () async {
      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'xp', name: 'XP', type: 'Investimento', opening: 0),
        ],
      );
      final mxrf = InvestAsset(
        id: 'mxrf',
        ticker: 'MXRF11',
        name: 'Maxi Renda',
        assetClass: InvestAssetClass.fii,
        accountId: 'xp',
      );
      final petr = InvestAsset(
        id: 'petr',
        ticker: 'PETR4',
        name: 'Petrobras',
        assetClass: InvestAssetClass.stock,
        accountId: 'xp',
      );
      store.addOrUpdateInvestAsset(mxrf);
      store.addOrUpdateInvestAsset(petr);
      store.addInvestOperation(
        InvestOperation(
          id: 'buy_mxrf_1',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.buy,
          date: '2026-10-01',
          quantity: 100,
          unitPriceCents: 950,
          totalCents: 95000,
        ),
        affectAccountCash: false,
      );
      store.addInvestOperation(
        InvestOperation(
          id: 'buy_petr_1',
          assetId: 'petr',
          accountId: 'xp',
          type: InvestOpType.buy,
          date: '2026-10-01',
          quantity: 50,
          unitPriceCents: 3800,
          totalCents: 190000,
        ),
        affectAccountCash: false,
      );

      final refNow = DateTime(2026, 12, 17);
      // 1) Sincroniza Dez/2026 oficial do MXRF11 (R$ 0,095) e Nov/2026 de PETR4
      //    Por padrão, apenas FIIs são provisionados até 2027-12 (12 meses).
      final res1 = await store.syncAndScheduleFiiDividends(
        nowOverride: refNow,
        provisionForecasts: true,
        includeStocksInForecast: false,
        forecastEndDateIso: '2027-12-31',
        preloadedEvents: {
          'mxrf': [
            FiiDividendEvent(
              ticker: 'MXRF11',
              paymentDateIso: '2026-12-14',
              lastDatePriorIso: '2026-11-30',
              ratePerQuota: 0.095,
              label: 'RENDIMENTO',
              relatedTo: 'Nov/2026',
              isinCode: 'BRMXRFCTF008',
            ),
          ],
          'petr': [
            FiiDividendEvent(
              ticker: 'PETR4',
              paymentDateIso: '2026-12-21',
              lastDatePriorIso: '2026-11-20',
              ratePerQuota: 0.50,
              label: 'DIVIDENDO',
              relatedTo: '2026',
              isinCode: 'BRPETRACNPR6',
            ),
          ],
        },
      );

      expect(res1.scheduledCount, 2); // MXRF11 + PETR4 oficiais
      expect(res1.promotedCount, 0);
      expect(res1.forecastedCount, 12); // Jan/2027..Dez/2027 para MXRF11

      final estimatedOps =
          store.db.investOps.where((o) => o.isEstimated).toList();
      expect(estimatedOps.length, 12);
      expect(estimatedOps.every((o) => o.assetId == 'mxrf'), isTrue);
      expect(estimatedOps.first.date, '2027-01-14');
      expect(estimatedOps.last.date, '2027-12-14');
      expect(estimatedOps.first.totalCents, 950); // 100 * 0,095 = R$ 9,50
      expect(
        estimatedOps.every((o) {
          final tx = store.db.txs.firstWhere((t) => t.id == o.linkedTxId);
          return !tx.rec && tx.amt == 950;
        }),
        isTrue,
      );

      // Blindagem contábil: totalDividendsCents ignora isEstimated
      final mxrfPos = InvestmentEngine.computeAssetPosition(
        mxrf,
        store.db.investOps.where((o) => o.assetId == 'mxrf').toList(),
      );
      expect(mxrfPos.totalDividendsCents, 950); // apenas Dez/2026 oficial

      // 2) Compra de +100 cotas em 2026-12-20 recalcula todas as 12 previsões
      store.addInvestOperation(
        InvestOperation(
          id: 'buy_mxrf_2',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.buy,
          date: '2026-12-20',
          quantity: 100,
          unitPriceCents: 960,
          totalCents: 96000,
        ),
        affectAccountCash: false,
      );
      final afterBuyOps =
          store.db.investOps.where((o) => o.isEstimated).toList();
      expect(afterBuyOps.length, 12);
      expect(afterBuyOps.every((o) => o.quantity == 200 && o.totalCents == 1900),
          isTrue);

      // 3) Quando sai o provento oficial de Jan/2027 (ex: R$ 0,10 no dia 15),
      //    promove a previsão de Jan/2027 para oficial e atualiza Fev..Dez para 0,10
      final res2 = await store.syncAndScheduleFiiDividends(
        nowOverride: DateTime(2027, 1, 5),
        lookbackDays: 30,
        provisionForecasts: true,
        forecastEndDateIso: '2027-12-31',
        preloadedEvents: {
          'mxrf': [
            FiiDividendEvent(
              ticker: 'MXRF11',
              paymentDateIso: '2027-01-15',
              lastDatePriorIso: '2026-12-30',
              ratePerQuota: 0.10,
              label: 'RENDIMENTO',
              relatedTo: 'Dez/2026',
              isinCode: 'BRMXRFCTF008',
            ),
          ],
        },
      );
      expect(res2.promotedCount, 1);
      final janOfficial = store.db.investOps.where(
        (o) =>
            o.assetId == 'mxrf' &&
            !o.isEstimated &&
            o.date == '2027-01-15',
      );
      expect(janOfficial.length, 1);
      expect(janOfficial.single.totalCents, 2000); // 200 * 0,10

      // Previsões de 2027-02 em diante já passam a usar R$ 0,10 (200 * 0,10 = R$ 20,00)
      final febForecast = store.db.investOps.firstWhere(
        (o) => o.assetId == 'mxrf' && o.isEstimated && o.date.startsWith('2027-02'),
      );
      expect(febForecast.totalCents, 2000);

      // 4) Venda parcial de 50 cotas reduz previsões para 150 cotas (R$ 15,00)
      store.addInvestOperation(
        InvestOperation(
          id: 'sell_mxrf_1',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.sell,
          date: '2027-01-20',
          quantity: 50,
          unitPriceCents: 980,
          totalCents: 49000,
        ),
        affectAccountCash: false,
      );
      final afterPartialSell =
          store.db.investOps.where((o) => o.assetId == 'mxrf' && o.isEstimated);
      expect(
        afterPartialSell.every((o) => o.quantity == 150 && o.totalCents == 1500),
        isTrue,
      );

      // 5) Venda total das 150 cotas restantes remove todas as previsões futuras
      store.addInvestOperation(
        InvestOperation(
          id: 'sell_mxrf_all',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.sell,
          date: '2027-01-25',
          quantity: 150,
          unitPriceCents: 980,
          totalCents: 147000,
        ),
        affectAccountCash: false,
      );
      expect(
        store.db.investOps.where((o) => o.assetId == 'mxrf' && o.isEstimated),
        isEmpty,
      );
    });

    test('Previdência Privada (PGBL/VGBL): tabela regressiva 35%→10%, progressivo 15%, resgate FIFO, saldo manual e aporte corporativo', () {
      // 1) Faixas da tabela regressiva da Previdência (Lei 11.053/2004)
      expect(InvestmentEngine.pensionRegressiveIrRate(365), 35.0);
      expect(InvestmentEngine.pensionRegressiveIrRate(1000), 30.0);
      expect(InvestmentEngine.pensionRegressiveIrRate(1800), 25.0);
      expect(InvestmentEngine.pensionRegressiveIrRate(2500), 20.0);
      expect(InvestmentEngine.pensionRegressiveIrRate(3200), 15.0);
      expect(InvestmentEngine.pensionRegressiveIrRate(4000), 10.0);
      expect(
        InvestmentEngine.pensionIrRate(365, taxRegime: 'progressivo'),
        15.0,
      );

      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'itau', name: 'Itaú', type: 'Investimento', opening: 0),
        ],
      );

      // 2) VGBL Regressivo (IR somente sobre lucro)
      final vgbl = InvestAsset(
        id: 'vgbl1',
        ticker: 'VGBL-ITAU',
        name: 'Prev Itaú VGBL',
        assetClass: InvestAssetClass.pension,
        accountId: 'itau',
        pensionType: 'VGBL',
        pensionTaxRegime: 'regressivo',
        manualPrice: true,
        currentPriceCents: 1200000, // R$ 12.000 bruto
      );
      store.addOrUpdateInvestAsset(vgbl);
      store.addInvestOperation(
        InvestOperation(
          id: 'vgbl_buy1',
          assetId: 'vgbl1',
          accountId: 'itau',
          type: InvestOpType.initialPosition,
          date: '2020-01-01', // > 6 anos em 2026-12-18 -> 20%
          quantity: 1,
          unitPriceCents: 1000000, // R$ 10.000 aplicado
          totalCents: 1000000,
        ),
        affectAccountCash: false,
      );
      // Como currentPriceCents já existia (12.000), o initialPosition somou +10.000 -> ajustar saldo manual para R$ 12.000
      store.updateAssetManualPrice('vgbl1', 1200000, manual: true);

      final vgblAsset = store.investAssetById('vgbl1')!;
      final vgblPos = InvestmentEngine.computeAssetPosition(
        vgblAsset,
        store.db.investOps.where((o) => o.assetId == 'vgbl1').toList(),
        asOfDateIso: '2026-12-18',
      );
      expect(vgblPos.currentGrossValueCents, 1200000);
      // Lucro = R$ 2.000; 2543 dias (6–8 anos) -> 20% de R$ 2.000 = R$ 400
      expect(vgblPos.estimatedTaxCents, 40000);
      expect(vgblPos.currentNetValueCents, 1160000);

      // 3) PGBL Regressivo Corporativo (IR sobre valor bruto total)
      final pgbl = InvestAsset(
        id: 'pgbl1',
        ticker: 'PGBL-CORP',
        name: 'Prev Empresa PGBL',
        assetClass: InvestAssetClass.pension,
        accountId: 'itau',
        pensionType: 'PGBL',
        pensionTaxRegime: 'regressivo',
        isCorporatePension: true,
        manualPrice: true,
      );
      store.addOrUpdateInvestAsset(pgbl);
      store.addInvestOperation(
        InvestOperation(
          id: 'pgbl_buy1',
          assetId: 'pgbl1',
          accountId: 'itau',
          type: InvestOpType.buy,
          date: '2026-06-01',
          quantity: 1,
          unitPriceCents: 500000, // R$ 5.000 meu aporte
          totalCents: 500000,
        ),
        affectAccountCash: true,
      );
      store.updateAssetManualPrice('pgbl1', 550000, manual: true); // R$ 5.500
      // Aporte corporativo (empresa) não debita conta e soma no saldo bruto manual
      store.addInvestOperation(
        InvestOperation(
          id: 'pgbl_corp',
          assetId: 'pgbl1',
          accountId: 'itau',
          type: InvestOpType.buy,
          date: '2026-07-01',
          quantity: 1,
          unitPriceCents: 500000, // R$ 5.000 contrapartida
          totalCents: 500000,
          memo: 'Contrapartida da empresa',
        ),
        affectAccountCash: false,
      );

      final pgblAsset = store.investAssetById('pgbl1')!;
      expect(pgblAsset.currentPriceCents, 1050000); // 5.500 + 5.000 = 10.500
      expect(store.pgblContributionsInYearCents(2026), 1000000); // R$ 10.000 no ano

      final pgblPos = InvestmentEngine.computeAssetPosition(
        pgblAsset,
        store.db.investOps.where((o) => o.assetId == 'pgbl1').toList(),
        asOfDateIso: '2026-12-18',
      );
      expect(pgblPos.currentGrossValueCents, 1050000);
      // PGBL <= 2 anos -> 35% sobre o valor bruto total (R$ 10.500 * 35% = R$ 3.675)
      expect(pgblPos.estimatedTaxCents, 367500);

      // 4) Resgate parcial FIFO em PGBL vs VGBL
      final sellPgblIr = InvestmentEngine.estimateSellIr(
        asset: pgblAsset,
        priorOps: store.db.investOps.where((o) => o.assetId == 'pgbl1').toList(),
        sellDateIso: '2026-12-18',
        sellQty: 1,
        grossSellCents: 525000, // resgate metade (R$ 5.250)
      );
      expect(sellPgblIr.irCents, 183750); // 35% de 5.250

      final sellVgblIr = InvestmentEngine.estimateSellIr(
        asset: vgblAsset,
        priorOps: store.db.investOps.where((o) => o.assetId == 'vgbl1').toList(),
        sellDateIso: '2026-12-18',
        sellQty: 0.5,
        grossSellCents: 600000, // metade: custo 5.000, lucro 1.000 -> 20% = 200
      );
      expect(sellVgblIr.irCents, 20000);
    });

    test('Fundos de Investimento (CVM): catálogo, cota com precisão, IOF + IR FIFO, come-cotas e lembrete Maio/Nov', () {
      // 1) Parse e busca no catálogo CVM
      const catalogJson =
          '{"updatedAt":"2026-12-20","count":2,"funds":['
          '["00017024000153","VERDE AM FIC FIM","Multimercado","longoPrazo",45.6859154,"2026-12-18"],'
          '["12345678000199","ALASKA BLACK FIA BDR NIVEL I","Ações","acoes",2.456789,"2026-12-18"]'
          ']}';
      final parsed = CvmFundCatalogService.parseCatalogJson(catalogJson);
      expect(parsed.updatedAt, '2026-12-20');
      expect(parsed.funds.length, 2);
      final matches = CvmFundCatalogService.instance.search(parsed.funds, 'acoes alaska');
      expect(matches.length, 1);
      expect(matches.single.taxRegime, 'acoes');
      expect(matches.single.quotaValue, closeTo(2.456789, 1e-6));

      // 2) Tabela oficial de IOF + IR por regime
      expect(InvestmentEngine.iofRegressiveRate(0), 0.0);
      expect(InvestmentEngine.iofRegressiveRate(1), 96.0);
      expect(InvestmentEngine.iofRegressiveRate(15), 50.0);
      expect(InvestmentEngine.iofRegressiveRate(30), 0.0);
      expect(InvestmentEngine.fundIrRate(100, taxRegime: 'curtoPrazo'), 22.5);
      expect(InvestmentEngine.fundIrRate(200, taxRegime: 'curtoPrazo'), 20.0);
      expect(InvestmentEngine.fundIrRate(100, taxRegime: 'acoes'), 15.0);
      expect(InvestmentEngine.fundIrRate(721, taxRegime: 'longoPrazo'), 15.0);

      // 3) Posição com cota exata, come-cotas reduzindo cotas e IOF+IR no resgate
      final fund = InvestAsset(
        id: 'f1',
        ticker: 'VERDE FIC',
        name: 'VERDE AM FIC FIM',
        assetClass: InvestAssetClass.fund,
        accountId: 'xp',
        cnpj: '00017024000153',
        fundClassification: 'Multimercado',
        fundTaxRegime: 'longoPrazo',
        quotaValue: 12.0,
        currentPriceCents: 1200,
      );
      final ops = [
        InvestOperation(
          id: 'buy1',
          assetId: 'f1',
          accountId: 'xp',
          type: InvestOpType.buy,
          date: '2026-01-01',
          quantity: 100.0,
          unitPriceCents: 1000,
          totalCents: 100000, // R$ 1.000 aplicado
        ),
        InvestOperation(
          id: 'cc1',
          assetId: 'f1',
          accountId: 'xp',
          type: InvestOpType.comeCotas,
          date: '2026-05-29',
          quantity: 5.0,
          unitPriceCents: 1100,
          totalCents: 0,
        ),
      ];
      final pos = InvestmentEngine.computeAssetPosition(
        fund,
        ops,
        asOfDateIso: '2026-12-20',
      );
      expect(pos.currentQty, closeTo(95.0, 1e-6));
      expect(pos.currentGrossValueCents, 114000); // 95 * 12,00
      // Lucro R$ 140,00; 353 dias (181-360d) -> 20% = R$ 28,00
      expect(pos.estimatedTaxCents, 2800);

      // Resgate antes de 30 dias aplica IOF + IR
      final shortOps = [
        InvestOperation(
          id: 'buy_short',
          assetId: 'f1',
          accountId: 'xp',
          type: InvestOpType.buy,
          date: '2026-12-05',
          quantity: 100.0,
          unitPriceCents: 1000,
          totalCents: 100000,
        ),
      ];
      final shortSellIr = InvestmentEngine.estimateSellIr(
        asset: fund,
        priorOps: shortOps,
        sellDateIso: '2026-12-20', // 15 dias -> IOF 50% + IR 22,5% sobre o restante
        sellQty: 100.0,
        grossSellCents: 110000, // lucro R$ 100,00
      );
      // IOF = 50% de 100 = 50; IR = 22,5% de 50 = 11,25 -> Total = 61,25 (6125 cents)
      expect(shortSellIr.irCents, 6125);

      // 4) Lembrete de Come-cotas em Maio/Novembro
      final insightsMay = InvestmentInsightsEngine.analyze(
        summary: InvestmentEngine.computePortfolio(
          Database(investAssets: [fund], investOps: ops),
        ),
        cashBalanceCents: 0,
        baseCurrency: 'BRL',
        asOfDateIso: '2026-05-15',
      );
      expect(
        insightsMay.insights.any((i) => i.id == 'come_cotas_month'),
        isTrue,
      );
    });

    test('InvestmentInsightsEngine analisa diversificação, IR, vencimento e alimenta contexto da IA Local', () {
      final now = DateTime.now();
      String fmtIso(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final todayIso = fmtIso(now);
      final cdbBuyIso = fmtIso(now.subtract(const Duration(days: 169)));
      final cdbMaturityIso = fmtIso(now.add(const Duration(days: 24)));

      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(
            id: 'inv1',
            name: 'XP',
            type: 'Investimento',
            opening: 300000, // R$ 3.000 caixa livre
          ),
        ],
        investAssets: [
          InvestAsset(
            id: 'a1',
            ticker: 'PETR4',
            name: 'Petrobras',
            assetClass: InvestAssetClass.stock,
            accountId: 'inv1',
            currentPriceCents: 4200,
          ),
          InvestAsset(
            id: 'cdb1',
            ticker: 'CDB 110% CDI',
            name: 'CDB Vencimento Próximo',
            assetClass: InvestAssetClass.fixedIncome,
            subType: 'CDB',
            accountId: 'inv1',
            indexer: InvestFixedIncomeIndexer.cdi,
            ratePct: 110.0,
            maturityDate: cdbMaturityIso,
          ),
        ],
        investOps: [
          InvestOperation(
            id: 'op1',
            assetId: 'a1',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-01-10',
            quantity: 100,
            unitPriceCents: 3000,
            totalCents: 300000,
          ),
          InvestOperation(
            id: 'op2',
            assetId: 'cdb1',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: cdbBuyIso, // 169 dias até hoje -> faltam 12 dias para 181d (20%)
            quantity: 1,
            unitPriceCents: 100000,
            totalCents: 100000,
          ),
          InvestOperation(
            id: 'op3',
            assetId: 'a1',
            accountId: 'inv1',
            type: InvestOpType.dividend,
            date: '2026-05-01',
            quantity: 100,
            unitPriceCents: 150,
            totalCents: 15000,
          ),
        ],
      );

      final summary = store.portfolioSummary();
      final cashBal = store.investmentCashBalance();
      final report = InvestmentInsightsEngine.analyze(
        summary: summary,
        cashBalanceCents: cashBal,
        baseCurrency: 'BRL',
        asOfDateIso: todayIso,
      );

      expect(report.diversificationScore, inInclusiveRange(10, 100));
      expect(report.fixedIncomeByIndexer.containsKey('CDI / Selic'), isTrue);
      // Concentração > 40% em PETR4, queda de alíquota de IR em 12d, vencimento <= 90d, caixa livre e proventos
      expect(report.insights.any((i) => i.id == 'conc_asset_crit'), isTrue);
      expect(report.insights.any((i) => i.id == 'ir_drop_cdb1'), isTrue);
      expect(report.insights.any((i) => i.id == 'mat_cdb1'), isTrue);
      expect(report.insights.any((i) => i.id == 'idle_cash'), isTrue);
      expect(report.insights.any((i) => i.id == 'passive_income'), isTrue);

      final aiSnapshot =
          FinancialInsightsEngine.buildCompactContextSnapshot(store);
      expect(aiSnapshot.containsKey('investments'), isTrue);
      expect(aiSnapshot['patrimony']['investmentsGross'], isNotNull);
      expect(aiSnapshot['patrimony']['consolidatedTotal'], isNotNull);
      expect(
        aiSnapshot['patrimony']['totalReal'],
        aiSnapshot['patrimony']['consolidatedTotal'],
      );
      final offlineSummary =
          FinancialInsightsEngine.generateOfflineDiagnosticMarkdown(
        store,
        topic: 'overview',
      );
      expect(offlineSummary, contains('Carteira de Investimentos'));
      expect(offlineSummary, contains('Patrimônio Real Consolidado'));
    });

    test('Contas Caixinha e Cofrinhos integram kAccountTypes e saldo total sem contar como caixa de corretora', () {
      expect(kAccountTypes, containsAll(['Caixinha', 'Cofrinhos']));
      expect(isSavingsOrReserveAccountType('Poupança'), isTrue);
      expect(isSavingsOrReserveAccountType('Caixinha'), isTrue);
      expect(isSavingsOrReserveAccountType('Cofrinhos'), isTrue);
      expect(isSavingsOrReserveAccountType('Investimento'), isFalse);

      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'c1', name: 'Caixinha Nubank', type: 'Caixinha', opening: 150000),
          Account(id: 'c2', name: 'Cofrinho Inter', type: 'Cofrinhos', opening: 250000),
          Account(id: 'i1', name: 'XP', type: 'Investimento', opening: 100000),
        ],
      );
      expect(store.investmentCashBalance(), 100000);
      expect(store.totalBalance(predicted: false), 500000);
    });

    test('InvestmentInsightsEngine gera alerta crítico para título vencido e aviso para vencimento hoje', () {
      const asOfIso = '2026-11-28';
      final expiredCdb = InvestAsset(
        id: 'rf_exp',
        accountId: 'i1',
        ticker: 'CDB-VENCIDO',
        name: 'CDB Vencido',
        assetClass: InvestAssetClass.fixedIncome,
        indexer: InvestFixedIncomeIndexer.cdi,
        ratePct: 100,
        maturityDate: '2026-11-20',
      );
      final dueTodayCdb = InvestAsset(
        id: 'rf_today',
        accountId: 'i1',
        ticker: 'CDB-HOJE',
        name: 'CDB Vence Hoje',
        assetClass: InvestAssetClass.fixedIncome,
        indexer: InvestFixedIncomeIndexer.cdi,
        ratePct: 100,
        maturityDate: '2026-11-28',
      );

      final db = Database(
        investAssets: [expiredCdb, dueTodayCdb],
        investOps: [
          InvestOperation(
            assetId: 'rf_exp',
            accountId: 'i1',
            type: InvestOpType.buy,
            date: '2025-11-20',
            quantity: 1,
            unitPriceCents: 1000000,
            totalCents: 1000000,
          ),
          InvestOperation(
            assetId: 'rf_today',
            accountId: 'i1',
            type: InvestOpType.buy,
            date: '2025-11-28',
            quantity: 1,
            unitPriceCents: 500000,
            totalCents: 500000,
          ),
        ],
      );

      final summary = InvestmentEngine.computePortfolio(
        db,
        asOfDateIso: asOfIso,
      );

      final report = InvestmentInsightsEngine.analyze(
        summary: summary,
        cashBalanceCents: 0,
        baseCurrency: 'BRL',
        asOfDateIso: asOfIso,
      );

      final expInsight = report.insights
          .firstWhere((i) => i.id == 'mat_rf_exp');
      expect(expInsight.severity, InvestmentInsightSeverity.critical);
      expect(expInsight.category, 'Vencido');
      expect(expInsight.title, contains('venceu há 8 dia(s)'));

      final todayInsight = report.insights
          .firstWhere((i) => i.id == 'mat_rf_today');
      expect(todayInsight.severity, InvestmentInsightSeverity.warning);
      expect(todayInsight.title, contains('vence hoje'));
    });

    test('InvestContributionPlan provisiona transferência, executa sem duplicar e sincroniza no SyncEngine', () {
      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'cc', name: 'Nubank', type: 'Corrente', opening: 500000),
          Account(id: 'inv', name: 'Nubank Invest', type: 'Investimento', opening: 0),
          Account(id: 'cx', name: 'Caixinha', type: 'Caixinha', opening: 0),
        ],
        investAssets: [
          InvestAsset(
            id: 'a1',
            accountId: 'inv',
            ticker: 'IVVB11',
            name: 'iShares S&P 500',
            assetClass: InvestAssetClass.etf,
            currentPriceCents: 30000,
          ),
        ],
      );

      final plan = InvestContributionPlan(
        name: 'Aporte Mensal',
        sourceAccountId: 'cc',
        destAccountId: 'inv',
        dayOfMonth: 5,
        amountCents: 100000,
        allocationMode: InvestPlanAllocationMode.percent,
        provisionTransfer: true,
        allocations: [InvestPlanAllocation(assetId: 'a1', percent: 100)],
      );
      store.saveInvestPlan(plan);

      final saved = store.db.investPlans.single;
      expect(saved.recurrenceRuleId, isNotNull);
      expect(store.db.recs.length, 1);

      final ym = todayISO().substring(0, 7);
      final pending = store.findPendingProvisionedTransferForPlan(saved, ym);
      expect(pending, isNotNull);
      expect(pending!.rec, isFalse);

      // Executa o aporte no mês: concilia a transferência provisionada sem duplicar e lança compra
      final recCountBefore =
          store.db.txs.where((t) => t.recId == saved.recurrenceRuleId && t.date.startsWith(ym)).length;
      store.executeInvestPlan(
        plan: saved,
        dateIso: '$ym-05',
        includeTransfer: true,
        transferAmountCents: 100000,
        buys: [(assetId: 'a1', quantity: 3, unitPriceCents: 30000, feesCents: 0)],
      );
      final recCountAfter =
          store.db.txs.where((t) => t.recId == saved.recurrenceRuleId && t.date.startsWith(ym)).length;
      expect(recCountAfter, recCountBefore); // Não duplicou a transferência do mês
      expect(store.findPendingProvisionedTransferForPlan(saved, ym), isNull);
      expect(store.db.investPlans.single.isExecutedForMonth(ym), isTrue);
      expect(store.db.investOps.length, 1);

      // Plano para conta de reserva (Caixinha) em modo valor fixo
      final reservePlan = InvestContributionPlan(
        name: 'Reserva Mensal',
        sourceAccountId: 'cc',
        destAccountId: 'cx',
        dayOfMonth: 10,
        amountCents: 50000,
        allocationMode: InvestPlanAllocationMode.fixed,
      );
      store.saveInvestPlan(reservePlan);
      expect(store.db.investPlans.length, 2);

      // Roundtrip JSON
      final roundtrip = Database.fromJson(store.db.toJson());
      expect(roundtrip.investPlans.length, 2);
      expect(roundtrip.investPlans.first.isExecutedForMonth(ym), isTrue);

      // Plano com startMonth futuro inicia recorrência no mês/ano escolhido
      final futurePlan = InvestContributionPlan(
        name: 'Aporte Futuro',
        sourceAccountId: 'cc',
        destAccountId: 'inv',
        dayOfMonth: 15,
        amountCents: 80000,
        startMonth: '2027-03',
      );
      store.saveInvestPlan(futurePlan);
      final savedFuture = store.db.investPlans.last;
      expect(savedFuture.startMonth, '2027-03');
      final futureRule =
          store.db.recs.firstWhere((r) => r.id == savedFuture.recurrenceRuleId);
      expect(futureRule.start, '2027-03-15');
    });

    test('Catálogo Tesouro, busca Yahoo/CoinGecko e prioridade Previdência CVM',
        () {
      const csvSample = '''
Tipo Titulo;Data Vencimento;Data Base;Taxa Compra Manha;Taxa Venda Manha;PU Compra Manha;PU Venda Manha;PU Base Manha
Tesouro IPCA+;15/05/2029;18/12/2026;7,45;7,57;4068,96;4050,12;4050,12
Tesouro IPCA+;15/05/2029;17/12/2026;7,40;7,52;4050,00;4030,00;4030,00
Tesouro Selic;01/03/2029;18/12/2026;0,10;0,11;18150,00;18140,00;18140,00
Tesouro Renda+ Aposentadoria Extra;15/12/2064;18/12/2026;7,12;7,24;512,30;508,10;508,10
''';
      final catalog = InvestmentQuoteService.parseTesouroCatalogCsv(csvSample);
      expect(catalog.length, 3);
      expect(catalog[0].title, 'Tesouro Selic 2029');
      expect(catalog[0].indexer, InvestFixedIncomeIndexer.selic);
      expect(catalog[0].maturityDateIso, '2029-03-01');
      expect(catalog[1].title, 'Tesouro IPCA+ 2029');
      expect(catalog[1].indexer, InvestFixedIncomeIndexer.ipca);
      expect(catalog[1].puVenda, closeTo(4050.12, 0.001));
      expect(catalog[1].rateCompra, closeTo(7.45, 0.001));
      expect(catalog[2].title, 'Tesouro Renda+ 2045');

      final yahooJson = jsonEncode({
        'quotes': [
          {
            'symbol': '^BVSP',
            'quoteType': 'INDEX',
            'shortname': 'IBOVESPA',
          },
          {
            'symbol': 'HGLG11.SA',
            'quoteType': 'EQUITY',
            'longname': 'CSHG LOGISTICA FII',
          },
          {
            'symbol': 'AAPL',
            'quoteType': 'EQUITY',
            'longname': 'Apple Inc.',
            'exchDisp': 'NASDAQ',
          },
          {
            'symbol': 'AAPL34.SA',
            'quoteType': 'EQUITY',
            'longname': 'APPLE INC BDR',
          },
        ],
      });
      final fiiResults = InvestmentQuoteService.parseYahooSearchJson(
        yahooJson,
        preferredClass: InvestAssetClass.fii,
      );
      expect(fiiResults.length, 3); // ^BVSP ignorado
      expect(fiiResults.first.ticker, 'HGLG11');
      expect(fiiResults.first.currency, 'BRL');
      expect(fiiResults.first.exchange, 'B3');

      final bdrResults = InvestmentQuoteService.parseYahooSearchJson(
        yahooJson,
        preferredClass: InvestAssetClass.bdr,
      );
      expect(bdrResults.first.ticker, 'AAPL34');

      final cgJson = jsonEncode({
        'coins': [
          {'symbol': 'sol', 'name': 'Solana'},
          {'symbol': 'SOL', 'name': 'Solana Dup'},
        ],
      });
      final cg = InvestmentQuoteService.parseCoinGeckoSearchJson(cgJson);
      expect(cg.length, 1);
      expect(cg.first.ticker, 'SOL');
      expect(cg.first.name, 'Solana');

      const cvmCatalog = [
        CvmFundEntry(
          cnpj: '11111111000111',
          name: 'ALASKA BLACK FIC FIA',
          classification: 'Ações',
          taxRegime: 'acoes',
          quotaValue: 3.1,
          quotaDate: '2026-12-18',
        ),
        CvmFundEntry(
          cnpj: '22222222000122',
          name: 'BRASILPREV RT FIXA PGBL FIC FIF',
          classification: 'Renda Fixa',
          taxRegime: 'longoPrazo',
          quotaValue: 4.5,
          quotaDate: '2026-12-18',
        ),
      ];
      final prevOnly = CvmFundCatalogService.instance.search(
        cvmCatalog,
        '',
        preferPension: true,
      );
      expect(prevOnly.length, 1);
      expect(prevOnly.first.cnpj, '22222222000122');
    });

    test('IR FIFO lote a lote em Tesouro Direto e mergeInvestAssets consolida preservando taxas e caixa',
        () {
      // Lote 1: > 720 dias (15% IR) -> lucro R$ 200 -> IR R$ 30,00 (3000 cents)
      // Lote 2: <= 180 dias (22,5% IR) -> lucro R$ 200 -> IR R$ 45,00 (4500 cents)
      final tesouro = InvestAsset(
        id: 't2040',
        ticker: 'TESOURO IPCA+ 2040',
        name: 'Tesouro IPCA+ 2040',
        assetClass: InvestAssetClass.tesouro,
        accountId: 'inv1',
        indexer: InvestFixedIncomeIndexer.ipca,
        currentPriceCents: 200000, // R$ 2.000,00
      );
      final ops = [
        InvestOperation(
          assetId: 't2040',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: '2024-01-10',
          quantity: 1.0,
          unitPriceCents: 180000, // custo 1800,00 -> lucro 200,00
        ),
        InvestOperation(
          assetId: 't2040',
          accountId: 'inv1',
          type: InvestOpType.buy,
          date: '2026-10-01',
          quantity: 1.0,
          unitPriceCents: 180000, // custo 1800,00 -> lucro 200,00
        ),
      ];
      final pos = InvestmentEngine.computeAssetPosition(
        tesouro,
        ops,
        asOfDateIso: '2026-12-20',
      );
      expect(pos.currentQty, 2.0);
      expect(pos.currentGrossValueCents, 400000);
      expect(pos.estimatedTaxCents, 7500); // 3000 + 4500 (FIFO lote a lote)

      // Teste mergeInvestAssets no MoneyStore
      final store = MoneyStore();
      final a1 = InvestAsset(
        id: 'a_691',
        ticker: 'TESOURO IPCA+ 2040 / IPCA + 6,91%',
        name: 'TESOURO IPCA+ 2040 / IPCA + 6,91%',
        assetClass: InvestAssetClass.tesouro,
        accountId: 'a1',
        currentPriceCents: 186252,
      );
      final a2 = InvestAsset(
        id: 'a_702',
        ticker: 'TESOURO IPCA+ 2040 / IPCA + 7,02%',
        name: 'TESOURO IPCA+ 2040 / IPCA + 7,02%',
        assetClass: InvestAssetClass.tesouro,
        accountId: 'a1',
        currentPriceCents: 186252,
      );
      store.db.investAssets.addAll([a1, a2]);
      store.db.txs.add(Transaction(
        id: 'tx_linked_1',
        acc: 'a1',
        date: '2025-05-10',
        amt: -174127,
        payee: 'Compra Tesouro',
        cat: 'Transferencias (D)',
      ));
      store.db.investOps.addAll([
        InvestOperation(
          id: 'op1',
          assetId: 'a_691',
          accountId: 'a1',
          type: InvestOpType.buy,
          date: '2025-01-10',
          quantity: 1.0,
          unitPriceCents: 172595,
        ),
        InvestOperation(
          id: 'op2',
          assetId: 'a_702',
          accountId: 'a1',
          type: InvestOpType.buy,
          date: '2025-05-10',
          quantity: 1.0,
          unitPriceCents: 174127,
          linkedTxId: 'tx_linked_1',
        ),
      ]);
      store.db.investPlans.add(InvestContributionPlan(
        name: 'Plano',
        sourceAccountId: 'a1',
        destAccountId: 'a1',
        amountCents: 100000,
        allocations: [
          InvestPlanAllocation(assetId: 'a_691', percent: 40),
          InvestPlanAllocation(assetId: 'a_702', percent: 60),
        ],
      ));

      final moved = store.mergeInvestAssets(
        targetAssetId: 'a_691',
        sourceAssetIds: ['a_702'],
        preserveSourceRateInMemo: true,
        preserveTargetRateInMemo: true,
      );
      expect(moved, 1);
      expect(store.db.investAssets.length, 1);
      expect(store.db.investAssets.single.id, 'a_691');
      expect(store.db.investOps.every((o) => o.assetId == 'a_691'), isTrue);
      expect(
        store.db.investOps.firstWhere((o) => o.id == 'op1').memo,
        'IPCA + 6,91%',
      );
      final movedOp2 = store.db.investOps.firstWhere((o) => o.id == 'op2');
      expect(movedOp2.memo, 'IPCA + 7,02%');
      expect(movedOp2.linkedTxId, 'tx_linked_1');
      expect(store.db.txs.single.amt, -174127); // Caixa intacto
      expect(store.db.investPlans.single.allocations.length, 1);
      expect(store.db.investPlans.single.allocations.single.percent, 100.0);
    });

    test('Venda parcial usa custo proporcional exato sem erro de arredondamento (CPTS11 e KNCR11)',
        () {
      // Caso 1: CPTS11 (7 compras = 2000 cotas / R$ 15.802,84; 2 vendas = 700 cotas -> 1300 cotas restantes / R$ 10.271,85)
      final cpts = InvestAsset(
        id: 'cpts11',
        ticker: 'CPTS11',
        name: 'Capitânia Securities II',
        assetClass: InvestAssetClass.fii,
        accountId: 'inv1',
      );
      final cptsOps = [
        InvestOperation(assetId: 'cpts11', accountId: 'inv1', type: InvestOpType.buy, date: '2025-01-01', quantity: 10, unitPriceCents: 756, feesCents: 3, totalCents: 7563),
        InvestOperation(assetId: 'cpts11', accountId: 'inv1', type: InvestOpType.buy, date: '2025-01-02', quantity: 20, unitPriceCents: 760, feesCents: 5, totalCents: 15205),
        InvestOperation(assetId: 'cpts11', accountId: 'inv1', type: InvestOpType.buy, date: '2025-01-03', quantity: 20, unitPriceCents: 748, feesCents: 5, totalCents: 14965),
        InvestOperation(assetId: 'cpts11', accountId: 'inv1', type: InvestOpType.buy, date: '2025-01-04', quantity: 150, unitPriceCents: 767, feesCents: 38, totalCents: 115088),
        InvestOperation(assetId: 'cpts11', accountId: 'inv1', type: InvestOpType.buy, date: '2025-01-05', quantity: 800, unitPriceCents: 805, feesCents: 209, totalCents: 644209),
        InvestOperation(assetId: 'cpts11', accountId: 'inv1', type: InvestOpType.buy, date: '2025-01-06', quantity: 500, unitPriceCents: 802, feesCents: 130, totalCents: 401130),
        InvestOperation(assetId: 'cpts11', accountId: 'inv1', type: InvestOpType.buy, date: '2025-01-07', quantity: 500, unitPriceCents: 764, feesCents: 124, totalCents: 382124),
        InvestOperation(assetId: 'cpts11', accountId: 'inv1', type: InvestOpType.sell, date: '2025-02-01', quantity: 327, unitPriceCents: 791, feesCents: 81, totalCents: 258576),
        InvestOperation(assetId: 'cpts11', accountId: 'inv1', type: InvestOpType.sell, date: '2025-02-02', quantity: 373, unitPriceCents: 792, feesCents: 93, totalCents: 295323),
      ];
      final cptsPos = InvestmentEngine.computeAssetPosition(cpts, cptsOps);
      expect(cptsPos.currentQty, 1300);
      expect(cptsPos.currentCostBasisCents, 1027185); // R$ 10.271,85 exato

      // Caso 2: KNCR11 (13 compras = 180 cotas / R$ 19.110,10; 2 vendas = 80 cotas -> 100 cotas restantes / R$ 10.616,72)
      final kncr = InvestAsset(
        id: 'kncr11',
        ticker: 'KNCR11',
        name: 'Kinea Rendimentos Imobiliários',
        assetClass: InvestAssetClass.fii,
        accountId: 'inv1',
      );
      final kncrOps = [
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2025-09-25', quantity: 1, unitPriceCents: 10498, feesCents: 4, totalCents: 10502),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2025-09-29', quantity: 4, unitPriceCents: 10483, feesCents: 14, totalCents: 41946),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2025-12-29', quantity: 10, unitPriceCents: 10773, feesCents: 35, totalCents: 107765),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2026-01-07', quantity: 6, unitPriceCents: 10535, feesCents: 20, totalCents: 63230),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2026-01-07', quantity: 29, unitPriceCents: 10536, feesCents: 100, totalCents: 305644),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2026-01-29', quantity: 10, unitPriceCents: 10673, feesCents: 34, totalCents: 106764),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2026-01-29', quantity: 10, unitPriceCents: 10674, feesCents: 35, totalCents: 106775),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2026-01-30', quantity: 40, unitPriceCents: 10689, feesCents: 139, totalCents: 427699),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2026-02-13', quantity: 2, unitPriceCents: 10577, feesCents: 7, totalCents: 21161),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2026-03-02', quantity: 8, unitPriceCents: 10639, feesCents: 28, totalCents: 85140),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2026-03-06', quantity: 10, unitPriceCents: 10600, feesCents: 35, totalCents: 106035),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2026-04-06', quantity: 22, unitPriceCents: 10563, feesCents: 75, totalCents: 232461),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.buy, date: '2026-04-06', quantity: 28, unitPriceCents: 10564, feesCents: 96, totalCents: 295888),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.sell, date: '2026-10-13', quantity: 4, unitPriceCents: 10579, feesCents: 13, totalCents: 42303),
        InvestOperation(assetId: 'kncr11', accountId: 'inv1', type: InvestOpType.sell, date: '2026-10-13', quantity: 76, unitPriceCents: 10580, feesCents: 253, totalCents: 803827),
      ];
      final kncrPos = InvestmentEngine.computeAssetPosition(kncr, kncrOps);
      expect(kncrPos.currentQty, 100);
      expect(kncrPos.currentCostBasisCents, 1061672); // R$ 10.616,72 exato
    });

    test(
        'Exclusão de transação na conta sincroniza investOps (remove proventos e preserva compras)',
        () {
      final store = MoneyStore();
      store.boot();
      store.db.accounts.clear();
      store.db.txs.clear();
      store.db.investAssets.clear();
      store.db.investOps.clear();

      store.db.accounts.add(Account(
        id: 'xp',
        name: 'XP',
        type: 'Investimento',
        opening: 100000,
      ));
      store.db.investAssets.add(InvestAsset(
        id: 'mxrf',
        ticker: 'MXRF11',
        name: 'Maxi Renda',
        assetClass: InvestAssetClass.fii,
        accountId: 'xp',
      ));

      // Compra vinculada ao caixa
      store.addInvestOperation(
        InvestOperation(
          id: 'op_buy',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.buy,
          date: '2026-01-10',
          quantity: 100,
          unitPriceCents: 950,
          totalCents: 95000,
        ),
        affectAccountCash: true,
      );
      // Provento oficial vinculado ao caixa
      store.addInvestOperation(
        InvestOperation(
          id: 'op_div_off',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.fiiYield,
          date: '2099-02-15',
          quantity: 100,
          unitPriceCents: 10,
          totalCents: 1000,
          isEstimated: false,
        ),
        affectAccountCash: true,
      );
      // Previsão vinculada ao caixa
      store.addInvestOperation(
        InvestOperation(
          id: 'op_div_est',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.fiiYield,
          date: '2099-03-15',
          quantity: 100,
          unitPriceCents: 10,
          totalCents: 1000,
          isEstimated: true,
        ),
        affectAccountCash: true,
      );

      final buyOp = store.db.investOps.firstWhere((o) => o.id == 'op_buy');
      final offOp = store.db.investOps.firstWhere((o) => o.id == 'op_div_off');
      final estOp = store.db.investOps.firstWhere((o) => o.id == 'op_div_est');
      expect(buyOp.linkedTxId, isNotNull);
      expect(offOp.linkedTxId, isNotNull);
      expect(estOp.linkedTxId, isNotNull);

      // 1) Excluir transação de provento oficial na conta -> remove InvestOperation vinculada
      store.deleteTransaction(offOp.linkedTxId!, ScopeChoice.only);
      expect(store.db.investOps.any((o) => o.id == 'op_div_off'), isFalse);

      // 2) Excluir transação de compra na conta -> preserva InvestOperation e limpa linkedTxId
      store.deleteTransaction(buyOp.linkedTxId!, ScopeChoice.only);
      final keptBuy = store.db.investOps.firstWhere((o) => o.id == 'op_buy');
      expect(keptBuy.linkedTxId, isNull);
      expect(keptBuy.quantity, 100);

      // 3) Limpeza em lote na conta também remove a previsão vinculada
      final removedBatch = store.executeBatchDelete(
        accountId: 'xp',
        isAllTime: true,
        startDate: '2020-01-01',
        endDate: '2099-12-31',
      );
      expect(removedBatch, 1);
      expect(store.db.investOps.any((o) => o.id == 'op_div_est'), isFalse);
      expect(store.db.investOps.any((o) => o.id == 'op_buy'), isTrue);
    });

    test(
        'clearOrphanedIncomeOps e clearPendingFutureDividends preservam conciliados e passados',
        () {
      final store = MoneyStore();
      store.boot();
      store.db.accounts.clear();
      store.db.txs.clear();
      store.db.investAssets.clear();
      store.db.investOps.clear();

      store.db.accounts.add(Account(
        id: 'xp',
        name: 'XP',
        type: 'Investimento',
        opening: 0,
      ));
      store.db.investAssets.add(InvestAsset(
        id: 'mxrf',
        ticker: 'MXRF11',
        name: 'Maxi Renda',
        assetClass: InvestAssetClass.fii,
        accountId: 'xp',
      ));

      // Provento órfão (linkedTxId aponta para tx inexistente)
      store.db.investOps.add(InvestOperation(
        id: 'op_orphan',
        assetId: 'mxrf',
        accountId: 'xp',
        type: InvestOpType.fiiYield,
        date: '2099-05-15',
        quantity: 100,
        unitPriceCents: 10,
        totalCents: 1000,
        linkedTxId: 'tx_missing_999',
      ));
      // Provento passado conciliado (NÃO deve ser removido)
      store.addInvestOperation(
        InvestOperation(
          id: 'op_past_rec',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.fiiYield,
          date: '2025-01-15',
          quantity: 100,
          unitPriceCents: 10,
          totalCents: 1000,
        ),
        affectAccountCash: true,
        forceReconciled: true,
      );
      // Provento oficial futuro pendente (deve ser removido por clearPendingFutureDividends)
      store.addInvestOperation(
        InvestOperation(
          id: 'op_future_off',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.fiiYield,
          date: '2099-06-15',
          quantity: 100,
          unitPriceCents: 10,
          totalCents: 1000,
          isEstimated: false,
        ),
        affectAccountCash: true,
        forceReconciled: false,
      );
      // Previsão futura pendente
      store.addInvestOperation(
        InvestOperation(
          id: 'op_future_est',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.fiiYield,
          date: '2099-07-15',
          quantity: 100,
          unitPriceCents: 10,
          totalCents: 1000,
          isEstimated: true,
        ),
        affectAccountCash: true,
        forceReconciled: false,
      );

      expect(store.orphanedIncomeOpsCount, 1);
      expect(store.pendingFutureOfficialDividendsCount, 2); // op_orphan + op_future_off
      expect(store.pendingEstimatedDividendsCount, 1);

      final orphanRemoved = store.clearOrphanedIncomeOps();
      expect(orphanRemoved, 1);
      expect(store.orphanedIncomeOpsCount, 0);
      expect(store.db.investOps.any((o) => o.id == 'op_orphan'), isFalse);

      final futureRemoved =
          store.clearPendingFutureDividends(includeOfficial: true);
      expect(futureRemoved, 2);
      expect(store.db.investOps.map((o) => o.id).toList(), ['op_past_rec']);
      expect(store.db.txs.length, 1);
    });

    test(
        'isInvestOpConfirmedPending marca provento oficial pendente e some ao conciliar',
        () {
      final store = MoneyStore();
      store.boot();
      store.db.accounts.clear();
      store.db.txs.clear();
      store.db.investAssets.clear();
      store.db.investOps.clear();

      store.db.accounts.add(Account(
        id: 'xp',
        name: 'XP',
        type: 'Investimento',
        opening: 0,
      ));
      store.db.investAssets.add(InvestAsset(
        id: 'mxrf',
        ticker: 'MXRF11',
        name: 'Maxi Renda',
        assetClass: InvestAssetClass.fii,
        accountId: 'xp',
      ));

      // Oficial pendente -> true
      store.addInvestOperation(
        InvestOperation(
          id: 'op_off_pending',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.fiiYield,
          date: '2099-05-15',
          quantity: 100,
          unitPriceCents: 10,
          totalCents: 1000,
          isEstimated: false,
        ),
        affectAccountCash: true,
        forceReconciled: false,
      );
      // Previsão -> false
      store.addInvestOperation(
        InvestOperation(
          id: 'op_est',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.fiiYield,
          date: '2099-06-15',
          quantity: 100,
          unitPriceCents: 10,
          totalCents: 1000,
          isEstimated: true,
        ),
        affectAccountCash: true,
        forceReconciled: false,
      );
      // Sem vínculo de caixa -> false
      store.addInvestOperation(
        InvestOperation(
          id: 'op_no_cash',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.fiiYield,
          date: '2099-07-15',
          quantity: 100,
          unitPriceCents: 10,
          totalCents: 1000,
        ),
        affectAccountCash: false,
      );
      // Órfã -> false
      store.db.investOps.add(InvestOperation(
        id: 'op_orphan',
        assetId: 'mxrf',
        accountId: 'xp',
        type: InvestOpType.fiiYield,
        date: '2099-08-15',
        quantity: 100,
        unitPriceCents: 10,
        totalCents: 1000,
        linkedTxId: 'tx_inexistente',
      ));

      final opOff =
          store.db.investOps.firstWhere((o) => o.id == 'op_off_pending');
      expect(store.isInvestOpConfirmedPending(opOff), isTrue);
      expect(
        store.isInvestOpConfirmedPending(
            store.db.investOps.firstWhere((o) => o.id == 'op_est')),
        isFalse,
      );
      expect(
        store.isInvestOpConfirmedPending(
            store.db.investOps.firstWhere((o) => o.id == 'op_no_cash')),
        isFalse,
      );
      expect(
        store.isInvestOpConfirmedPending(
            store.db.investOps.firstWhere((o) => o.id == 'op_orphan')),
        isFalse,
      );

      // Ao conciliar a transação vinculada, deixa de exibir CONFIRMADO
      final txIdx = store.db.txs.indexWhere((t) => t.id == opOff.linkedTxId);
      expect(txIdx, greaterThanOrEqualTo(0));
      store.db.txs[txIdx] = store.db.txs[txIdx].copyWith(rec: true);
      expect(store.isInvestOpConfirmedPending(opOff), isFalse);
    });

    test(
        'syncAndScheduleFiiDividends usa 31/12 do ano corrente por padrão e respeita forecastEndDateIso customizado',
        () async {
      final store = MoneyStore();
      store.boot();
      store.db.accounts.clear();
      store.db.txs.clear();
      store.db.investAssets.clear();
      store.db.investOps.clear();

      store.db.accounts.add(Account(
        id: 'xp',
        name: 'XP',
        type: 'Investimento',
        opening: 0,
      ));
      store.db.investAssets.add(InvestAsset(
        id: 'mxrf',
        ticker: 'MXRF11',
        name: 'Maxi Renda',
        assetClass: InvestAssetClass.fii,
        accountId: 'xp',
      ));
      store.addInvestOperation(
        InvestOperation(
          id: 'buy_1',
          assetId: 'mxrf',
          accountId: 'xp',
          type: InvestOpType.buy,
          date: '2026-10-01',
          quantity: 100,
          unitPriceCents: 950,
          totalCents: 95000,
        ),
        affectAccountCash: false,
      );

      final events = {
        'mxrf': [
          FiiDividendEvent(
            ticker: 'MXRF11',
            paymentDateIso: '2026-12-14',
            lastDatePriorIso: '2026-11-30',
            ratePerQuota: 0.10,
            label: 'RENDIMENTO',
            relatedTo: 'Nov/2026',
            isinCode: 'BRMXRFCTF008',
          ),
        ],
      };

      // Sem forecastEndDateIso em 2027-01-01 -> provisiona Jan/2027..Dez/2027 (não 2028)
      final resDefault = await store.syncAndScheduleFiiDividends(
        nowOverride: DateTime(2027, 1, 1),
        provisionForecasts: true,
        preloadedEvents: events,
      );
      expect(resDefault.forecastedCount, 12);
      final defaultEst = store.db.investOps
          .where((o) => o.isEstimated)
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      expect(defaultEst.first.date, '2027-01-14');
      expect(defaultEst.last.date, '2027-12-14');
      expect(defaultEst.any((o) => o.date.startsWith('2028-')), isFalse);

      // Limpa e testa data final customizada (2027-06-10 -> para em Maio pois pagamento é dia 14)
      store.clearEstimatedDividends();
      final resCustom = await store.syncAndScheduleFiiDividends(
        nowOverride: DateTime(2027, 1, 1),
        provisionForecasts: true,
        forecastEndDateIso: '2027-06-10',
        preloadedEvents: events,
      );
      expect(resCustom.forecastedCount, 5); // Jan..Mai 2027
      final customEst = store.db.investOps
          .where((o) => o.isEstimated)
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      expect(customEst.last.date, '2027-05-14');

      // Com 2027-06-30 inclui Junho
      final resJune = await store.syncAndScheduleFiiDividends(
        nowOverride: DateTime(2027, 1, 1),
        provisionForecasts: true,
        forecastEndDateIso: '2027-06-30',
        preloadedEvents: events,
      );
      expect(resJune.forecastedCount, 6);
      expect(
        store.db.investOps.any((o) => o.isEstimated && o.date == '2027-06-14'),
        isTrue,
      );
    });
  });
}
