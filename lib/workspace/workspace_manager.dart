import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../services/cloud_sync_service.dart';
import '../services/platform_io.dart';
import '../services/sync_engine.dart';
import '../store/money_store.dart';
import '../ui/theme/liquid_glass.dart';
import 'workspace_descriptor.dart';

class WorkspaceManager extends ChangeNotifier {
  static const int maxTabs = 5;

  final List<WorkspaceDescriptor> _tabs = <WorkspaceDescriptor>[];
  final Map<String, MoneyStore> _stores = <String, MoneyStore>{};
  String _activeId = '';
  Future<void> _opQueue = Future<void>.value();
  bool _isInternalTransition = false;
  bool _disposed = false;
  int _idCounter = 0;

  final String? appSupportDirOverride;
  final Duration cloudDeactivateSyncTimeout;

  WorkspaceManager({
    required MoneyStore initialStore,
    this.appSupportDirOverride,
    this.cloudDeactivateSyncTimeout = const Duration(seconds: 3),
  }) {
    final initialDesc = _descriptorFromStore(
      initialStore,
      id: _nextId(),
    );
    _tabs.add(initialDesc);
    _stores[initialDesc.id] = initialStore;
    _activeId = initialDesc.id;
    initialStore.addListener(_onActiveStoreChanged);
    CloudSyncService.instance.addListener(_onCloudAccountsChanged);

    if (!kIsWeb && initialStore.enableWorkspaceTabs) {
      _restoreLazyTabsFromConfig(initialDesc);
    }
  }

  List<WorkspaceDescriptor> get tabs => List.unmodifiable(_tabs);
  String get activeId => _activeId;
  MoneyStore get activeStore => _stores[_activeId]!;
  bool get isEnabled => activeStore.enableWorkspaceTabs;
  bool get canAddTab => _tabs.length < maxTabs;
  bool isTabLoaded(String id) => _stores.containsKey(id);

  String _nextId() {
    _idCounter++;
    return 'ws_${DateTime.now().microsecondsSinceEpoch}_$_idCounter';
  }

  String _configPath() {
    final dir = appSupportDirOverride ?? activeStore.appSupportDirPath;
    if (dir.isEmpty) return '';
    return '$dir${Platform.pathSeparator}config.json';
  }

