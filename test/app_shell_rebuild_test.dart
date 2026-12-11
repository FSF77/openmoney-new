import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/cloud_sync_service.dart';
import 'package:openmoney/services/sync_engine.dart';
import 'package:openmoney/store/money_store.dart';
import 'package:openmoney/ui/app_shell.dart';
import 'package:openmoney/ui/views/dashboard_overview_view.dart';

void main() {
  group('Phase 4: MoneyStore & AppShell Rebuild Granularity', () {
    test('MoneyStore.navNotifier tracks navigation and dataRevision increments on rebuildIndexes', () {
      final store = MoneyStore(autoBoot: false);
      expect(store.navNotifier.value, NavModule.account);

      final initialRev = store.dataRevision;
      store.navigateTo(NavModule.dashboard);
      expect(store.navNotifier.value, NavModule.dashboard);

      store.rebuildIndexes();
      expect(store.dataRevision, initialRev + 1);
      store.dispose();
    });

    testWidgets('SyncEngine status notifications do not rebuild AppShell main view when loaded', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() async {
        await tester.binding.setSurfaceSize(null);
        SyncEngine.instance.stop();
        CloudSyncService.instance.logout();
      });

      final store = MoneyStore(autoBoot: false);
      store.db = Database(
        v: 7,
        accounts: [
          Account(id: 'a1', name: 'Conta Corrente', type: 'Corrente', opening: 10000),
        ],
        cats: [CategoryItem(name: 'Geral', type: 'Despesa')],
        txs: [],
      );
      store.showWelcomeScreen = false;
      store.rebuildIndexes();
      store.navigateTo(NavModule.dashboard);

      SyncEngine.instance.configureStateForTesting(
        store: store,
        lastSeq: 5,
        hasLoadedRemoteState: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: OpenMoneyAppShell(store: store),
        ),
      );
      await tester.pump();

      final dashFinder = find.byType(DashboardOverviewView);
      expect(dashFinder, findsOneWidget);
      final widgetBefore = tester.widget<DashboardOverviewView>(dashFinder);

      // Dispara múltiplas notificações de status do SyncEngine (ex.: tick de WebSocket/sync)
      SyncEngine.instance.notifyStatusForTesting();
      SyncEngine.instance.notifyStatusForTesting();
      await tester.pump();

      // O widget da view principal não deve ter sido reconstruído pelo root ListenableBuilder
      final widgetAfter = tester.widget<DashboardOverviewView>(dashFinder);
      expect(identical(widgetBefore, widgetAfter), isTrue);
      expect(tester.takeException(), isNull);
    });
  });
}
