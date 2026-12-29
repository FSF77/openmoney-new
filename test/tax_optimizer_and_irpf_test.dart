import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/irpf_annual_report_engine.dart';
import 'package:openmoney/services/tax_optimizer_engine.dart';
import 'package:openmoney/store/money_store.dart';

void main() {
  group('TaxOptimizerEngine & IrpfAnnualReportEngine', () {
    test('Otimizador PGBL 12% e radar de queda de alíquota regressiva', () {
      final db = Database(
        accounts: [
          Account(id: 'cc1', name: 'Banco PF', type: 'Corrente', opening: 0),
          Account(id: 'inv1', name: 'Corretora', type: 'Investimento', opening: 0),
        ],
        txs: [
          Transaction(
            acc: 'cc1',
            date: '2026-03-05',
            payee: 'Empresa XYZ',
            cat: 'Renda › Pró-labore',
            amt: 10000000, // R$ 100.000,00
            rec: true,
          ),
        ],
        investAssets: [
          InvestAsset(
            id: 'pgbl1',
            ticker: 'PGBL XP',
            name: 'Previdência PGBL',
            assetClass: InvestAssetClass.pension,
            accountId: 'inv1',
            pensionType: 'PGBL',
            pensionTaxRegime: 'regressivo',
          ),
          InvestAsset(
            id: 'cdb1',
            ticker: 'CDB 110%',
            name: 'CDB Banco',
            assetClass: InvestAssetClass.fixedIncome,
            accountId: 'inv1',
            indexer: InvestFixedIncomeIndexer.cdi,
            ratePct: 110,
          ),
        ],
        investOps: [
          InvestOperation(
            assetId: 'pgbl1',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-04-01',
            quantity: 1,
            unitPriceCents: 400000, // R$ 4.000,00 aportado (teto 12% = R$ 12.000)
            totalCents: 400000,
          ),
          InvestOperation(
            assetId: 'cdb1',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-01-01',
            quantity: 1,
            unitPriceCents: 1000000,
            totalCents: 1000000,
          ),
        ],
      );

      // 165 dias após 2026-01-01 -> faltam 16 dias para 181 dias (queda de 22.5% -> 20.0%)
      final opt = TaxOptimizerEngine.analyze(db: db, asOfDateIso: '2026-06-15');
      expect(opt.pgbl.taxableIncomeCents, 10000000);
      expect(opt.pgbl.maxDeductible12PctCents, 1200000);
      expect(opt.pgbl.pgblContributedOwnCents, 400000);
      expect(opt.pgbl.remainingGapCents, 800000);
      expect(opt.pgbl.estimatedTaxSavingsCents, 220000); // 27.5% de R$ 8.000
      expect(
        opt.alerts.any((a) => a.kind == TaxAlertKind.rateDrop),
        isTrue,
      );
    });

    test('Espelho IRPF usa custo de aquisição em 31/12 e filtra contas PJ por padrão', () {
      final db = Database(
        accounts: [
          Account(id: 'pf1', name: 'Conta PF', type: 'Corrente', opening: 100000),
          Account(
            id: 'pj1',
            name: 'Conta PJ',
            type: 'Corrente',
            opening: 500000,
            business: 'PJ',
          ),
          Account(id: 'inv1', name: 'Corretora PF', type: 'Investimento', opening: 0),
        ],
        txs: [
          Transaction(
            acc: 'pf1',
            date: '2026-05-10',
            payee: 'Clinica Saude',
            cat: 'Saúde › Médicos',
            amt: -80000,
            rec: true,
          ),
          Transaction(
            acc: 'pf1',
            date: '2026-06-10',
            payee: 'Minha Empresa',
            cat: 'Renda › Distribuição de Lucros',
            amt: 1500000,
            rec: true,
          ),
          Transaction(
            acc: 'pj1',
            date: '2026-06-10',
            payee: 'Cliente PJ',
            cat: 'Renda › Pró-labore',
            amt: 2000000,
            rec: true,
          ),
        ],
        investAssets: [
          InvestAsset(
            id: 'itub4',
            ticker: 'ITUB4',
            name: 'Itau Unibanco',
            assetClass: InvestAssetClass.stock,
            accountId: 'inv1',
            currentPriceCents: 4000, // valor de mercado R$ 40,00 (não usado em Bens e Direitos!)
          ),
        ],
        investOps: [
          InvestOperation(
            assetId: 'itub4',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-02-01',
            quantity: 100,
            unitPriceCents: 2500, // custo de aquisição R$ 2.500,00
            totalCents: 250000,
          ),
          InvestOperation(
            assetId: 'itub4',
            accountId: 'inv1',
            type: InvestOpType.dividend,
            date: '2026-08-01',
            quantity: 100,
            unitPriceCents: 150,
            totalCents: 15000,
          ),
        ],
      );

      final report =
          IrpfAnnualReportEngine.generate(db: db, year: 2026, businessScope: 'PF');
      // Apenas conta PF (PJ excluída quando businessScope == 'PF')
      expect(report.accounts.length, 1);
      expect(report.accounts.first.accountId, 'pf1');
      expect(report.accounts.first.balanceYearCents, 100000 - 80000 + 1500000);

      // Bens e Direitos usa CUSTO DE AQUISIÇÃO (R$ 2.500,00), não mercado (R$ 4.000,00)
      expect(report.assets.length, 1);
      expect(report.assets.first.costYearCents, 250000);
      expect(report.assets.first.rfbGroup, '03');
      expect(report.assets.first.rfbCode, '01');

      // Saúde em Pagamentos Dedutíveis
      expect(report.deductiblePayments.length, 1);
      expect(report.deductiblePayments.first.totalCents, 80000);
      expect(report.deductiblePayments.first.rfbCode, '26');

      // Distribuição de lucros + dividendos em Isentos (Cód. 09)
      expect(report.totalExemptIncomeCents, 1500000 + 15000);
      // Receita da conta PJ não vazou para PF
      expect(report.taxableIncomes, isEmpty);

      // Escopo padrão (ALL) inclui todas as contas
      final reportAll = IrpfAnnualReportEngine.generate(db: db, year: 2026);
      expect(reportAll.accounts.length, 2);
      expect(reportAll.taxableIncomes.length, 1);
    });

    test('Alterar categoria Educação para Nenhuma persiste irpfTag=none no JSON', () {
      final store = MoneyStore();
      store.db.cats.add(CategoryItem(name: 'Educação', type: 'Despesa'));
      expect(
        store.db.cats.firstWhere((c) => c.path == 'Educação').effectiveIrpfTag,
        IrpfCategoryTag.education,
      );

      store.setCategoryIrpfTag('Educação', IrpfCategoryTag.none);
      final updated = store.db.cats.firstWhere((c) => c.path == 'Educação');
      expect(updated.irpfTag, 'none');
      expect(updated.effectiveIrpfTag, IrpfCategoryTag.none);

      // Round-trip JSON mantém 'none' sem voltar para inferência automática
      final roundTrip = CategoryItem.fromJson(updated.toJson());
      expect(roundTrip.irpfTag, 'none');
      expect(roundTrip.effectiveIrpfTag, IrpfCategoryTag.none);
    });

    test('CNPJ em FII/Ação é preservado no JSON e elimina pendência no Espelho IRPF', () {
      final db = Database(
        accounts: [
          Account(id: 'inv1', name: 'Corretora', type: 'Investimento', opening: 0),
        ],
        investAssets: [
          InvestAsset(
            id: 'hglg11',
            ticker: 'HGLG11',
            name: 'CSHG Logística',
            assetClass: InvestAssetClass.fii,
            accountId: 'inv1',
            cnpj: '11.728.688/0001-47',
          ),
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
            assetId: 'hglg11',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-02-01',
            quantity: 10,
            unitPriceCents: 16000,
            totalCents: 160000,
          ),
          InvestOperation(
            assetId: 'petr4',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-02-01',
            quantity: 100,
            unitPriceCents: 3500,
            totalCents: 350000,
          ),
        ],
      );

      final roundTripFii = InvestAsset.fromJson(db.investAssets.first.toJson());
      expect(roundTripFii.cnpj, '11.728.688/0001-47');

      final report = IrpfAnnualReportEngine.generate(db: db, year: 2026);
      expect(report.warnings.any((w) => w.contains('HGLG11')), isFalse);
      expect(report.warnings.any((w) => w.contains('PETR4')), isTrue);
    });

    test('Doações em espécie entram em Doações Efetuadas (Cód. 80) sem somar em dedutíveis', () {
      final db = Database(
        accounts: [
          Account(id: 'cc1', name: 'Conta Corrente', type: 'Corrente', opening: 0),
        ],
        cats: [
          ...kDefaultCats,
          CategoryItem(name: 'Doações', parent: 'Família', type: 'Despesa'),
        ],
        txs: [
          Transaction(
            acc: 'cc1',
            date: '2026-04-10',
            payee: 'Filha',
            cat: 'Família › Doações',
            amt: -300000,
            rec: true,
          ),
          Transaction(
            acc: 'cc1',
            date: '2026-08-10',
            payee: 'Filha',
            cat: 'Família › Doações',
            amt: -200000,
            rec: true,
          ),
          Transaction(
            acc: 'cc1',
            date: '2026-09-10',
            payee: 'Esposa',
            cat: 'Família › Doações',
            amt: -500000,
            rec: true,
          ),
        ],
      );

      final report = IrpfAnnualReportEngine.generate(db: db, year: 2026);
      expect(report.deductiblePayments, isEmpty);
      expect(report.donations.length, 2);
      expect(report.totalDonationsCents, 1000000);
      expect(report.donations.every((d) => d.rfbCode == '80'), isTrue);
    });

    test('Resgate/vencimento de LCA isenta entra em Rendimentos Isentos (Cód. 12) e CDB em Trib. Exclusiva (Cód. 06)', () {
      final db = Database(
        accounts: [
          Account(id: 'inv1', name: 'Corretora', type: 'Investimento', opening: 0),
        ],
        investAssets: [
          InvestAsset(
            id: 'lca1',
            ticker: 'LCA BANCO X',
            name: 'LCA 90% CDI',
            assetClass: InvestAssetClass.fixedIncome,
            subType: 'LCA',
            accountId: 'inv1',
            taxExempt: true,
          ),
          InvestAsset(
            id: 'cdb1',
            ticker: 'CDB BANCO Y',
            name: 'CDB 100% CDI',
            assetClass: InvestAssetClass.fixedIncome,
            subType: 'CDB',
            accountId: 'inv1',
            taxExempt: false,
          ),
        ],
        investOps: [
          InvestOperation(
            assetId: 'lca1',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-01-02',
            quantity: 1,
            unitPriceCents: 500000, // R$ 5.000,00
            totalCents: 500000,
          ),
          InvestOperation(
            assetId: 'lca1',
            accountId: 'inv1',
            type: InvestOpType.sell,
            date: '2026-12-29',
            quantity: 1,
            unitPriceCents: 557323, // R$ 5.573,23 -> lucro R$ 573,23
            totalCents: 557323,
          ),
          InvestOperation(
            assetId: 'cdb1',
            accountId: 'inv1',
            type: InvestOpType.buy,
            date: '2026-01-02',
            quantity: 1,
            unitPriceCents: 1000000, // R$ 10.000,00
            totalCents: 1000000,
          ),
          InvestOperation(
            assetId: 'cdb1',
            accountId: 'inv1',
            type: InvestOpType.sell,
            date: '2026-12-29',
            quantity: 1,
            unitPriceCents: 1100000, // bruto R$ 11.000,00, IR 17.5% = R$ 175,00 -> liq R$ 825,00
            totalCents: 1100000,
            taxCents: 17500,
          ),
        ],
      );

      final report = IrpfAnnualReportEngine.generate(db: db, year: 2026);
      expect(report.exemptIncomes.length, 1);
      expect(report.exemptIncomes.first.rfbCode, '12');
      expect(report.exemptIncomes.first.totalCents, 57323); // R$ 573,23

      expect(report.exclusiveIncomes.length, 1);
      expect(report.exclusiveIncomes.first.rfbCode, '06');
      expect(report.exclusiveIncomes.first.totalCents, 82500); // R$ 825,00
      expect(report.exclusiveIncomes.first.taxWithheldCents, 17500);
    });
  });
}
