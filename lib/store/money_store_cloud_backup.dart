part of 'money_store.dart';

extension MoneyStoreCloudBackup on MoneyStore {
  void startPeriodicCloudSync() {
    SyncEngine.instance.start(this);
  }

  void stopPeriodicCloudSync() {
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = null;
    SyncEngine.instance.stop();
  }

  /// Aplica diretamente um CloudDatabaseSnapshot já baixado (ex: após restaurar backup diário)
  void applyCloudSnapshot(CloudDatabaseSnapshot snap) {
    cancelPendingSave();
    if (db.txs.isNotEmpty && !kIsWeb) {
      BackupManager.instance.createSafetyBackup(
        appSupportDirPath: _appSupportDirPath,
        reason: 'pre-apply-cloud-snapshot',
        databasePath: dbPath.startsWith('cloud://') ? null : dbPath,
        jsonContent: jsonEncode(db.toJson()),
      );
    }
    db = Database.fromJson(snap.payload);
    if (snap.preferences.isNotEmpty) {
      applyPreferencesMap(snap.preferences);
      final cfg = _readConfig();
      cfg.addAll(snap.preferences);
      _writeConfig(cfg);
    }
    if (CloudSyncService.instance.isAuthenticated) {
      _storageMode = 'cloud';
      dbPath = 'cloud://${CloudSyncService.instance.userEmail}';
    }
    migrate();
    syncRecs();
    syncCards(settleCardInvoices: _shouldSettleImportedCardInvoicesOnLoad());
    rebuildIndexes();
    if (db.accounts.isNotEmpty && accById(selectedAccountId) == null) {
      selectedAccountId = db.accounts.first.id;
    }
    SyncEngine.instance.onFullDatabaseReplaced(
      db: db,
      prefs: exportPreferencesMap(),
      revision: snap.syncSeq > snap.revision ? snap.syncSeq : snap.revision,
    );
    saveCloudSessionToConfig();
    _notify();
  }

  /// Sincroniza a sessão atual a partir da nuvem via SyncEngine v2 em tempo real
  Future<bool> syncFromCloud() async {
    cancelPendingSave();
    _fileWatcherSub?.cancel();
    _fileWatcherSub = null;
    if (!CloudSyncService.instance.isAuthenticated) return false;

    if (_storageMode == 'local' &&
        dbPath.isNotEmpty &&
        !dbPath.startsWith('cloud://')) {
      _lastLocalDbPath = dbPath;
      _performDiskWrite();
    }

    _storageMode = 'cloud';
    dbPath = 'cloud://${CloudSyncService.instance.userEmail}';
    showWelcomeScreen = false;
    final cfg = _readConfig();
    cfg['storageMode'] = 'cloud';
    cfg['dbPath'] = dbPath;
    if (_lastLocalDbPath.isNotEmpty) {
      cfg['lastLocalDbPath'] = _lastLocalDbPath;
    }
    _writeConfig(cfg);
    _notify();

    SyncEngine.instance.start(
      this,
      triggerInitialSync: false,
      hasValidLocalCache: false,
    );
    final ok = await SyncEngine.instance.syncNow(forceFullPull: true);
    if (ok) {
      ensureDailyLocalBackup();
      saveCloudSessionToConfig();
      _notify();
    }
    return ok;
  }

  /// Envia uma nova base completa (ex: após importar .json ou criar base limpa) para a conta Cloud
  Future<bool> pushLocalToCloud({bool force = false}) async {
    cancelPendingSave();
    if (!CloudSyncService.instance.isAuthenticated) return false;
    final ok = await CloudSyncService.instance.pushDatabase(
      payload: db.toJson(),
      preferences: exportPreferencesMap(),
      force: force,
    );
    if (ok) {
      SyncEngine.instance.onFullDatabaseReplaced(
        db: db,
        prefs: exportPreferencesMap(),
        revision: CloudSyncService.instance.revision,
      );
      saveCloudSessionToConfig();
      _notify();
    }
    return ok;
  }

  /// Exporta o arquivo openmoney.json (faz download direto no navegador quando na Web)
  Future<String?> exportDatabaseFileWithPicker() async {
    final defaultName = 'openmoney-${todayISO()}.json';
    final savePath = await NativeFilePicker.saveFile(
      title: 'Exportar Base de Dados OpenMoney (.json)',
      defaultName: defaultName,
      allowedExtensions: const ['json'],
    );
    if (savePath == null || savePath.isEmpty) return null;
    final prettyJson = exportDatabaseJson(pretty: true);
    File(savePath).writeAsStringSync(prettyJson, flush: true);
    return savePath;
  }

