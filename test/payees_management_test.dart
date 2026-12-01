import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/sync_engine.dart';
import 'package:openmoney/store/money_store.dart';
import 'package:openmoney/ui/modals/transaction_modal.dart';
import 'package:openmoney/ui/views/payees_view.dart';
import 'package:openmoney/ui/widgets/payee_select_form_field.dart';

void main() {
  group('Installment helpers & Migration (Opção 1)', () {
    test('extractInstallmentFromPayee parses common installment formats', () {
      expect(extractInstallmentFromPayee('Amazon (1/3)'), (pn: 1, pt: 3));
      expect(extractInstallmentFromPayee('Mercado Livre 2/12'), (pn: 2, pt: 12));
      expect(extractInstallmentFromPayee('Loja - [3/6]'), (pn: 3, pt: 6));
      expect(extractInstallmentFromPayee('PIX 05/11 MARIA'), isNull);
      expect(extractInstallmentFromPayee('Uber'), isNull);
      expect(extractInstallmentFromPayee('10/1'), isNull);
    });

    test('migrate() cleans payee on installments and extracts pn/pt when missing', () {
      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0),
        ],
        txs: [
          Transaction(
            id: 't1',
            acc: 'a1',
            date: '2026-11-10',
            payee: 'Amazon (1/3)',
            cat: 'Compras',
            memo: '',
            amt: -10000,
            rec: true,
            pn: 1,
            pt: 3,
          ),
          Transaction(
            id: 't2',
            acc: 'a1',
            date: '2026-11-11',
            payee: 'Magalu 2/5',
            cat: 'Compras',
            memo: '',
            amt: -5000,
            rec: true,
          ),
          Transaction(
            id: 't3',
            acc: 'a1',
            date: '2026-11-12',
            payee: 'Previsão Mercado',
            cat: 'Alimentação',
            memo: '',
            amt: -20000,
            rec: false,
          ),
        ],
      );

      store.migrate();

      expect(store.db.txs[0].payee, 'Amazon');
      expect(store.db.txs[0].pn, 1);
      expect(store.db.txs[0].pt, 3);

      expect(store.db.txs[1].payee, 'Magalu');
      expect(store.db.txs[1].pn, 2);
      expect(store.db.txs[1].pt, 5);

      expect(store.db.txs[2].payee, 'Previsão Mercado');
      expect(store.db.txs[2].pn, isNull);
      expect(store.db.txs[2].pt, isNull);

      // Idempotência
      store.migrate();
      expect(store.db.txs[0].payee, 'Amazon');
      expect(store.db.txs[1].payee, 'Magalu');
    });
  });

  group('Database payees serialization & SyncEngine', () {
    test('Database serializes and deserializes payees cleanly (v7 backwards compatible)', () {
      final dbWithout = Database.fromJson({
        'accounts': [
          {'id': 'a1', 'name': 'Conta', 'type': 'Corrente', 'opening': 0}
        ],
        'v': 7,
      });
      expect(dbWithout.payees, isEmpty);
      expect(dbWithout.toJson().containsKey('payees'), isFalse);

      final dbWith = Database.fromJson({
        'accounts': [
          {'id': 'a1', 'name': 'Conta', 'type': 'Corrente', 'opening': 0}
        ],
        'payees': ['Amazon', 'Padaria Central'],
        'v': 7,
      });
      expect(dbWith.payees, ['Amazon', 'Padaria Central']);
      expect(dbWith.toJson()['payees'], ['Amazon', 'Padaria Central']);
    });

    test('SyncEngine extracts record map and computes diff for payees collection', () {
      final db = Database(payees: ['Amazon']);
      final prefs = <String, dynamic>{};
      final initial = SyncEngine.extractRecordMap(db, prefs);
      expect(initial.containsKey('payees/Amazon'), isTrue);
      expect(initial['payees/Amazon']!.coll, 'payees');
      expect(jsonDecode(initial['payees/Amazon']!.jsonStr), 'Amazon');

      final baseline = <String, String>{};
      initial.forEach((k, v) => baseline[k] = v.jsonStr);

      db.payees.add('Uber');
      final diffAdd = SyncEngine.computeDiff(
        baseline: baseline,
        db: db,
        prefs: prefs,
      );
      expect(diffAdd.length, 1);
      expect(diffAdd.first.coll, 'payees');
      expect(diffAdd.first.id, 'Uber');
      expect(diffAdd.first.deleted, isFalse);

      baseline['payees/Uber'] = jsonEncode('Uber');
      db.payees.remove('Amazon');
      final diffDel = SyncEngine.computeDiff(
        baseline: baseline,
        db: db,
        prefs: prefs,
      );
      expect(diffDel.length, 1);
      expect(diffDel.first.coll, 'payees');
      expect(diffDel.first.id, 'Amazon');
      expect(diffDel.first.deleted, isTrue);
    });
  });

  group('MoneyStore Payees CRUD', () {
    MoneyStore buildStore() {
      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0),
        ],
        txs: [
          Transaction(
            id: 't1',
            acc: 'a1',
            date: '2026-11-10',
            payee: 'Padaria Central',
            cat: 'Alimentação',
            memo: '',
            amt: -1500,
            rec: true,
          ),
          Transaction(
            id: 't2',
            acc: 'a1',
            date: '2026-11-12',
            payee: 'Padaria Central',
            cat: 'Alimentação',
            memo: '',
            amt: -2000,
            rec: true,
          ),
          Transaction(
            id: 't3',
            acc: 'a1',
            date: '2026-11-15',
            payee: 'Previsão Alimentação',
            cat: 'Alimentação',
            memo: '',
            amt: -50000,
            rec: false,
          ),
        ],
        recs: [
          RecurrenceRule(
            id: 'r1',
            acc: 'a1',
            start: '2026-11-01',
            freq: 'monthly',
            payee: 'Padaria Central',
            cat: 'Alimentação',
            memo: '',
            amt: -1500,
            nextSeq: 2,
          ),
        ],
      );
      return store;
    }

    test('allPayees excludes predictions and deduplicates case-insensitively', () {
      final store = buildStore();
      expect(store.allPayees, ['Padaria Central']);
      expect(store.transactionCountForPayee('Padaria Central'), 2);
      expect(store.addPayee('padaria central'), isNotNull);
      expect(store.addPayee('Previsão Energia'), isNotNull);
      expect(store.addPayee('Supermercado Bom'), isNull);
      expect(store.allPayees, ['Padaria Central', 'Supermercado Bom']);
    });

    test('renamePayee updates catalog, transactions, and recurrences', () {
      final store = buildStore();
      expect(store.renamePayee('Padaria Central', 'Padaria Nova'), isNull);
      expect(store.allPayees, ['Padaria Nova']);
      expect(store.db.txs[0].payee, 'Padaria Nova');
      expect(store.db.txs[1].payee, 'Padaria Nova');
      expect(store.db.recs[0].payee, 'Padaria Nova');
    });

    test('deletePayee requires replacement when transactions exist and migrates them', () {
      final store = buildStore();
      // Sem substituto deve falhar
      expect(store.deletePayee('Padaria Central'), isNotNull);
      expect(store.transactionCountForPayee('Padaria Central'), 2);

      // Com substituto novo deve migrar txs e recs e remover antigo
      expect(
        store.deletePayee('Padaria Central', replacement: 'Mercado Bairro'),
        isNull,
      );
      expect(store.allPayees, ['Mercado Bairro']);
      expect(store.transactionCountForPayee('Mercado Bairro'), 2);
      expect(store.db.txs[0].payee, 'Mercado Bairro');
      expect(store.db.recs[0].payee, 'Mercado Bairro');

      // Favorecido sem lançamentos exclui direto
      expect(store.addPayee('Temporário'), isNull);
      expect(store.deletePayee('Temporário'), isNull);
      expect(store.allPayees.contains('Temporário'), isFalse);
    });
  });

  group('Widget tests: PayeeSelectFormField & PayeesView', () {
    testWidgets('PayeeSelectFormField searches and creates new payee inline', (tester) async {
      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0),
        ],
        payees: ['Amazon', 'Padaria Central'],
      );
      String selected = '';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: StatefulBuilder(
                builder: (ctx, setState) {
                  return PayeeSelectFormField(
                    store: store,
                    currentValue: selected,
                    onChanged: (v) => setState(() => selected = v),
                  );
                },
              ),
            ),
          ),
        ),
      );

      // Abre o seletor
      await tester.tap(find.byType(PayeeSelectFormField));
      await tester.pumpAndSettle();

      expect(find.text('Amazon'), findsOneWidget);
      expect(find.text('Padaria Central'), findsOneWidget);

      // Digita um novo favorecido
      await tester.enterText(find.byType(TextField).last, 'Cafeteria Sol');
      await tester.pumpAndSettle();

      expect(
        find.text('Adicionar novo favorecido: "Cafeteria Sol"'),
        findsOneWidget,
      );

      // Clica para criar e selecionar
      await tester.tap(find.text('Adicionar novo favorecido: "Cafeteria Sol"'));
      await tester.pumpAndSettle();

      expect(selected, 'Cafeteria Sol');
      expect(store.allPayees.contains('Cafeteria Sol'), isTrue);
    });

    testWidgets('PayeesView lists, searches, and shows move dialog on delete', (tester) async {
      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0),
        ],
        payees: ['Amazon', 'Uber'],
        txs: [
          Transaction(
            id: 't1',
            acc: 'a1',
            date: '2026-11-10',
            payee: 'Amazon',
            cat: 'Compras',
            memo: '',
            amt: -9900,
            rec: true,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: PayeesView(store: store),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Amazon'), findsOneWidget);
      expect(find.text('Uber'), findsOneWidget);
      expect(find.text('1 lanç.'), findsOneWidget);

      // Tenta excluir Amazon (que tem 1 lançamento) -> abre diálogo de migração
      await tester.tap(find.byTooltip('Excluir favorecido').first);
      await tester.pumpAndSettle();

      expect(find.text('Mover Lançamentos antes de Excluir'), findsOneWidget);
      expect(find.text('Mover e Excluir'), findsOneWidget);

      await tester.tap(find.text('Mover e Excluir'));
      await tester.pumpAndSettle();

      expect(store.allPayees, ['Uber']);
      expect(store.db.txs.first.payee, 'Uber');
    });

    test('exactPayeeLastCategory does not fuzzy-match unrelated payees', () {
      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0),
        ],
        txs: [
          Transaction(
            id: 't1',
            acc: 'a1',
            date: '2026-11-10',
            payee: 'Posto Estrela',
            cat: 'Transporte',
            memo: '',
            amt: -10000,
            rec: true,
          ),
        ],
        payees: ['Posto Estrela', 'Posto Novo'],
      );

      expect(store.exactPayeeLastCategory('Posto Estrela')?.category, 'Transporte');
      expect(store.exactPayeeLastCategory('Posto Novo'), isNull);
    });

    testWidgets('PayeesView rename dialog opens, saves, and closes without disposed controller error', (tester) async {
      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0),
        ],
        payees: ['Amazon'],
        txs: [
          Transaction(
            id: 't1',
            acc: 'a1',
            date: '2026-11-10',
            payee: 'Amazon',
            cat: 'Compras',
            memo: '',
            amt: -5000,
            rec: true,
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp(home: PayeesView(store: store)));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Editar favorecido'));
      await tester.pumpAndSettle();

      expect(find.text('Editar Favorecido'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Amazon Brasil');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      expect(store.allPayees, ['Amazon Brasil']);
      expect(store.db.txs.first.payee, 'Amazon Brasil');
      expect(tester.takeException(), isNull);
    });

    test('payeesForType filters by Despesa vs Receita and keeps zero-tx payees', () {
      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0),
        ],
        payees: ['Novo Cadastro'],
        txs: [
          Transaction(
            id: 't1',
            acc: 'a1',
            date: '2026-11-10',
            payee: 'Mercado',
            cat: 'Alimentação',
            memo: '',
            amt: -5000,
            rec: true,
          ),
          Transaction(
            id: 't2',
            acc: 'a1',
            date: '2026-11-11',
            payee: 'Rendimentos',
            cat: 'Investimentos',
            memo: '',
            amt: 15000,
            rec: true,
          ),
        ],
      );

      expect(store.payeesForType(isExpense: true), ['Mercado', 'Novo Cadastro']);
      expect(
        store.payeesForType(isExpense: false),
        ['Novo Cadastro', 'Rendimentos'],
      );
      expect(
        store.payeesForType(isExpense: null),
        ['Mercado', 'Novo Cadastro', 'Rendimentos'],
      );
    });

    testWidgets('PayeeSelectFormField sorts >5 txs A-Z first then <=5 txs A-Z', (tester) async {
      final store = MoneyStore(autoBoot: false);
      final txs = <Transaction>[
        // Zara tem 6 lançamentos (>5) -> deve vir no primeiro grupo (A-Z)
        for (int i = 0; i < 6; i++)
          Transaction(
            id: 'z$i',
            acc: 'a1',
            date: '2026-11-0${i + 1}',
            payee: 'Zara',
            cat: 'Vestuário',
            memo: '',
            amt: -1000,
            rec: true,
          ),
        // Padaria tem 7 lançamentos (>5) -> deve vir antes de Zara (P < Z)
        for (int i = 0; i < 7; i++)
          Transaction(
            id: 'p$i',
            acc: 'a1',
            date: '2026-11-0${i + 1}',
            payee: 'Padaria',
            cat: 'Alimentação',
            memo: '',
            amt: -1000,
            rec: true,
          ),
        // Amazon tem 2 lançamentos (<=5) -> deve vir depois do divisor
        for (int i = 0; i < 2; i++)
          Transaction(
            id: 'a$i',
            acc: 'a1',
            date: '2026-11-0${i + 1}',
            payee: 'Amazon',
            cat: 'Compras',
            memo: '',
            amt: -1000,
            rec: true,
          ),
        // Rendimentos é Receita -> não deve aparecer quando isExpenseFilter: true
        Transaction(
          id: 'r1',
          acc: 'a1',
          date: '2026-11-01',
          payee: 'Rendimentos',
          cat: 'Investimentos',
          memo: '',
          amt: 5000,
          rec: true,
        ),
      ];

      store.db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0),
        ],
        txs: txs,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: PayeeSelectFormField(
                store: store,
                currentValue: '',
                isExpenseFilter: true,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byType(PayeeSelectFormField));
      await tester.pumpAndSettle();

      expect(find.text('Rendimentos'), findsNothing);
      final padariaY = tester.getTopLeft(find.text('Padaria')).dy;
      final zaraY = tester.getTopLeft(find.text('Zara')).dy;
      final amazonY = tester.getTopLeft(find.text('Amazon')).dy;

      expect(padariaY < zaraY, isTrue);
      expect(zaraY < amazonY, isTrue);
    });

    testWidgets('showTransactionCreateModal blocks saving expense without payee', (tester) async {
      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showTransactionCreateModal(
                  ctx,
                  store,
                  initialAccountId: 'a1',
                  initialTxType: 'expense',
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      // Informa apenas o valor, deixando o Favorecido vazio
      await tester.enterText(
        find.widgetWithText(TextField, 'Valor (R\$)'),
        '50,00',
      );
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      expect(find.text('Selecione ou crie um favorecido.'), findsOneWidget);
      expect(store.db.txs, isEmpty);
    });

    testWidgets('PayeeSelectFormField inline rename updates catalog, txs, and field value', (tester) async {
      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0),
        ],
        payees: ['Padaria Antiga'],
        txs: [
          Transaction(
            id: 't1',
            acc: 'a1',
            date: '2026-11-10',
            payee: 'Padaria Antiga',
            cat: 'Alimentação',
            memo: '',
            amt: -1200,
            rec: true,
          ),
        ],
      );
      String selected = 'Padaria Antiga';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: StatefulBuilder(
                builder: (ctx, setState) {
                  return PayeeSelectFormField(
                    store: store,
                    currentValue: selected,
                    onChanged: (v) => setState(() => selected = v),
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();

      expect(find.text('Editar Favorecido'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Padaria Central');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      expect(selected, 'Padaria Central');
      expect(store.allPayees, ['Padaria Central']);
      expect(store.db.txs.first.payee, 'Padaria Central');
    });
  });
}
