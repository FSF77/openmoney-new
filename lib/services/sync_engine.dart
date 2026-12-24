import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import '../models/openmoney_models.dart';
import '../store/money_store.dart';
import 'backup_manager.dart';
import 'cloud_sync_service.dart';
import 'platform_io.dart';

class SyncChange {
  final String coll;
  final String id;
  final dynamic data;
  final bool deleted;
  final int seq;

  const SyncChange({
    required this.coll,
    required this.id,
    this.data,
    this.deleted = false,
    this.seq = 0,
  });

  Map<String, dynamic> toJson() => {
        'coll': coll,
        'id': id,
        'data': deleted ? null : data,
        if (deleted) 'deleted': true,
        if (seq > 0) 'seq': seq,
      };

  factory SyncChange.fromJson(Map<String, dynamic> json) {
    final isDel = json['deleted'] == true || json['data'] == null;
    return SyncChange(
      coll: (json['coll'] ?? '').toString(),
      id: (json['id'] ?? '').toString(),
      data: isDel ? null : json['data'],
      deleted: isDel,
      seq: (json['seq'] as num?)?.toInt() ?? 0,
    );
  }
}

class SyncEngine extends ChangeNotifier with WidgetsBindingObserver {
  SyncEngine._();
  static final SyncEngine instance = SyncEngine._();

  MoneyStore? _store;
  final Map<String, String> _baseline = <String, String>{};
  final Map<String, SyncChange> _outbox = <String, SyncChange>{};

  int _lastSeq = 0;
  int _generation = 0;
  bool _hasLoadedRemoteState = false;
  bool _isRunning = false;
  bool _isSyncing = false;
  bool _isApplyingRemote = false;
  bool _pendingForceFullPull = false;
  Future<bool>? _activeSyncFuture;
  bool _wsConnected = false;
  int _wsFailCount = 0;
  DateTime? _nextWsAttemptAt;
  bool _needsBackupCheck = true;
  DateTime? _lastBackupCheckAt;

  Timer? _deltaPollTimer;
  Timer? _wsPingTimer;
  Timer? _flushTimer;
  Timer? _compactTimer;
  PlatformWebSocket? _ws;

  @visibleForTesting
  Future<({int statusCode, String body})> Function({
    required String method,
    required String url,
    Map<String, String>? headers,
    String? body,
    Duration timeout,
  })? httpRequestOverrideForTesting;

  Future<({int statusCode, String body})> _httpRequest({
    required String method,
    required String url,
    Map<String, String>? headers,
    String? body,
    Duration timeout = const Duration(seconds: 25),
  }) {
    final override = httpRequestOverrideForTesting;
    if (override != null) {
      return override(
        method: method,
        url: url,
        headers: headers,
        body: body,
        timeout: timeout,
      );
    }
    return platformHttpRequest(
      method: method,
      url: url,
      headers: headers,
      body: body,
      timeout: timeout,
    );
  }

  MoneyStore? get boundStore => _store;
  int get lastSeq => _lastSeq;
  bool get hasLoadedRemoteState => _hasLoadedRemoteState;
  int get pendingOutboxCount => _outbox.length;
  bool get isSyncing => _isSyncing;
  bool get isWsConnected => _wsConnected;
  bool get isApplyingRemote => _isApplyingRemote;

  bool _isStale(int gen, String expectedUserId) =>
      gen != _generation ||
      expectedUserId.isEmpty ||
      expectedUserId != CloudSyncService.instance.userId;

  String _seqStorageKey(String userId) => 'openmoney_sync_seq_v2_$userId';
  String _outboxStorageKey(String userId) => 'openmoney_sync_outbox_v2_$userId';
  String _cacheStorageKey(String userId) => 'openmoney_web_cache_$userId';

  // ==========================================================================
  // Extração Granular, Diff e Merge por Registro (Testáveis e Determinísticos)
  // ==========================================================================

