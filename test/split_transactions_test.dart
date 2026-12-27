import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/analytics_engine.dart';
import 'package:openmoney/services/cash_flow_engine.dart';
import 'package:openmoney/services/importers_exporters.dart';
import 'package:openmoney/services/irpf_annual_report_engine.dart';
import 'package:openmoney/services/simples_nacional_engine.dart';
import 'package:openmoney/services/sync_engine.dart';
import 'package:openmoney/store/money_store.dart';

void main() {
  MoneyStore buildTestStore() {
    final store = MoneyStore();
    store.db = Database(
      accounts: [
        Account(id: 'a1', name: 'Conta Corrente', type: 'Corrente', opening: 100000),
        Account(id: 'pj1', name: 'Conta PJ', type: 'Corrente', opening: 0, business: 'PJ'),
      ],
      cats: [
        CategoryItem(name: 'Alimentação', type: 'Despesa'),
        CategoryItem(name: 'Mercado', parent: 'Alimentação', type: 'Despesa'),
        CategoryItem(name: 'Casa', type: 'Despesa'),
        CategoryItem(name: 'Limpeza', parent: 'Casa', type: 'Despesa'),
        CategoryItem(name: 'Reembolso', type: 'Despesa', includeInReports: false),
        CategoryItem(name: 'Saúde', type: 'Despesa', irpfTag: 'health'),
        CategoryItem(name: 'Salário', type: 'Receita', irpfTag: 'taxableIncome'),
        CategoryItem(name: 'INSS', type: 'Despesa', irpfTag: 'inss'),
        CategoryItem(name: 'Outros', type: 'Despesa'),
      ],
      budgets: {
        'Alimentação': 50000,
      },
    );
    store.rebuildIndexes();
    return store;
  }

  group('TransactionSplit model & serialization', () {
    test('omits splits when empty and round-trips mixed signs and memos', () {
      final simple = Transaction(
        id: 't1',
        acc: 'a1',
        date: '2026-11-10',
        payee: 'Padaria',
        cat: 'Alimentação',
        amt: -2500,
        rec: true,
      );
      expect(simple.isSplit, isFalse);
      expect(simple.toJson().containsKey('splits'), isFalse);
      expect(simple.effectiveSplits.length, 1);

      final splitTx = Transaction(
        id: 't2',
        acc: 'a1',
        date: '2026-11-05',
        payee: 'Empresa XYZ',
        cat: kSplitCategoryLabel,
        amt: 850000,
        rec: true,
        splits: [
          TransactionSplit(cat: 'Salário', amt: 1000000, memo: 'Bruto'),
          TransactionSplit(cat: 'INSS', amt: -150000, memo: 'Desconto'),
        ],
      );
      final json = splitTx.toJson();
      final decoded = Transaction.fromJson(json);
      expect(decoded.isSplit, isTrue);
      expect(decoded.splits!.length, 2);
      expect(decoded.splits![0].cat, 'Salário');
      expect(decoded.splits![0].amt, 1000000);
      expect(decoded.splits![0].memo, 'Bruto');
      expect(decoded.splits![1].amt, -150000);
      expect(decoded.amountForCategoryPath('INSS'), -150000);
      expect(decoded.matchesCategoryPath('Salário'), isTrue);
    });
  });

  group('MoneyStore split operations, installments, recurrences & taxonomy', () {
    test('creates split transaction, preserves account balance and validates sum', () {
      final store = buildTestStore();
      store.addTransaction(
        accId: 'a1',
        date: '2026-11-10',
        payee: 'Supermercado',
        catSelection: kSplitCategoryLabel,
        memo: 'Compra do mês',
        signedAmt: -35000,
        splits: [
          TransactionSplit(cat: 'Alimentação › Mercado', amt: -25000),
          TransactionSplit(cat: 'Casa › Limpeza', amt: -10000, memo: 'Sabão'),
        ],
      );

      expect(store.db.txs.length, 1);
      final tx = store.db.txs.first;
      expect(tx.isSplit, isTrue);
      expect(tx.cat, kSplitCategoryLabel);
      expect(tx.amt, -35000);
      expect(store.balance(store.accById('a1')!, predicted: false), 65000);

      expect(
        () => store.addTransaction(
          accId: 'a1',
          date: '2026-11-10',
          payee: 'Erro',
          catSelection: kSplitCategoryLabel,
          memo: '',
          signedAmt: -30000,
          splits: [
            TransactionSplit(cat: 'Alimentação', amt: -10000),
            TransactionSplit(cat: 'Casa', amt: -10000),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('distributes splits proportionally across installments with exact sum', () {
      final store = buildTestStore();
      store.addTransaction(
        accId: 'a1',
        date: '2026-11-10',
        payee: 'Loja',
        catSelection: kSplitCategoryLabel,
        memo: '',
        signedAmt: -1000, // 3x -> -334, -333, -333
        mode: 'installment',
        installments: 3,
        splits: [
          TransactionSplit(cat: 'Alimentação', amt: -500),
          TransactionSplit(cat: 'Casa', amt: -500),
        ],
      );

      expect(store.db.txs.length, 3);
      for (final tx in store.db.txs) {
        expect(tx.isSplit, isTrue);
        final sum = tx.splits!.fold<int>(0, (a, s) => a + s.amt);
        expect(sum, tx.amt);
      }
      final totalAll = store.db.txs.fold<int>(0, (a, t) => a + t.amt);
      expect(totalAll, -1000);
    });

    test('propagates splits in RecurrenceRule and syncRecs', () {
      final store = buildTestStore();
      store.addTransaction(
        accId: 'a1',
        date: '2026-11-01',
        payee: 'Condomínio',
        catSelection: kSplitCategoryLabel,
        memo: '',
        signedAmt: -60000,
        mode: 'recurring',
        freq: 'monthly',
        splits: [
          TransactionSplit(cat: 'Casa', amt: -45000),
          TransactionSplit(cat: 'Casa › Limpeza', amt: -15000),
        ],
      );

      expect(store.db.recs.length, 1);
      expect(store.db.recs.first.isSplit, isTrue);
      expect(store.db.txs.isNotEmpty, isTrue);
      expect(store.db.txs.first.isSplit, isTrue);
      expect(store.db.txs.first.splits!.length, 2);
    });

    test('saveCategory and deleteCategory update tx.splits and rec.splits', () {
      final store = buildTestStore();
      store.addTransaction(
        accId: 'a1',
        date: '2026-11-10',
        payee: 'Supermercado',
        catSelection: kSplitCategoryLabel,
        memo: '',
        signedAmt: -30000,
        splits: [
          TransactionSplit(cat: 'Alimentação › Mercado', amt: -20000),
          TransactionSplit(cat: 'Casa › Limpeza', amt: -10000),
        ],
      );

      expect(store.categoryUsageCount('Alimentação › Mercado'), 1);

      store.saveCategory(
        editingPath: 'Alimentação › Mercado',
        name: 'Supermercado',
        parent: 'Alimentação',
        type: 'Despesa',
      );
      expect(
        store.db.txs.first.splits!.first.cat,
        'Alimentação › Supermercado',
      );

      store.deleteCategory('Casa › Limpeza', replacement: 'Outros');
      expect(store.db.txs.first.splits![1].cat, 'Outros');
    });

    test('batchUpdateTransactions preserves splits by default', () {
      final store = buildTestStore();
      store.addTransaction(
        accId: 'a1',
        date: '2026-11-10',
        payee: 'A',
        catSelection: kSplitCategoryLabel,
        memo: '',
        signedAmt: -30000,
        splits: [
          TransactionSplit(cat: 'Alimentação', amt: -20000),
          TransactionSplit(cat: 'Casa', amt: -10000),
        ],
      );
      final id = store.db.txs.first.id;

      store.batchUpdateTransactions(
        ids: {id},
        payload: const BatchTransactionEditPayload(
          applyCategory: true,
          category: 'Outros',
          preserveSplitCategories: true,
        ),
      );
      expect(store.db.txs.first.isSplit, isTrue);

      store.batchUpdateTransactions(
        ids: {id},
        payload: const BatchTransactionEditPayload(
          applyCategory: true,
          category: 'Outros',
          preserveSplitCategories: false,
        ),
      );
      expect(store.db.txs.first.isSplit, isFalse);
      expect(store.db.txs.first.cat, 'Outros');
    });
  });

  group('Reports, Analytics, CashFlow, Budgets, Predictions & IRPF', () {
    test('buildMonthlyReport, AnalyticsEngine and CashFlowEngine allocate per split', () {
      final store = buildTestStore();
      store.addTransaction(
        accId: 'a1',
        date: '2026-11-10',
        payee: 'Supermercado',
        catSelection: kSplitCategoryLabel,
        memo: '',
        signedAmt: -35000,
        splits: [
          TransactionSplit(cat: 'Alimentação › Mercado', amt: -20000),
          TransactionSplit(cat: 'Casa › Limpeza', amt: -10000),
          TransactionSplit(cat: 'Reembolso', amt: -5000), // includeInReports = false
        ],
      );

      final report = store.buildMonthlyReport('2026-11');
      // Reembolso (5000) é excluído dos relatórios; total = 30000
      expect(report.totalExpense, 30000);
      expect(report.expenseGroups.length, 2);

      final analytics = AnalyticsEngine.compute(
        store,
        const AnalyticsFilter(fromYM: '2026-11', toYM: '2026-11'),
        now: DateTime(2026, 11, 15),
      );
      expect(analytics.expense, 30000);
      expect(analytics.byCategory.length, 2);

      final cf = CashFlowEngine.buildMatrix(
        transactions: store.db.txs,
        accounts: store.db.accounts,
        periodKind: CashFlowPeriodKind.monthly,
        year: 2026,
        isCategoryIncludedInCashFlow: store.isCategoryIncludedInCashFlow,
      );
      expect(cf.expenseSection.grandTotal, 35000);
    });

    test('checkBudgetExceeded and adjustPredictions evaluate split slices', () {
      final store = buildTestStore();
      store.addTransaction(
        accId: 'a1',
        date: '2026-11-01',
        payee: 'Previsão Alimentação',
        catSelection: 'Alimentação › Mercado',
        memo: '',
        signedAmt: -40000,
      );
      store.addTransaction(
        accId: 'a1',
        date: '2026-11-05',
        payee: 'Supermercado',
        catSelection: kSplitCategoryLabel,
        memo: '',
        signedAmt: -35000,
        splits: [
          TransactionSplit(cat: 'Alimentação › Mercado', amt: -25000),
          TransactionSplit(cat: 'Casa › Limpeza', amt: -10000),
        ],
      );

      final res = store.adjustPredictions('2026-11', '2026-11');
      expect(res.totalDeductedCents, 25000);

      final report = store.getPredictionsReport('2026-11');
      expect(report.groups.length, 1);
      final grp = report.groups.first;
      expect(grp.totalSpentCents, 25000);
      expect(grp.spentTransactions.length, 1);
      expect(grp.spentTransactions.first.amountForCategoryPath(grp.category).abs(), 25000);

      final budgetWarning = store.checkBudgetExceeded(
        accId: 'a1',
        date: '2026-11-10',
        catSelection: kSplitCategoryLabel,
        signedAmt: -40000,
        splits: [
          TransactionSplit(cat: 'Alimentação › Mercado', amt: -30000),
          TransactionSplit(cat: 'Casa › Limpeza', amt: -10000),
        ],
      );
      expect(budgetWarning, isNotNull);
      expect(budgetWarning!.categoryPath, 'Alimentação');
    });

    test('IrpfAnnualReportEngine & SimplesNacionalEngine process mixed splits', () {
      final store = buildTestStore();
      store.addTransaction(
        accId: 'a1',
        date: '2026-06-05',
        payee: 'Empresa ABC',
        catSelection: kSplitCategoryLabel,
        memo: 'Holerite',
        signedAmt: 850000,
        splits: [
          TransactionSplit(cat: 'Salário', amt: 1000000),
          TransactionSplit(cat: 'INSS', amt: -150000),
        ],
      );
      store.addTransaction(
        accId: 'a1',
        date: '2026-06-15',
        payee: 'Clínica',
        catSelection: kSplitCategoryLabel,
        memo: '',
        signedAmt: -50000,
        splits: [
          TransactionSplit(cat: 'Saúde', amt: -35000),
          TransactionSplit(cat: 'Outros', amt: -15000),
        ],
      );

      final irpf = IrpfAnnualReportEngine.generate(db: store.db, year: 2026);
      expect(irpf.taxableIncomes.single.totalCents, 1000000);
      expect(
        irpf.deductiblePayments.where((p) => p.tag == IrpfCategoryTag.inss).single.totalCents,
        150000,
      );
      expect(
        irpf.deductiblePayments.where((p) => p.tag == IrpfCategoryTag.health).single.totalCents,
        35000,
      );

      store.addTransaction(
        accId: 'pj1',
        date: '2026-06-20',
        payee: 'Fornecedor PJ',
        catSelection: kSplitCategoryLabel,
        memo: '',
        signedAmt: -20000,
        splits: [
          TransactionSplit(cat: 'Casa', amt: -12000),
          TransactionSplit(cat: 'Outros', amt: -8000),
        ],
      );
      final pjProfit = SimplesNacionalEngine.computeProfitDistributionSummary(
        store.db,
        2026,
        selectedMonthYM: '2026-06',
      );
      expect(pjProfit.estimatedNetProfitCents, 780000);
    });
  });

  group('CSV, QIF & Sync v2', () {
    test('CSVExporter and CSVImporter round-trip multi-line splits and deduplicate', () {
      final store = buildTestStore();
      store.addTransaction(
        accId: 'a1',
        date: '2026-11-10',
        payee: 'Supermercado',
        catSelection: kSplitCategoryLabel,
        memo: 'Compra mensal',
        signedAmt: -35000,
        splits: [
          TransactionSplit(cat: 'Alimentação › Mercado', amt: -25000, memo: 'Hortifruti'),
          TransactionSplit(cat: 'Casa › Limpeza', amt: -10000, memo: 'Sabão'),
        ],
      );

      final csv = CSVExporter.generateCSV(
        transactions: store.db.txs,
        accounts: store.db.accounts,
      );
      expect(csv.split('\r\n').where((l) => l.isNotEmpty).length, 4); // header + saldo inicial + 2 splits

      final imported = CSVImporter.parse(
        content: csv,
        existingAccounts: store.db.accounts,
        existingCats: store.db.cats,
        existingTxs: const [],
      );
      final splitTxs =
          imported.newTxs.where((t) => t.payee != 'SALDO INICIAL').toList();
      expect(splitTxs.length, 1);
      final rTx = splitTxs.first;
      expect(rTx.isSplit, isTrue);
      expect(rTx.amt, -35000);
      expect(rTx.splits!.length, 2);
      expect(rTx.splits![0].memo, 'Hortifruti');
      expect(rTx.splits![1].cat, 'Casa › Limpeza');

      // Reimportação na mesma base deve pular duplicata
      final dup = CSVImporter.parse(
        content: csv,
        existingAccounts: store.db.accounts,
        existingCats: store.db.cats,
        existingTxs: store.db.txs,
      );
      expect(dup.newTxs.where((t) => t.payee != 'SALDO INICIAL'), isEmpty);
      expect(dup.skippedCount, 1);
    });

    test('QIFImporter parses S/E/\$ split lines', () {
      const qif = '''
!Type:Bank
D10/11/2026
T-350.00
PSupermercado
MCompra
SAlimentacao:Mercado
EHortifruti
\$-250.00
SCasa:Limpeza
ESabao
\$-100.00
^
''';
      final res = QIFImporter.parse(
        content: qif,
        existingAccounts: [Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0)],
        existingCats: [],
        existingTxs: [],
      );
      expect(res.newTxs.length, 1);
      final tx = res.newTxs.first;
      expect(tx.isSplit, isTrue);
      expect(tx.amt, -35000);
      expect(tx.splits!.length, 2);
      expect(tx.splits![0].cat, 'Alimentacao › Mercado');
      expect(tx.splits![0].memo, 'Hortifruti');
    });

    test('SyncEngine.extractRecordMap includes splits in record jsonStr', () {
      final db = Database(
        txs: [
          Transaction(
            id: 'tx1',
            acc: 'a1',
            date: '2026-11-10',
            payee: 'Mercado',
            cat: kSplitCategoryLabel,
            amt: -30000,
            splits: [
              TransactionSplit(cat: 'Alimentação', amt: -20000),
              TransactionSplit(cat: 'Casa', amt: -10000),
            ],
          ),
        ],
      );
      final map = SyncEngine.extractRecordMap(db, const {});
      expect(map['txs/tx1']?.jsonStr.contains('"splits"'), isTrue);
    });
  });
}