  /// Importa um arquivo openmoney.json escolhido pelo usuário (no navegador Web ou Desktop/Mobile)
  Future<bool> importDatabaseFileWithPicker() async {
    final selectedPath = await NativeFilePicker.pickFile(
      title: 'Importar Base de Dados OpenMoney (.json)',
      allowedExtensions: const ['json'],
    );
    if (selectedPath == null || selectedPath.isEmpty) return false;
    try {
      final raw = await File(selectedPath).readAsString();
      if (raw.trim().isEmpty) return false;

      if (db.txs.isNotEmpty && !kIsWeb) {
        BackupManager.instance.createSafetyBackup(
          appSupportDirPath: _appSupportDirPath,
          reason: 'pre-import',
          databasePath: dbPath.startsWith('cloud://') ? null : dbPath,
          jsonContent: jsonEncode(db.toJson()),
        );
      }
      loadFromJsonString(
        raw,
        virtualPath: kIsWeb
            ? (CloudSyncService.instance.isAuthenticated
                ? 'cloud://${CloudSyncService.instance.userEmail}'
                : 'openmoney.json')
            : selectedPath,
      );
      if (!kIsWeb && dbPath.isNotEmpty) {
        _performDiskWrite();
      }
      if (CloudSyncService.instance.isAuthenticated) {
        await pushLocalToCloud(force: true);
      } else {
        save(immediate: true);
      }
      return true;
    } catch (e) {
      debugPrint('[OpenMoney] Erro ao importar base: $e');
      return false;
    }
  }

  bool get hasConfiguredLocalDatabase {
    final path = _lastLocalDbPath.isNotEmpty ? _lastLocalDbPath : dbPath;
    if (path.isEmpty || path.startsWith('cloud://')) return false;
    if (kIsWeb) return true;
    return File(path).existsSync();
  }

  void disconnectLocalDatabase() {
    cancelPendingSave();
    _stopLocalBackupTimer();
    SyncEngine.instance.stop();
    _fileWatcherSub?.cancel();
    _fileWatcherSub = null;
    db = Database();
    dbPath = '';
    _lastLocalDbPath = '';
    _storageMode = 'local';
    final cfg = _readConfig();
    cfg['dbPath'] = '';
    cfg['lastLocalDbPath'] = '';
    cfg['storageMode'] = 'local';
    _writeConfig(cfg);
    rebuildIndexes();
    showWelcomeScreen = true;
    _notify();
  }

  void disconnectLocalDatabases(List<String> paths) {
    final set = paths.toSet();
    if (set.contains(dbPath)) {
      disconnectLocalDatabase();
    }
    recentFiles.removeWhere((r) => set.contains(r.path));
    final cfg = _readConfig();
    cfg['recentFiles'] = recentFiles.map((r) => r.toJson()).toList();
    _writeConfig(cfg);
    _notify();
  }

  void removeSavedCloudAccount(String userId) {
    final cloud = CloudSyncService.instance;
    final isCurrent = cloud.userId == userId;
    cloud.removeSavedAccount(userId);
    saveCloudSessionToConfig();
    if (isCurrent && storageMode == 'cloud') {
      if (hasConfiguredLocalDatabase) {
        switchToLocalMode();
      } else {
        disconnectLocalDatabase();
      }
    }
    _notify();
  }

  void removeAllSavedCloudAccounts() {
    final cloud = CloudSyncService.instance;
    cloud.removeAllSavedAccounts();
    saveCloudSessionToConfig();
    if (storageMode == 'cloud') {
      if (hasConfiguredLocalDatabase) {
        switchToLocalMode();
      } else {
        disconnectLocalDatabase();
      }
    }
    _notify();
  }

