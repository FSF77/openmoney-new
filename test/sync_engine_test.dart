import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/cloud_sync_service.dart';
import 'package:openmoney/services/sync_engine.dart';

void main() {
  group('SyncEngine v2 — Granular Record Diff & Real-Time Merge', () {
    test('computeDiff detects insert, update, and delete tombstone per record', () {
      final db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta Corrente', type: 'Corrente', opening: 10000),
        ],
        cats: [
          CategoryItem(name: 'Alimentação', type: 'Despesa'),
        ],
        txs: [
          Transaction(
            id: 'tx1',
            acc: 'a1',
            date: '2026-11-07',
            payee: 'Padaria',
            cat: 'Alimentação',
            amt: -2500,
            rec: true,
            createdAt: 1000.0,
          ),
        ],
      );
      final prefs = <String, dynamic>{'isDarkMode': true};
      final baseline = <String, String>{};

      // Seed initial baseline
      final initialMap = SyncEngine.extractRecordMap(db, prefs);
      initialMap.forEach((k, v) => baseline[k] = v.jsonStr);

      // Sem alterações -> diff vazio
      expect(
        SyncEngine.computeDiff(baseline: baseline, db: db, prefs: prefs),
        isEmpty,
      );

      // 1. Insere novo lançamento tx2
      db.txs.add(
        Transaction(
          id: 'tx2',
          acc: 'a1',
          date: '2026-11-07',
          payee: 'Supermercado',
          cat: 'Alimentação',
          amt: -15000,
          rec: true,
          createdAt: 1001.0,
        ),
      );

      final diffInsert = SyncEngine.computeDiff(
        baseline: baseline,
        db: db,
        prefs: prefs,
      );
      expect(diffInsert.length, 1);
      expect(diffInsert.first.coll, 'txs');
      expect(diffInsert.first.id, 'tx2');
      expect(diffInsert.first.deleted, isFalse);

      // 2. Edita tx1 e remove tx2
      db.txs.firstWhere((t) => t.id == 'tx1').amt = -3200;
      db.txs.removeWhere((t) => t.id == 'tx2');

      final diffUpdateAndDelete = SyncEngine.computeDiff(
        baseline: baseline,
        db: db,
        prefs: prefs,
      );
      expect(diffUpdateAndDelete.length, 2);

      final updatedTx1 =
          diffUpdateAndDelete.firstWhere((c) => c.id == 'tx1');
      expect(updatedTx1.coll, 'txs');
      expect(updatedTx1.deleted, isFalse);
      expect((updatedTx1.data as Map)['amt'], -3200);

      final deletedTx2 =
          diffUpdateAndDelete.firstWhere((c) => c.id == 'tx2');
      expect(deletedTx2.coll, 'txs');
      expect(deletedTx2.deleted, isTrue);
      expect(deletedTx2.data, isNull);
    });

    test('Concurrent edits on two devices merge without overwriting each other and without echo loop', () {
      final dbDeviceA = Database(
        accounts: [
          Account(id: 'a1', name: 'Nubank', type: 'Corrente', opening: 0),
        ],
        txs: [],
      );
      final dbDeviceB = Database(
        accounts: [
          Account(id: 'a1', name: 'Nubank', type: 'Corrente', opening: 0),
        ],
        txs: [],
      );
      final prefsA = <String, dynamic>{'isDarkMode': true};
      final prefsB = <String, dynamic>{'isDarkMode': true};

      final baselineA = <String, String>{};
      final baselineB = <String, String>{};
      SyncEngine.extractRecordMap(dbDeviceA, prefsA)
          .forEach((k, v) => baselineA[k] = v.jsonStr);
      SyncEngine.extractRecordMap(dbDeviceB, prefsB)
          .forEach((k, v) => baselineB[k] = v.jsonStr);

      // Dispositivo A cria tx_A
      dbDeviceA.txs.add(
        Transaction(
          id: 'tx_A',
          acc: 'a1',
          date: '2026-11-07',
          payee: 'Uber',
          cat: 'Transporte',
          amt: -2990,
          rec: true,
          createdAt: 2000.0,
        ),
      );
      final changesFromA = SyncEngine.computeDiff(
        baseline: baselineA,
        db: dbDeviceA,
        prefs: prefsA,
      );

      // Dispositivo B (simultaneamente/offline) cria tx_B e um orçamento
      dbDeviceB.txs.add(
        Transaction(
          id: 'tx_B',
          acc: 'a1',
          date: '2026-11-07',
          payee: 'iFood',
          cat: 'Alimentação',
          amt: -6490,
          rec: true,
          createdAt: 2001.0,
        ),
      );
      dbDeviceB.budgets['Alimentação'] = 120000;
      final changesFromB = SyncEngine.computeDiff(
        baseline: baselineB,
        db: dbDeviceB,
        prefs: prefsB,
      );

      // Dispositivo A recebe delta de B; Dispositivo B recebe delta de A
      SyncEngine.applyChangesToDatabase(
        db: dbDeviceA,
        prefs: prefsA,
        changes: changesFromB,
        baseline: baselineA,
      );
      SyncEngine.applyChangesToDatabase(
        db: dbDeviceB,
        prefs: prefsB,
        changes: changesFromA,
        baseline: baselineB,
      );

      // Ambos os dispositivos convergem com tx_A e tx_B intactos!
      expect(dbDeviceA.txs.map((t) => t.id).toSet(), {'tx_A', 'tx_B'});
      expect(dbDeviceB.txs.map((t) => t.id).toSet(), {'tx_A', 'tx_B'});
      expect(dbDeviceA.budgets['Alimentação'], 120000);
      expect(dbDeviceB.budgets['Alimentação'], 120000);

      // Anti-eco: nenhum dos dois dispositivos gera novo diff após aplicar mudanças remotas
      expect(
        SyncEngine.computeDiff(
            baseline: baselineA, db: dbDeviceA, prefs: prefsA),
        isEmpty,
      );
      expect(
        SyncEngine.computeDiff(
            baseline: baselineB, db: dbDeviceB, prefs: prefsB),
        isEmpty,
      );
    });

    test('Diff e Merge de investAssets, investOps e investIndicators funciona sem eco', () {
      final dbA = Database(accounts: [
        Account(id: 'inv1', name: 'Corretora', type: 'Investimento', opening: 0),
      ]);
      final dbB = Database(accounts: [
        Account(id: 'inv1', name: 'Corretora', type: 'Investimento', opening: 0),
      ]);
      final prefsA = <String, dynamic>{};
      final prefsB = <String, dynamic>{};
      final baseA = <String, String>{};
      final baseB = <String, String>{};

      SyncEngine.extractRecordMap(dbA, prefsA).forEach((k, v) => baseA[k] = v.jsonStr);
      SyncEngine.extractRecordMap(dbB, prefsB).forEach((k, v) => baseB[k] = v.jsonStr);

      dbA.investAssets.add(InvestAsset(
        id: 'ast1',
        ticker: 'PETR4',
        name: 'Petrobras',
        assetClass: InvestAssetClass.stock,
        accountId: 'inv1',
      ));
      dbA.investOps.add(InvestOperation(
        id: 'op1',
        assetId: 'ast1',
        accountId: 'inv1',
        type: InvestOpType.buy,
        date: '2026-11-25',
        quantity: 100,
        unitPriceCents: 3500,
      ));
      dbA.investIndicators = MarketIndicators(cdiAnnual: 11.4, updatedAt: '2026-11-25');

      final diff = SyncEngine.computeDiff(baseline: baseA, db: dbA, prefs: prefsA);
      expect(diff.length, 3);

      SyncEngine.applyChangesToDatabase(
        db: dbB,
        prefs: prefsB,
        changes: diff,
        baseline: baseB,
      );

      expect(dbB.investAssets.length, 1);
      expect(dbB.investAssets.first.ticker, 'PETR4');
      expect(dbB.investOps.length, 1);
      expect(dbB.investIndicators?.cdiAnnual, 11.4);
      expect(SyncEngine.computeDiff(baseline: baseB, db: dbB, prefs: prefsB), isEmpty);
    });
  });

  group('CloudSyncService — 90-day JWT, Sliding Refresh & 401 Expiry Guard', () {
    String buildFakeJwt(int expSeconds) {
      final header = base64Url
          .encode(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})))
          .replaceAll('=', '');
      final payload = base64Url
          .encode(utf8.encode(jsonEncode({'sub': 'u1', 'exp': expSeconds})))
          .replaceAll('=', '');
      return '$header.$payload.sig';
    }

    tearDown(() {
      CloudSyncService.instance.logout();
    });

    test('parseJwtExpiration extracts UTC DateTime and rejects malformed tokens', () {
      const expSec = 1800000000;
      final token = buildFakeJwt(expSec);
      final parsed = CloudSyncService.parseJwtExpiration(token);
      expect(parsed, DateTime.fromMillisecondsSinceEpoch(expSec * 1000, isUtc: true));

      expect(CloudSyncService.parseJwtExpiration(''), isNull);
      expect(CloudSyncService.parseJwtExpiration('not-a-jwt'), isNull);
      expect(CloudSyncService.parseJwtExpiration('a.!!!.c'), isNull);
    });

    test('markSessionExpired preserves user context & outbox count and clears on sync/logout', () {
      final cloud = CloudSyncService.instance;
      final futureExp = DateTime.now().toUtc().add(const Duration(days: 85)).millisecondsSinceEpoch ~/ 1000;
      cloud.loadSessionFromConfig({
        'cloudAuthToken': buildFakeJwt(futureExp),
        'cloudUserId': 'u_123',
        'cloudUserEmail': 'user@openmoney.app.br',
        'cloudUserName': 'Usuário Teste',
        'cloudRevision': 12,
      });

      expect(cloud.isAuthenticated, isTrue);
      expect(cloud.isSessionExpired, isFalse);

      cloud.setSyncEngineStatus(state: CloudSyncState.error, pendingCount: 2);
      cloud.markSessionExpired();

      expect(cloud.isSessionExpired, isTrue);
      expect(cloud.isAuthenticated, isTrue);
      expect(cloud.userId, 'u_123');
      expect(cloud.userEmail, 'user@openmoney.app.br');
      expect(cloud.statusLabel, 'Sessão expirada (2 na fila)');

      cloud.setSyncEngineStatus(state: CloudSyncState.error, pendingCount: 0);
      expect(cloud.statusLabel, 'Sessão expirada · Reconectar');

      cloud.setSyncEngineStatus(state: CloudSyncState.synced, revision: 13);
      expect(cloud.isSessionExpired, isFalse);
      expect(cloud.statusLabel, 'Tempo Real (r13)');

      cloud.markSessionExpired();
      expect(cloud.isSessionExpired, isTrue);
      cloud.logout();
      expect(cloud.isSessionExpired, isFalse);
      expect(cloud.isAuthenticated, isFalse);
    });

    test('refreshSessionIfNeeded skips network when >60d remain and expires locally when past exp', () async {
      final cloud = CloudSyncService.instance;
      final now = DateTime.utc(2026, 12, 9, 12, 0);
      final exp80d = now.add(const Duration(days: 80)).millisecondsSinceEpoch ~/ 1000;

      cloud.loadSessionFromConfig({
        'cloudAuthToken': buildFakeJwt(exp80d),
        'cloudUserId': 'u_refresh',
        'cloudUserEmail': 'refresh@openmoney.app.br',
      });

      final skippedOk = await cloud.refreshSessionIfNeeded(now: now);
      expect(skippedOk, isTrue);
      expect(cloud.isSessionExpired, isFalse);

      // Token já expirado há 2 dias -> marca expirado localmente sem rede
      final expPast = now.subtract(const Duration(days: 2)).millisecondsSinceEpoch ~/ 1000;
      cloud.loadSessionFromConfig({
        'cloudAuthToken': buildFakeJwt(expPast),
        'cloudUserId': 'u_refresh',
        'cloudUserEmail': 'refresh@openmoney.app.br',
      });

      final expiredOk = await cloud.refreshSessionIfNeeded(now: now);
      expect(expiredOk, isFalse);
      expect(cloud.isSessionExpired, isTrue);
    });
  });
}
