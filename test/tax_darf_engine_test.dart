import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/tax_darf_engine.dart';

void main() {
  group('TaxDarfEngine', () {
    test('Isenção de R\$ 20k em Ações BR não consome prejuízo acumulado', () {
      final db = Database(
        accounts: [
          Account(id: 'inv1', name: 'Corretora', type: 'Investimento', opening: 0),
        ],
        taxProfile: TaxProfile(initialLossCommonCents: 500000), // R$ 5.000 prejuízo
        investAssets: [
          InvestAsset(
            id: 'petr4',
            ticker: 'PETR4',
            name: 'Petrobras',
            assetClass: InvestAssetClass.stock,
            accountId: 'inv1',
          ),
        ],
        investOps: [
          InvestOperation(
            assetId: 'petr4',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-01-10',
            quantity: 500,
            unitPriceCents: 2000, // R$ 20,00 -> custo R$ 10.000
            totalCents: 1000000,
          ),
          InvestOperation(
            assetId: 'petr4',
            accountId: 'inv1',
            type: InvestOpType.sell,
            date: '2026-02-15',
            quantity: 500,
            unitPriceCents: 3000, // R$ 30,00 -> venda R$ 15.000 (<= 20k)
            totalCents: 1500000,
          ),
        ],
      );

      final res = TaxDarfEngine.computeMonth(db: db, monthYM: '2026-02');
      final common = res.pools[TaxPoolKind.commonSwing]!;
      expect(common.grossSalesCents, 1500000);
      expect(common.exemptProfitCents, 500000);
      expect(common.netTaxCents, 0);
      // Prejuízo anterior de R$ 5.000 permanece intacto
      expect(common.lossCarryOutCents, 500000);
      expect(res.darf6015PayableCents, 0);
      expect(res.status, MonthlyTaxStatus.exempt);
    });

    test('Venda > R\$ 20k tributa 15% abatendo prejuízo acumulado e IRRF', () {
      final db = Database(
        accounts: [
          Account(id: 'inv1', name: 'Corretora', type: 'Investimento', opening: 0),
        ],
        taxProfile: TaxProfile(initialLossCommonCents: 200000), // R$ 2.000
        investAssets: [
          InvestAsset(
            id: 'vale3',
            ticker: 'VALE3',
            name: 'Vale',
            assetClass: InvestAssetClass.stock,
            accountId: 'inv1',
          ),
        ],
        investOps: [
          InvestOperation(
            assetId: 'vale3',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-01-05',
            quantity: 1000,
            unitPriceCents: 2000, // R$ 20.000
            totalCents: 2000000,
          ),
          InvestOperation(
            assetId: 'vale3',
            accountId: 'inv1',
            type: InvestOpType.sell,
            date: '2026-03-10',
            quantity: 1000,
            unitPriceCents: 3000, // R$ 30.000 (> 20k), lucro R$ 10.000
            totalCents: 3000000,
            irrfCents: 150, // R$ 1,50 dedo-duro
          ),
        ],
      );

      final res = TaxDarfEngine.computeMonth(db: db, monthYM: '2026-03');
      final common = res.pools[TaxPoolKind.commonSwing]!;
      expect(common.lossCompensatedCents, 200000);
      expect(common.taxableBaseCents, 800000); // R$ 8.000
      expect(common.grossTaxCents, 120000); // 15% = R$ 1.200
      expect(common.netTaxCents, 119850); // R$ 1.198,50 após IRRF
      expect(res.darf6015PayableCents, 119850);
      expect(res.darf6015DueDateIso, '2026-04-30');
    });

    test('Detecção automática de Day Trade (20% isolado do Swing Trade)', () {
      final db = Database(
        accounts: [
          Account(id: 'inv1', name: 'Corretora', type: 'Investimento', opening: 0),
        ],
        taxProfile: TaxProfile(initialLossCommonCents: 1000000), // não compensa DT
        investAssets: [
          InvestAsset(
            id: 'bova11',
            ticker: 'BOVA11',
            name: 'BOVA11',
            assetClass: InvestAssetClass.etf,
            accountId: 'inv1',
          ),
        ],
        investOps: [
          InvestOperation(
            assetId: 'bova11',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-04-06',
            quantity: 100,
            unitPriceCents: 10000, // R$ 10.000
            totalCents: 1000000,
          ),
          InvestOperation(
            assetId: 'bova11',
            accountId: 'inv1',
            type: InvestOpType.sell,
            date: '2026-04-06',
            quantity: 100,
            unitPriceCents: 11000, // R$ 11.000 -> lucro R$ 1.000
            totalCents: 1100000,
          ),
        ],
      );

      final res = TaxDarfEngine.computeMonth(db: db, monthYM: '2026-04');
      final dt = res.pools[TaxPoolKind.dayTrade]!;
      expect(dt.realizedPnlCents, 100000);
      expect(dt.netTaxCents, 20000); // 20% sobre R$ 1.000 = R$ 200
      expect(res.pools[TaxPoolKind.commonSwing]!.lossCarryOutCents, 1000000);
    });

    test('FIIs tributam 20% isolado e DARF < R\$ 10 acumula para o mês seguinte', () {
      final db = Database(
        accounts: [
          Account(id: 'inv1', name: 'Corretora', type: 'Investimento', opening: 0),
        ],
        investAssets: [
          InvestAsset(
            id: 'mxrf11',
            ticker: 'MXRF11',
            name: 'Maxi Renda',
            assetClass: InvestAssetClass.fii,
            accountId: 'inv1',
          ),
        ],
        investOps: [
          InvestOperation(
            assetId: 'mxrf11',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-01-05',
            quantity: 100,
            unitPriceCents: 1000, // R$ 1.000
            totalCents: 100000,
          ),
          InvestOperation(
            assetId: 'mxrf11',
            accountId: 'inv1',
            type: InvestOpType.sell,
            date: '2026-05-10',
            quantity: 20,
            unitPriceCents: 1200, // lucro R$ 40 -> 20% = R$ 8 (< R$ 10)
            totalCents: 24000,
          ),
          InvestOperation(
            assetId: 'mxrf11',
            accountId: 'inv1',
            type: InvestOpType.sell,
            date: '2026-06-10',
            quantity: 20,
            unitPriceCents: 1200, // lucro R$ 40 -> 20% = R$ 8 + R$ 8 = R$ 16
            totalCents: 24000,
          ),
        ],
      );

      final yearRes = TaxDarfEngine.computeYear(db: db, year: 2026);
      final may = yearRes.months.firstWhere((m) => m.monthYM == '2026-05');
      final jun = yearRes.months.firstWhere((m) => m.monthYM == '2026-06');
      expect(may.darf6015ComputedCents, 800);
      expect(may.darf6015PayableCents, 0);
      expect(may.darf6015CarryOutCents, 800);
      expect(may.status, MonthlyTaxStatus.accumulated);

      expect(jun.darf6015CarryInCents, 800);
      expect(jun.darf6015PayableCents, 1600); // R$ 16,00
      expect(jun.status, MonthlyTaxStatus.due);
    });

    test('Cripto Nacional isenção R\$ 35k vs Exterior Lei 14.754 anual 15%', () {
      final db = Database(
        accounts: [
          Account(id: 'br', name: 'Mercado Bitcoin', type: 'Investimento', opening: 0),
          Account(
            id: 'us',
            name: 'Avenue',
            type: 'Investimento',
            opening: 0,
            currency: 'USD',
            isForeignCustody: true,
          ),
        ],
        investAssets: [
          InvestAsset(
            id: 'btc',
            ticker: 'BTC',
            name: 'Bitcoin',
            assetClass: InvestAssetClass.crypto,
            accountId: 'br',
          ),
          InvestAsset(
            id: 'aapl',
            ticker: 'AAPL',
            name: 'Apple',
            assetClass: InvestAssetClass.stock,
            accountId: 'us',
            currency: 'USD',
            isForeignCustody: true,
          ),
        ],
        investOps: [
          InvestOperation(
            assetId: 'btc',
            accountId: 'br',
            type: InvestOpType.buy,
            date: '2026-01-10',
            quantity: 0.1,
            unitPriceCents: 20000000, // R$ 20.000
            totalCents: 2000000,
          ),
          InvestOperation(
            assetId: 'btc',
            accountId: 'br',
            type: InvestOpType.sell,
            date: '2026-02-10',
            quantity: 0.1,
            unitPriceCents: 30000000, // R$ 30.000 (<= 35k)
            totalCents: 3000000,
          ),
          InvestOperation(
            assetId: 'aapl',
            accountId: 'us',
            type: InvestOpType.buy,
            date: '2026-01-15',
            quantity: 10,
            unitPriceCents: 10000, // US$ 1.000
            totalCents: 100000,
          ),
          InvestOperation(
            assetId: 'aapl',
            accountId: 'us',
            type: InvestOpType.sell,
            date: '2026-03-15',
            quantity: 10,
            unitPriceCents: 12000, // US$ 1.200 -> ganho US$ 200
            totalCents: 120000,
          ),
        ],
      );

      final yearRes = TaxDarfEngine.computeYear(db: db, year: 2026);
      final feb = yearRes.months.firstWhere((m) => m.monthYM == '2026-02');
      expect(feb.pools[TaxPoolKind.cryptoNational]!.isExemptMonth, isTrue);
      expect(feb.darf4600PayableCents, 0);

      expect(yearRes.foreign.totalGainsCents, 20000);
      expect(yearRes.foreign.taxDue15PctCents, 3000); // 15%
    });
  });
}
