import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/cloud_sync_service.dart';
import 'package:openmoney/services/platform_io.dart';
import 'package:openmoney/services/sync_engine.dart';
import 'package:openmoney/store/money_store.dart';

void main() {
  group('SyncEngine generation guard (R1)', () {
    test('stale delta pull response after stop/account switch does not mutate new account', () async {
      final tempDir = Directory.systemTemp.createTempSync('om_gen_pull_');
      final engine = SyncEngine.instance;
      final cloud = CloudSyncService.instance;
      try {
        overrideNativeStorageDirForTesting(tempDir.path);
        cloud.loadSessionFromConfig({
          'cloudApiBaseUrl': 'https://example.invalid',
          'cloudAuthToken': 'token_u1',
          'cloudUserId': 'user1',
          'cloudUserEmail': 'u1@example.com',
          'cloudRevision': 5,
        });

        final store1 = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        engine.configureStateForTesting(
          store: store1,
          lastSeq: 5,
          hasLoadedRemoteState: true,
        );

        final pullCompleter = Completer<({int statusCode, String body})>();
        engine.httpRequestOverrideForTesting = ({
          required String method,
          required String url,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 25),
        }) {
          return pullCompleter.future;
        };

        final syncFuture = engine.syncNow();
        await Future<void>.delayed(Duration.zero);

        // Simula troca de aba/conta enquanto o GET /api/sync de user1 ainda está em voo
        engine.stop();
        cloud.loadSessionFromConfig({
          'cloudApiBaseUrl': 'https://example.invalid',
          'cloudAuthToken': 'token_u2',
          'cloudUserId': 'user2',
          'cloudUserEmail': 'u2@example.com',
          'cloudRevision': 10,
        });

        final store2 = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        engine.configureStateForTesting(
          store: store2,
          lastSeq: 10,
          hasLoadedRemoteState: true,
        );

        // Resposta atrasada de user1 chega agora
        pullCompleter.complete((
          statusCode: 200,
          body: jsonEncode({
            'seq': 42,
            'snapshotSeq': 42,
            'changes': [
              {
                'coll': 'txs',
                'id': 'tx_u1',
                'deleted': false,
                'data': Transaction(
                  id: 'tx_u1',
                  acc: 'a1',
                  date: '2026-12-18',
                  payee: 'Vazamento U1',
                  cat: 'Outros',
                  amt: -9900,
                  rec: true,
                  createdAt: 1000.0,
                ).toJson(),
              },
            ],
          }),
        ));

        final result = await syncFuture;
        expect(result, isFalse);
        expect(store2.db.txs.any((t) => t.id == 'tx_u1'), isFalse);
        expect(engine.lastSeq, 10);
        expect(webLocalStorageGet('openmoney_sync_seq_v2_user2'), isNot('42'));
      } finally {
        engine.httpRequestOverrideForTesting = null;
        engine.stop();
        cloud.logout();
        overrideNativeStorageDirForTesting(null);
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('stale 401 response from previous account does not expire active account session', () async {
      final tempDir = Directory.systemTemp.createTempSync('om_gen_401_');
      final engine = SyncEngine.instance;
      final cloud = CloudSyncService.instance;
      try {
        overrideNativeStorageDirForTesting(tempDir.path);
        cloud.loadSessionFromConfig({
          'cloudApiBaseUrl': 'https://example.invalid',
          'cloudAuthToken': 'token_u1',
          'cloudUserId': 'user1',
          'cloudUserEmail': 'u1@example.com',
          'cloudRevision': 5,
        });

        final store1 = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        engine.configureStateForTesting(
          store: store1,
          lastSeq: 5,
          hasLoadedRemoteState: true,
        );

        final pullCompleter = Completer<({int statusCode, String body})>();
        engine.httpRequestOverrideForTesting = ({
          required String method,
          required String url,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 25),
        }) {
          return pullCompleter.future;
        };

        final syncFuture = engine.syncNow();
        await Future<void>.delayed(Duration.zero);

        engine.stop();
        cloud.loadSessionFromConfig({
          'cloudApiBaseUrl': 'https://example.invalid',
          'cloudAuthToken': 'token_u2',
          'cloudUserId': 'user2',
          'cloudUserEmail': 'u2@example.com',
          'cloudRevision': 10,
        });

        final store2 = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        engine.configureStateForTesting(
          store: store2,
          lastSeq: 10,
          hasLoadedRemoteState: true,
        );

        pullCompleter.complete((statusCode: 401, body: '{"error":"unauthorized"}'));

        final result = await syncFuture;
        expect(result, isFalse);
        expect(cloud.isSessionExpired, isFalse);
      } finally {
        engine.httpRequestOverrideForTesting = null;
        engine.stop();
        cloud.logout();
        overrideNativeStorageDirForTesting(null);
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('stale outbox flush response after account switch does not touch new account outbox or seq', () async {
      final tempDir = Directory.systemTemp.createTempSync('om_gen_outbox_');
      final engine = SyncEngine.instance;
      final cloud = CloudSyncService.instance;
      try {
        overrideNativeStorageDirForTesting(tempDir.path);
        cloud.loadSessionFromConfig({
          'cloudApiBaseUrl': 'https://example.invalid',
          'cloudAuthToken': 'token_u1',
          'cloudUserId': 'user1',
          'cloudUserEmail': 'u1@example.com',
          'cloudRevision': 5,
        });

        final store1 = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        store1.db.txs.add(
          Transaction(
            id: 'tx_u1_local',
            acc: 'a1',
            date: '2026-12-18',
            payee: 'Local U1',
            cat: 'Outros',
            amt: -1500,
            rec: true,
            createdAt: 1000.0,
          ),
        );
        engine.configureStateForTesting(
          store: store1,
          lastSeq: 5,
          hasLoadedRemoteState: true,
          baseline: {},
        );
        engine.onLocalSave(store1.db, {}, from: store1);
        expect(engine.pendingOutboxCount, greaterThan(0));

        final postCompleter = Completer<({int statusCode, String body})>();
        engine.httpRequestOverrideForTesting = ({
          required String method,
          required String url,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 25),
        }) {
          return postCompleter.future;
        };

        final syncFuture = engine.syncNow();
        await Future<void>.delayed(Duration.zero);

        engine.stop();
        cloud.loadSessionFromConfig({
          'cloudApiBaseUrl': 'https://example.invalid',
          'cloudAuthToken': 'token_u2',
          'cloudUserId': 'user2',
          'cloudUserEmail': 'u2@example.com',
          'cloudRevision': 10,
        });

        final store2 = MoneyStore(autoBoot: false, appSupportDirOverride: tempDir.path);
        engine.configureStateForTesting(
          store: store2,
          lastSeq: 10,
          hasLoadedRemoteState: true,
        );

        postCompleter.complete((
          statusCode: 200,
          body: jsonEncode({'ok': true, 'seq': 99}),
        ));

        final result = await syncFuture;
        expect(result, isFalse);
        expect(engine.lastSeq, 10);
        expect(engine.pendingOutboxCount, 0);
        expect(webLocalStorageGet('openmoney_sync_seq_v2_user2'), isNot('99'));
      } finally {
        engine.httpRequestOverrideForTesting = null;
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