  Future<void> switchToLocalMode({String? path}) async {
    cancelPendingSave();
    SyncEngine.instance.stop();
    _storageMode = 'local';
    final cfg = _readConfig();
    cfg['storageMode'] = 'local';

    String targetPath = path ?? _lastLocalDbPath;
    if (targetPath.isEmpty ||
        targetPath.startsWith('cloud://') ||
        !File(targetPath).existsSync()) {
      final cfgDbPath = (cfg['dbPath'] as String?) ?? '';
      if (cfgDbPath.isNotEmpty &&
          !cfgDbPath.startsWith('cloud://') &&
          File(cfgDbPath).existsSync()) {
        targetPath = cfgDbPath;
      } else {
        targetPath = (cfg['lastLocalDbPath'] as String?) ?? '';
      }
    }

    if (targetPath.isEmpty || !File(targetPath).existsSync()) {
      for (final rf in recentFiles) {
        if (!rf.path.startsWith('cloud://') && File(rf.path).existsSync()) {
          targetPath = rf.path;
          break;
        }
      }
    }

    if (targetPath.isEmpty || !File(targetPath).existsSync()) {
      targetPath = _defaultDbFilePath;
      if (!File(targetPath).existsSync()) {
        // Nenhuma base local existente encontrada: solicita configuração ao usuário
        _writeConfig(cfg);
        dbPath = '';
        _lastLocalDbPath = '';
        db = Database();
        rebuildIndexes();
        showWelcomeScreen = true;
        _notify();
        return;
      }
    }

    _lastLocalDbPath = targetPath;
    dbPath = targetPath;
    cfg['dbPath'] = targetPath;
    cfg['lastLocalDbPath'] = targetPath;
    _writeConfig(cfg);
    showWelcomeScreen = false;

    if (File(targetPath).existsSync()) {
      try {
        final raw = File(targetPath).readAsStringSync();
        db = Database.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        db = Database();
      }
    } else {
      db = Database();
    }

    migrate();
    syncRecs();
    syncCards(settleCardInvoices: _shouldSettleImportedCardInvoicesOnLoad());
    rebuildIndexes();
    if (db.accounts.isNotEmpty) {
      selectedAccountId = db.accounts.first.id;
      if (startupView == 'dashboard') {
        activeModule = NavModule.dashboard;
      }
    }
    _setupFileWatcher(targetPath);
    ensureDailyLocalBackup();
    _startLocalBackupTimer();
    _notify();
  }

  Future<bool> switchToCloudMode({
    String? accountUserId,
    bool preserveMemoryIfNoCache = false,
  }) async {
    cancelPendingSave();
    _stopLocalBackupTimer();
    _fileWatcherSub?.cancel();
    _fileWatcherSub = null;

    // Preserva base local se estávamos em modo local
    if (_storageMode == 'local' &&
        dbPath.isNotEmpty &&
        !dbPath.startsWith('cloud://')) {
      _lastLocalDbPath = dbPath;
      _performDiskWrite();
    }

    _storageMode = 'cloud';
    final cfg = _readConfig();
    cfg['storageMode'] = 'cloud';
    if (_lastLocalDbPath.isNotEmpty) {
      cfg['lastLocalDbPath'] = _lastLocalDbPath;
    }

    final cloud = CloudSyncService.instance;
    if (accountUserId != null && accountUserId.isNotEmpty) {
      final targetAcc = cloud.savedAccounts
          .where((a) => a.userId == accountUserId)
          .firstOrNull;
      if (targetAcc != null) {
        cloud.switchToSavedAccount(targetAcc);
      }
    }

    if (!cloud.isAuthenticated) {
      _writeConfig(cfg);
      _notify();
      return false;
    }

    dbPath = 'cloud://${cloud.userEmail}';
    cfg['dbPath'] = dbPath;
    _writeConfig(cfg);
    showWelcomeScreen = false;

    bool loadedFromCache = false;
    final cachedRaw = webLocalStorageGet('openmoney_web_cache_${cloud.userId}');
    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      try {
        final cached = jsonDecode(cachedRaw);
        if (cached is Map<String, dynamic> &&
            cached['payload'] is Map<String, dynamic>) {
          final candidateDb =
              Database.fromJson(cached['payload'] as Map<String, dynamic>);
          final cachedRev = (cached['revision'] as num?)?.toInt() ?? 0;
          if (_isValidCloudCachePayload(candidateDb, cachedRev)) {
            db = candidateDb;
            if (cached['preferences'] is Map<String, dynamic>) {
              applyPreferencesMap(
                  cached['preferences'] as Map<String, dynamic>);
            }
            loadedFromCache = true;
          } else {
            webLocalStorageRemove('openmoney_web_cache_${cloud.userId}');
          }
        }
      } catch (_) {}
    }

    if (!loadedFromCache && !preserveMemoryIfNoCache) {
      db = Database();
    }

    migrate();
    syncRecs();
    syncCards(settleCardInvoices: _shouldSettleImportedCardInvoicesOnLoad());
    rebuildIndexes();
    if (db.accounts.isNotEmpty) {
      selectedAccountId = db.accounts.first.id;
      if (startupView == 'dashboard') {
        activeModule = NavModule.dashboard;
      }
    }
    if (loadedFromCache && db.txs.isNotEmpty) {
      ensureDailyLocalBackup();
    }
    _notify();

