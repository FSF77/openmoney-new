import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/cloud_sync_service.dart';
import 'package:openmoney/services/platform_io.dart';
import 'package:openmoney/services/sync_engine.dart';
import 'package:openmoney/store/money_store.dart';

void main() {
  group('SyncEngine foreign store guard (R2)', () {
    test('onLocalSave ignores calls from a store other than boundStore', () {
      final tempDir = Directory.systemTemp.createTempSync('om_foreign_store_');
      final engine = SyncEngine.instance;
      final cloud = CloudSyncService.instance;
      try {
        overrideNativeStorageDirForTesting(tempDir.path);
        cloud.loadSessionFromConfig({
          'cloudAuthToken': 'token_test',
          'cloudUserId': 'u_foreign',
          'cloudUserEmail': 'foreign@example.com',
          'cloudRevision': 10,
        });

        final storeA = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        final storeB = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);

        storeB.db.txs.add(
          Transaction(
            id: 'tx_b',
            acc: 'a1',
            date: '2026-12-18',
            payee: 'Store B',
            cat: 'Outros',
            amt: -2500,
            rec: true,
            createdAt: 1000.0,
          ),
        );

        engine.configureStateForTesting(
          store: storeA,
          lastSeq: 10,
          hasLoadedRemoteState: true,
          baseline: {},
        );
        expect(identical(engine.boundStore, storeA), isTrue);

        // Save vindo de storeB (aba em segundo plano) deve ser ignorado
        engine.onLocalSave(storeB.db, {}, from: storeB);
        expect(engine.pendingOutboxCount, 0);
        expect(webLocalStorageGet('openmoney_sync_outbox_v2_u_foreign'), isNull);

        // Save vindo do próprio storeA deve enfileirar normalmente
        storeA.db.txs.add(
          Transaction(
            id: 'tx_a',
            acc: 'a1',
            date: '2026-12-18',
            payee: 'Store A',
            cat: 'Outros',
            amt: -3500,
            rec: true,
            createdAt: 1001.0,
          ),
        );
        engine.onLocalSave(storeA.db, {}, from: storeA);
        expect(engine.pendingOutboxCount, greaterThan(0));
      } finally {
        engine.stop();
        cloud.logout();
        overrideNativeStorageDirForTesting(null);
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });
  });
}