  static Map<String, ({String coll, String id, dynamic data, String jsonStr})>
      extractRecordMap(Database db, Map<String, dynamic> prefs) {
    final map =
        <String, ({String coll, String id, dynamic data, String jsonStr})>{};

    for (final acc in db.accounts) {
      final d = acc.toJson();
      map['accounts/${acc.id}'] = (
        coll: 'accounts',
        id: acc.id,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    for (final cat in db.cats) {
      final cid = cat.id;
      final d = cat.toJson();
      map['cats/$cid'] = (
        coll: 'cats',
        id: cid,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    for (final tx in db.txs) {
      final d = tx.toJson();
      map['txs/${tx.id}'] = (
        coll: 'txs',
        id: tx.id,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    for (final rec in db.recs) {
      final d = rec.toJson();
      map['recs/${rec.id}'] = (
        coll: 'recs',
        id: rec.id,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    db.budgets.forEach((k, v) {
      map['budgets/$k'] = (
        coll: 'budgets',
        id: k,
        data: v,
        jsonStr: jsonEncode(v),
      );
    });

    db.comments.forEach((k, v) {
      map['comments/$k'] = (
        coll: 'comments',
        id: k,
        data: v,
        jsonStr: jsonEncode(v),
      );
    });

    for (final tag in db.tags) {
      map['tags/$tag'] = (
        coll: 'tags',
        id: tag,
        data: tag,
        jsonStr: jsonEncode(tag),
      );
    }

    for (final payee in db.payees) {
      map['payees/$payee'] = (
        coll: 'payees',
        id: payee,
        data: payee,
        jsonStr: jsonEncode(payee),
      );
    }

    map['meta/predMode'] = (
      coll: 'meta',
      id: 'predMode',
      data: db.predMode,
      jsonStr: jsonEncode(db.predMode),
    );

    final accOrder = db.accounts.map((a) => a.id).toList();
    map['meta/accountOrder'] = (
      coll: 'meta',
      id: 'accountOrder',
      data: accOrder,
      jsonStr: jsonEncode(accOrder),
    );

    if (db.investIndicators != null) {
      final d = db.investIndicators!.toJson();
      map['meta/investIndicators'] = (
        coll: 'meta',
        id: 'investIndicators',
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    if (db.taxProfile != null) {
      final d = db.taxProfile!.toJson();
      map['meta/taxProfile'] = (
        coll: 'meta',
        id: 'taxProfile',
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    if (db.pjProfile != null && db.pjProfile!.hasPersistedData) {
      final d = db.pjProfile!.toJson();
      map['meta/pjProfile'] = (
        coll: 'meta',
        id: 'pjProfile',
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    for (final asset in db.investAssets) {
      final d = asset.toJson();
      map['investAssets/${asset.id}'] = (
        coll: 'investAssets',
        id: asset.id,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    for (final op in db.investOps) {
      final d = op.toJson();
      map['investOps/${op.id}'] = (
        coll: 'investOps',
        id: op.id,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    for (final plan in db.investPlans) {
      final d = plan.toJson();
      map['investPlans/${plan.id}'] = (
        coll: 'investPlans',
        id: plan.id,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    for (final darf in db.taxDarfs) {
      final d = darf.toJson();
      map['taxDarfs/${darf.id}'] = (
        coll: 'taxDarfs',
        id: darf.id,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    for (final inv in db.pjInvoices) {
      final d = inv.toJson();
      map['pjInvoices/${inv.id}'] = (
        coll: 'pjInvoices',
        id: inv.id,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    for (final pay in db.pjPayrolls) {
      final d = pay.toJson();
      map['pjPayrolls/${pay.id}'] = (
        coll: 'pjPayrolls',
        id: pay.id,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    for (final das in db.pjDasRecords) {
      final d = das.toJson();
      map['pjDasRecords/${das.id}'] = (
        coll: 'pjDasRecords',
        id: das.id,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    for (final profit in db.pjProfitDistributions) {
      final d = profit.toJson();
      map['pjProfitDistributions/${profit.id}'] = (
        coll: 'pjProfitDistributions',
        id: profit.id,
        data: d,
        jsonStr: jsonEncode(d),
      );
    }

    if (prefs.isNotEmpty) {
      map['prefs/userPrefs'] = (
        coll: 'prefs',
        id: 'userPrefs',
        data: prefs,
        jsonStr: jsonEncode(prefs),
      );
    }

    return map;
  }

  static List<SyncChange> computeDiff({
    required Map<String, String> baseline,
    required Database db,
    required Map<String, dynamic> prefs,
  }) {
    final current = extractRecordMap(db, prefs);
    final changes = <SyncChange>[];

    // 1. Novos registros ou registros modificados
    current.forEach((key, entry) {
      final prevJson = baseline[key];
      if (prevJson != entry.jsonStr) {
        changes.add(
          SyncChange(
            coll: entry.coll,
            id: entry.id,
            data: entry.data,
            deleted: false,
          ),
        );
        baseline[key] = entry.jsonStr;
      }
    });

    // 2. Registros excluídos (Tombstones)
    final removedKeys = <String>[];
    for (final oldKey in baseline.keys) {
      if (!current.containsKey(oldKey)) {
        removedKeys.add(oldKey);
      }
    }
    for (final oldKey in removedKeys) {
      baseline.remove(oldKey);
      final slashIdx = oldKey.indexOf('/');
      if (slashIdx <= 0) continue;
      final coll = oldKey.substring(0, slashIdx);
      final id = oldKey.substring(slashIdx + 1);
      changes.add(
        SyncChange(
          coll: coll,
          id: id,
          data: null,
          deleted: true,
        ),
      );
    }

    return changes;
  }

  static bool applyChangesToDatabase({
    required Database db,
    required Map<String, dynamic> prefs,
    required List<SyncChange> changes,
    required Map<String, String> baseline,
  }) {
    if (changes.isEmpty) return false;
    bool modified = false;

    Map<String, Account>? accMap;
    Map<String, CategoryItem>? catMap;
    Map<String, Transaction>? txMap;
    Map<String, RecurrenceRule>? recMap;
    Map<String, InvestAsset>? investAssetMap;
    Map<String, InvestOperation>? investOpMap;
    Map<String, InvestContributionPlan>? investPlanMap;
    Map<String, TaxDarfRecord>? taxDarfMap;
    Map<String, PjInvoiceRecord>? pjInvoiceMap;
    Map<String, PjPayrollRecord>? pjPayrollMap;
    Map<String, PjDasRecord>? pjDasMap;
    Map<String, PjProfitDistributionRecord>? pjProfitMap;
    List<String>? pendingAccountOrder;

    for (final ch in changes) {
      final coll = ch.coll;
      final id = ch.id;
      if (coll.isEmpty || id.isEmpty) continue;
      final key = '$coll/$id';
      final isDel = ch.deleted || ch.data == null;

      if (coll == 'txs') {
        txMap ??= {for (final t in db.txs) t.id: t};
        if (isDel) {
          if (txMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is Map) {
          final parsed =
              Transaction.fromJson(Map<String, dynamic>.from(ch.data as Map));
          txMap[id] = parsed;
          baseline[key] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'accounts') {
        accMap ??= {for (final a in db.accounts) a.id: a};
        if (isDel) {
          if (accMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is Map) {
          final parsed =
              Account.fromJson(Map<String, dynamic>.from(ch.data as Map));
          accMap[id] = parsed;
          baseline[key] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'cats') {
        catMap ??= {for (final c in db.cats) c.id: c};
        if (isDel) {
          if (catMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else {
          final parsed = CategoryItem.fromJson(ch.data);
          catMap[parsed.id] = parsed;
          baseline['cats/${parsed.id}'] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'recs') {
        recMap ??= {for (final r in db.recs) r.id: r};
        if (isDel) {
          if (recMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is Map) {
          final parsed = RecurrenceRule.fromJson(
              Map<String, dynamic>.from(ch.data as Map));
          recMap[id] = parsed;
          baseline[key] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'budgets') {
        if (isDel) {
          if (db.budgets.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is num) {
          final val = (ch.data as num).toInt();
          db.budgets[id] = val;
          baseline[key] = jsonEncode(val);
          modified = true;
        }
      } else if (coll == 'comments') {
        if (isDel) {
          if (db.comments.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data != null) {
          final val = ch.data.toString();
          db.comments[id] = val;
          baseline[key] = jsonEncode(val);
          modified = true;
        }
      } else if (coll == 'tags') {
        if (isDel) {
          final prevLen = db.tags.length;
          db.tags.removeWhere((t) => t.toLowerCase() == id.toLowerCase());
          if (db.tags.length != prevLen) modified = true;
          baseline.remove(key);
        } else {
          final tagName = (ch.data?.toString() ?? id).trim();
          if (tagName.isNotEmpty) {
            if (!db.tags.any((t) => t.toLowerCase() == tagName.toLowerCase())) {
              db.tags.add(tagName);
              db.tags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
              modified = true;
            }
            baseline[key] = jsonEncode(tagName);
          }
        }
      } else if (coll == 'payees') {
        if (isDel) {
          final prevLen = db.payees.length;
          db.payees.removeWhere((p) => p.toLowerCase() == id.toLowerCase());
          if (db.payees.length != prevLen) modified = true;
          baseline.remove(key);
        } else {
          final payeeName = (ch.data?.toString() ?? id).trim();
          if (payeeName.isNotEmpty) {
            if (!db.payees.any((p) => p.toLowerCase() == payeeName.toLowerCase())) {
              db.payees.add(payeeName);
              db.payees.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
              modified = true;
            }
            baseline[key] = jsonEncode(payeeName);
          }
        }
      } else if (coll == 'investAssets') {
        investAssetMap ??= {for (final a in db.investAssets) a.id: a};
        if (isDel) {
          if (investAssetMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is Map) {
          final parsed = InvestAsset.fromJson(
              Map<String, dynamic>.from(ch.data as Map));
          investAssetMap[id] = parsed;
          baseline[key] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'investOps') {
        investOpMap ??= {for (final o in db.investOps) o.id: o};
        if (isDel) {
          if (investOpMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is Map) {
          final parsed = InvestOperation.fromJson(
              Map<String, dynamic>.from(ch.data as Map));
          investOpMap[id] = parsed;
          baseline[key] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'investPlans') {
        investPlanMap ??= {for (final p in db.investPlans) p.id: p};
        if (isDel) {
          if (investPlanMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is Map) {
          final parsed = InvestContributionPlan.fromJson(
              Map<String, dynamic>.from(ch.data as Map));
          investPlanMap[id] = parsed;
          baseline[key] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'taxDarfs') {
        taxDarfMap ??= {for (final d in db.taxDarfs) d.id: d};
        if (isDel) {
          if (taxDarfMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is Map) {
          final parsed = TaxDarfRecord.fromJson(
              Map<String, dynamic>.from(ch.data as Map));
          taxDarfMap[id] = parsed;
          baseline[key] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'pjInvoices') {
        pjInvoiceMap ??= {for (final i in db.pjInvoices) i.id: i};
        if (isDel) {
          if (pjInvoiceMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is Map) {
          final parsed = PjInvoiceRecord.fromJson(
              Map<String, dynamic>.from(ch.data as Map));
          pjInvoiceMap[id] = parsed;
          baseline[key] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'pjPayrolls') {
        pjPayrollMap ??= {for (final p in db.pjPayrolls) p.id: p};
        if (isDel) {
          if (pjPayrollMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is Map) {
          final parsed = PjPayrollRecord.fromJson(
              Map<String, dynamic>.from(ch.data as Map));
          pjPayrollMap[id] = parsed;
          baseline[key] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'pjDasRecords') {
        pjDasMap ??= {for (final d in db.pjDasRecords) d.id: d};
        if (isDel) {
          if (pjDasMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is Map) {
          final parsed = PjDasRecord.fromJson(
              Map<String, dynamic>.from(ch.data as Map));
          pjDasMap[id] = parsed;
          baseline[key] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'pjProfitDistributions') {
        pjProfitMap ??= {
          for (final p in db.pjProfitDistributions) p.id: p,
        };
        if (isDel) {
          if (pjProfitMap.remove(id) != null) modified = true;
          baseline.remove(key);
        } else if (ch.data is Map) {
          final parsed = PjProfitDistributionRecord.fromJson(
              Map<String, dynamic>.from(ch.data as Map));
          pjProfitMap[id] = parsed;
          baseline[key] = jsonEncode(parsed.toJson());
          modified = true;
        }
      } else if (coll == 'meta') {
        if (id == 'predMode' && !isDel) {
          final mode = ch.data == 'invoice' ? 'invoice' : 'month';
          if (db.predMode != mode) {
            db.predMode = mode;
            modified = true;
          }
          baseline[key] = jsonEncode(mode);
        } else if (id == 'accountOrder' && ch.data is List) {
          pendingAccountOrder =
              (ch.data as List).map((e) => e.toString()).toList();
          baseline[key] = jsonEncode(pendingAccountOrder);
          modified = true;
        } else if (id == 'investIndicators' && !isDel && ch.data is Map) {
          db.investIndicators = MarketIndicators.fromJson(
              Map<String, dynamic>.from(ch.data as Map));
          baseline[key] = jsonEncode(db.investIndicators!.toJson());
          modified = true;
        } else if (id == 'taxProfile') {
          if (isDel) {
            db.taxProfile = null;
            baseline.remove(key);
            modified = true;
          } else if (ch.data is Map) {
            db.taxProfile =
                TaxProfile.fromJson(Map<String, dynamic>.from(ch.data as Map));
            baseline[key] = jsonEncode(db.taxProfile!.toJson());
            modified = true;
          }
        } else if (id == 'pjProfile') {
          if (isDel) {
            db.pjProfile = null;
            baseline.remove(key);
            modified = true;
          } else if (ch.data is Map) {
            db.pjProfile = PjSimplesProfile.fromJson(
                Map<String, dynamic>.from(ch.data as Map));
            baseline[key] = jsonEncode(db.pjProfile!.toJson());
            modified = true;
          }
        }
      } else if (coll == 'prefs') {
        if (id == 'userPrefs' && ch.data is Map) {
          final incomingPrefs = Map<String, dynamic>.from(ch.data as Map);
          prefs.addAll(incomingPrefs);
          baseline[key] = jsonEncode(prefs);
          modified = true;
        }
      }
    }

    if (txMap != null) db.txs = txMap.values.toList();
    if (accMap != null) {
      final list = accMap.values.toList();
      if (list.isNotEmpty) {
        db.accounts = list;
      }
    }
    if (catMap != null) db.cats = catMap.values.toList();
    if (recMap != null) db.recs = recMap.values.toList();
    if (investAssetMap != null) db.investAssets = investAssetMap.values.toList();
    if (investOpMap != null) db.investOps = investOpMap.values.toList();
    if (investPlanMap != null) db.investPlans = investPlanMap.values.toList();
    if (taxDarfMap != null) db.taxDarfs = taxDarfMap.values.toList();
    if (pjInvoiceMap != null) db.pjInvoices = pjInvoiceMap.values.toList();
    if (pjPayrollMap != null) db.pjPayrolls = pjPayrollMap.values.toList();
    if (pjDasMap != null) db.pjDasRecords = pjDasMap.values.toList();
    if (pjProfitMap != null) {
      db.pjProfitDistributions = pjProfitMap.values.toList();
    }

    if (pendingAccountOrder != null && db.accounts.length > 1) {
      final byId = {for (final a in db.accounts) a.id: a};
      final ordered = <Account>[];
      for (final aid in pendingAccountOrder) {
        final acc = byId.remove(aid);
        if (acc != null) ordered.add(acc);
      }
      ordered.addAll(byId.values);
      db.accounts = ordered;
    }

    return modified;
  }

  // ==========================================================================
  // Inicialização e Ciclo de Vida (Apenas Web na Etapa 1)
  // ==========================================================================

  void seedBaseline(Database db, Map<String, dynamic> prefs) {
    _baseline.clear();
    final current = extractRecordMap(db, prefs);
    current.forEach((key, entry) {
      _baseline[key] = entry.jsonStr;
    });
  }

  void start(
    MoneyStore store, {
    bool triggerInitialSync = true,
    bool hasValidLocalCache = false,
  }) {
    _store = store;
    final cloud = CloudSyncService.instance;
    if (!cloud.isAuthenticated) {
      stop();
      return;
    }

    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {}

    _loadPersistedState(
      cloud.userId,
      hasValidLocalCache: hasValidLocalCache,
    );

    if (_hasLoadedRemoteState) {
      // Se há alterações pendentes na outbox offline de sessão anterior e o cache local é válido, aplica-as na memória
      if (_outbox.isNotEmpty) {
        final prefs = store.exportPreferencesMap();
        applyChangesToDatabase(
          db: store.db,
          prefs: prefs,
          changes: _outbox.values.toList(),
          baseline: _baseline,
        );
        store.onRemoteChangesApplied(updatedPrefs: prefs);
      }
      seedBaseline(store.db, store.exportPreferencesMap());
    } else {
      _baseline.clear();
    }

    registerWebSyncListeners(
      onOnline: () {
        _wsFailCount = 0;
        _nextWsAttemptAt = null;
        _ensureWebSocket();
        syncNow();
      },
      onOffline: () {
        _wsConnected = false;
        CloudSyncService.instance.setSyncEngineStatus(
          state: CloudSyncState.error,
          pendingCount: _outbox.length,
        );
        notifyListeners();
      },
      onVisibleOrFocus: () {
        final cloud = CloudSyncService.instance;
        if (cloud.isAuthenticated) {
          _wsFailCount = 0;
          _nextWsAttemptAt = null;
          if (cloud.isSessionExpired) {
            _closeWebSocket();
            return;
          }
          if (_lastBackupCheckAt == null ||
              DateTime.now().difference(_lastBackupCheckAt!).inMinutes >= 30) {
            _needsBackupCheck = true;
            _store?.ensureDailyLocalBackup();
          }
          unawaited(_refreshSessionAndPersist());
          _ensureWebSocket();
          syncNow();
        }
      },
      onBroadcastMessage: (msg) {
        final cloud = CloudSyncService.instance;
        if (!cloud.isAuthenticated || cloud.isSessionExpired) return;
        if (msg.startsWith('sync:${cloud.userId}:')) {
          syncNow();
        }
      },
    );

    _needsBackupCheck = true;
    _isRunning = true;
    _startTimers();
    if (!CloudSyncService.instance.isSessionExpired) {
      unawaited(_refreshSessionAndPersist());
      _ensureWebSocket();
      if (triggerInitialSync) {
        syncNow(forceFullPull: !_hasLoadedRemoteState);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isRunning) {
      final cloud = CloudSyncService.instance;
      if (cloud.isAuthenticated) {
        _wsFailCount = 0;
        _nextWsAttemptAt = null;
        if (cloud.isSessionExpired) {
          _closeWebSocket();
          return;
        }
        if (_lastBackupCheckAt == null ||
            DateTime.now().difference(_lastBackupCheckAt!).inMinutes >= 30) {
          _needsBackupCheck = true;
          _store?.ensureDailyLocalBackup();
        }
        unawaited(_refreshSessionAndPersist());
        _ensureWebSocket();
        syncNow();
      }
    }
  }

  void _closeWebSocket() {
    _ws?.close();
    _ws = null;
    _wsConnected = false;
  }

  Future<void> _refreshSessionAndPersist() async {
    final cloud = CloudSyncService.instance;
    if (!cloud.isAuthenticated || cloud.isSessionExpired) return;
    final gen = _generation;
    final uid = cloud.userId;
    final prevToken = cloud.authToken;
    final ok = await cloud.refreshSessionIfNeeded();
    if (_isStale(gen, uid)) return;
    if (ok && cloud.authToken != prevToken) {
      _store?.saveCloudSessionToConfig();
    }
  }

  void stop() {
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    _generation++;
    _isRunning = false;
    _isSyncing = false;
    _pendingForceFullPull = false;
    _activeSyncFuture = null;
    _hasLoadedRemoteState = false;
    _lastSeq = 0;
    _needsBackupCheck = true;
    _lastBackupCheckAt = null;
    _baseline.clear();
    _outbox.clear();
    _deltaPollTimer?.cancel();
    _deltaPollTimer = null;
    _wsPingTimer?.cancel();
    _wsPingTimer = null;
    _flushTimer?.cancel();
    _flushTimer = null;
    _compactTimer?.cancel();
    _compactTimer = null;
    _ws?.close();
    _ws = null;
    _wsConnected = false;
  }

  /// Sincroniza o estado interno do SyncEngine imediatamente após upload completo (PUT /api/db) ou restauração de backup
  void onFullDatabaseReplaced({
    required Database db,
    required Map<String, dynamic> prefs,
    required int revision,
  }) {
    _outbox.clear();
    _lastSeq = revision;
    _hasLoadedRemoteState = revision > 0;
    seedBaseline(db, prefs);
    _persistState();
    _persistLocalCache();
    if (CloudSyncService.instance.isAuthenticated) {
      broadcastWebSyncSignal(
        'sync:${CloudSyncService.instance.userId}:$_lastSeq',
      );
    }
  }

  void resetForAccountSwitch(Database db, Map<String, dynamic> prefs) {
    _generation++;
    _isSyncing = false;
    _pendingForceFullPull = false;
    _activeSyncFuture = null;
    _outbox.clear();
    _baseline.clear();
    _lastSeq = 0;
    _hasLoadedRemoteState = false;
    if (CloudSyncService.instance.isAuthenticated) {
      _ws?.close();
      _ws = null;
      _wsConnected = false;
      _ensureWebSocket();
      syncNow(forceFullPull: true);
    }
  }

  void _loadPersistedState(
    String userId, {
    required bool hasValidLocalCache,
  }) {
    if (userId.isEmpty) return;

    if (hasValidLocalCache) {
      final rawSeq = webLocalStorageGet(_seqStorageKey(userId));
      _lastSeq = rawSeq != null ? (int.tryParse(rawSeq) ?? 0) : 0;
      _hasLoadedRemoteState = _lastSeq > 0;
    } else {
      // Se não há cache local válido carregado em memória (ex: bases grandes na Web ou novo login),
      // obriga pull completo do snapshot binário antes de habilitar diffs locais!
      _lastSeq = 0;
      _hasLoadedRemoteState = false;
    }

    _outbox.clear();
    final rawOutbox = webLocalStorageGet(_outboxStorageKey(userId));
    if (rawOutbox != null && rawOutbox.isNotEmpty) {
      try {
        final list = jsonDecode(rawOutbox);
        if (list is List) {
          for (final item in list) {
            if (item is Map) {
              final ch = SyncChange.fromJson(Map<String, dynamic>.from(item));
              if (ch.coll.isNotEmpty && ch.id.isNotEmpty) {
                _outbox['${ch.coll}/${ch.id}'] = ch;
              }
            }
          }
        }
      } catch (_) {}
    }
  }

  void _persistState({String? userId}) {
    final targetUserId = userId ?? CloudSyncService.instance.userId;
    if (targetUserId.isEmpty) return;
    if (_lastSeq > 0) {
      webLocalStorageSet(_seqStorageKey(targetUserId), _lastSeq.toString());
    }
    if (_outbox.isEmpty) {
      webLocalStorageRemove(_outboxStorageKey(targetUserId));
    } else {
      final list = _outbox.values.map((e) => e.toJson()).toList();
      webLocalStorageSet(_outboxStorageKey(targetUserId), jsonEncode(list));
    }
  }

  bool _isSuspiciousEmptyDb(Database db) {
    if (db.txs.isNotEmpty) return false;
    if (_baseline.keys.any((k) => k.startsWith('txs/'))) return true;
    final effectiveRev = _lastSeq > CloudSyncService.instance.revision
        ? _lastSeq
        : CloudSyncService.instance.revision;
    if (effectiveRev > 1 && db.accounts.length <= 1) {
      if (db.accounts.isEmpty) return true;
      final acc = db.accounts.first;
      if (acc.id == 'a1' && acc.name == 'Conta Corrente' && acc.opening == 0) {
        return true;
      }
    }
    return false;
  }

  @visibleForTesting
  void configureStateForTesting({
    MoneyStore? store,
    int lastSeq = 0,
    bool hasLoadedRemoteState = false,
    Map<String, String>? baseline,
  }) {
    _store = store;
    _lastSeq = lastSeq;
    _hasLoadedRemoteState = hasLoadedRemoteState;
    if (baseline != null) {
      _baseline
        ..clear()
        ..addAll(baseline);
    }
  }

  @visibleForTesting
  void notifyStatusForTesting() => notifyListeners();

  void _persistLocalCache({String? userId}) {
    if (_store == null || !_hasLoadedRemoteState) return;
    if (_isSuspiciousEmptyDb(_store!.db)) return;
    final targetUserId = userId ?? CloudSyncService.instance.userId;
    if (targetUserId.isEmpty) return;
    try {
      final payloadMap = _store!.db.toJson();
      final encoded = jsonEncode({
        'revision': _lastSeq,
        'updatedAt': DateTime.now().toIso8601String(),
        'payload': payloadMap,
        'preferences': _store!.exportPreferencesMap(),
      });
      if (kIsWeb) {
        if (encoded.length < 2000000) {
          webLocalStorageSet(_cacheStorageKey(targetUserId), encoded);
        } else {
          webLocalStorageRemove(_cacheStorageKey(targetUserId));
        }
      } else {
        // No Desktop/Mobile, grava no arquivo de cache isolado sem limite de 2MB
        webLocalStorageSet(_cacheStorageKey(targetUserId), encoded);
      }
    } catch (_) {}
  }

  void _scheduleClientCompaction() {
    final gen = _generation;
    final uid = CloudSyncService.instance.userId;
    _compactTimer?.cancel();
    _compactTimer = Timer(const Duration(seconds: 4), () async {
      if (_isStale(gen, uid) ||
          !_isRunning ||
          _isSyncing ||
          !_hasLoadedRemoteState ||
          _outbox.isNotEmpty ||
          _lastSeq <= 0 ||
          _store == null) {
        return;
      }
      final cloud = CloudSyncService.instance;
      if (!cloud.isAuthenticated || !webIsOnline()) return;
      // Proteção extra: nunca compacta se a memória estiver vazia mas o baseline/revisão indicar base populada
      if (_isSuspiciousEmptyDb(_store!.db) ||
          (_baseline.length > 20 &&
              _store!.db.txs.isEmpty &&
              _store!.db.accounts.length <= 1)) {
        return;
      }
      await cloud.pushDatabase(
        payload: _store!.db.toJson(),
        preferences: _store!.exportPreferencesMap(),
        compactSeq: _lastSeq,
      );
    });
  }

  // ==========================================================================
  // Captura Automática em store.save()
  // ==========================================================================

  void onLocalSave(
    Database db,
    Map<String, dynamic> prefs, {
    MoneyStore? from,
  }) {
    if (from != null && !identical(_store, from)) return;
    if (_isApplyingRemote || !_hasLoadedRemoteState) return;
    final cloud = CloudSyncService.instance;
    if (!cloud.isAuthenticated) return;

    // Trava de segurança: bloqueia geração acidental de tombstones em massa se a memória
    // foi reiniciada sem passar pelo fluxo explícito de resetToBlankDatabaseAndSync
    if (_isSuspiciousEmptyDb(db) ||
        (_baseline.length > 20 && db.txs.isEmpty && db.accounts.length <= 1)) {
      return;
    }

    final diffs = computeDiff(
      baseline: _baseline,
      db: db,
      prefs: prefs,
    );
    if (diffs.isEmpty && _outbox.isEmpty) return;

    for (final ch in diffs) {
      _outbox['${ch.coll}/${ch.id}'] = ch;
    }
    _persistState(userId: cloud.userId);
    _persistLocalCache(userId: cloud.userId);

    if (!webIsOnline()) {
      CloudSyncService.instance.setSyncEngineStatus(
        state: CloudSyncState.error,
        pendingCount: _outbox.length,
      );
      notifyListeners();
      return;
    }

    _flushTimer?.cancel();
    _flushTimer = Timer(const Duration(milliseconds: 60), () {
      syncNow();
    });
  }

  // ==========================================================================
  // Loop de Sincronização Real-Time (Outbox Flush + Delta Pull + WebSocket)
  // ==========================================================================

  void _startTimers() {
    _deltaPollTimer?.cancel();
    int tick = 0;
    _deltaPollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      final cloud = CloudSyncService.instance;
      if (!_isRunning || !cloud.isAuthenticated) return;
      if (cloud.isSessionExpired) {
        _closeWebSocket();
        return;
      }
      tick++;
      if (_lastBackupCheckAt == null ||
          DateTime.now().difference(_lastBackupCheckAt!).inMinutes >= 30) {
        _needsBackupCheck = true;
        _store?.ensureDailyLocalBackup();
      }
      final visible = webIsDocumentVisible();
      // Quando visível: sincroniza delta a cada 2s (ou 6s se WebSocket estiver ativo)
      // Quando em segundo plano: sincroniza a cada 14s
      if (visible) {
        if (!_wsConnected || _outbox.isNotEmpty || tick % 3 == 0) {
          syncNow();
        }
      } else if (tick % 7 == 0) {
        syncNow();
      }
    });

    _wsPingTimer?.cancel();
    _wsPingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      final cloud = CloudSyncService.instance;
      if (cloud.isSessionExpired) {
        _closeWebSocket();
        return;
      }
      if (_wsConnected && _ws != null && _ws!.isOpen) {
        _ws!.send(jsonEncode({'type': 'ping'}));
      } else if (_isRunning && cloud.isAuthenticated && webIsOnline()) {
        _ensureWebSocket();
      }
    });
  }

  void _ensureWebSocket() {
    if (!_isRunning) return;
    final cloud = CloudSyncService.instance;
    if (!cloud.isAuthenticated || cloud.isSessionExpired || !webIsOnline()) {
      if (cloud.isSessionExpired) _closeWebSocket();
      return;
    }
    if (_ws != null && _ws!.isOpen) return;

    if (_nextWsAttemptAt != null &&
        DateTime.now().isBefore(_nextWsAttemptAt!)) {
      return;
    }

    final base = cloud.resolvedBaseUrl;
    if (base.isEmpty) return;
    final wsBase = base.startsWith('https://')
        ? base.replaceFirst('https://', 'wss://')
        : (base.startsWith('http://')
            ? base.replaceFirst('http://', 'ws://')
            : 'wss://$base');
    final wsUrl =
        '$wsBase/api/sync?token=${Uri.encodeQueryComponent(cloud.authToken)}';

    final gen = _generation;
    final uid = cloud.userId;

    _ws?.close();
    _ws = PlatformWebSocket.connect(
      wsUrl,
      onOpen: () {
        if (_isStale(gen, uid)) return;
        _wsConnected = true;
        _wsFailCount = 0;
        _nextWsAttemptAt = null;
        notifyListeners();
      },
      onMessage: (rawMsg) {
        if (_isStale(gen, uid)) return;
        _handleWebSocketMessage(rawMsg);
      },
      onClose: () {
        if (_isStale(gen, uid)) return;
        _wsConnected = false;
        _wsFailCount++;
        // Backoff exponencial caso o Durable Object não esteja vinculado no painel
        final backoffSec = (_wsFailCount <= 2)
            ? 15
            : (_wsFailCount <= 5 ? 60 : 300);
        _nextWsAttemptAt = DateTime.now().add(Duration(seconds: backoffSec));
        notifyListeners();
      },
    );
  }

  void _handleWebSocketMessage(String rawMsg) {
    try {
      final decoded = jsonDecode(rawMsg);
      if (decoded is! Map) return;
      final type = decoded['type']?.toString() ?? '';
      final remoteSeq = (decoded['seq'] as num?)?.toInt() ?? 0;

      if (type == 'hello' || type == 'pong') {
        if (remoteSeq > _lastSeq) {
          syncNow();
        }
        return;
      }

      if (type == 'sync') {
        final isReset = decoded['reset'] == true;
        if (isReset) {
          syncNow(forceFullPull: true);
          return;
        }
        final rawChanges = decoded['changes'];
        if (_hasLoadedRemoteState &&
            rawChanges is List &&
            rawChanges.isNotEmpty &&
            remoteSeq == _lastSeq + 1) {
          final changes = rawChanges
              .whereType<Map>()
              .map((m) => SyncChange.fromJson(Map<String, dynamic>.from(m)))
              .toList();
          _applyIncomingDelta(changes, remoteSeq);
        } else if (remoteSeq > _lastSeq) {
          syncNow();
        }
      }
    } catch (_) {}
  }

  Future<bool> syncNow({bool forceFullPull = false}) async {
    if (_store == null) return false;
    final cloud = CloudSyncService.instance;
    if (!cloud.isAuthenticated) return false;
    if (cloud.isSessionExpired) {
      _closeWebSocket();
      return false;
    }
    if (!webIsOnline()) {
      cloud.setSyncEngineStatus(
        state: CloudSyncState.error,
        pendingCount: _outbox.length,
      );
      return false;
    }

    if (_activeSyncFuture != null) {
      if (forceFullPull) {
        _pendingForceFullPull = true;
      }
      final prevResult = await _activeSyncFuture!;
      if (_pendingForceFullPull) {
        _pendingForceFullPull = false;
        return await syncNow(forceFullPull: true);
      }
      return prevResult;
    }

    final future = _executeSyncNow(forceFullPull: forceFullPull);
    _activeSyncFuture = future;
    try {
      final result = await future;
      if (_pendingForceFullPull) {
        _pendingForceFullPull = false;
        _activeSyncFuture = null;
        return await syncNow(forceFullPull: true);
      }
      return result;
    } finally {
      if (identical(_activeSyncFuture, future)) {
        _activeSyncFuture = null;
      }
    }
  }

  Future<bool> _executeSyncNow({required bool forceFullPull}) async {
    final cloud = CloudSyncService.instance;
    final gen = _generation;
    final uid = cloud.userId;
    if (uid.isEmpty) return false;

    _isSyncing = true;
    if (_outbox.isNotEmpty ||
        !_hasLoadedRemoteState ||
        _lastSeq == 0 ||
        forceFullPull) {
      cloud.setSyncEngineStatus(
        state: CloudSyncState.syncing,
        pendingCount: _outbox.length,
      );
    }

    try {
      // 1. Se ainda não carregou o estado inicial em memória (ou foi solicitado pull completo),
      // baixa o snapshot binário Gzip (0.5ms CPU no Worker) + deltas posteriores
      if (!_hasLoadedRemoteState || _lastSeq == 0 || forceFullPull) {
        final pulled = await _pullFullSnapshotAndDeltas(
          generation: gen,
          expectedUserId: uid,
        );
        if (_isStale(gen, uid)) return false;
        if (!pulled) return false;
      }

      // 2. Se há alterações locais na fila (Outbox), envia o lote atômico por registro
      if (_outbox.isNotEmpty) {
        final pushed = await _flushOutboxBatch(
          generation: gen,
          expectedUserId: uid,
        );
        if (_isStale(gen, uid)) return false;
        if (!pushed) return false;
      } else {
        // 3. Caso contrário, consulta delta incremental leve desde _lastSeq
        final pulled = await _pullDeltaIncremental(
          since: _lastSeq,
          generation: gen,
          expectedUserId: uid,
        );
        if (_isStale(gen, uid)) return false;
        if (!pulled) return false;
      }

      if (_isStale(gen, uid)) return false;
      cloud.setSyncEngineStatus(
        state: CloudSyncState.synced,
        revision: _lastSeq,
        pendingCount: _outbox.length,
      );
      return true;
    } catch (e) {
      if (_isStale(gen, uid)) return false;
      cloud.setSyncEngineStatus(
        state: CloudSyncState.error,
        pendingCount: _outbox.length,
        error: e.toString(),
      );
      return false;
    } finally {
      if (gen == _generation) {
        _isSyncing = false;
        notifyListeners();
      }
    }
  }

  /// Baixa o snapshot base via stream binário Gzip (suporta bases de 10MB+ sem limite de CPU no Worker)
  /// e aplica em seguida quaisquer registros de delta gravados em user_sync_records.
  Future<bool> _pullFullSnapshotAndDeltas({
    required int generation,
    required String expectedUserId,
  }) async {
    final cloud = CloudSyncService.instance;
    CloudDatabaseSnapshot? snap;
    for (int attempt = 0; attempt < 3; attempt++) {
      snap = await cloud.fetchDatabase();
      if (_isStale(generation, expectedUserId)) return false;
      if (snap != null && snap.payload.isNotEmpty) {
        break;
      }
      if (!_isRunning || !cloud.isAuthenticated) {
        return false;
      }
      if (attempt < 2) {
        await Future.delayed(Duration(milliseconds: 800 * (attempt + 1)));
        if (_isStale(generation, expectedUserId)) return false;
      }
    }
    if (snap == null || snap.payload.isEmpty) {
      return false;
    }

    final baseSeq = snap.snapshotSeq > 0 ? snap.snapshotSeq : snap.revision;
    _applyFullSnapshot(
      payload: snap.payload,
      preferences: snap.preferences,
      newSeq: baseSeq,
      expectedUserId: expectedUserId,
    );
    _needsBackupCheck = false;
    _lastBackupCheckAt = DateTime.now();

    if (snap.syncSeq > baseSeq) {
      final deltaOk = await _pullDeltaIncremental(
        since: baseSeq,
        generation: generation,
        expectedUserId: expectedUserId,
        allowRecursiveFullPull: false,
      );
      if (_isStale(generation, expectedUserId)) return false;
      if (!deltaOk) return false;
      _scheduleClientCompaction();
    }
    return true;
  }

  Future<bool> _pullDeltaIncremental({
    required int since,
    required int generation,
    required String expectedUserId,
    bool allowRecursiveFullPull = true,
  }) async {
    final cloud = CloudSyncService.instance;
    final base = cloud.resolvedBaseUrl;
    if (base.isEmpty) return false;

    final includeEnsureBackup = _needsBackupCheck;
    final tzOffset = DateTime.now().timeZoneOffset.inMinutes;
    final url = includeEnsureBackup
        ? '$base/api/sync?since=$since&ensureBackup=1&tzOffset=$tzOffset'
        : '$base/api/sync?since=$since';

    final res = await _httpRequest(
      method: 'GET',
      url: url,
      headers: {
        'Authorization': 'Bearer ${cloud.authToken}',
      },
      timeout: const Duration(seconds: 25),
    );
    if (_isStale(generation, expectedUserId)) return false;

    if (res.statusCode == 401) {
      _closeWebSocket();
      cloud.markSessionExpired();
      return false;
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      cloud.setSyncEngineStatus(
        state: CloudSyncState.error,
        pendingCount: _outbox.length,
      );
      return false;
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) return false;

    if (includeEnsureBackup) {
      _needsBackupCheck = false;
      _lastBackupCheckAt = DateTime.now();
    }

    final remoteSeq = (decoded['seq'] as num?)?.toInt() ?? _lastSeq;
    final remoteSnapshotSeq =
        (decoded['snapshotSeq'] as num?)?.toInt() ?? remoteSeq;
    final needFullReload = decoded['fullReloadRequired'] == true;

    if (needFullReload && allowRecursiveFullPull) {
      return await _pullFullSnapshotAndDeltas(
        generation: generation,
        expectedUserId: expectedUserId,
      );
    }

    final rawChanges = decoded['changes'];
    if (rawChanges is List && rawChanges.isNotEmpty) {
      final changes = rawChanges
          .whereType<Map>()
          .map((m) => SyncChange.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      _applyIncomingDelta(
        changes,
        remoteSeq,
        expectedUserId: expectedUserId,
      );
    } else if (remoteSeq > _lastSeq) {
      _lastSeq = remoteSeq;
      _persistState(userId: expectedUserId);
    }

    if (remoteSnapshotSeq < _lastSeq && _outbox.isEmpty) {
      _scheduleClientCompaction();
    }

    return true;
  }

  Future<bool> _flushOutboxBatch({
    required int generation,
    required String expectedUserId,
  }) async {
    if (_outbox.isEmpty || _store == null || !_hasLoadedRemoteState) {
      return true;
    }
    final cloud = CloudSyncService.instance;
    final base = cloud.resolvedBaseUrl;
    if (base.isEmpty) return false;

    final batchEntries = Map<String, SyncChange>.from(_outbox);
    final opId =
        '${expectedUserId}_${DateTime.now().microsecondsSinceEpoch}_${batchEntries.length}';

    final res = await _httpRequest(
      method: 'POST',
      url: '$base/api/sync',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${cloud.authToken}',
      },
      body: jsonEncode({
        'opId': opId,
        'since': _lastSeq,
        'changes': batchEntries.values.map((c) => c.toJson()).toList(),
      }),
      timeout: const Duration(seconds: 25),
    );
    if (_isStale(generation, expectedUserId)) return false;

    if (res.statusCode == 401) {
      _closeWebSocket();
      cloud.markSessionExpired();
      return false;
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      cloud.setSyncEngineStatus(
        state: CloudSyncState.error,
        pendingCount: _outbox.length,
      );
      return false;
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      return false;
    }

    final needFullReload = decoded['fullReloadRequired'] == true;
    if (needFullReload) {
      return await _pullFullSnapshotAndDeltas(
        generation: generation,
        expectedUserId: expectedUserId,
      );
    }

    // Remove da outbox apenas os itens que não sofreram nova edição local durante o request
    batchEntries.forEach((key, sentChange) {
      final currentInOutbox = _outbox[key];
      if (identical(currentInOutbox, sentChange)) {
        _outbox.remove(key);
      }
    });

    final newSeq = (decoded['seq'] as num?)?.toInt() ?? _lastSeq;

    final rawRemote = decoded['remoteChanges'];
    if (rawRemote is List && rawRemote.isNotEmpty) {
      final remoteChanges = rawRemote
          .whereType<Map>()
          .map((m) => SyncChange.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      _applyIncomingDelta(
        remoteChanges,
        newSeq,
        expectedUserId: expectedUserId,
      );
    } else {
      _lastSeq = newSeq;
      _persistState(userId: expectedUserId);
      _persistLocalCache(userId: expectedUserId);
    }

    // Agenda compactação binária Gzip em background pelo cliente (zero CPU no Worker)
    _scheduleClientCompaction();

    // Notifica outras abas do mesmo navegador instantaneamente (0ms)
    broadcastWebSyncSignal('sync:$expectedUserId:$_lastSeq');
    return true;
  }

  void _applyFullSnapshot({
    required Map<String, dynamic> payload,
    required Map<String, dynamic> preferences,
    required int newSeq,
    String? expectedUserId,
  }) {
    final store = _store;
    if (store == null) return;

    final existingTxCount = store.db.txs.length;
    final incomingTxs = (payload['txs'] as List?)?.length ?? 0;

    // Anti-Wipe Guard: se a base local já possui lançamentos e o snapshot remoto veio vazio com revisão zero,
    // aborta a substituição destrutiva para proteger a integridade dos dados locais
    if (existingTxCount >= 10 && incomingTxs == 0 && newSeq == 0) {
      debugPrint(
        '[SyncEngine] Anti-Wipe: snapshot remoto vazio ignorado pois base local possui $existingTxCount lançamentos.',
      );
      return;
    }

    // Safety Backup pré-substituição remota
    if (existingTxCount > 0 && !kIsWeb) {
      try {
        BackupManager.instance.createSafetyBackup(
          appSupportDirPath: store.appSupportDirPath,
          reason: 'pre-remote-snapshot',
          jsonContent: jsonEncode(store.db.toJson()),
        );
      } catch (_) {}
    }

    _isApplyingRemote = true;
    try {
      store.db = Database.fromJson(payload);
      final mergedPrefs = store.exportPreferencesMap()..addAll(preferences);

      // Se houver edições locais pendentes na outbox, reaplica por cima do snapshot remoto
      if (_outbox.isNotEmpty) {
        applyChangesToDatabase(
          db: store.db,
          prefs: mergedPrefs,
          changes: _outbox.values.toList(),
          baseline: _baseline,
        );
      }

      store.onRemoteChangesApplied(updatedPrefs: mergedPrefs);
      seedBaseline(store.db, store.exportPreferencesMap());
      _lastSeq = newSeq > 0 ? newSeq : 1;
      _hasLoadedRemoteState = true;
      _persistState(userId: expectedUserId);
      _persistLocalCache(userId: expectedUserId);
    } finally {
      _isApplyingRemote = false;
    }
  }

  void _applyIncomingDelta(
    List<SyncChange> changes,
    int newSeq, {
    String? expectedUserId,
  }) {
    final store = _store;
    if (store == null) return;
    if (!_hasLoadedRemoteState) {
      unawaited(syncNow(forceFullPull: true));
      return;
    }

    // Filtra chaves que ainda possuem edição local mais nova aguardando envio na outbox
    final filtered = changes
        .where((ch) => !_outbox.containsKey('${ch.coll}/${ch.id}'))
        .toList();

    _isApplyingRemote = true;
    try {
      if (filtered.isNotEmpty) {
        final prefs = store.exportPreferencesMap();
        final modified = applyChangesToDatabase(
          db: store.db,
          prefs: prefs,
          changes: filtered,
          baseline: _baseline,
        );
        if (modified) {
          store.onRemoteChangesApplied(updatedPrefs: prefs);
          seedBaseline(store.db, store.exportPreferencesMap());
        }
      }
      if (newSeq > 0) {
        _lastSeq = newSeq;
      }
      _hasLoadedRemoteState = true;
      _persistState(userId: expectedUserId);
      _persistLocalCache(userId: expectedUserId);
    } finally {
      _isApplyingRemote = false;
    }
  }
}
