import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/store/money_store.dart';

void main() {
  group('MoneyStoreTaxonomy.recentTags', () {
    test('orders tags by most recent usage up to today and keeps allTags alphabetical', () {
      final store = MoneyStore();
      final today = DateTime.now();
      String isoOffset(int days) {
        final d = today.add(Duration(days: days));
        final y = d.year.toString().padLeft(4, '0');
        final m = d.month.toString().padLeft(2, '0');
        final day = d.day.toString().padLeft(2, '0');
        return '$y-$m-$day';
      }

      store.db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta', type: 'Corrente', opening: 0),
        ],
        tags: ['zebra', 'alpha', 'futuro'],
        txs: [
          Transaction(
            id: 'tx_old',
            acc: 'a1',
            date: isoOffset(-10),
            payee: 'Mercado',
            cat: 'Alimentação',
            amt: -5000,
            tags: ['antiga'],
            createdAt: 100.0,
          ),
          Transaction(
            id: 'tx_today_early',
            acc: 'a1',
            date: isoOffset(0),
            payee: 'Café',
            cat: 'Alimentação',
            amt: -1500,
            tags: ['cafe'],
            createdAt: 200.0,
          ),
          Transaction(
            id: 'tx_today_late',
            acc: 'a1',
            date: isoOffset(0),
            payee: 'Uber',
            cat: 'Transporte',
            amt: -2500,
            tags: ['transporte'],
            createdAt: 300.0,
          ),
          Transaction(
            id: 'tx_yesterday',
            acc: 'a1',
            date: isoOffset(-1),
            payee: 'Cliente',
            cat: 'Receitas',
            amt: 10000,
            tags: ['cliente'],
            createdAt: 900.0,
          ),
          Transaction(
            id: 'tx_future',
            acc: 'a1',
            date: isoOffset(5),
            payee: 'Agendamento',
            cat: 'Outros',
            amt: -3000,
            tags: ['futuro'],
            createdAt: 9999.0,
          ),
          Transaction(
            id: 'tx_auto',
            acc: 'a1',
            date: isoOffset(0),
            payee: 'Auto',
            cat: 'Outros',
            amt: -100,
            auto: true,
            tags: ['ignorada_auto'],
            createdAt: 99999.0,
          ),
        ],
      );

      expect(
        store.recentTags,
        [
          'transporte', // hoje, createdAt 300
          'cafe', // hoje, createdAt 200
          'cliente', // ontem
          'antiga', // 10 dias atrás
          'futuro', // apenas lançamento futuro
          'alpha', // catálogo sem uso (A-Z)
          'zebra', // catálogo sem uso (A-Z)
        ],
      );

      expect(
        store.allTags,
        [
          'alpha',
          'antiga',
          'cafe',
          'cliente',
          'futuro',
          'ignorada_auto',
          'transporte',
          'zebra',
        ],
      );
    });
  });
}
