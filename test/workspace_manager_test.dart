import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/cloud_sync_service.dart';
import 'package:openmoney/services/platform_io.dart';
import 'package:openmoney/services/sync_engine.dart';
import 'package:openmoney/store/money_store.dart';
import 'package:openmoney/ui/theme/liquid_glass.dart';
import 'package:openmoney/workspace/workspace_descriptor.dart';
import 'package:openmoney/workspace/workspace_manager.dart';

String _sampleDbJson({required String accName, required String txPayee}) {
  final db = Database(
    accounts: [Account(id: 'a1', name: accName, type: 'Corrente', opening: 1000)],
    txs: [
      Transaction(
        id: 'tx_${accName.hashCode}',
        acc: 'a1',
        date: '2026-12-18',
        payee: txPayee,
        cat: 'Outros',
        amt: -500,
        rec: true,
        createdAt: 1000.0,
      ),
    ],
  );
  return jsonEncode(db.toJson());
}

void main() {
  group('WorkspaceManager', () {
    test('opens two local bases independently, deduplicates same path, and enforces maxTabs=5', () async {
      final tempDir = Directory.systemTemp.createTempSync('om_ws_mgr_local_');
      WorkspaceManager? manager;
      try {
        overrideNativeStorageDirForTesting(tempDir.path);
        final db1 = File('${tempDir.path}/base1.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'Banco 1', txPayee: 'Padaria 1'));
        final db2 = File('${tempDir.path}/base2.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'Banco 2', txPayee: 'Padaria 2'));
        final db3 = File('${tempDir.path}/base3.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'Banco 3', txPayee: 'Padaria 3'));
        final db4 = File('${tempDir.path}/base4.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'Banco 4', txPayee: 'Padaria 4'));
        final db5 = File('${tempDir.path}/base5.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'Banco 5', txPayee: 'Padaria 5'));
        final db6 = File('${tempDir.path}/base6.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'Banco 6', txPayee: 'Padaria 6'));

        final initial = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        initial.openDatabaseFromPath(db1.path);
        initial.setEnableWorkspaceTabs(true);

        manager = WorkspaceManager(
          initialStore: initial,
          appSupportDirOverride: tempDir.path,
        );
        expect(manager.tabs.length, 1);
        expect(manager.activeStore.db.accounts.first.name, 'Banco 1');

        expect(await manager.openLocal(db2.path), isTrue);
        expect(manager.tabs.length, 2);
        expect(manager.activeStore.db.accounts.first.name, 'Banco 2');

        // Reabrir base1 deve focar a aba existente sem duplicar
        expect(await manager.openLocal(db1.path), isTrue);
        expect(manager.tabs.length, 2);
        expect(manager.activeStore.db.accounts.first.name, 'Banco 1');

        expect(await manager.openLocal(db3.path), isTrue);
        expect(await manager.openLocal(db4.path), isTrue);
        expect(await manager.openLocal(db5.path), isTrue);
        expect(manager.tabs.length, 5);
        expect(manager.canAddTab, isFalse);

        // 6ª aba bloqueada pelo limite
        expect(await manager.openLocal(db6.path), isFalse);
        expect(manager.tabs.length, 5);

        // Não fecha a última aba se restar apenas 1, mas fecha normalmente com >1
        final tabToClose = manager.tabs.last.id;
        await manager.close(tabToClose);
        expect(manager.tabs.length, 4);
      } finally {
        manager?.dispose();
        SyncEngine.instance.stop();
        CloudSyncService.instance.logout();
        overrideNativeStorageDirForTesting(null);
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('flushPendingSave flushes debounced local write before switching tabs', () async {
      final tempDir = Directory.systemTemp.createTempSync('om_ws_flush_');
      WorkspaceManager? manager;
      try {
        overrideNativeStorageDirForTesting(tempDir.path);
        final db1 = File('${tempDir.path}/b1.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'B1', txPayee: 'Antes'));
        final db2 = File('${tempDir.path}/b2.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'B2', txPayee: 'B2Tx'));

        final initial = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        initial.openDatabaseFromPath(db1.path);
        initial.setEnableWorkspaceTabs(true);

        manager = WorkspaceManager(
          initialStore: initial,
          appSupportDirOverride: tempDir.path,
        );
        final id1 = manager.activeId;
        expect(await manager.openLocal(db2.path), isTrue);
        expect(await manager.activate(id1), isTrue);

        // Mutação com save() debounced (350ms), trocando imediatamente para db2
        initial.db.txs.first.payee = 'DepoisFlush';
        initial.save(immediate: false);
        await manager.activate(manager.tabs[1].id);

        final savedOnDisk = jsonDecode(db1.readAsStringSync()) as Map<String, dynamic>;
        final txs = savedOnDisk['txs'] as List;
        expect((txs.first as Map)['payee'], 'DepoisFlush');
      } finally {
        manager?.dispose();
        SyncEngine.instance.stop();
        CloudSyncService.instance.logout();
        overrideNativeStorageDirForTesting(null);
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('cloud tab switch isolates outbox, preserves per-account themes, and catches up on return', () async {
      final tempDir = Directory.systemTemp.createTempSync('om_ws_cloud_');
      WorkspaceManager? manager;
      final cloud = CloudSyncService.instance;
      final engine = SyncEngine.instance;
      try {
        overrideNativeStorageDirForTesting(tempDir.path);

        // Prepara cache e sessão para user1 e user2
        webLocalStorageSet(
          'openmoney_web_cache_u1',
          jsonEncode({
            'revision': 5,
            'payload': jsonDecode(_sampleDbJson(accName: 'Cloud U1', txPayee: 'U1 Tx')),
            'preferences': {'isDarkMode': true, 'accentColorKey': 'emerald'},
          }),
        );
        webLocalStorageSet('openmoney_sync_seq_v2_u1', '5');

        webLocalStorageSet(
          'openmoney_web_cache_u2',
          jsonEncode({
            'revision': 8,
            'payload': jsonDecode(_sampleDbJson(accName: 'Cloud U2', txPayee: 'U2 Tx')),
            'preferences': {'isDarkMode': false, 'accentColorKey': 'orange'},
          }),
        );
        webLocalStorageSet('openmoney_sync_seq_v2_u2', '8');

        engine.httpRequestOverrideForTesting = ({
          required String method,
          required String url,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 25),
        }) async {
          return (
            statusCode: 200,
            body: jsonEncode({'ok': true, 'seq': 8, 'snapshotSeq': 8, 'changes': []}),
          );
        };

        cloud.loadSessionFromConfig({
          'cloudApiBaseUrl': 'https://example.invalid',
          'cloudAuthToken': 'tok_u2',
          'cloudUserId': 'u2',
          'cloudUserEmail': 'u2@example.com',
          'cloudUserName': 'User 2',
          'cloudRevision': 8,
          'cloudSavedAccounts': [
            {
              'userId': 'u1',
              'email': 'u1@example.com',
              'name': 'User 1',
              'authToken': 'tok_u1',
              'apiBaseUrl': 'https://example.invalid',
              'revision': 5,
            },
            {
              'userId': 'u2',
              'email': 'u2@example.com',
              'name': 'User 2',
              'authToken': 'tok_u2',
              'apiBaseUrl': 'https://example.invalid',
              'revision': 8,
            },
          ],
        });

        final initial = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        initial.setEnableWorkspaceTabs(true);
        await initial.switchToCloudMode(accountUserId: 'u1');

        manager = WorkspaceManager(
          initialStore: initial,
          appSupportDirOverride: tempDir.path,
          cloudDeactivateSyncTimeout: const Duration(milliseconds: 200),
        );
        final u1TabId = manager.activeId;
        expect(initial.isDarkMode, isTrue);
        expect(initial.accentColorKey, 'emerald');

        // Abre aba Cloud u2
        expect(await manager.openCloud('u2'), isTrue);
        expect(cloud.userId, 'u2');
        expect(manager.activeStore.isDarkMode, isFalse);
        expect(manager.activeStore.accentColorKey, 'orange');
        expect(OpenMoneyColors.activeAccentKey, 'orange');

        // Volta para u1 e confirma restauração do tema e do store
        expect(await manager.activate(u1TabId), isTrue);
        expect(cloud.userId, 'u1');
        expect(manager.activeStore.isDarkMode, isTrue);
        expect(manager.activeStore.accentColorKey, 'emerald');
        expect(OpenMoneyColors.activeAccentKey, 'emerald');
        expect(manager.activeStore.db.accounts.first.name, 'Cloud U1');
      } finally {
        engine.httpRequestOverrideForTesting = null;
        manager?.dispose();
        engine.stop();
        cloud.logout();
        overrideNativeStorageDirForTesting(null);
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('lazy restoration loads descriptors without instantiating background stores until clicked', () async {
      final tempDir = Directory.systemTemp.createTempSync('om_ws_lazy_');
      WorkspaceManager? manager;
      try {
        overrideNativeStorageDirForTesting(tempDir.path);
        final db1 = File('${tempDir.path}/l1.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'L1', txPayee: 'T1'));
        final db2 = File('${tempDir.path}/l2.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'L2', txPayee: 'T2'));

        File('${tempDir.path}/config.json').writeAsStringSync(
          jsonEncode({
            'enableWorkspaceTabs': true,
            'storageMode': 'local',
            'dbPath': db1.path,
            'workspaceTabs': [
              WorkspaceDescriptor(
                id: 'saved_1',
                kind: WorkspaceKind.local,
                path: db1.path,
                title: 'l1.json',
              ).toJson(),
              WorkspaceDescriptor(
                id: 'saved_2',
                kind: WorkspaceKind.local,
                path: db2.path,
                title: 'l2.json',
              ).toJson(),
            ],
          }),
        );

        final booted = MoneyStore(autoBoot: true, appSupportDirOverride: tempDir.path);
        expect(booted.enableWorkspaceTabs, isTrue);

        manager = WorkspaceManager(
          initialStore: booted,
          appSupportDirOverride: tempDir.path,
        );
        expect(manager.tabs.length, 2);
        expect(manager.isTabLoaded(manager.tabs[0].id), isTrue);
        expect(manager.isTabLoaded(manager.tabs[1].id), isFalse);

        await manager.activate(manager.tabs[1].id);
        expect(manager.isTabLoaded(manager.tabs[1].id), isTrue);
        expect(manager.activeStore.db.accounts.first.name, 'L2');

        // Desativar a flag fecha abas de fundo
        manager.activeStore.setEnableWorkspaceTabs(false);
        expect(manager.tabs.length, 1);
      } finally {
        manager?.dispose();
        SyncEngine.instance.stop();
        CloudSyncService.instance.logout();
        overrideNativeStorageDirForTesting(null);
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('closing active cloud tab and restarting does not resurrect closed tab and keeps remaining active tab', () async {
      final tempDir = Directory.systemTemp.createTempSync('om_ws_close_restart_');
      WorkspaceManager? manager1;
      WorkspaceManager? manager2;
      final cloud = CloudSyncService.instance;
      final engine = SyncEngine.instance;
      try {
        overrideNativeStorageDirForTesting(tempDir.path);
        for (final uid in ['u1', 'u2', 'u3']) {
          webLocalStorageSet(
            'openmoney_web_cache_$uid',
            jsonEncode({
              'revision': 5,
              'payload': jsonDecode(_sampleDbJson(accName: 'Acc $uid', txPayee: 'Tx $uid')),
              'preferences': {'isDarkMode': true},
            }),
          );
          webLocalStorageSet('openmoney_sync_seq_v2_$uid', '5');
        }
        engine.httpRequestOverrideForTesting = ({
          required String method,
          required String url,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 25),
        }) async {
          return (
            statusCode: 200,
            body: jsonEncode({'ok': true, 'seq': 5, 'snapshotSeq': 5, 'changes': []}),
          );
        };

        cloud.loadSessionFromConfig({
          'cloudApiBaseUrl': 'https://example.invalid',
          'cloudAuthToken': 'tok_u1',
          'cloudUserId': 'u1',
          'cloudUserEmail': 'u1@example.com',
          'cloudUserName': 'User 1',
          'cloudRevision': 5,
          'cloudSavedAccounts': [
            for (final i in [1, 2, 3])
              {
                'userId': 'u$i',
                'email': 'u$i@example.com',
                'name': 'User $i',
                'authToken': 'tok_u$i',
                'apiBaseUrl': 'https://example.invalid',
                'revision': 5,
              },
          ],
        });

        final initial = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        initial.setEnableWorkspaceTabs(true);
        await initial.switchToCloudMode(accountUserId: 'u1');

        manager1 = WorkspaceManager(
          initialStore: initial,
          appSupportDirOverride: tempDir.path,
          cloudDeactivateSyncTimeout: const Duration(milliseconds: 200),
        );
        expect(await manager1.openCloud('u2'), isTrue);
        expect(await manager1.openCloud('u3'), isTrue);
        expect(manager1.tabs.length, 3);
        expect(cloud.userId, 'u3');

        // Fecha a aba ativa (u3); u2 deve virar ativa
        await manager1.close(manager1.activeId);
        expect(manager1.tabs.length, 2);
        expect(cloud.userId, 'u2');

        manager1.dispose();
        manager1 = null;
        engine.stop();
        cloud.logout();

        // Simula reabertura do app
        final booted = MoneyStore(autoBoot: true, appSupportDirOverride: tempDir.path);
        manager2 = WorkspaceManager(
          initialStore: booted,
          appSupportDirOverride: tempDir.path,
          cloudDeactivateSyncTimeout: const Duration(milliseconds: 200),
        );

        expect(cloud.userId, 'u2');
        expect(manager2.tabs.map((t) => t.userId).toList(), ['u1', 'u2']);
        expect(manager2.activeStore.db.accounts.first.name, 'Acc u2');
        expect(manager2.tabs[1].id, manager2.activeId);
      } finally {
        engine.httpRequestOverrideForTesting = null;
        manager1?.dispose();
        manager2?.dispose();
        engine.stop();
        cloud.logout();
        overrideNativeStorageDirForTesting(null);
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('switching between loaded cloud tabs and restarting opens the last active tab in saved order', () async {
      final tempDir = Directory.systemTemp.createTempSync('om_ws_switch_restart_');
      WorkspaceManager? manager1;
      WorkspaceManager? manager2;
      final cloud = CloudSyncService.instance;
      final engine = SyncEngine.instance;
      try {
        overrideNativeStorageDirForTesting(tempDir.path);
        for (final uid in ['u1', 'u2', 'u3']) {
          webLocalStorageSet(
            'openmoney_web_cache_$uid',
            jsonEncode({
              'revision': 5,
              'payload': jsonDecode(_sampleDbJson(accName: 'Acc $uid', txPayee: 'Tx $uid')),
              'preferences': {'isDarkMode': true},
            }),
          );
          webLocalStorageSet('openmoney_sync_seq_v2_$uid', '5');
        }
        engine.httpRequestOverrideForTesting = ({
          required String method,
          required String url,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 25),
        }) async {
          return (
            statusCode: 200,
            body: jsonEncode({'ok': true, 'seq': 5, 'snapshotSeq': 5, 'changes': []}),
          );
        };

        cloud.loadSessionFromConfig({
          'cloudApiBaseUrl': 'https://example.invalid',
          'cloudAuthToken': 'tok_u1',
          'cloudUserId': 'u1',
          'cloudUserEmail': 'u1@example.com',
          'cloudUserName': 'User 1',
          'cloudRevision': 5,
          'cloudSavedAccounts': [
            for (final i in [1, 2, 3])
              {
                'userId': 'u$i',
                'email': 'u$i@example.com',
                'name': 'User $i',
                'authToken': 'tok_u$i',
                'apiBaseUrl': 'https://example.invalid',
                'revision': 5,
              },
          ],
        });

        final initial = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        initial.setEnableWorkspaceTabs(true);
        await initial.switchToCloudMode(accountUserId: 'u1');

        manager1 = WorkspaceManager(
          initialStore: initial,
          appSupportDirOverride: tempDir.path,
          cloudDeactivateSyncTimeout: const Duration(milliseconds: 200),
        );
        expect(await manager1.openCloud('u2'), isTrue);
        final u2Id = manager1.activeId;
        expect(await manager1.openCloud('u3'), isTrue);

        // Volta para u2 (já carregada em memória) e encerra o app
        expect(await manager1.activate(u2Id), isTrue);
        expect(cloud.userId, 'u2');

        manager1.dispose();
        manager1 = null;
        engine.stop();
        cloud.logout();

        // Simula reabertura do app
        final booted = MoneyStore(autoBoot: true, appSupportDirOverride: tempDir.path);
        manager2 = WorkspaceManager(
          initialStore: booted,
          appSupportDirOverride: tempDir.path,
          cloudDeactivateSyncTimeout: const Duration(milliseconds: 200),
        );

        expect(cloud.userId, 'u2');
        expect(manager2.tabs.map((t) => t.userId).toList(), ['u1', 'u2', 'u3']);
        expect(manager2.tabs[1].id, manager2.activeId);
        expect(manager2.activeStore.db.accounts.first.name, 'Acc u2');
      } finally {
        engine.httpRequestOverrideForTesting = null;
        manager1?.dispose();
        manager2?.dispose();
        engine.stop();
        cloud.logout();
        overrideNativeStorageDirForTesting(null);
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('reorder updates tab sequence immediately and persists across restart', () async {
      final tempDir = Directory.systemTemp.createTempSync('om_ws_reorder_');
      WorkspaceManager? manager1;
      WorkspaceManager? manager2;
      try {
        overrideNativeStorageDirForTesting(tempDir.path);
        final db1 = File('${tempDir.path}/a.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'A', txPayee: 'TA'));
        final db2 = File('${tempDir.path}/b.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'B', txPayee: 'TB'));
        final db3 = File('${tempDir.path}/c.json')
          ..writeAsStringSync(_sampleDbJson(accName: 'C', txPayee: 'TC'));

        final initial = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        initial.openDatabaseFromPath(db1.path);
        initial.setEnableWorkspaceTabs(true);

        manager1 = WorkspaceManager(
          initialStore: initial,
          appSupportDirOverride: tempDir.path,
        );
        expect(await manager1.openLocal(db2.path), isTrue);
        expect(await manager1.openLocal(db3.path), isTrue);
        expect(manager1.tabs.map((t) => t.title).toList(), ['a.json', 'b.json', 'c.json']);

        // Move 'c.json' (index 2) para a primeira posição (index 0)
        manager1.reorder(2, 0);
        expect(manager1.tabs.map((t) => t.title).toList(), ['c.json', 'a.json', 'b.json']);
        expect(manager1.activeStore.db.accounts.first.name, 'C');

        // Move 'c.json' (index 0) para o meio (index 2 na convenção ReorderableListView -> posição final 1)
        manager1.reorder(0, 2);
        expect(manager1.tabs.map((t) => t.title).toList(), ['a.json', 'c.json', 'b.json']);

        manager1.dispose();
        manager1 = null;

        // Simula reabertura do app
        final booted = MoneyStore(autoBoot: true, appSupportDirOverride: tempDir.path);
        manager2 = WorkspaceManager(
          initialStore: booted,
          appSupportDirOverride: tempDir.path,
        );
        expect(manager2.tabs.map((t) => t.title).toList(), ['a.json', 'c.json', 'b.json']);
        expect(manager2.tabs[1].id, manager2.activeId);
      } finally {
        manager1?.dispose();
        manager2?.dispose();
        SyncEngine.instance.stop();
        CloudSyncService.instance.logout();
        overrideNativeStorageDirForTesting(null);
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });
  });
}