  Map<String, dynamic> _readConfig() {
    if (kIsWeb) return <String, dynamic>{};
    final path = _configPath();
    if (path.isEmpty) return <String, dynamic>{};
    try {
      final f = File(path);
      if (f.existsSync()) {
        final decoded = jsonDecode(f.readAsStringSync());
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  void _writeConfig(Map<String, dynamic> cfg) {
    if (kIsWeb) return;
    final path = _configPath();
    if (path.isEmpty) return;
    try {
      final f = File(path);
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(jsonEncode(cfg), flush: true);
    } catch (_) {}
  }

  void _persistTabsToConfig() {
    if (kIsWeb) return;
    final cfg = _readConfig();
    cfg['workspaceTabs'] = _tabs.map((t) => t.toJson()).toList();
    cfg['activeWorkspaceId'] = _activeId;
    _writeConfig(cfg);
  }

  WorkspaceDescriptor _descriptorFromStore(
    MoneyStore store, {
    required String id,
  }) {
    final cloud = CloudSyncService.instance;
    if (store.isCloudMode && cloud.isAuthenticated) {
      final title = cloud.userName.trim().isNotEmpty
          ? cloud.userName.trim()
          : (cloud.userEmail.trim().isNotEmpty
              ? cloud.userEmail.trim()
              : 'OpenMoney Cloud');
      return WorkspaceDescriptor(
        id: id,
        kind: WorkspaceKind.cloud,
        userId: cloud.userId,
        email: cloud.userEmail,
        title: title,
      );
    }
    final path = store.dbPath;
    final title = _fileTitleFromPath(path);
    return WorkspaceDescriptor(
      id: id,
      kind: WorkspaceKind.local,
      path: path,
      title: title,
    );
  }

  static String _fileTitleFromPath(String path) {
    if (path.trim().isEmpty) return 'Base Local';
    final normalized = path.replaceAll('\\', '/');
    final seg = normalized.split('/').last.trim();
    if (seg.isEmpty) return 'Base Local';
    return seg;
  }

  void _restoreLazyTabsFromConfig(WorkspaceDescriptor initialDesc) {
    final cfg = _readConfig();
    final rawList = cfg['workspaceTabs'];
    if (rawList is! List) return;

    final ordered = <WorkspaceDescriptor>[];
    final seenKeys = <String>{};
    final savedAccounts = CloudSyncService.instance.savedAccounts;
    bool insertedInitial = false;

    for (final item in rawList) {
      if (ordered.length >= maxTabs) break;
      if (item is! Map) continue;
      final desc = WorkspaceDescriptor.fromJson(Map<String, dynamic>.from(item));
      if (desc.id.isEmpty) continue;
      final key = desc.identityKey;
      if (key == 'local:' || key == 'cloud:' || seenKeys.contains(key)) {
        continue;
      }
      if (key == initialDesc.identityKey) {
        seenKeys.add(key);
        ordered.add(initialDesc);
        insertedInitial = true;
        continue;
      }
      if (desc.kind == WorkspaceKind.cloud) {
        final hasAcc = savedAccounts.any((a) => a.userId == desc.userId);
        if (!hasAcc) continue;
      } else {
        final p = desc.path ?? '';
        if (p.isEmpty || !File(p).existsSync()) continue;
      }
      seenKeys.add(key);
      ordered.add(desc);
    }

    if (!insertedInitial) {
      ordered.insert(0, initialDesc);
      if (ordered.length > maxTabs) {
        ordered.removeRange(maxTabs, ordered.length);
      }
    }

    _tabs
      ..clear()
      ..addAll(ordered);
  }

  Future<T> _enqueue<T>(Future<T> Function() fn) {
    final completer = Completer<T>();
    _opQueue = _opQueue.then((_) async {
      try {
        final res = await fn();
        completer.complete(res);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<void> _deactivateCurrent() async {
    final current = activeStore;
    current.removeListener(_onActiveStoreChanged);
    current.flushPendingSave();
    if (current.isCloudMode && CloudSyncService.instance.isAuthenticated) {
      try {
        await SyncEngine.instance
            .syncNow()
            .timeout(cloudDeactivateSyncTimeout, onTimeout: () => false);
      } catch (_) {}
      current.saveCloudSessionToConfig();
    }
    SyncEngine.instance.stop();
  }

  void _syncThemeColorsFromStore(MoneyStore store) {
    OpenMoneyColors.activeAccentKey = store.accentColorKey;
    OpenMoneyColors.activeIsFlatClean = store.isFlatClean;
  }

  Future<bool> activate(String id) {
    return _enqueue(() {
      if (_disposed) return Future<bool>.value(false);
      return _activateInternal(id);
    });
  }

  void _restorePreviousAfterFailure() {
    final prev = activeStore;
    if (prev.isCloudMode && CloudSyncService.instance.isAuthenticated) {
      prev.reactivateCloudWorkspace(hasValidLocalCache: true);
    } else {
      prev.reactivateLocalWorkspace();
    }
    prev.addListener(_onActiveStoreChanged);
  }

  Future<bool> openLocal(String path) {
    return _enqueue(() async {
      if (_disposed) return false;
      final candidate = WorkspaceDescriptor(
        id: _nextId(),
        kind: WorkspaceKind.local,
        path: path,
        title: _fileTitleFromPath(path),
      );
      final existingIdx =
          _tabs.indexWhere((t) => t.identityKey == candidate.identityKey);
      if (existingIdx >= 0) {
        final existingId = _tabs[existingIdx].id;
        if (existingId != _activeId) {
          // Já estamos dentro de _enqueue, executa troca direta
          return _activateInternal(existingId);
        }
        return true;
      }
      if (_tabs.length >= maxTabs) return false;
      if (!kIsWeb && !File(path).existsSync()) return false;

      _isInternalTransition = true;
      try {
        await _deactivateCurrent();
        final supportDir =
            appSupportDirOverride ?? activeStore.appSupportDirPath;
        final newStore = MoneyStore(
          autoBoot: false,
          appSupportDirOverride: supportDir,
        );
        newStore.enableWorkspaceTabs = activeStore.enableWorkspaceTabs;
        final ok = newStore.openDatabaseFromPath(path);
        if (!ok) {
          newStore.dispose();
          _restorePreviousAfterFailure();
          return false;
        }
        _tabs.add(candidate);
        _stores[candidate.id] = newStore;
        _activeId = candidate.id;
        _syncThemeColorsFromStore(newStore);
        newStore.addListener(_onActiveStoreChanged);
        _persistTabsToConfig();
        notifyListeners();
        return true;
      } finally {
        _isInternalTransition = false;
      }
    });
  }

  Future<bool> openCloud(String userId) {
    return _enqueue(() async {
      if (_disposed) return false;
      final acc = CloudSyncService.instance.savedAccounts
          .where((a) => a.userId == userId)
          .firstOrNull;
      if (acc == null) return false;

      final candidate = WorkspaceDescriptor(
        id: _nextId(),
        kind: WorkspaceKind.cloud,
        userId: acc.userId,
        email: acc.email,
        title: acc.name.trim().isNotEmpty ? acc.name.trim() : acc.email,
      );
      final existingIdx =
          _tabs.indexWhere((t) => t.identityKey == candidate.identityKey);
      if (existingIdx >= 0) {
        final existingId = _tabs[existingIdx].id;
        if (existingId != _activeId) {
          return _activateInternal(existingId);
        }
        return true;
      }
      if (_tabs.length >= maxTabs) return false;

      _isInternalTransition = true;
      try {
        await _deactivateCurrent();
        final supportDir =
            appSupportDirOverride ?? activeStore.appSupportDirPath;
        final newStore = MoneyStore(
          autoBoot: false,
          appSupportDirOverride: supportDir,
        );
        newStore.enableWorkspaceTabs = activeStore.enableWorkspaceTabs;
        final ok = await newStore.switchToCloudMode(accountUserId: acc.userId);
        if (!ok) {
          newStore.dispose();
          _restorePreviousAfterFailure();
          return false;
        }
        newStore.saveCloudSessionToConfig();
        _tabs.add(candidate);
        _stores[candidate.id] = newStore;
        _activeId = candidate.id;
        _syncThemeColorsFromStore(newStore);
        newStore.addListener(_onActiveStoreChanged);
        _persistTabsToConfig();
        notifyListeners();
        return true;
      } finally {
        _isInternalTransition = false;
      }
    });
  }

  Future<bool> _activateInternal(String id) async {
    if (id == _activeId) return true;
    final idx = _tabs.indexWhere((t) => t.id == id);
    if (idx < 0) return false;
    final target = _tabs[idx];

    _isInternalTransition = true;
    try {
      await _deactivateCurrent();
      MoneyStore? targetStore = _stores[target.id];
      if (targetStore != null) {
        if (target.kind == WorkspaceKind.cloud) {
          final acc = CloudSyncService.instance.savedAccounts
              .where((a) => a.userId == target.userId)
              .firstOrNull;
          if (acc != null) {
            CloudSyncService.instance.switchToSavedAccount(acc);
          }
          targetStore.reactivateCloudWorkspace(hasValidLocalCache: true);
        } else {
          targetStore.reactivateLocalWorkspace();
        }
      } else {
        final supportDir =
            appSupportDirOverride ?? activeStore.appSupportDirPath;
        final created = MoneyStore(
          autoBoot: false,
          appSupportDirOverride: supportDir,
        );
        created.enableWorkspaceTabs = activeStore.enableWorkspaceTabs;
        if (target.kind == WorkspaceKind.cloud) {
          final ok = await created.switchToCloudMode(
            accountUserId: target.userId,
          );
          if (!ok) {
            created.dispose();
            _restorePreviousAfterFailure();
            return false;
          }
          created.saveCloudSessionToConfig();
        } else {
          final ok = created.openDatabaseFromPath(target.path ?? '');
          if (!ok) {
            created.dispose();
            _restorePreviousAfterFailure();
            return false;
          }
        }
        _stores[target.id] = created;
        targetStore = created;
      }

      _activeId = target.id;
      _syncThemeColorsFromStore(targetStore);
      targetStore.addListener(_onActiveStoreChanged);
      _persistTabsToConfig();
      notifyListeners();
      return true;
    } finally {
      _isInternalTransition = false;
    }
  }

  void moveTab(int oldIndex, int targetIndex) {
    if (_disposed) return;
    if (oldIndex < 0 || oldIndex >= _tabs.length) return;
    if (targetIndex < 0 ||
        targetIndex >= _tabs.length ||
        targetIndex == oldIndex) {
      return;
    }
    final moved = _tabs.removeAt(oldIndex);
    _tabs.insert(targetIndex, moved);
    _persistTabsToConfig();
    notifyListeners();
  }

  void reorder(int oldIndex, int newIndex) {
    final targetIndex = newIndex > oldIndex ? newIndex - 1 : newIndex;
    moveTab(oldIndex, targetIndex);
  }

  Future<void> close(String id) {
    return _enqueue(() async {
      if (_disposed) return;
      if (_tabs.length <= 1) return;
      final idx = _tabs.indexWhere((t) => t.id == id);
      if (idx < 0) return;

      if (id == _activeId) {
        final neighborIdx = idx > 0 ? idx - 1 : 1;
        await _activateInternal(_tabs[neighborIdx].id);
      }

      _tabs.removeWhere((t) => t.id == id);
      final removedStore = _stores.remove(id);
      if (removedStore != null) {
        removedStore.removeListener(_onActiveStoreChanged);
        removedStore.flushPendingSave();
        removedStore.dispose();
      }
      _persistTabsToConfig();
      notifyListeners();
    });
  }

  void _onActiveStoreChanged() {
    if (_disposed || _isInternalTransition) return;
    final current = activeStore;

    // 1. Se o usuário desativou a flag, fecha e descarta todas as abas em segundo plano
    if (!current.enableWorkspaceTabs && _tabs.length > 1) {
      final bgIds =
          _tabs.where((t) => t.id != _activeId).map((t) => t.id).toList();
      for (final bgId in bgIds) {
        final bgStore = _stores.remove(bgId);
        if (bgStore != null) {
          bgStore.flushPendingSave();
          bgStore.dispose();
        }
      }
      _tabs.removeWhere((t) => t.id != _activeId);
      _persistTabsToConfig();
      notifyListeners();
      return;
    }

    // 2. Verifica se a aba ativa mudou de identidade (ex: abriu outro arquivo ou trocou de conta)
    final activeIdx = _tabs.indexWhere((t) => t.id == _activeId);
    if (activeIdx >= 0) {
      final prevDesc = _tabs[activeIdx];
      final nextDesc = _descriptorFromStore(current, id: _activeId);
      if (nextDesc.identityKey != prevDesc.identityKey ||
          nextDesc.title != prevDesc.title) {
        _tabs[activeIdx] = nextDesc;
        // Remove eventual aba de fundo duplicada com a nova identidade
        final dupIds = _tabs
            .where((t) =>
                t.id != _activeId && t.identityKey == nextDesc.identityKey)
            .map((t) => t.id)
            .toList();
        for (final dupId in dupIds) {
          _tabs.removeWhere((t) => t.id == dupId);
          final dupStore = _stores.remove(dupId);
          if (dupStore != null) {
            dupStore.flushPendingSave();
            dupStore.dispose();
          }
        }
        _persistTabsToConfig();
        notifyListeners();
      }
    }
  }

  void _onCloudAccountsChanged() {
    if (_disposed || _isInternalTransition) return;
    final savedIds =
        CloudSyncService.instance.savedAccounts.map((a) => a.userId).toSet();
    final staleBgIds = _tabs
        .where((t) =>
            t.id != _activeId &&
            t.kind == WorkspaceKind.cloud &&
            !savedIds.contains(t.userId))
        .map((t) => t.id)
        .toList();
    if (staleBgIds.isEmpty) return;

    for (final id in staleBgIds) {
      _tabs.removeWhere((t) => t.id == id);
      final bgStore = _stores.remove(id);
      if (bgStore != null) {
        bgStore.flushPendingSave();
        bgStore.dispose();
      }
    }
    _persistTabsToConfig();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    CloudSyncService.instance.removeListener(_onCloudAccountsChanged);
    for (final store in _stores.values) {
      store.removeListener(_onActiveStoreChanged);
      store.dispose();
    }
    _stores.clear();
    _tabs.clear();
    super.dispose();
  }
}