    SyncEngine.instance.start(this, hasValidLocalCache: loadedFromCache);
    return true;
  }

  void _performDiskWrite() {
    if (kIsWeb || dbPath.isEmpty || dbPath.startsWith('cloud://')) return;
    try {
      final targetFile = File(dbPath);
      targetFile.parent.createSync(recursive: true);

      // Trava Anti-Wipe: nunca sobrescreve base populada por vazia sem confirmação explícita
      if (!_allowDestructiveOverwrite &&
          targetFile.existsSync() &&
          targetFile.lengthSync() > 0) {
        try {
          final prevContent = targetFile.readAsStringSync();
          final prevDecoded = jsonDecode(prevContent);
          if (prevDecoded is Map && prevDecoded['txs'] is List) {
            final prevCount = (prevDecoded['txs'] as List).length;
            BackupManager.assertSafeDatabaseMutation(
              existingTxCount: prevCount,
              newTxCount: db.txs.length,
              operation: 'Gravação em Disco ($dbPath)',
              userExplicitlyConfirmed: _allowDestructiveOverwrite,
              onViolation: () {
                BackupManager.instance.createSafetyBackup(
                  appSupportDirPath: _appSupportDirPath,
                  reason: 'blocked-wipe-disk',
                  databasePath: targetFile.path,
                );
              },
            );
          }
        } catch (e) {
          if (e is StateError) {
            debugPrint('[MoneyStore] $e');
            return;
          }
        }
      }

      final encoded = jsonEncode(db.toJson());

      // Gravação direta e síncrona com flush obrigatório
      targetFile.writeAsStringSync(encoded, flush: true);
      _lastSavedModificationDate = targetFile.lastModifiedSync();
      _ensureDailyBackup(targetFile);
    } catch (_) {
      try {
        final f = File(dbPath);
        f.writeAsStringSync(jsonEncode(db.toJson()), flush: true);
        _lastSavedModificationDate = f.lastModifiedSync();
      } catch (_) {}
    }
  }

  String get appSupportDirPath => _appSupportDirPath;

  void _ensureDailyBackup(File dbFile) {
    ensureDailyLocalBackup();
  }

  /// Garante a criação de backups locais periódicos (.zip, 3 a 4 vezes ao dia),
  /// tanto para bases locais em disco quanto para contas online (Cloud Sync v2).
  void ensureDailyLocalBackup({bool force = false}) {
    if (kIsWeb || _appSupportDirPath.isEmpty) return;
    if (db.accounts.isEmpty && db.txs.isEmpty) return;

    final jsonStr = jsonEncode(db.toJson());
    BackupManager.instance.ensureDailyBackup(
      appSupportDirPath: _appSupportDirPath,
      databasePath: dbPath,
      jsonContent: jsonStr,
      force: force,
    );
    if (!dbPath.startsWith('cloud://') && dbPath.isNotEmpty) {
      AuditLogManager.instance.pruneOldLogs(dbPath: dbPath, retentionDays: 30);
    }
  }

  void _startLocalBackupTimer() {
    if (kIsWeb) return;
    _localBackupTimer?.cancel();
    _localBackupTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      if (!isCloudMode &&
          !kIsWeb &&
          !showWelcomeScreen &&
          !showMissingDatabasePrompt) {
        ensureDailyLocalBackup();
      }
    });
  }

  void _stopLocalBackupTimer() {
    _localBackupTimer?.cancel();
    _localBackupTimer = null;
  }

  Future<String?> createManualZipBackup() async {
    if (kIsWeb) return null;
    final jsonStr = jsonEncode(db.toJson());
    return await BackupManager.instance.createTimestampedBackup(
      appSupportDirPath: _appSupportDirPath,
      databasePath: dbPath,
      jsonContent: jsonStr,
      prefix: 'manual',
    );
  }

  Future<String?> createAutomaticPreDeleteBackup() async {
    if (kIsWeb) return null;
    final jsonStr = jsonEncode(db.toJson());
    return await BackupManager.instance.createTimestampedBackup(
      appSupportDirPath: _appSupportDirPath,
      databasePath: dbPath,
      jsonContent: jsonStr,
      prefix: 'backup-pre-exclusao',
    );
  }

  List<BackupFileInfo> availableBackups() {
    return BackupManager.instance.availableBackups(
      appSupportDirPath: _appSupportDirPath,
    );
  }

  void revealBackupsInFinder() {
    BackupManager.instance.revealInFinder(_appSupportDirPath);
  }

  String get logFilePath => AuditLogManager.instance.logFilePathForDatabase(
        dbPath,
        appSupportDirPath: _appSupportDirPath,
      );

  Future<List<AuditLogEntry>> readRecentAuditLogs({int limit = 500}) async {
    return await AuditLogManager.instance.readRecentLogs(
      dbPath: dbPath,
      appSupportDirPath: _appSupportDirPath,
      limit: limit,
    );
  }

  void revealLogFileInFinder() {
    if (kIsWeb || dbPath.isEmpty) return;
    final logPath = logFilePath;
    if (logPath.isEmpty) return;
    final f = File(logPath);
    if (!f.existsSync()) {
      f.writeAsStringSync('');
    }
    if (Platform.isMacOS) {
      Process.run('open', ['-R', logPath]);
    } else if (Platform.isWindows) {
      Process.run('explorer.exe', ['/select,', logPath]);
    } else if (Platform.isLinux) {
      Process.run('xdg-open', [f.parent.path]);
    }
  }

  void openLogFileInEditor() {
    if (kIsWeb || dbPath.isEmpty) return;
    final logPath = logFilePath;
    if (logPath.isEmpty) return;
    final f = File(logPath);
    if (!f.existsSync()) {
      f.writeAsStringSync('');
    }
    if (Platform.isMacOS) {
      Process.run('open', [logPath]);
    } else if (Platform.isWindows) {
      Process.run('cmd.exe', ['/c', 'start', '', logPath]);
    } else if (Platform.isLinux) {
      Process.run('xdg-open', [logPath]);
    }
  }

  Future<bool> restoreDatabaseFromZip(String zipPath) async {
    final loaded = await BackupManager.instance.extractDatabase(zipPath: zipPath);
    if (loaded == null) return false;

    db = loaded;
    migrate();
    syncRecs();
    syncCards(settleCardInvoices: _shouldSettleImportedCardInvoicesOnLoad());
    rebuildIndexes();
    if (db.accounts.isNotEmpty) {
      selectedAccountId = db.accounts.first.id;
      if (startupView == 'dashboard') {
        activeModule = NavModule.dashboard;
      }
    }
    if (isCloudMode) {
      await pushLocalToCloud(force: true);
    } else {
      save(immediate: true);
    }
    ensureDailyLocalBackup(force: true);
    _notify();
    return true;
  }

  // MARK: - Migration & Sync

  bool _shouldSettleImportedCardInvoicesOnLoad() {
    final cardIds = db.accounts
        .where((a) => a.type == kCardType)
        .map((a) => a.id)
        .toSet();
    if (cardIds.isEmpty) return false;
    bool hasInvPay = false;
    bool hasReconciledCardTx = false;
    for (final tx in db.txs) {
      if (tx.xfer != null && tx.xfer!.startsWith('invpay:')) {
        hasInvPay = true;
        break;
      }
      if (cardIds.contains(tx.acc) && tx.auto != true && tx.rec) {
        hasReconciledCardTx = true;
      }
    }
    return !hasInvPay && hasReconciledCardTx;
  }

  void migrate() {
    db.cats.sort(byCatSort);
    for (int i = 0; i < db.accounts.length; i++) {
      if (db.accounts[i].type == kCardType) {
        final fallbackPay = db.accounts
                .where((a) =>
                    a.id != db.accounts[i].id && a.type != kCardType)
                .firstOrNull
                ?.id ??
            db.accounts
                .where((a) => a.id != db.accounts[i].id)
                .firstOrNull
                ?.id ??
            '';
        if (db.accounts[i].card == null) {
          db.accounts[i].card = CardConfig(
            closeDay: 1,
            dueDay: 10,
            pay: fallbackPay,
          );
        } else if (db.accounts[i].card!.pay.isEmpty ||
            !db.accounts.any((a) => a.id == db.accounts[i].card!.pay)) {
          db.accounts[i].card!.pay = fallbackPay;
        }
        db.accounts[i].invoices ??= {};
      }
    }
    for (int i = 0; i < db.txs.length; i++) {
      db.txs[i].createdAt ??= 1000000.0 + i.toDouble();
    }

    if (db.v < 7) {
      // Migra chaves de faturas de cartão de crédito do padrão legado (mês de fechamento)
      // para o padrão oficial de mercado (mês de vencimento da fatura).
      for (int aIdx = 0; aIdx < db.accounts.length; aIdx++) {
        final acc = db.accounts[aIdx];
        if (acc.type != kCardType || acc.card == null) continue;
        final cardCfg = acc.card!;
        if (cardCfg.dueDay > cardCfg.closeDay) continue;

        final cardId = acc.id;
        final newInvoices = <String, InvoiceInfo>{};
        final keyMigrationMap = <String, String>{};

        if (acc.invoices != null) {
          for (final entry in acc.invoices!.entries) {
            final oldK = entry.key;
            final info = entry.value;
            final expectedDueMonth = addMonthsYM(oldK, 1);
            if (info.due.startsWith(expectedDueMonth)) {
              final newK = expectedDueMonth;
              newInvoices[newK] = info;
              keyMigrationMap[oldK] = newK;
            } else {
              newInvoices[oldK] = info;
            }
          }
          acc.invoices = newInvoices;
        }

        if (keyMigrationMap.isNotEmpty) {
          for (int tIdx = 0; tIdx < db.txs.length; tIdx++) {
            final tx = db.txs[tIdx];
            if (tx.acc == cardId && tx.ik != null) {
              final newIk = keyMigrationMap[tx.ik!];
              if (newIk != null) {
                tx.ik = newIk;
              }
            }
            if (tx.auto == true && tx.card == cardId && tx.inv != null) {
              final oldInv = tx.inv!;
              final newInv = keyMigrationMap[oldInv];
              if (newInv != null) {
                tx.inv = newInv;
                tx.xfer = 'inv:$cardId:$newInv';
                tx.memo = 'Fatura ${fmtMonth(newInv)}';
                if (tx.id.startsWith('inv:$cardId:$oldInv:')) {
                  final suffix = tx.id.length >= 2 ? tx.id.substring(tx.id.length - 2) : '';
                  tx.id = 'inv:$cardId:$newInv$suffix';
                }
              }
            }
          }
        }
      }
    }
    sanitizeAndReconcileBudgets();

    // Migra descrições parceladas para manter `payee` limpo usando `pn`/`pt`
    bool migratedInstallmentPayees = false;
    for (int i = 0; i < db.txs.length; i++) {
      final tx = db.txs[i];
      if (tx.auto == true || tx.xfer != null || isPredictionPayee(tx.payee)) {
        continue;
      }
      if (tx.pn != null && tx.pt != null) {
        final cleaned = stripInstallmentFromPayee(tx.payee);
        if (cleaned.isNotEmpty && cleaned != tx.payee) {
          tx.payee = cleaned;
          migratedInstallmentPayees = true;
        }
      } else {
        final parsed = extractInstallmentFromPayee(tx.payee);
        if (parsed != null) {
          final cleaned = stripInstallmentFromPayee(tx.payee);
          if (cleaned.isNotEmpty) {
            tx.pn = parsed.pn;
            tx.pt = parsed.pt;
            tx.payee = cleaned;
            migratedInstallmentPayees = true;
          }
        }
      }
    }
    if (migratedInstallmentPayees) {
      markIndexesDirty();
    }

    db.v = 7;
  }

  void syncRecs() {
    if (db.recs.isEmpty) return;
    final existingIds = db.txs.map((t) => t.id).toSet();
    final newTxs = <Transaction>[];
    final today = todayISO();

    for (int rIdx = 0; rIdx < db.recs.length; rIdx++) {
      if (db.recs[rIdx].nextSeq < 1) db.recs[rIdx].nextSeq = 1;
      final r = db.recs[rIdx];
      final int monthsAhead;
      switch (r.freq) {
        case 'yearly':
        case 'anual':
          monthsAhead = 60;
          break;
        case 'semiannual':
        case 'semestral':
          monthsAhead = 48;
          break;
        case 'quarterly':
        case 'trimestral':
          monthsAhead = 36;
          break;
        case 'bimonthly':
        case 'bimestral':
        case 'monthly':
        case 'mensal':
          monthsAhead = 24;
          break;
        default:
          monthsAhead = 12;
      }

      final h1 = addMonthsDate(today, monthsAhead);
      final h2 = '$_month-31';
      final horizon = h1.compareTo(h2) >= 0 ? h1 : h2;

      while (true) {
        final seq = db.recs[rIdx].nextSeq;
        final d = addFreqDate(r.start, r.freq, seq - 1);
        if (r.end != null && d.compareTo(r.end!) > 0) break;
        if (d.compareTo(horizon) > 0 && seq > 1) break;

        final id = 'rec:${r.id}:$seq';
        final isTransfer = r.peer != null;
        final xid = isTransfer ? 'xrec:${r.id}:$seq' : null;

        if (!existingIds.contains(id)) {
          final curAcc = accById(r.acc);
          final accCur = curAcc?.effectiveCurrency ?? 'BRL';
          final txRateToBrl = accCur == 'BRL' ? null : rateToBrl(accCur);
          final curIsCard = curAcc?.type == kCardType && curAcc?.card != null;
          final curIk = curIsCard ? invKeyFor(curAcc!.card!, d) : null;

          newTxs.add(
            Transaction(
              id: id,
              acc: r.acc,
              peer: r.peer,
              date: d,
              payee: r.payee,
              cat: r.cat,
              memo: r.memo,
              amt: r.amt,
              splits: (!isTransfer && r.isSplit)
                  ? r.splits!.map((s) => s.copyWith()).toList()
                  : null,
              rec: seq == 1 &&
                  _shouldStartReconciled(
                    acc: curAcc,
                    date: d,
                    today: today,
                    txIk: curIk,
                    isTransfer: isTransfer,
                  ),
              xfer: xid,
              ik: curIk,
              recId: r.id,
              recFreq: r.freq,
              recSeq: seq,
              rate: txRateToBrl,
            ),
          );
          existingIds.add(id);
        }

        if (r.peer != null) {
          final peerId = r.peer!;
          final peerTxId = 'rec:${r.id}:$seq:peer';
          if (!existingIds.contains(peerTxId)) {
            final peerAcc = accById(peerId);
            final curAcc = accById(r.acc);
            final accCur = curAcc?.effectiveCurrency ?? 'BRL';
            final peerCur = peerAcc?.effectiveCurrency ?? 'BRL';
            final peerAmt = accCur == peerCur
                ? -r.amt
                : convertCents(
                    -r.amt,
                    fromCurrency: accCur,
                    toCurrency: peerCur,
                    rates: db.rates,
                  );
            final peerRateToBrl =
                peerCur == 'BRL' ? null : rateToBrl(peerCur);
            final peerIsCard =
                peerAcc?.type == kCardType && peerAcc?.card != null;
            final peerIk = peerIsCard ? invKeyFor(peerAcc!.card!, d) : null;

            newTxs.add(
              Transaction(
                id: peerTxId,
                acc: peerId,
                peer: r.acc,
                date: d,
                payee: r.payee,
                cat: 'Transferência: ${curAcc?.name ?? ""}',
                memo: r.memo,
                amt: peerAmt,
                rec: d.compareTo(today) <= 0 && seq == 1,
                xfer: xid,
                ik: peerIk,
                recId: r.id,
                recFreq: r.freq,
                recSeq: seq,
                rate: peerRateToBrl,
              ),
            );
            existingIds.add(peerTxId);
          }
        }

        db.recs[rIdx].nextSeq += 1;
        if (db.recs[rIdx].nextSeq > 5000) break;
      }
    }

    if (newTxs.isNotEmpty) {
      db.txs.addAll(newTxs);
      markIndexesDirty();
    }
  }

  void syncCards({bool settleCardInvoices = false}) {
    final cards = {
      for (final a in db.accounts.where((a) => a.type == kCardType)) a.id: a
    };
    if (cards.isEmpty) {
      db.txs.removeWhere(
        (t) =>
            (t.auto == true && t.card != null) ||
            (t.xfer != null && t.xfer!.startsWith('invpay:')),
      );
      return;
    }

    db.txs.removeWhere((t) {
      final isAutoCard = t.auto == true && t.card != null;
      final isInvPay = t.xfer != null && t.xfer!.startsWith('invpay:');
      if (!isAutoCard && !isInvPay) return false;
      if (t.card != null && !cards.containsKey(t.card)) return true;
      return false;
    });

    final today = todayISO();
    final cardTxIndices = <String, List<int>>{};
    final autoTxMap = <String, int>{};
    final settledKeysByCard = <String, Set<String>>{};

    for (int idx = 0; idx < db.txs.length; idx++) {
      final tx = db.txs[idx];
      if (tx.auto == true) {
        autoTxMap[tx.id] = idx;
        if (tx.card != null && tx.inv != null && tx.rec) {
          settledKeysByCard.putIfAbsent(tx.card!, () => {}).add(tx.inv!);
        }
      } else if (cards.containsKey(tx.acc)) {
        cardTxIndices.putIfAbsent(tx.acc, () => []).add(idx);
      }
    }

    final xidsToRemove = <String>{};
    final newAutoTxs = <Transaction>[];

    for (int aIdx = 0; aIdx < db.accounts.length; aIdx++) {
      if (db.accounts[aIdx].type != kCardType ||
          db.accounts[aIdx].card == null) {
        continue;
      }
      final cardCfg = db.accounts[aIdx].card!;
      final cardId = db.accounts[aIdx].id;
      final cardName = db.accounts[aIdx].name;
      final invoices =
          Map<String, InvoiceInfo>.from(db.accounts[aIdx].invoices ?? {});
      bool invoicesModified = false;

      for (final entry in invoices.entries.toList()) {
        final k = entry.key;
        final inv = entry.value;
        if (inv.manual != true) {
          final d = invDates(cardCfg, k);
          if (d.close != inv.close ||
              d.due != inv.due ||
              cardCfg.pay != inv.pay) {
            invoices[k] = InvoiceInfo(
              close: d.close,
              due: d.due,
              pay: cardCfg.pay,
              manual: inv.manual,
            );
            invoicesModified = true;
          }
        } else if (!db.accounts.any((a) => a.id == inv.pay) &&
            cardCfg.pay.isNotEmpty) {
          invoices[k] = InvoiceInfo(
            close: inv.close,
            due: inv.due,
            pay: cardCfg.pay,
            manual: inv.manual,
          );
          invoicesModified = true;
        }
      }

      final indices = cardTxIndices[cardId] ?? [];
      final sums = <String, int>{};

      for (final tIdx in indices) {
        final ik = db.txs[tIdx].ik ?? invKeyFor(cardCfg, db.txs[tIdx].date);
        if (db.txs[tIdx].ik != ik) {
          db.txs[tIdx].ik = ik;
        }
        if (!invoices.containsKey(ik)) {
          final d = invDates(cardCfg, ik);
          invoices[ik] = InvoiceInfo(
            close: d.close,
            due: d.due,
            pay: cardCfg.pay,
          );
          invoicesModified = true;
        }
        sums[ik] = (sums[ik] ?? 0) + db.txs[tIdx].amt;
      }

      final settledForCard = settledKeysByCard[cardId] ?? const <String>{};
      final allKeys = {...invoices.keys, ...sums.keys};
      for (final k in allKeys) {
        final total = sums[k] ?? 0;
        final autoXid = 'inv:$cardId:$k';
        final payXid = 'invpay:$cardId:$k';
        final inv = invoices[k];
        if (inv == null) continue;
        final payAccExists = db.accounts.any((a) => a.id == inv.pay);

        if (total >= 0 || !payAccExists) {
          xidsToRemove.add(autoXid);
          xidsToRemove.add(payXid);
          continue;
        }

        // Limpa invpay legado se existir para esta fatura
        xidsToRemove.add(payXid);

        final amt = total.abs();
        final payAccName = accById(inv.pay)?.name ?? '';
        final label = 'Pagamento do Cartão "$cardName"';
        final cat = 'Transferência: $cardName';
        final payCat = 'Transferência: $payAccName';
        final isDueOnOrBeforeToday = inv.due.compareTo(today) <= 0;
        final existingPayIdx = autoTxMap['$autoXid:p'];
        final existingCardIdx = autoTxMap['$autoXid:c'];
        final hasOfxSettled = (existingPayIdx != null &&
                db.txs[existingPayIdx].rec &&
                (db.txs[existingPayIdx].fitid?.isNotEmpty ?? false)) ||
            (existingCardIdx != null &&
                db.txs[existingCardIdx].rec &&
                (db.txs[existingCardIdx].fitid?.isNotEmpty ?? false));
        final shouldSettle = (settleCardInvoices || settledForCard.contains(k)) &&
            isDueOnOrBeforeToday;
        final isReconciled = shouldSettle || hasOfxSettled;

        _upsertAutoTxFast(
          autoTxMap: autoTxMap,
          appended: newAutoTxs,
          id: '$autoXid:c',
          acc: cardId,
          peer: inv.pay,
          date: inv.due,
          payee: label,
          cat: payCat,
          amt: amt,
          rec: isReconciled,
          xfer: autoXid,
          card: cardId,
          inv: k,
          ik: k,
        );
        _upsertAutoTxFast(
          autoTxMap: autoTxMap,
          appended: newAutoTxs,
          id: '$autoXid:p',
          acc: inv.pay,
          peer: cardId,
          date: inv.due,
          payee: label,
          cat: cat,
          amt: -amt,
          rec: isReconciled,
          xfer: autoXid,
          card: cardId,
          inv: k,
          ik: null,
        );
      }

      if (invoicesModified) {
        db.accounts[aIdx].invoices = invoices;
      }
    }

    if (xidsToRemove.isNotEmpty) {
      db.txs.removeWhere(
          (t) => t.xfer != null && xidsToRemove.contains(t.xfer!));
      markIndexesDirty();
    }
    if (newAutoTxs.isNotEmpty) {
      db.txs.addAll(newAutoTxs);
      markIndexesDirty();
    }
  }

  void _upsertAutoTxFast({
    required Map<String, int> autoTxMap,
    required List<Transaction> appended,
    required String id,
    required String acc,
    required String peer,
    required String date,
    required String payee,
    required String cat,
    required int amt,
    required String xfer,
    required String card,
    required String inv,
    String? ik,
    bool rec = false,
  }) {
    final idx = autoTxMap[id];
    if (idx != null) {
      final t = db.txs[idx];
      t.acc = acc;
      t.peer = peer;
      t.date = date;
      t.payee = payee;
      t.cat = cat;
      t.amt = amt;
      t.rec = rec;
      t.xfer = xfer;
      t.card = card;
      t.inv = inv;
      t.ik = ik;
      t.auto = true;
    } else {
      final tx = Transaction(
        id: id,
        acc: acc,
        peer: peer,
        date: date,
        payee: payee,
        cat: cat,
        memo: 'Fatura ${fmtMonth(inv)}',
        amt: amt,
        rec: rec,
        xfer: xfer,
        auto: true,
        card: card,
        inv: inv,
        ik: ik,
      );
      appended.add(tx);
      autoTxMap[id] = db.txs.length + appended.length - 1;
    }
  }
}
