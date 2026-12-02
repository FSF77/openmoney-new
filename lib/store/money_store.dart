import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/openmoney_models.dart';
import '../models/prediction_models.dart';
import '../services/audit_log_manager.dart';
import '../services/b3_import_service.dart';
import '../services/backup_manager.dart';
import '../services/cash_flow_engine.dart';
import '../services/cloud_sync_service.dart';
import '../services/currency_rate_service.dart';
import '../services/importers_exporters.dart';
import '../services/investment_engine.dart';
import '../services/investment_quote_service.dart';
import '../services/native_file_picker.dart';
import '../services/ofx_reconciliation_service.dart';
import '../services/platform_io.dart';
import '../services/sync_engine.dart';
import '../services/update_service.dart';
import '../ui/theme/liquid_glass.dart';

enum NavModule {
  dashboard,
  account,
  investments,
  transactions,
  cashFlow,
  reports,
  charts,
  budget,
  categories,
  payees,
  tags,
  search,
  agenda,
  dueBills,
  installments,
  predictions,
  settings,
}

enum BatchTagMode {
  add,
  replace,
  remove,
}

enum BatchAmountSignMode {
  keepOriginal,
  expense,
  income,
}

class BatchTransactionEditPayload {
  final bool applyPayee;
  final String payee;

  final bool applyCategory;
  final String category;

  final bool applyTags;
  final BatchTagMode tagMode;
  final List<String> tags;

  final bool applyMemo;
  final String memo;

  final bool applyAmount;
  final int absAmountCents;
  final BatchAmountSignMode amountSignMode;

  final bool applyDate;
  final String date;

  final bool applyAccount;
  final String accountId;

  final bool applyReconciled;
  final bool reconciled;

  const BatchTransactionEditPayload({
    this.applyPayee = false,
    this.payee = '',
    this.applyCategory = false,
    this.category = '',
    this.applyTags = false,
    this.tagMode = BatchTagMode.add,
    this.tags = const [],
    this.applyMemo = false,
    this.memo = '',
    this.applyAmount = false,
    this.absAmountCents = 0,
    this.amountSignMode = BatchAmountSignMode.keepOriginal,
    this.applyDate = false,
    this.date = '',
    this.applyAccount = false,
    this.accountId = '',
    this.applyReconciled = false,
    this.reconciled = false,
  });

  bool get hasAnyChange =>
      applyPayee ||
      applyCategory ||
      applyTags ||
      applyMemo ||
      applyAmount ||
      applyDate ||
      applyAccount ||
      applyReconciled;
}

class TransferRateSuggestion {
  final double rateToBrl;
  final String date;
  final String peerAccountName;
  final bool isInbound;

  const TransferRateSuggestion({
    required this.rateToBrl,
    required this.date,
    required this.peerAccountName,
    required this.isInbound,
  });
}

enum ScopeChoice {
  only,
  forward,
  all,
  cancel,
}

class AccountMonthData {
  final int openingReal;
  final int openingPred;
  final List<Transaction> transactions;

  const AccountMonthData({
    required this.openingReal,
    required this.openingPred,
    required this.transactions,
  });
}

class BatchDeletePreview {
  final int count;
  final int incomeCents;
  final int expenseCents;
  final int netCents;
  final int affectedAccountsCount;

  const BatchDeletePreview({
    required this.count,
    required this.incomeCents,
    required this.expenseCents,
    required this.netCents,
    required this.affectedAccountsCount,
  });
}

class _PayeeCacheEntry {
  String name;
  String cat;
  bool isExpense;
  int count;
  String lastDate;
  String accId;

  _PayeeCacheEntry({
    required this.name,
    required this.cat,
    required this.isExpense,
    required this.count,
    required this.lastDate,
    this.accId = '',
  });
}

class MoneyStore extends ChangeNotifier {
  Database db = Database();
  String dbPath = '';
  String _storageMode = 'local';
  String get storageMode {
    if (isCloudMode) return 'cloud';
    return _storageMode;
  }
  bool get isCloudMode {
    if (showWelcomeScreen) return false;
    final cloud = CloudSyncService.instance;
    if (!cloud.isAuthenticated) return false;
    if (kIsWeb) return !cloud.isWebOfflineGuestMode;
    return _storageMode == 'cloud' || dbPath.startsWith('cloud://');
  }

  bool _isValidCloudCachePayload(Database candidateDb, int cachedRev) {
    final effectiveRev = cachedRev > CloudSyncService.instance.revision
        ? cachedRev
        : CloudSyncService.instance.revision;
    final isBlankDefault = candidateDb.txs.isEmpty &&
        candidateDb.accounts.length <= 1 &&
        (candidateDb.accounts.isEmpty ||
            (candidateDb.accounts.first.id == 'a1' &&
                candidateDb.accounts.first.opening == 0));
    if (isBlankDefault && effectiveRev > 1) {
      return false;
    }
    return true;
  }
  String _lastLocalDbPath = '';
  String get lastLocalDbPath => _lastLocalDbPath;
  bool _allowDestructiveOverwrite = false;

  NavModule activeModule = NavModule.account;
  String selectedAccountId = 'a1';
  String _lastUsedAccountId = '';
  String get lastUsedAccountId {
    if (_lastUsedAccountId.isNotEmpty && accById(_lastUsedAccountId)?.isInactive == false) {
      return _lastUsedAccountId;
    }
    if (selectedAccountId.isNotEmpty && accById(selectedAccountId)?.isInactive == false) {
      return selectedAccountId;
    }
    return activeAccounts.firstOrNull?.id ?? db.accounts.firstOrNull?.id ?? 'a1';
  }

  void setLastUsedAccount(String accId) {
    _lastUsedAccountId = accId;
    final cfg = _readConfig();
    cfg['lastUsedAccountId'] = accId;
    _writeConfig(cfg);
    notifyListeners();
  }

  String get baseCurrency => db.effectiveBaseCurrency;

  void setBaseCurrency(String code) {
    final normalized = code.trim().toUpperCase();
    if (normalized.isEmpty || normalized == db.baseCurrency) return;
    db.baseCurrency = normalized;
    markIndexesDirty();
    save();
    checkAndRefreshRatesDaily();
  }

  double rateToBase(String fromCurrency) {
    return exchangeRateBetween(
      fromCurrency: fromCurrency,
      toCurrency: baseCurrency,
      rates: db.rates,
    );
  }

  double rateToBrl(String fromCurrency) {
    return exchangeRateBetween(
      fromCurrency: fromCurrency,
      toCurrency: 'BRL',
      rates: db.rates,
    );
  }

  int convertToBase(int cents, String fromCurrency, {double? txRateToBrl}) {
    final from = fromCurrency.trim().toUpperCase();
    final base = baseCurrency;
    if (from == base) return cents;
    if (txRateToBrl != null && txRateToBrl > 0) {
      if (base == 'BRL') return (cents * txRateToBrl).round();
      final baseRateToBrl = rateToBrl(base);
      if (baseRateToBrl > 0) {
        return (cents * (txRateToBrl / baseRateToBrl)).round();
      }
    }
    return convertCents(
      cents,
      fromCurrency: from,
      toCurrency: base,
      rates: db.rates,
    );
  }

  CurrencyRateInfo? rateInfoFor(String currencyCode) {
    return db.rates[currencyCode.trim().toUpperCase()];
  }

  /// Retorna a taxa efetiva `accCurrency -> BRL` da transferência entre moedas mais
  /// recente nessa conta (priorizando transferências até [onOrBeforeDate] e de entrada/compra).
  TransferRateSuggestion? lastTransferRateForAccount(
    String accId, {
    String? onOrBeforeDate,
  }) {
    final acc = accById(accId);
    if (acc == null) return null;
    final accCur = acc.effectiveCurrency;
    if (accCur == 'BRL') return null;

    final cutoff = (onOrBeforeDate ?? '').trim();
    final xferPeers = <String, List<Transaction>>{};
    final candidates = <Transaction>[];

    for (final t in db.txs) {
      final x = t.xfer;
      if (x != null && x.isNotEmpty) {
        xferPeers.putIfAbsent(x, () => []).add(t);
      }
      if (t.acc == accId && x != null && x.isNotEmpty && t.peer != null) {
        if (cutoff.isNotEmpty && t.date.compareTo(cutoff) > 0) continue;
        final peerAcc = accById(t.peer!);
        if (peerAcc != null && peerAcc.effectiveCurrency != accCur) {
          candidates.add(t);
        }
      }
    }

    if (candidates.isEmpty) return null;

    candidates.sort((a, b) {
      final dc = b.date.compareTo(a.date);
      if (dc != 0) return dc;
      final aIn = a.amt > 0 ? 1 : 0;
      final bIn = b.amt > 0 ? 1 : 0;
      if (aIn != bIn) return bIn.compareTo(aIn);
      return (b.createdAt ?? 0).compareTo(a.createdAt ?? 0);
    });

    for (final t in candidates) {
      final peerAcc = accById(t.peer ?? '');
      if (peerAcc == null) continue;
      final peerCur = peerAcc.effectiveCurrency;
      double? resolved;
      if (t.rate != null && t.rate! > 0) {
        resolved = t.rate!;
      } else if (t.amt != 0) {
        final peers = xferPeers[t.xfer!] ?? const [];
        Transaction? peerTx;
        for (final p in peers) {
          if (p.id != t.id) {
            peerTx = p;
            break;
          }
        }
        if (peerTx != null && peerTx.amt != 0) {
          if (peerCur == 'BRL') {
            resolved = peerTx.amt.abs() / t.amt.abs();
          } else if (peerTx.rate != null && peerTx.rate! > 0) {
            resolved = (peerTx.amt.abs() * peerTx.rate!) / t.amt.abs();
          }
        }
      }
      if (resolved != null && resolved > 0 && !resolved.isNaN) {
        return TransferRateSuggestion(
          rateToBrl: resolved,
          date: t.date,
          peerAccountName: peerAcc.name,
          isInbound: t.amt > 0,
        );
      }
    }
    return null;
  }

  /// Resolve a melhor taxa padrão `currency -> BRL` de forma síncrona:
  /// para datas passadas prioriza a última transferência cambial até a data,
  /// depois o cache histórico (BCB/AwesomeAPI), e por fim a cotação vigente.
  double resolveDefaultRateToBrl(String accId, String dateIso) {
    final cur = accById(accId)?.effectiveCurrency ?? 'BRL';
    if (cur == 'BRL') return 1.0;
    final trimmedDate = dateIso.trim();
    if (trimmedDate.isNotEmpty && trimmedDate.compareTo(todayISO()) < 0) {
      final xfer = lastTransferRateForAccount(accId, onOrBeforeDate: trimmedDate);
      if (xfer != null && xfer.rateToBrl > 0) {
        return xfer.rateToBrl;
      }
      final cached = CurrencyRateService.cachedHistoricalRate(cur, trimmedDate);
      if (cached != null && cached.rateToBrl > 0) {
        return cached.rateToBrl;
      }
    }
    return rateToBrl(cur);
  }

  bool _isPastForeignNonTransfer(Transaction t, String today) {
    if (t.xfer != null || t.peer != null) return false;
    if (t.date.compareTo(today) >= 0) return false;
    final cur = accById(t.acc)?.effectiveCurrency ?? 'BRL';
    return cur != 'BRL' && cur != baseCurrency;
  }

  int countPastForeignTransactionsForRateSync() {
    final today = todayISO();
    int count = 0;
    for (final t in db.txs) {
      if (_isPastForeignNonTransfer(t, today)) count++;
    }
    return count;
  }

  /// Recalcula a taxa histórica (`rate`) dos lançamentos passados não-transferência
  /// em contas de moeda estrangeira usando: 1) última transferência cambial <= data,
  /// ou 2) consulta histórica BCB PTAX / AwesomeAPI pela data do lançamento.
  Future<({int totalScanned, int updated, int fromTransfer, int fromApi})>
      recalculatePastTransactionRates() async {
    final today = todayISO();
    final targets =
        db.txs.where((t) => _isPastForeignNonTransfer(t, today)).toList();
    if (targets.isEmpty) {
      return (totalScanned: 0, updated: 0, fromTransfer: 0, fromApi: 0);
    }

    // Pré-busca em paralelo (dedupado por moeda + data) somente para os que não possuem transferência prévia
    final apiKeysNeeded = <({String cur, String date})>{};
    final transferRatesByTxId = <String, double>{};
    for (final t in targets) {
      final xfer = lastTransferRateForAccount(t.acc, onOrBeforeDate: t.date);
      if (xfer != null && xfer.rateToBrl > 0) {
        transferRatesByTxId[t.id] = xfer.rateToBrl;
      } else {
        final cur = accById(t.acc)?.effectiveCurrency ?? 'BRL';
        apiKeysNeeded.add((cur: cur, date: t.date));
      }
    }

    final apiRatesByKey = <String, double>{};
    for (final item in apiKeysNeeded) {
      final res = await CurrencyRateService.fetchHistoricalRateToBrl(
        item.cur,
        item.date,
      );
      if (res != null && res.rateToBrl > 0) {
        apiRatesByKey['${item.cur}|${item.date}'] = res.rateToBrl;
      }
    }

    int updated = 0;
    int fromTransfer = 0;
    int fromApi = 0;
    for (final t in targets) {
      final txTransferRate = transferRatesByTxId[t.id];
      if (txTransferRate != null) {
        if ((t.rate == null) || (t.rate! - txTransferRate).abs() > 0.00005) {
          t.rate = txTransferRate;
          updated++;
        }
        fromTransfer++;
      } else {
        final cur = accById(t.acc)?.effectiveCurrency ?? 'BRL';
        final apiRate = apiRatesByKey['$cur|${t.date}'];
        if (apiRate != null && apiRate > 0) {
          if ((t.rate == null) || (t.rate! - apiRate).abs() > 0.00005) {
            t.rate = apiRate;
            updated++;
          }
          fromApi++;
        }
      }
    }

    if (updated > 0) {
      markIndexesDirty();
      save(immediate: true);
      AuditLogManager.instance.logAsync(
        dbPath: dbPath,
        action: AuditAction.update,
        entity: AuditEntity.transaction,
        summary:
            'Cotações históricas recalculadas em $updated lançamento(s) ($fromTransfer via transferência, $fromApi via BCB/API)',
      );
      notifyListeners();
    }

    return (
      totalScanned: targets.length,
      updated: updated,
      fromTransfer: fromTransfer,
      fromApi: fromApi,
    );
  }

  void updateCurrencyRate(String currencyCode, double rateToBrlValue,
      {bool manual = true}) {
    final code = currencyCode.trim().toUpperCase();
    if (code == 'BRL' || rateToBrlValue <= 0) return;
    db.rates[code] = CurrencyRateInfo(
      rate: rateToBrlValue,
      manual: manual,
      updatedAt: DateTime.now().toIso8601String(),
      source: manual ? 'Manual' : 'AwesomeAPI',
    );
    markIndexesDirty();
    save();
  }

  void setCurrencyRateAuto(String currencyCode) {
    final code = currencyCode.trim().toUpperCase();
    final existing = db.rates[code];
    if (existing != null) {
      db.rates[code] = existing.copyWith(manual: false, source: 'AwesomeAPI');
    }
    refreshOnlineRates(force: true);
  }

  bool _isRefreshingRates = false;
  bool get isRefreshingRates => _isRefreshingRates;

  Future<void> checkAndRefreshRatesDaily() async {
    if (!CurrencyRateService.shouldRefreshOnline(db)) return;
    await refreshOnlineRates(force: false);
  }

  Future<bool> refreshOnlineRates({bool force = false}) async {
    if (_isRefreshingRates) return false;
    _isRefreshingRates = true;
    notifyListeners();
    try {
      final fetched = await CurrencyRateService.fetchOnlineRates(force: force);
      if (fetched == null || fetched.isEmpty) return false;
      bool changed = false;
      fetched.forEach((code, info) {
        final existing = db.rates[code];
        if (existing != null && existing.manual) {
          return;
        }
        db.rates[code] = info;
        changed = true;
      });
      if (changed) {
        markIndexesDirty();
        save();
      }
      return changed;
    } finally {
      _isRefreshingRates = false;
      notifyListeners();
    }
  }
  int reminderDaysAhead = 3;
  bool isDarkMode = true;
  bool requireBiometricUnlock = false;
  static const List<double> kFontScales = [0.90, 1.00, 1.15, 1.30, 1.45];
  double fontScaleDesktop = 1.0;
  double fontScaleMobile = 1.0;

  bool get isMobilePlatform {
    if (kIsWeb) {
      return defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android;
    }
    return Platform.isIOS || Platform.isAndroid;
  }

  double get fontScale => isMobilePlatform ? fontScaleMobile : fontScaleDesktop;
  set fontScale(double val) {
    if (isMobilePlatform) {
      fontScaleMobile = val;
    } else {
      fontScaleDesktop = val;
    }
  }
  bool isSidebarVisible = true;
  String accentColorKey = 'sky';
  bool isFlatClean = false;
  String uiDensityMode = 'compact'; // 'compact' | 'comfortable'
  String sidebarMode = 'expanded'; // 'expanded' | 'miniRail' | 'hidden'
  String startupView = 'lastAccount'; // 'dashboard' | 'lastAccount'
  String ledgerViewMode = 'list'; // 'list' | 'table'
  List<String> agendaFilters = ['bills', 'income'];
  void setAgendaFilters(List<String> filters) {
    agendaFilters = List<String>.from(filters);
    final cfg = _readConfig();
    cfg['agendaFilters'] = agendaFilters;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }
  /// Preferências do Dashboard de Gráficos (período, contas, metas).
  Map<String, dynamic> chartsPrefs = <String, dynamic>{};
  bool sortAscendingDate = true;
  bool dashboardAccountsShowActive = true;
  bool dashboardAccountsShowZeroBalance = true;
  bool dashboardInvestmentsShowZeroBalance = true;
  String investDividendCategory = 'Investimentos (+) › Dividendos';
  String investIrCategory = 'Investimentos (-) › IR';
  bool dashboardCardsShowZeroBalance = true;
  List<String> dashboardWidgetsOrder = [
    'patrimony',
    'aiInsights',
    'accounts',
    'investments',
    'dueBills',
    'receivables',
    'cards',
    'categories',
    'quickActions',
  ];
  Map<String, bool> dashboardWidgets = {
    'patrimony': true,
    'aiInsights': true,
    'accounts': true,
    'investments': true,
    'dueBills': true,
    'receivables': true,
    'cards': true,
    'categories': true,
    'quickActions': true,
  };
  bool isGeminiAiEnabled = false;
  bool get isAiAssistantEnabled => isGeminiAiEnabled;
  String geminiApiKey = '';
  String openrouterApiKey = '';
  String claudeApiKey = '';
  String openaiApiKey = '';
  String aiProvider = 'openrouter'; // 'openrouter' | 'gemini' | 'claude' | 'openai' | 'apple' | 'bridge'
  String aiConsumptionMode = 'cloudManaged'; // 'byok' | 'cloudManaged' | 'promptBridge'
  String aiPreferredModel = '';
  bool isAiAssistantPanelOpen = false;
  String? pendingAiInitialPrompt;
  String? pendingAiFocusAccountId;
  String? pendingAiFocusCategory;
  bool sidebarShowFavorites = true;
  bool sidebarShowActiveAccounts = true;
  bool sidebarShowInactiveAccounts = false;
  bool sidebarShowPlanning = true;
  bool sidebarShowModules = false;
  bool hidePatrimonyBalance = false;
  bool hideAccountsBalance = false;
  bool hideInvestmentsBalance = false;
  bool hideCardsBalance = false;
  bool showInlineTransactionEntry = true;
  bool payeeSuggestionIncludeAccount = false;
  int payeeSuggestionLookbackDays = 90;
  bool showMissingDatabasePrompt = false;
  bool showWelcomeScreen = false;
  String missingDatabasePath = '';
  List<RecentFileItem> recentFiles = [];
  ImportSummary? lastImportSummary;
  PredictionsAdjustResult? lastPredictionsResult;
  String? highlightedTxId;
  String _month = todayISO().substring(0, 7);

  String get month => _month;
  set month(String value) {
    if (_month != value) {
      _month = value;
      syncRecs();
      rebuildPredictedBalances();
      notifyListeners();
    }
  }

  void navigateTo(NavModule module, {String? accountId}) {
    activeModule = module;
    if (accountId != null) {
      selectedAccountId = accountId;
      if (module == NavModule.account) {
        final acc = accById(accountId);
        if (acc != null) {
          if (acc.type == kCardType && acc.card != null) {
            final targetIk = defaultInvoiceForAccount(acc);
            if (_month != targetIk) {
              _month = targetIk;
              syncRecs();
              rebuildPredictedBalances();
            }
          } else {
            final curMonth = todayISO().substring(0, 7);
            if (_month != curMonth) {
              _month = curMonth;
              syncRecs();
              rebuildPredictedBalances();
            }
          }
        }
      }
    }
    notifyListeners();
  }

  String get databaseDisplayName {
    if (dbPath.isEmpty) return 'openmoney.json';
    final norm = dbPath.replaceAll('\\', '/');
    final parts = norm.split('/');
    final name = parts.isNotEmpty ? parts.last : '';
    return name.isEmpty ? 'openmoney.json' : name;
  }

  String get windowTitle => 'OpenMoney — $databaseDisplayName';

  // Fast In-Memory Indexing for 30k+ Transactions
  final Map<String, ({int real, int pred})> _cachedBalances = {};
  int _cachedTotalReal = 0;
  int _cachedTotalPred = 0;
  Map<String, List<Transaction>> _cachedTxsByAccount = {};
  Map<String, List<Transaction>> _cachedTxsByMonth = {};
  Map<String, _PayeeCacheEntry> _cachedPayeeSuggestions = {};
  List<String> _cachedAllPayees = [];
  Map<String, int> _cachedPayeeTxCounts = {};
  Map<String, int> _cachedExpensePayeeTxCounts = {};
  Map<String, int> _cachedIncomePayeeTxCounts = {};
  Map<String, String> _cachedPayeeNorm = {};
  Map<String, CategoryItem> _cachedCatsByPath = {};
  bool _indexesDirty = true;

  Timer? _debounceSaveTimer;
  Timer? _localBackupTimer;
  StreamSubscription<FileSystemEvent>? _fileWatcherSub;
  DateTime? _lastSavedModificationDate;
  late final String _appSupportDirPath;
  late final String _configFilePath;
  late final String _defaultDbFilePath;

  MoneyStore({
    bool autoBoot = true,
    @visibleForTesting String? appSupportDirOverride,
  }) {
    _initPaths(appSupportDirOverride: appSupportDirOverride);
    if (autoBoot) {
      boot();
    }
  }

  void _initPaths({String? appSupportDirOverride}) {
    if (kIsWeb) {
      _appSupportDirPath = '';
      _configFilePath = '';
      _defaultDbFilePath = 'openmoney.json';
      return;
    }
    final sep = Platform.pathSeparator;
    if (appSupportDirOverride != null && appSupportDirOverride.isNotEmpty) {
      _appSupportDirPath = appSupportDirOverride;
      _configFilePath = '$_appSupportDirPath${sep}config.json';
      _defaultDbFilePath = '$_appSupportDirPath${sep}openmoney.json';
      return;
    }
    // Salvaguarda: em ambiente de testes automatizados (flutter test), nunca utilizar o Application Support real do usuário!
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      final testDir = '${Directory.systemTemp.path}${sep}OpenMoney_Test_Support';
      _appSupportDirPath = testDir;
      _configFilePath = '$_appSupportDirPath${sep}config.json';
      _defaultDbFilePath = '$_appSupportDirPath${sep}openmoney.json';
      return;
    }
    String baseDir;
    if (Platform.isWindows) {
      baseDir = Platform.environment['APPDATA'] ??
          '${Platform.environment['USERPROFILE'] ?? '.'}${sep}AppData${sep}Roaming';
    } else if (Platform.isMacOS) {
      final home = Platform.environment['HOME'] ?? '.';
      baseDir = '$home/Library/Application Support';
    } else if (Platform.isIOS) {
      final home = Platform.environment['HOME'] ?? '.';
      baseDir = '$home/Documents';
    } else {
      final home = Platform.environment['HOME'] ?? '.';
      baseDir = '$home/.local/share';
    }
    _appSupportDirPath = '$baseDir${sep}OpenMoneyNew';
    _configFilePath = '$_appSupportDirPath${sep}config.json';
    _defaultDbFilePath = '$_appSupportDirPath${sep}openmoney.json';
  }

  String defaultCloudOrDocumentsDir() {
    if (kIsWeb) return '';
    final sep = Platform.pathSeparator;
    if (Platform.isMacOS) {
      final home = Platform.environment['HOME'] ?? '';
      final icloud = '$home/Library/Mobile Documents/com~apple~CloudDocs';
      if (Directory(icloud).existsSync()) return icloud;
      return '$home/Documents';
    } else if (Platform.isWindows) {
      final oneDrive = Platform.environment['OneDrive'] ??
          Platform.environment['OneDriveConsumer'];
      if (oneDrive != null &&
          oneDrive.isNotEmpty &&
          Directory(oneDrive).existsSync()) {
        return oneDrive;
      }
      final userProfile = Platform.environment['USERPROFILE'] ?? '.';
      return '$userProfile${sep}Documents';
    }
    return _appSupportDirPath;
  }

  Map<String, dynamic> _readConfig() {
    if (kIsWeb) {
      final raw = webLocalStorageGet('openmoney_web_config');
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) return decoded;
          if (decoded is Map) return Map<String, dynamic>.from(decoded);
        } catch (_) {}
      }
      return {};
    }
    if (_configFilePath.isEmpty) return {};
    try {
      final f = File(_configFilePath);
      if (!f.existsSync()) return {};
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {};
  }

  void _writeConfig(Map<String, dynamic> cfg) {
    if (kIsWeb) {
      webLocalStorageSet('openmoney_web_config', jsonEncode(cfg));
      return;
    }
    if (_configFilePath.isEmpty) return;
    try {
      Directory(_appSupportDirPath).createSync(recursive: true);
      File(_configFilePath).writeAsStringSync(jsonEncode(cfg), flush: true);
    } catch (_) {}
  }

  Map<String, dynamic> exportPreferencesMap() {
    return <String, dynamic>{
      'reminderDaysAhead': reminderDaysAhead,
      'isDarkMode': isDarkMode,
      'isSidebarVisible': isSidebarVisible,
      'accentColorKey': accentColorKey,
      'isFlatClean': isFlatClean,
      'uiDensityMode': uiDensityMode,
      'sidebarMode': sidebarMode,
      'startupView': startupView,
      'ledgerViewMode': ledgerViewMode,
      'agendaFilters': List<String>.from(agendaFilters),
      'chartsPrefs': Map<String, dynamic>.from(chartsPrefs),
      'sortAscendingDate': sortAscendingDate,
      'dashboardAccountsShowActive': dashboardAccountsShowActive,
      'dashboardAccountsShowZeroBalance': dashboardAccountsShowZeroBalance,
      'dashboardInvestmentsShowZeroBalance': dashboardInvestmentsShowZeroBalance,
      'investDividendCategory': investDividendCategory,
      'investIrCategory': investIrCategory,
      'dashboardCardsShowZeroBalance': dashboardCardsShowZeroBalance,
      'dashboardWidgetsOrder': List<String>.from(dashboardWidgetsOrder),
      'dashboardWidgets': Map<String, bool>.from(dashboardWidgets),
      'sidebarShowFavorites': sidebarShowFavorites,
      'sidebarShowActiveAccounts': sidebarShowActiveAccounts,
      'sidebarShowInactiveAccounts': sidebarShowInactiveAccounts,
      'sidebarShowPlanning': sidebarShowPlanning,
      'sidebarShowModules': sidebarShowModules,
      'hidePatrimonyBalance': hidePatrimonyBalance,
      'hideAccountsBalance': hideAccountsBalance,
      'hideInvestmentsBalance': hideInvestmentsBalance,
      'hideCardsBalance': hideCardsBalance,
      'showInlineTransactionEntry': showInlineTransactionEntry,
      'payeeSuggestionIncludeAccount': payeeSuggestionIncludeAccount,
      'payeeSuggestionLookbackDays': payeeSuggestionLookbackDays,
      'lastUsedAccountId': _lastUsedAccountId,
      'aiProvider': aiProvider,
      'aiConsumptionMode': aiConsumptionMode,
      'aiPreferredModel': aiPreferredModel,
      'isGeminiAiEnabled': isGeminiAiEnabled,
      'requireBiometricUnlock': requireBiometricUnlock,
    };
  }

  void applyPreferencesMap(Map<String, dynamic> cfg) {
    if (cfg['requireBiometricUnlock'] is bool) {
      requireBiometricUnlock = cfg['requireBiometricUnlock'] as bool;
    }
    if (cfg['reminderDaysAhead'] is num) {
      reminderDaysAhead =
          (cfg['reminderDaysAhead'] as num).toInt().clamp(1, 60);
    }
    if (cfg['isDarkMode'] is bool) {
      isDarkMode = cfg['isDarkMode'] as bool;
    }
    if (cfg['accentColorKey'] is String) {
      accentColorKey = cfg['accentColorKey'] as String;
    }
    OpenMoneyColors.activeAccentKey = accentColorKey;
    if (cfg['isFlatClean'] is bool) {
      isFlatClean = cfg['isFlatClean'] as bool;
    }
    OpenMoneyColors.activeIsFlatClean = isFlatClean;
    if (cfg['chartsPrefs'] is Map) {
      chartsPrefs = Map<String, dynamic>.from(cfg['chartsPrefs'] as Map);
    }
    if (cfg['uiDensityMode'] is String) {
      uiDensityMode = cfg['uiDensityMode'] as String;
    }
    if (cfg['sidebarMode'] is String) {
      sidebarMode = cfg['sidebarMode'] as String;
    }
    if (cfg['startupView'] is String) {
      startupView = cfg['startupView'] as String;
    }
    if (cfg['ledgerViewMode'] is String) {
      ledgerViewMode = cfg['ledgerViewMode'] as String;
    }
    if (cfg['agendaFilters'] is List) {
      final list = (cfg['agendaFilters'] as List).map((e) => e.toString()).toList();
      if (list.isNotEmpty) agendaFilters = list;
    }
    if (cfg['sortAscendingDate'] is bool) {
      sortAscendingDate = cfg['sortAscendingDate'] as bool;
    }
    if (cfg['dashboardAccountsShowActive'] is bool) {
      dashboardAccountsShowActive = cfg['dashboardAccountsShowActive'] as bool;
    }
    if (cfg['dashboardAccountsShowZeroBalance'] is bool) {
      dashboardAccountsShowZeroBalance =
          cfg['dashboardAccountsShowZeroBalance'] as bool;
    }
    if (cfg['dashboardInvestmentsShowZeroBalance'] is bool) {
      dashboardInvestmentsShowZeroBalance =
          cfg['dashboardInvestmentsShowZeroBalance'] as bool;
    }
    if (cfg['investDividendCategory'] is String &&
        (cfg['investDividendCategory'] as String).trim().isNotEmpty) {
      investDividendCategory =
          (cfg['investDividendCategory'] as String).trim();
    }
    if (cfg['investIrCategory'] is String &&
        (cfg['investIrCategory'] as String).trim().isNotEmpty) {
      investIrCategory = (cfg['investIrCategory'] as String).trim();
    }
    if (cfg['dashboardCardsShowZeroBalance'] is bool) {
      dashboardCardsShowZeroBalance =
          cfg['dashboardCardsShowZeroBalance'] as bool;
    }
    if (cfg['dashboardWidgetsOrder'] is List) {
      final list = (cfg['dashboardWidgetsOrder'] as List)
          .map((e) => e.toString())
          .where((e) => e != 'budget')
          .toList();
      if (list.isNotEmpty) {
        dashboardWidgetsOrder = list;
        for (final k in [
          'patrimony',
          'aiInsights',
          'accounts',
          'investments',
          'dueBills',
          'receivables',
          'cards',
          'categories',
          'quickActions'
        ]) {
          if (!dashboardWidgetsOrder.contains(k)) {
            final patIdx = dashboardWidgetsOrder.indexOf('patrimony');
            final accIdx = dashboardWidgetsOrder.indexOf('accounts');
            final dueIdx = dashboardWidgetsOrder.indexOf('dueBills');
            if (k == 'aiInsights' && patIdx != -1) {
              dashboardWidgetsOrder.insert(patIdx + 1, k);
            } else if (k == 'investments' && accIdx != -1) {
              dashboardWidgetsOrder.insert(accIdx + 1, k);
            } else if (k == 'receivables' && dueIdx != -1) {
              dashboardWidgetsOrder.insert(dueIdx + 1, k);
            } else {
              dashboardWidgetsOrder.add(k);
            }
          }
        }
      }
    }
    if (cfg['dashboardWidgets'] is Map) {
      final map = Map<String, dynamic>.from(cfg['dashboardWidgets'] as Map);
      map.forEach((k, v) {
        if (v is bool) dashboardWidgets[k] = v;
      });
    }
    if (cfg['fontScaleDesktop'] is num) {
      final s = (cfg['fontScaleDesktop'] as num).toDouble();
      if (s >= 0.80 && s <= 1.80) {
        fontScaleDesktop = s;
      }
    } else if (cfg['fontScale'] is num && !isMobilePlatform) {
      final s = (cfg['fontScale'] as num).toDouble();
      if (s >= 0.80 && s <= 1.80) {
        fontScaleDesktop = s;
      }
    }
    if (cfg['fontScaleMobile'] is num) {
      final s = (cfg['fontScaleMobile'] as num).toDouble();
      if (s >= 0.80 && s <= 1.80) {
        fontScaleMobile = s;
      }
    } else if (cfg['fontScale'] is num && isMobilePlatform) {
      final s = (cfg['fontScale'] as num).toDouble();
      if (s >= 0.80 && s <= 1.80) {
        fontScaleMobile = s;
      }
    }
    if (cfg['isGeminiAiEnabled'] is bool) {
      isGeminiAiEnabled = cfg['isGeminiAiEnabled'] as bool;
    }
    if (cfg['geminiApiKey'] is String) {
      geminiApiKey = cfg['geminiApiKey'] as String;
    }
    if (cfg['openrouterApiKey'] is String) {
      openrouterApiKey = cfg['openrouterApiKey'] as String;
    }
    if (cfg['claudeApiKey'] is String) {
      claudeApiKey = cfg['claudeApiKey'] as String;
    }
    if (cfg['openaiApiKey'] is String) {
      openaiApiKey = cfg['openaiApiKey'] as String;
    }
    if (cfg['aiProvider'] is String &&
        (cfg['aiProvider'] as String).trim().isNotEmpty) {
      aiProvider = (cfg['aiProvider'] as String).trim();
    }
    if (cfg['aiConsumptionMode'] is String &&
        (cfg['aiConsumptionMode'] as String).trim().isNotEmpty) {
      aiConsumptionMode = (cfg['aiConsumptionMode'] as String).trim();
    }
    if (cfg['aiPreferredModel'] is String) {
      aiPreferredModel = (cfg['aiPreferredModel'] as String).trim();
    }
    if (cfg['isSidebarVisible'] is bool) {
      isSidebarVisible = cfg['isSidebarVisible'] as bool;
    }
    if (cfg['sidebarShowFavorites'] is bool) {
      sidebarShowFavorites = cfg['sidebarShowFavorites'] as bool;
    }
    if (cfg['sidebarShowActiveAccounts'] is bool) {
      sidebarShowActiveAccounts = cfg['sidebarShowActiveAccounts'] as bool;
    }
    if (cfg['sidebarShowInactiveAccounts'] is bool) {
      sidebarShowInactiveAccounts = cfg['sidebarShowInactiveAccounts'] as bool;
    }
    if (cfg['sidebarShowPlanning'] is bool) {
      sidebarShowPlanning = cfg['sidebarShowPlanning'] as bool;
    }
    if (cfg['sidebarShowModules'] is bool) {
      sidebarShowModules = cfg['sidebarShowModules'] as bool;
    }
    if (cfg['hidePatrimonyBalance'] is bool) {
      hidePatrimonyBalance = cfg['hidePatrimonyBalance'] as bool;
    }
    if (cfg['hideAccountsBalance'] is bool) {
      hideAccountsBalance = cfg['hideAccountsBalance'] as bool;
    }
    if (cfg['hideInvestmentsBalance'] is bool) {
      hideInvestmentsBalance = cfg['hideInvestmentsBalance'] as bool;
    }
    if (cfg['hideCardsBalance'] is bool) {
      hideCardsBalance = cfg['hideCardsBalance'] as bool;
    }
    if (cfg['showInlineTransactionEntry'] is bool) {
      showInlineTransactionEntry = cfg['showInlineTransactionEntry'] as bool;
    }
    if (cfg['payeeSuggestionIncludeAccount'] is bool) {
      payeeSuggestionIncludeAccount = cfg['payeeSuggestionIncludeAccount'] as bool;
    }
    if (cfg['payeeSuggestionLookbackDays'] is int) {
      payeeSuggestionLookbackDays = cfg['payeeSuggestionLookbackDays'] as int;
    }
    if (cfg['lastUsedAccountId'] is String) {
      _lastUsedAccountId = cfg['lastUsedAccountId'] as String;
    }
  }

  void saveCloudSessionToConfig() {
    final cfg = _readConfig();
    final updated = CloudSyncService.instance.exportSessionToConfig(cfg);
    _writeConfig(updated);
  }

  void boot() {
    AuditLogManager.instance.defaultAppSupportDirPath = _appSupportDirPath;
    final cfg = _readConfig();
    applyPreferencesMap(cfg);
    CloudSyncService.instance.loadSessionFromConfig(cfg);

    // 1. Detecção de atualização de versão ou build (Backup Imutável Obrigatório Pré-Update)
    final lastRunVersion = cfg['lastRunVersion']?.toString() ?? '';
    final lastRunBuild = (cfg['lastRunBuild'] as num?)?.toInt() ?? 0;
    final curVersion = OpenMoneyVersion.version;
    final curBuild = OpenMoneyVersion.build;
    if (lastRunVersion.isNotEmpty &&
        (lastRunVersion != curVersion || lastRunBuild != curBuild)) {
      if (!kIsWeb) {
        final existingLocal = (cfg['lastLocalDbPath'] as String?) ??
            (cfg['dbPath'] as String?) ??
            _defaultDbFilePath;
        BackupManager.instance.createSafetyBackup(
          appSupportDirPath: _appSupportDirPath,
          reason: 'pre-update-v$curVersion-b$curBuild',
          databasePath: existingLocal,
        );
      }
    }
    cfg['lastRunVersion'] = curVersion;
    cfg['lastRunBuild'] = curBuild;

    // 2. Resolução do modo de armazenamento e isolamento (Local vs. Cloud)
    _storageMode = (cfg['storageMode'] as String?) ?? (kIsWeb ? 'cloud' : 'local');
    _lastLocalDbPath = (cfg['lastLocalDbPath'] as String?) ?? '';
    if (_lastLocalDbPath.isEmpty &&
        cfg['dbPath'] is String &&
        !(cfg['dbPath'] as String).startsWith('cloud://')) {
      _lastLocalDbPath = cfg['dbPath'] as String;
    }

    final cfgDbPath = (cfg['dbPath'] as String?) ?? '';
    // 3. Inicialização no Modo Online (Cloud Sync v2 em Tempo Real)
    if ((kIsWeb &&
            CloudSyncService.instance.isAuthenticated &&
            !CloudSyncService.instance.isWebOfflineGuestMode) ||
        (CloudSyncService.instance.isAuthenticated &&
            (_storageMode == 'cloud' ||
                cfgDbPath.startsWith('cloud://') ||
                (cfg['storageMode'] == null && !hasConfiguredLocalDatabase)))) {
      _storageMode = 'cloud';
      dbPath = 'cloud://${CloudSyncService.instance.userEmail}';
      cfg['storageMode'] = 'cloud';
      cfg['dbPath'] = dbPath;
      if (_lastLocalDbPath.isNotEmpty) {
        cfg['lastLocalDbPath'] = _lastLocalDbPath;
      }
      _writeConfig(cfg);

      // Carrega cache instantâneo isolado do usuário
      bool loadedFromCache = false;
      final cachedRaw = webLocalStorageGet(
        'openmoney_web_cache_${CloudSyncService.instance.userId}',
      );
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
              webLocalStorageRemove(
                'openmoney_web_cache_${CloudSyncService.instance.userId}',
              );
            }
          }
        } catch (_) {}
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
      notifyListeners();
      SyncEngine.instance.start(
        this,
        hasValidLocalCache: loadedFromCache,
      );
      unawaited(checkAndRefreshRatesDaily());
      return;
    }

    if (kIsWeb) {
      _storageMode = 'local';
      dbPath = 'openmoney.json';
      migrate();
      syncRecs();
      syncCards(settleCardInvoices: _shouldSettleImportedCardInvoicesOnLoad());
      rebuildIndexes();
      notifyListeners();
      return;
    }

    // 4. Inicialização no Modo Local (Desktop/Mobile - Arquivo .json no computador)
    _storageMode = 'local';
    SyncEngine.instance.stop();

    try {
      Directory(_appSupportDirPath).createSync(recursive: true);
    } catch (_) {}

    if (cfg['recentFiles'] is List) {
      recentFiles = (cfg['recentFiles'] as List)
          .whereType<Map>()
          .map((m) => RecentFileItem.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    if (Platform.isIOS && cfg['bookmarkData'] is String) {
      final b64 = cfg['bookmarkData'] as String;
      NativeFilePicker.resolveIosBookmark(b64).then((res) {
        if (res != null) {
          if (res.path.isNotEmpty && res.path != cfg['dbPath']) {
            cfg['dbPath'] = res.path;
          }
          if (res.bookmark != null && res.bookmark!.isNotEmpty) {
            cfg['bookmarkData'] = res.bookmark;
          }
          _writeConfig(cfg);
        }
      });
    }

    final configuredPath = _lastLocalDbPath.isNotEmpty
        ? _lastLocalDbPath
        : ((cfg['dbPath'] as String?)?.trim() ?? '');
    final hasConfiguredPath =
        configuredPath.isNotEmpty && !configuredPath.startsWith('cloud://');

    // Se é o primeiro acesso (sem arquivo configurado e sem arquivo padrão existente),
    // abre a tela de Boas-Vindas mostrando opções de base Local e Online
    if (!hasConfiguredPath && !File(_defaultDbFilePath).existsSync()) {
      showWelcomeScreen = true;
      dbPath = '';
      db = Database();
      rebuildIndexes();
      notifyListeners();
      _writeConfig(cfg);
      return;
    }

    if (hasConfiguredPath && !File(configuredPath).existsSync()) {
      missingDatabasePath = configuredPath;
      showMissingDatabasePrompt = true;
      dbPath = '';
      db = Database();
      rebuildIndexes();
      notifyListeners();
      return;
    }

    final targetPath = hasConfiguredPath ? configuredPath : _defaultDbFilePath;
    dbPath = targetPath;
    _lastLocalDbPath = targetPath;
    cfg['dbPath'] = targetPath;
    cfg['lastLocalDbPath'] = targetPath;
    _writeConfig(cfg);

    if (File(targetPath).existsSync()) {
      try {
        final raw = File(targetPath).readAsStringSync();
        final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
        db = Database.fromJson(jsonMap);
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

    _performDiskWrite();
    registerRecentFile(targetPath);
    _setupFileWatcher(targetPath);
    _startLocalBackupTimer();
    notifyListeners();
    unawaited(checkAndRefreshRatesDaily());
  }

  void _syncPreferencesOnWeb() {
    if (kIsWeb && CloudSyncService.instance.isAuthenticated) {
      SyncEngine.instance.onLocalSave(db, exportPreferencesMap());
    }
  }

  void toggleThemeMode() {
    isDarkMode = !isDarkMode;
    final cfg = _readConfig();
    cfg['isDarkMode'] = isDarkMode;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setAccentColorKey(String key) {
    accentColorKey = key;
    OpenMoneyColors.activeAccentKey = key;
    final cfg = _readConfig();
    cfg['accentColorKey'] = key;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setIsFlatClean(bool value) {
    isFlatClean = value;
    OpenMoneyColors.activeIsFlatClean = value;
    final cfg = _readConfig();
    cfg['isFlatClean'] = value;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setUiDensityMode(String mode) {
    uiDensityMode = mode;
    final cfg = _readConfig();
    cfg['uiDensityMode'] = mode;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setSidebarMode(String mode) {
    sidebarMode = mode;
    isSidebarVisible = mode != 'hidden';
    final cfg = _readConfig();
    cfg['sidebarMode'] = mode;
    cfg['isSidebarVisible'] = isSidebarVisible;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setStartupView(String view) {
    startupView = view;
    final cfg = _readConfig();
    cfg['startupView'] = view;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setRequireBiometricUnlock(bool value) {
    if (requireBiometricUnlock == value) return;
    requireBiometricUnlock = value;
    final cfg = _readConfig();
    cfg['requireBiometricUnlock'] = value;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setChartsPrefs(Map<String, dynamic> prefs) {
    chartsPrefs = Map<String, dynamic>.from(prefs);
    final cfg = _readConfig();
    cfg['chartsPrefs'] = chartsPrefs;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setLedgerViewMode(String mode) {
    ledgerViewMode = mode;
    final cfg = _readConfig();
    cfg['ledgerViewMode'] = mode;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleSortAscendingDate() {
    sortAscendingDate = !sortAscendingDate;
    final cfg = _readConfig();
    cfg['sortAscendingDate'] = sortAscendingDate;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void reorderDashboardWidgets(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final item = dashboardWidgetsOrder.removeAt(oldIndex);
    dashboardWidgetsOrder.insert(newIndex, item);
    final cfg = _readConfig();
    cfg['dashboardWidgetsOrder'] = List<String>.from(dashboardWidgetsOrder);
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleDashboardAccountsShowActive() {
    dashboardAccountsShowActive = !dashboardAccountsShowActive;
    final cfg = _readConfig();
    cfg['dashboardAccountsShowActive'] = dashboardAccountsShowActive;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setDashboardAccountsShowActive(bool value) {
    dashboardAccountsShowActive = value;
    final cfg = _readConfig();
    cfg['dashboardAccountsShowActive'] = dashboardAccountsShowActive;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleDashboardAccountsShowZeroBalance() {
    dashboardAccountsShowZeroBalance = !dashboardAccountsShowZeroBalance;
    final cfg = _readConfig();
    cfg['dashboardAccountsShowZeroBalance'] = dashboardAccountsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setDashboardAccountsShowZeroBalance(bool value) {
    dashboardAccountsShowZeroBalance = value;
    final cfg = _readConfig();
    cfg['dashboardAccountsShowZeroBalance'] = dashboardAccountsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleDashboardInvestmentsShowZeroBalance() {
    dashboardInvestmentsShowZeroBalance = !dashboardInvestmentsShowZeroBalance;
    final cfg = _readConfig();
    cfg['dashboardInvestmentsShowZeroBalance'] = dashboardInvestmentsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setDashboardInvestmentsShowZeroBalance(bool value) {
    dashboardInvestmentsShowZeroBalance = value;
    final cfg = _readConfig();
    cfg['dashboardInvestmentsShowZeroBalance'] = dashboardInvestmentsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleDashboardCardsShowZeroBalance() {
    dashboardCardsShowZeroBalance = !dashboardCardsShowZeroBalance;
    final cfg = _readConfig();
    cfg['dashboardCardsShowZeroBalance'] = dashboardCardsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setDashboardCardsShowZeroBalance(bool value) {
    dashboardCardsShowZeroBalance = value;
    final cfg = _readConfig();
    cfg['dashboardCardsShowZeroBalance'] = dashboardCardsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void moveDashboardWidgetStep(String key, int step) {
    final idx = dashboardWidgetsOrder.indexOf(key);
    if (idx == -1) return;
    final newIdx = (idx + step).clamp(0, dashboardWidgetsOrder.length - 1);
    if (idx == newIdx) return;
    final item = dashboardWidgetsOrder.removeAt(idx);
    dashboardWidgetsOrder.insert(newIdx, item);
    final cfg = _readConfig();
    cfg['dashboardWidgetsOrder'] = List<String>.from(dashboardWidgetsOrder);
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setDashboardWidget(String key, bool enabled) {
    dashboardWidgets[key] = enabled;
    final cfg = _readConfig();
    cfg['dashboardWidgets'] = Map<String, bool>.from(dashboardWidgets);
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  String get fontScaleLabel {
    final pct = (fontScale * 100).round();
    if ((fontScale - 1.0).abs() < 0.01) return '100% (Padrão)';
    return '$pct%';
  }

  void setFontScale(double scale) {
    final clamped = (scale * 100).round() / 100.0;
    final val = clamped.clamp(0.85, 1.60);
    final cfg = _readConfig();
    if (isMobilePlatform) {
      fontScaleMobile = val;
      cfg['fontScaleMobile'] = val;
    } else {
      fontScaleDesktop = val;
      cfg['fontScaleDesktop'] = val;
    }
    cfg['fontScale'] = val;
    _writeConfig(cfg);
    notifyListeners();
  }

  void zoomIn() {
    for (final s in kFontScales) {
      if (s > fontScale + 0.02) {
        setFontScale(s);
        return;
      }
    }
  }

  void zoomOut() {
    for (int i = kFontScales.length - 1; i >= 0; i--) {
      final s = kFontScales[i];
      if (s < fontScale - 0.02) {
        setFontScale(s);
        return;
      }
    }
  }

  void resetZoom() {
    setFontScale(1.0);
  }

  void setGeminiAiEnabled(bool enabled) {
    setAiAssistantEnabled(enabled);
  }

  void setAiAssistantEnabled(bool enabled) {
    isGeminiAiEnabled = enabled;
    if (!enabled) {
      isAiAssistantPanelOpen = false;
    }
    final cfg = _readConfig();
    cfg['isGeminiAiEnabled'] = isGeminiAiEnabled;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setGeminiApiKey(String apiKey) {
    setGeminiConfig(enabled: isGeminiAiEnabled, apiKey: apiKey);
  }

  void setGeminiConfig({required bool enabled, required String apiKey}) {
    isGeminiAiEnabled = enabled;
    if (!enabled) {
      isAiAssistantPanelOpen = false;
    }
    geminiApiKey = apiKey.trim();
    final cfg = _readConfig();
    cfg['isGeminiAiEnabled'] = isGeminiAiEnabled;
    cfg['geminiApiKey'] = geminiApiKey;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setAiAssistantConfig({
    bool? enabled,
    String? provider,
    String? consumptionMode,
    String? geminiKey,
    String? openrouterKey,
    String? claudeKey,
    String? openaiKey,
    String? preferredModel,
  }) {
    if (enabled != null) {
      isGeminiAiEnabled = enabled;
      if (!enabled) {
        isAiAssistantPanelOpen = false;
      }
    }
    if (provider != null && provider.trim().isNotEmpty) {
      aiProvider = provider.trim();
    }
    if (consumptionMode != null && consumptionMode.trim().isNotEmpty) {
      aiConsumptionMode = consumptionMode.trim();
    }
    if (geminiKey != null) geminiApiKey = geminiKey.trim();
    if (openrouterKey != null) openrouterApiKey = openrouterKey.trim();
    if (claudeKey != null) claudeApiKey = claudeKey.trim();
    if (openaiKey != null) openaiApiKey = openaiKey.trim();
    if (preferredModel != null) aiPreferredModel = preferredModel.trim();

    final cfg = _readConfig();
    cfg['isGeminiAiEnabled'] = isGeminiAiEnabled;
    cfg['aiProvider'] = aiProvider;
    cfg['aiConsumptionMode'] = aiConsumptionMode;
    cfg['aiPreferredModel'] = aiPreferredModel;
    cfg['geminiApiKey'] = geminiApiKey;
    cfg['openrouterApiKey'] = openrouterApiKey;
    cfg['claudeApiKey'] = claudeApiKey;
    cfg['openaiApiKey'] = openaiApiKey;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleAiAssistantPanel() {
    if (!isAiAssistantEnabled) {
      isAiAssistantPanelOpen = false;
      notifyListeners();
      return;
    }
    isAiAssistantPanelOpen = !isAiAssistantPanelOpen;
    notifyListeners();
  }

  void openAiAssistant({
    String? initialPrompt,
    String? focusAccountId,
    String? focusCategory,
  }) {
    if (!isAiAssistantEnabled) return;
    if (initialPrompt != null && initialPrompt.trim().isNotEmpty) {
      pendingAiInitialPrompt = initialPrompt.trim();
    }
    if (focusAccountId != null) {
      pendingAiFocusAccountId = focusAccountId;
    }
    if (focusCategory != null) {
      pendingAiFocusCategory = focusCategory;
    }
    isAiAssistantPanelOpen = true;
    notifyListeners();
  }

  void closeAiAssistantPanel() {
    if (!isAiAssistantPanelOpen) return;
    isAiAssistantPanelOpen = false;
    notifyListeners();
  }

  String? consumePendingAiPrompt() {
    final p = pendingAiInitialPrompt;
    pendingAiInitialPrompt = null;
    return p;
  }

  void toggleSidebar() {
    isSidebarVisible = !isSidebarVisible;
    final cfg = _readConfig();
    cfg['isSidebarVisible'] = isSidebarVisible;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleSidebarFavorites() {
    sidebarShowFavorites = !sidebarShowFavorites;
    final cfg = _readConfig();
    cfg['sidebarShowFavorites'] = sidebarShowFavorites;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleSidebarActiveAccounts() {
    sidebarShowActiveAccounts = !sidebarShowActiveAccounts;
    final cfg = _readConfig();
    cfg['sidebarShowActiveAccounts'] = sidebarShowActiveAccounts;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleSidebarInactiveAccounts() {
    sidebarShowInactiveAccounts = !sidebarShowInactiveAccounts;
    final cfg = _readConfig();
    cfg['sidebarShowInactiveAccounts'] = sidebarShowInactiveAccounts;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleSidebarPlanning() {
    sidebarShowPlanning = !sidebarShowPlanning;
    final cfg = _readConfig();
    cfg['sidebarShowPlanning'] = sidebarShowPlanning;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleSidebarModules() {
    sidebarShowModules = !sidebarShowModules;
    final cfg = _readConfig();
    cfg['sidebarShowModules'] = sidebarShowModules;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleHidePatrimonyBalance() {
    hidePatrimonyBalance = !hidePatrimonyBalance;
    final cfg = _readConfig();
    cfg['hidePatrimonyBalance'] = hidePatrimonyBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleHideAccountsBalance() {
    hideAccountsBalance = !hideAccountsBalance;
    final cfg = _readConfig();
    cfg['hideAccountsBalance'] = hideAccountsBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleHideInvestmentsBalance() {
    hideInvestmentsBalance = !hideInvestmentsBalance;
    final cfg = _readConfig();
    cfg['hideInvestmentsBalance'] = hideInvestmentsBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void toggleHideCardsBalance() {
    hideCardsBalance = !hideCardsBalance;
    final cfg = _readConfig();
    cfg['hideCardsBalance'] = hideCardsBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setShowInlineTransactionEntry(bool value) {
    showInlineTransactionEntry = value;
    final cfg = _readConfig();
    cfg['showInlineTransactionEntry'] = showInlineTransactionEntry;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setPayeeSuggestionIncludeAccount(bool value) {
    payeeSuggestionIncludeAccount = value;
    final cfg = _readConfig();
    cfg['payeeSuggestionIncludeAccount'] = payeeSuggestionIncludeAccount;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setPayeeSuggestionLookbackDays(int days) {
    payeeSuggestionLookbackDays = days;
    final cfg = _readConfig();
    cfg['payeeSuggestionLookbackDays'] = payeeSuggestionLookbackDays;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setReminderDaysAhead(int days) {
    reminderDaysAhead = days.clamp(1, 60);
    final cfg = _readConfig();
    cfg['reminderDaysAhead'] = reminderDaysAhead;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void _setupFileWatcher(String path) {
    _fileWatcherSub?.cancel();
    _fileWatcherSub = null;
    if (kIsWeb || path.isEmpty) return;
    try {
      final file = File(path);
      final dir = file.parent;
      if (dir.existsSync()) {
        _fileWatcherSub = dir.watch(events: FileSystemEvent.modify).listen((e) {
          if (e.path == path || e.path.endsWith(databaseDisplayName)) {
            reloadFromDiskIfNeeded();
          }
        });
      }
    } catch (_) {}
  }

  void reloadFromDiskIfNeeded() {
    if (kIsWeb || dbPath.isEmpty) return;
    try {
      final f = File(dbPath);
      if (!f.existsSync()) return;
      final modDate = f.lastModifiedSync();
      if (_lastSavedModificationDate != null &&
          !modDate.isAfter(_lastSavedModificationDate!)) {
        ensureDailyLocalBackup();
        return;
      }
      reloadFromDisk();
    } catch (_) {}
  }

  void reloadFromDisk() {
    if (kIsWeb || dbPath.isEmpty) return;
    try {
      final f = File(dbPath);
      if (!f.existsSync()) return;
      final raw = f.readAsStringSync();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      db = Database.fromJson(decoded);
      migrate();
      syncRecs();
      syncCards(settleCardInvoices: _shouldSettleImportedCardInvoicesOnLoad());
      rebuildIndexes();
      _lastSavedModificationDate = f.lastModifiedSync();
      ensureDailyLocalBackup();
      notifyListeners();
    } catch (_) {}
  }

  bool openDatabaseFromPath(String path, {String? bookmarkData}) {
    if (path.isEmpty) return false;
    try {
      final f = File(path);
      if (!f.existsSync()) {
        debugPrint('[OpenMoney] Arquivo não encontrado: $path');
        return false;
      }
      final raw = f.readAsStringSync();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final loaded = Database.fromJson(decoded);

      dbPath = kIsWeb && CloudSyncService.instance.isAuthenticated
          ? 'cloud://${CloudSyncService.instance.userEmail}'
          : path;
      db = loaded;
      migrate();
      syncRecs();
      syncCards(settleCardInvoices: _shouldSettleImportedCardInvoicesOnLoad());
      rebuildIndexes();
      if (db.accounts.isNotEmpty) {
        selectedAccountId = db.accounts.first.id;
        activeModule = NavModule.account;
      }

      if (!kIsWeb) {
        _storageMode = 'local';
        _lastLocalDbPath = path;
        SyncEngine.instance.stop();
        final cfg = _readConfig();
        cfg['storageMode'] = 'local';
        cfg['dbPath'] = path;
        cfg['lastLocalDbPath'] = path;
        if (bookmarkData != null && bookmarkData.isNotEmpty) {
          cfg['bookmarkData'] = bookmarkData;
        }
        _writeConfig(cfg);
      }

      save(immediate: true);
      if (!kIsWeb) {
        registerRecentFile(path);
        _setupFileWatcher(path);
        _startLocalBackupTimer();
      }
      showMissingDatabasePrompt = false;
      showWelcomeScreen = false;
      notifyListeners();
      return true;
    } catch (e, st) {
      debugPrint('[OpenMoney] Erro ao carregar base $path: $e\n$st');
      return false;
    }
  }

  void loadFromJsonMap(Map<String, dynamic> decoded, {String virtualPath = ''}) {
    db = Database.fromJson(decoded);
    if (virtualPath.isNotEmpty) {
      dbPath = virtualPath;
    }
    migrate();
    syncRecs();
    syncCards(settleCardInvoices: _shouldSettleImportedCardInvoicesOnLoad());
    rebuildIndexes();
    if (db.accounts.isNotEmpty) {
      selectedAccountId = db.accounts.first.id;
      activeModule = NavModule.account;
    }
    notifyListeners();
  }

  void loadFromJsonString(String rawJson, {String virtualPath = ''}) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    loadFromJsonMap(decoded, virtualPath: virtualPath);
  }

  /// Reseta a base em memória para uma Nova Base em Branco (Schema v7) e sincroniza na nuvem
  Future<bool> resetToBlankDatabaseAndSync({bool pushToCloud = true}) async {
    cancelPendingSave();
    if (db.txs.isNotEmpty && !kIsWeb) {
      BackupManager.instance.createSafetyBackup(
        appSupportDirPath: _appSupportDirPath,
        reason: 'pre-reset-blank',
        databasePath: dbPath.startsWith('cloud://') ? null : dbPath,
        jsonContent: jsonEncode(db.toJson()),
      );
    }
    _allowDestructiveOverwrite = true;
    try {
      db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta Corrente', type: 'Corrente', opening: 0),
        ],
        cats: List<CategoryItem>.from(kDefaultCats),
        txs: [],
        recs: [],
        budgets: {},
        v: 7,
      );
      if (isCloudMode || (kIsWeb && CloudSyncService.instance.isAuthenticated)) {
        _storageMode = 'cloud';
        dbPath = 'cloud://${CloudSyncService.instance.userEmail}';
      }
      rebuildIndexes();
      selectedAccountId = 'a1';
      activeModule = NavModule.account;
      if (!kIsWeb && dbPath.isNotEmpty && !dbPath.startsWith('cloud://')) {
        _performDiskWrite();
      }
      notifyListeners();
      if (pushToCloud && CloudSyncService.instance.isAuthenticated) {
        return await pushLocalToCloud(force: true);
      }
      return true;
    } finally {
      _allowDestructiveOverwrite = false;
    }
  }

  void createNewDatabaseAtPath(String path, {String? bookmarkData}) {
    if (db.txs.isNotEmpty && !kIsWeb) {
      BackupManager.instance.createSafetyBackup(
        appSupportDirPath: _appSupportDirPath,
        reason: 'pre-create-new',
        databasePath: dbPath.startsWith('cloud://') ? null : dbPath,
        jsonContent: jsonEncode(db.toJson()),
      );
    }
    _allowDestructiveOverwrite = true;
    try {
      db = Database(
        accounts: [
          Account(id: 'a1', name: 'Conta Corrente', type: 'Corrente', opening: 0),
        ],
        cats: List<CategoryItem>.from(kDefaultCats),
        txs: [],
        recs: [],
        budgets: {},
        v: 7,
      );
      _storageMode = 'local';
      _lastLocalDbPath = path;
      dbPath = path;
      final cfg = _readConfig();
      cfg['storageMode'] = 'local';
      cfg['dbPath'] = path;
      cfg['lastLocalDbPath'] = path;
      if (bookmarkData != null && bookmarkData.isNotEmpty) {
        cfg['bookmarkData'] = bookmarkData;
      }
      _writeConfig(cfg);
      rebuildIndexes();
      selectedAccountId = 'a1';
      activeModule = NavModule.account;
      showMissingDatabasePrompt = false;
      showWelcomeScreen = false;
      save(immediate: true);
      registerRecentFile(path);
      _setupFileWatcher(path);
      notifyListeners();
    } finally {
      _allowDestructiveOverwrite = false;
    }
  }

  void moveDatabaseToPath(String newPath) {
    if (newPath.isEmpty) return;
    dbPath = newPath;
    final cfg = _readConfig();
    cfg['dbPath'] = newPath;
    _writeConfig(cfg);
    save(immediate: true);
    registerRecentFile(newPath);
    _setupFileWatcher(newPath);
    notifyListeners();
  }

  void registerRecentFile(String path) {
    if (path.isEmpty) return;
    final list = recentFiles.where((r) => r.path != path).toList();
    list.insert(0, RecentFileItem(path: path, lastOpened: DateTime.now()));
    if (list.length > 10) {
      recentFiles = list.sublist(0, 10);
    } else {
      recentFiles = list;
    }
    final cfg = _readConfig();
    cfg['recentFiles'] = recentFiles.map((r) => r.toJson()).toList();
    _writeConfig(cfg);
  }

  void removeRecentFile(String path) {
    recentFiles.removeWhere((r) => r.path == path);
    final cfg = _readConfig();
    cfg['recentFiles'] = recentFiles.map((r) => r.toJson()).toList();
    _writeConfig(cfg);
    notifyListeners();
  }

  void clearRecentFiles() {
    recentFiles.clear();
    final cfg = _readConfig();
    cfg['recentFiles'] = [];
    _writeConfig(cfg);
    notifyListeners();
  }

  String exportDatabaseJson({bool pretty = true}) {
    if (pretty) {
      return const JsonEncoder.withIndent('  ').convert(db.toJson());
    }
    return jsonEncode(db.toJson());
  }

  void markIndexesDirty() {
    _indexesDirty = true;
    dataRevision++;
  }

  void rebuildIndexesIfNeeded() {
    if (_indexesDirty) {
      rebuildIndexes();
    }
  }

  void rebuildIndexes() {
    final realByAcc = <String, int>{};
    final predByAcc = <String, int>{};
    final byAcc = <String, List<Transaction>>{};
    final byMonth = <String, List<Transaction>>{};
    final payeeMap = <String, _PayeeCacheEntry>{};

    final cardAccounts = <String, Account>{};
    for (final acc in db.accounts) {
      realByAcc[acc.id] = acc.opening;
      predByAcc[acc.id] = acc.opening;
      byAcc[acc.id] = [];
      if (acc.type == kCardType && acc.card != null) {
        cardAccounts[acc.id] = acc;
      }
    }

    final endOfMonth = '$_month-31';

    for (final tx in db.txs) {
      byAcc.putIfAbsent(tx.acc, () => []).add(tx);
      final mPrefix = tx.date.length >= 7 ? tx.date.substring(0, 7) : tx.date;
      byMonth.putIfAbsent(mPrefix, () => []).add(tx);

      if (tx.rec) {
        realByAcc[tx.acc] = (realByAcc[tx.acc] ?? 0) + tx.amt;
      }

      final cardAcc = cardAccounts[tx.acc];
      if (cardAcc != null) {
        // Para cartão de crédito: lançamentos normais entram se ik <= _month;
        // Pagamentos automáticos só abatem se conciliados, ou se de fatura anterior ainda dentro do prazo de vencimento.
        final ik = tx.ik ?? tx.inv ?? invKeyFor(cardAcc.card!, tx.date);
        if (ik.compareTo(_month) <= 0) {
          if (tx.auto != true) {
            predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
          } else {
            if (tx.rec) {
              predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
            } else if (ik.compareTo(_month) < 0) {
              final dueDate = cardAcc.invoices?[ik]?.due ??
                  invDates(cardAcc.card!, ik).due;
              if (todayISO().compareTo(dueDate) <= 0) {
                predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
              }
            }
          }
        }
      } else {
        if (tx.rec || tx.date.compareTo(endOfMonth) <= 0) {
          predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
        }
      }

      if (tx.auto != true && tx.xfer == null && !isPredictionPayee(tx.payee)) {
        final clean = stripInstallmentFromPayee(tx.payee);
        if (clean.isNotEmpty && !isPredictionPayee(clean)) {
          final isExp = tx.amt < 0;
          final key = '${isExp ? "exp" : "inc"}:${clean.toLowerCase()}';
          final entry = payeeMap[key];
          if (entry != null) {
            entry.count += 1;
            if (tx.date.compareTo(entry.lastDate) >= 0) {
              entry.name = clean;
              entry.lastDate = tx.date;
              entry.cat = tx.cat;
              entry.isExpense = isExp;
              entry.accId = tx.acc;
            }
          } else {
            payeeMap[key] = _PayeeCacheEntry(
              name: clean,
              cat: tx.cat,
              isExpense: isExp,
              count: 1,
              lastDate: tx.date,
              accId: tx.acc,
            );
          }
        }
      }
    }

    for (final entry in byAcc.entries) {
      entry.value.sort((a, b) {
        final dc = a.date.compareTo(b.date);
        if (dc != 0) return dc;
        final tA = a.createdAt ?? 0.0;
        final tB = b.createdAt ?? 0.0;
        if (tA != tB) return tA.compareTo(tB);
        return a.id.compareTo(b.id);
      });
    }

    int totalReal = 0;
    int totalPred = 0;
    _cachedBalances.clear();
    for (final acc in db.accounts) {
      final r = realByAcc[acc.id] ?? acc.opening;
      final p = predByAcc[acc.id] ?? acc.opening;
      _cachedBalances[acc.id] = (real: r, pred: p);
      totalReal += convertToBase(r, acc.effectiveCurrency);
      totalPred += convertToBase(p, acc.effectiveCurrency);
    }

    _cachedTotalReal = totalReal;
    _cachedTotalPred = totalPred;
    _cachedTxsByAccount = byAcc;
    _cachedTxsByMonth = byMonth;
    _cachedPayeeSuggestions = payeeMap;

    // Constrói catálogo O(1) de favorecidos e contagens sem re-varrer db.txs
    final allPayeesMap = <String, String>{};
    final txCounts = <String, int>{};
    final expCounts = <String, int>{};
    final incCounts = <String, int>{};
    for (final p in db.payees) {
      final clean = stripInstallmentFromPayee(p).trim();
      if (clean.isEmpty || isPredictionPayee(clean)) continue;
      allPayeesMap.putIfAbsent(clean.toLowerCase(), () => clean);
    }
    for (final v in payeeMap.values) {
      final key = v.name.trim().toLowerCase();
      if (key.isEmpty) continue;
      allPayeesMap.putIfAbsent(key, () => v.name);
      txCounts[key] = (txCounts[key] ?? 0) + v.count;
      if (v.isExpense) {
        expCounts[key] = (expCounts[key] ?? 0) + v.count;
      } else {
        incCounts[key] = (incCounts[key] ?? 0) + v.count;
      }
    }
    for (final rec in db.recs) {
      if (isPredictionPayee(rec.payee)) continue;
      final clean = stripInstallmentFromPayee(rec.payee).trim();
      if (clean.isEmpty || isPredictionPayee(clean)) continue;
      allPayeesMap.putIfAbsent(clean.toLowerCase(), () => clean);
    }
    final normMap = <String, String>{};
    final allPayeesList = allPayeesMap.values.toList();
    for (final p in allPayeesList) {
      normMap[p] = removeDiacritics(p).toLowerCase();
    }
    allPayeesList.sort((a, b) => normMap[a]!.compareTo(normMap[b]!));

    _cachedAllPayees = allPayeesList;
    _cachedPayeeTxCounts = txCounts;
    _cachedExpensePayeeTxCounts = expCounts;
    _cachedIncomePayeeTxCounts = incCounts;
    _cachedPayeeNorm = normMap;
    _cachedCatsByPath = {
      for (final c in db.cats) c.path.toLowerCase(): c,
    };
    _indexesDirty = false;
  }

  void rebuildPredictedBalances() {
    final endOfMonth = '$_month-31';
    final predByAcc = <String, int>{};
    final cardAccounts = <String, Account>{};
    for (final acc in db.accounts) {
      predByAcc[acc.id] = acc.opening;
      if (acc.type == kCardType && acc.card != null) {
        cardAccounts[acc.id] = acc;
      }
    }
    for (final tx in db.txs) {
      final cardAcc = cardAccounts[tx.acc];
      if (cardAcc != null) {
        // Para cartão de crédito: lançamentos normais entram se ik <= _month;
        // Pagamentos automáticos só abatem se conciliados, ou se de fatura anterior ainda dentro do prazo de vencimento.
        final ik = tx.ik ?? tx.inv ?? invKeyFor(cardAcc.card!, tx.date);
        if (ik.compareTo(_month) <= 0) {
          if (tx.auto != true) {
            predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
          } else {
            if (tx.rec) {
              predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
            } else if (ik.compareTo(_month) < 0) {
              final dueDate = cardAcc.invoices?[ik]?.due ??
                  invDates(cardAcc.card!, ik).due;
              if (todayISO().compareTo(dueDate) <= 0) {
                predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
              }
            }
          }
        }
      } else {
        if (tx.rec || tx.date.compareTo(endOfMonth) <= 0) {
          predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
        }
      }
    }
    int totalPred = 0;
    for (final acc in db.accounts) {
      final p = predByAcc[acc.id] ?? acc.opening;
      final r = _cachedBalances[acc.id]?.real ?? acc.opening;
      _cachedBalances[acc.id] = (real: r, pred: p);
      totalPred += convertToBase(p, acc.effectiveCurrency);
    }
    _cachedTotalPred = totalPred;
  }

  void cancelPendingSave() {
    _debounceSaveTimer?.cancel();
    _debounceSaveTimer = null;
  }

  /// Contador monotônico de revisões de dados (incrementado a cada mutação salva
  /// ou alteração remota aplicada). Usado por caches analíticos (IA/Insights)
  /// para invalidação O(1) sem varrer `db.txs`.
  int dataRevision = 0;

  void save({bool immediate = false}) {
    dataRevision++;
    rebuildIndexesIfNeeded();
    notifyListeners();

    cancelPendingSave();

    if (isCloudMode || kIsWeb) {
      if (immediate) {
        SyncEngine.instance.onLocalSave(db, exportPreferencesMap());
        return;
      }
      _debounceSaveTimer = Timer(const Duration(milliseconds: 350), () {
        SyncEngine.instance.onLocalSave(db, exportPreferencesMap());
      });
      return;
    }

    if (dbPath.isEmpty) return;

    if (immediate) {
      _performDiskWrite();
      return;
    }

    _debounceSaveTimer = Timer(const Duration(milliseconds: 350), () {
      _performDiskWrite();
    });
  }

  /// Aplica alterações recebidas em tempo real do servidor sem disparar eco de save()
  void onRemoteChangesApplied({Map<String, dynamic>? updatedPrefs}) {
    dataRevision++;
    if (updatedPrefs != null && updatedPrefs.isNotEmpty) {
      applyPreferencesMap(updatedPrefs);
      final cfg = _readConfig();
      cfg.addAll(updatedPrefs);
      _writeConfig(cfg);
    }
    if (kIsWeb && CloudSyncService.instance.isAuthenticated) {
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
    ensureDailyLocalBackup();
    saveCloudSessionToConfig();
    notifyListeners();
  }

  Timer? _periodicSyncTimer;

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
    notifyListeners();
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
    notifyListeners();

    SyncEngine.instance.start(
      this,
      triggerInitialSync: false,
      hasValidLocalCache: false,
    );
    final ok = await SyncEngine.instance.syncNow(forceFullPull: true);
    if (ok) {
      ensureDailyLocalBackup();
      saveCloudSessionToConfig();
      notifyListeners();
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
      notifyListeners();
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
    notifyListeners();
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
    notifyListeners();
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
    notifyListeners();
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
    notifyListeners();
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
        notifyListeners();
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
    notifyListeners();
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
      notifyListeners();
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
    notifyListeners();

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
    notifyListeners();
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

  // MARK: - Queries & Balances

  Account? accById(String? id) {
    if (id == null) return null;
    for (final a in db.accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  int balance(Account a, {bool predicted = false}) {
    rebuildIndexesIfNeeded();
    final pair = _cachedBalances[a.id];
    if (pair != null) {
      return predicted ? pair.pred : pair.real;
    }
    return a.opening;
  }

  int totalBalance({bool predicted = false}) {
    rebuildIndexesIfNeeded();
    return predicted ? _cachedTotalPred : _cachedTotalReal;
  }

  /// Saldo consolidado previsto até o final do ano da competência atual (ex: até 31/12).
  int totalBalancePredictedYear() {
    rebuildIndexesIfNeeded();
    final currentYear = _month.length >= 4 ? _month.substring(0, 4) : todayISO().substring(0, 4);
    final endOfYear = '$currentYear-12-31';
    final endYearMonth = '$currentYear-12';

    final cardAccounts = <String, Account>{};
    final predByAcc = <String, int>{};
    for (final acc in db.accounts) {
      predByAcc[acc.id] = acc.opening;
      if (acc.type == kCardType && acc.card != null) {
        cardAccounts[acc.id] = acc;
      }
    }

    final today = todayISO();
    for (final tx in db.txs) {
      final cardAcc = cardAccounts[tx.acc];
      if (cardAcc != null) {
        final ik = tx.ik ?? tx.inv ?? invKeyFor(cardAcc.card!, tx.date);
        if (ik.compareTo(endYearMonth) <= 0) {
          if (tx.auto != true) {
            predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
          } else {
            if (tx.rec) {
              predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
            } else if (ik.compareTo(endYearMonth) <= 0) {
              final dueDate = cardAcc.invoices?[ik]?.due ??
                  invDates(cardAcc.card!, ik).due;
              if (today.compareTo(dueDate) <= 0 && dueDate.compareTo(endOfYear) <= 0) {
                predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
              }
            }
          }
        }
      } else {
        if (tx.rec || tx.date.compareTo(endOfYear) <= 0) {
          predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
        }
      }
    }

    int total = 0;
    for (final acc in db.accounts) {
      final p = predByAcc[acc.id] ?? acc.opening;
      total += convertToBase(p, acc.effectiveCurrency);
    }
    return total;
  }

  List<Account> get activeAccounts =>
      db.accounts.where((a) => a.isActive).toList();
  List<Account> get inactiveAccounts =>
      db.accounts.where((a) => a.isInactive).toList();
  List<Account> get favoriteAccounts =>
      db.accounts.where((a) => a.isFavorite).toList();
  List<Account> get regularActiveAccounts =>
      db.accounts.where((a) => a.isActive && !a.isFavorite).toList();
  List<Account> get regularInactiveAccounts =>
      db.accounts.where((a) => a.isInactive && !a.isFavorite).toList();

  /// Contas ativas para destino de transferência:
  /// Contas normais (não-cartão) vêm primeiro (Favoritas › Ativas),
  /// e contas do tipo Cartão de Crédito ficam sempre no fim da lista (mesmo as favoritas).
  List<Account> transferDestinationAccounts({String? excludeId}) {
    final nonCardFavs = db.accounts.where((a) =>
        a.isActive &&
        a.type != kCardType &&
        a.isFavorite &&
        (excludeId == null || a.id != excludeId));
    final nonCardOthers = db.accounts.where((a) =>
        a.isActive &&
        a.type != kCardType &&
        !a.isFavorite &&
        (excludeId == null || a.id != excludeId));

    final cardFavs = db.accounts.where((a) =>
        a.isActive &&
        a.type == kCardType &&
        a.isFavorite &&
        (excludeId == null || a.id != excludeId));
    final cardOthers = db.accounts.where((a) =>
        a.isActive &&
        a.type == kCardType &&
        !a.isFavorite &&
        (excludeId == null || a.id != excludeId));

    final list = <Account>[
      ...nonCardFavs,
      ...nonCardOthers,
      ...cardFavs,
      ...cardOthers,
    ];
    if (list.isEmpty) {
      list.addAll(db.accounts.where(
          (a) => a.isActive && (excludeId == null || a.id != excludeId)));
    }
    return list;
  }

  /// Lista ordenada de todos os negócios cadastrados nas contas (sem duplicatas).
  List<String> get allBusinesses {
    final set = <String>{};
    for (final acc in db.accounts) {
      final b = acc.business?.trim();
      if (b != null && b.isNotEmpty) {
        set.add(b);
      }
    }
    final list = set.toList();
    list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Retorna as contas ativas que pertencem a um negócio específico.
  List<Account> accountsForBusiness(String business) {
    final bNorm = business.trim().toLowerCase();
    return activeAccounts
        .where((a) => (a.business?.trim().toLowerCase() ?? '') == bNorm)
        .toList();
  }

  /// Retorna o nome do negócio de uma conta.
  String? businessForAccountId(String accId) => accById(accId)?.business;

  AccountMonthData accountMonthData(String accountId, String targetMonth) {
    rebuildIndexesIfNeeded();
    final accTxs = _cachedTxsByAccount[accountId] ?? [];
    final monthStart = '$targetMonth-01';
    final monthEnd = '$targetMonth-31';

    int low = 0;
    int high = accTxs.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (accTxs[mid].date.compareTo(monthStart) < 0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    final startIdx = low;

    low = startIdx;
    high = accTxs.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (accTxs[mid].date.compareTo(monthEnd) <= 0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    final endIdx = low;

    final opening = accById(accountId)?.opening ?? 0;
    int runningReal = opening;
    int runningPred = opening;
    for (int i = 0; i < startIdx; i++) {
      final t = accTxs[i];
      if (t.rec) runningReal += t.amt;
      runningPred += t.amt;
    }

    final monthTxs = accTxs.sublist(startIdx, endIdx);
    return AccountMonthData(
      openingReal: runningReal,
      openingPred: runningPred,
      transactions: monthTxs,
    );
  }

  List<Transaction> monthTransactions(String targetMonth) {
    rebuildIndexesIfNeeded();
    return _cachedTxsByMonth[targetMonth] ?? [];
  }

  List<Transaction> accountTransactions(String accountId) {
    rebuildIndexesIfNeeded();
    return _cachedTxsByAccount[accountId] ?? [];
  }

  InvoiceSummary? invoiceSummary(String cardId, String key) {
    final cardAcc = accById(cardId);
    if (cardAcc == null ||
        cardAcc.type != kCardType ||
        cardAcc.card == null) {
      return null;
    }
    final cardCfg = cardAcc.card!;
    final invInfo = cardAcc.invoices?[key] ??
        (() {
          final d = invDates(cardCfg, key);
          return InvoiceInfo(close: d.close, due: d.due, pay: cardCfg.pay);
        })();
    final payAccName = accById(invInfo.pay)?.name ?? '—';

    rebuildIndexesIfNeeded();
    final cardTxs = _cachedTxsByAccount[cardId] ?? [];

    int charges = 0;
    int payments = 0;
    int chargesRec = 0;
    int paymentsRec = 0;
    for (final t in cardTxs) {
      if (t.auto == true && !t.rec) continue;
      final ik = t.ik ?? t.inv ?? invKeyFor(cardCfg, t.date);
      if (ik == key) {
        if (t.amt < 0) {
          charges += t.amt.abs();
          if (t.rec) chargesRec += t.amt.abs();
        } else if (t.amt > 0) {
          payments += t.amt;
          if (t.rec) paymentsRec += t.amt;
        }
      }
    }

    final remaining = (charges - payments) > 0 ? (charges - payments) : 0;
    final cleared = (chargesRec - paymentsRec) > 0 ? (chargesRec - paymentsRec) : 0;
    final isFullyPaid = charges > 0 && remaining == 0;

    return InvoiceSummary(
      key: key,
      closeDate: invInfo.close,
      dueDate: invInfo.due,
      payAccountId: invInfo.pay,
      payAccountName: payAccName,
      chargesCents: charges,
      paymentsCents: payments,
      remainingCents: remaining,
      clearedCents: cleared,
      isFullyPaid: isFullyPaid,
    );
  }

  /// Retorna a fatura padrão/ativa de um cartão de crédito para navegação e visualização.
  /// Se existir uma fatura anterior que fechou recentemente e cujo vencimento ainda não ocorreu
  /// (ou seja, está em aberto aguardando quitação entre a data de fechamento e o vencimento)
  /// e possuir saldo a pagar, essa fatura fechada é retornada.
  /// Caso contrário (já quitada ou sem pendências), retorna a fatura aberta do ciclo atual.
  String defaultInvoiceForAccount(Account acc, {String? today}) {
    final refToday = today ?? todayISO();
    final cardCfg = acc.card;
    if (cardCfg == null) {
      return refToday.length >= 7 ? refToday.substring(0, 7) : refToday;
    }
    final openIk = invKeyFor(cardCfg, refToday);
    final prevIk = addMonthsYM(openIk, -1);
    final prevDates = invDates(cardCfg, prevIk);
    final invInfo = acc.invoices?[prevIk];
    final closeDate = (invInfo != null && invInfo.close.isNotEmpty)
        ? invInfo.close
        : prevDates.close;
    final dueDate = (invInfo != null && invInfo.due.isNotEmpty)
        ? invInfo.due
        : prevDates.due;

    // Fatura anterior fechada recentemente aguardando quitação até o vencimento
    if (closeDate.compareTo(refToday) <= 0 && dueDate.compareTo(refToday) >= 0) {
      final summary = invoiceSummary(acc.id, prevIk);
      if (summary != null && summary.chargesCents > 0 && !summary.isFullyPaid) {
        return prevIk;
      }
    }

    return openIk;
  }

  /// Retorna os dados de sobreposição quando o cartão possui uma fatura fechada
  /// ainda não paga dentro do prazo até o vencimento (`closeDate <= today <= dueDate`)
  /// coexistindo com o próximo ciclo aberto (`openIk`).
  ({
    String closedIk,
    InvoiceSummary closedSummary,
    String nextIk,
    InvoiceSummary nextSummary,
  })? cardOverlapInvoices(Account acc, {String? today}) {
    final cardCfg = acc.card;
    if (acc.type != kCardType || cardCfg == null) return null;
    final refToday = today ?? todayISO();
    final openIk = invKeyFor(cardCfg, refToday);
    final prevIk = addMonthsYM(openIk, -1);
    final prevDates = invDates(cardCfg, prevIk);
    final invInfo = acc.invoices?[prevIk];
    final closeDate = (invInfo != null && invInfo.close.isNotEmpty)
        ? invInfo.close
        : prevDates.close;
    final dueDate = (invInfo != null && invInfo.due.isNotEmpty)
        ? invInfo.due
        : prevDates.due;

    if (closeDate.compareTo(refToday) <= 0 &&
        dueDate.compareTo(refToday) >= 0) {
      final closedSummary = invoiceSummary(acc.id, prevIk);
      if (closedSummary != null &&
          closedSummary.chargesCents > 0 &&
          !closedSummary.isFullyPaid) {
        final nextSummary = invoiceSummary(acc.id, openIk);
        if (nextSummary != null) {
          return (
            closedIk: prevIk,
            closedSummary: closedSummary,
            nextIk: openIk,
            nextSummary: nextSummary,
          );
        }
      }
    }
    return null;
  }

  /// Retorna os lançamentos e saldo anterior acumulado da fatura `key` de um cartão de crédito.
  AccountMonthData cardInvoiceMonthData(String cardId, String key) {
    final cardAcc = accById(cardId);
    if (cardAcc == null ||
        cardAcc.type != kCardType ||
        cardAcc.card == null) {
      return accountMonthData(cardId, key);
    }
    final cardCfg = cardAcc.card!;
    rebuildIndexesIfNeeded();
    final cardTxs = _cachedTxsByAccount[cardId] ?? [];

    int priorReal = cardAcc.opening;
    int priorPred = cardAcc.opening;
    final priorRealByIk = <String, int>{};
    final priorPredByIk = <String, int>{};
    final hasPendingAutoByIk = <String>{};
    final invTxs = <Transaction>[];
    final today = todayISO();

    for (final t in cardTxs) {
      final ik = t.ik ?? t.inv ?? invKeyFor(cardCfg, t.date);
      if (ik.compareTo(key) < 0) {
        if (t.auto == true && !t.rec) {
          hasPendingAutoByIk.add(ik);
        } else {
          if (t.rec) {
            priorRealByIk[ik] = (priorRealByIk[ik] ?? 0) + t.amt;
          }
          priorPredByIk[ik] = (priorPredByIk[ik] ?? 0) + t.amt;
        }
      } else if (ik == key) {
        if (t.auto != true || t.rec) {
          invTxs.add(t);
        }
      }
    }

    final priorKeys = {...priorRealByIk.keys, ...priorPredByIk.keys};
    for (final ik in priorKeys) {
      final dueDate =
          cardAcc.invoices?[ik]?.due ?? invDates(cardCfg, ik).due;
      if (hasPendingAutoByIk.contains(ik) && today.compareTo(dueDate) <= 0) {
        // Fatura anterior dentro do prazo normal de pagamento não rola saldo para a próxima
        continue;
      }
      priorReal += priorRealByIk[ik] ?? 0;
      priorPred += priorPredByIk[ik] ?? 0;
    }

    invTxs.sort((a, b) {
      final dc = a.date.compareTo(b.date);
      if (dc != 0) return dc;
      final tA = a.createdAt ?? 0.0;
      final tB = b.createdAt ?? 0.0;
      if (tA != tB) return tA.compareTo(tB);
      return a.id.compareTo(b.id);
    });

    return AccountMonthData(
      openingReal: priorReal,
      openingPred: priorPred,
      transactions: invTxs,
    );
  }

  /// Retorna o saldo conciliado (`predicted: false`) ou previsto (`predicted: true`)
  /// isolado para a fatura `key` de um cartão de crédito.
  int cardInvoiceBalance(String cardId, String key, {bool predicted = false}) {
    final data = cardInvoiceMonthData(cardId, key);
    if (predicted) {
      return data.openingPred +
          data.transactions.fold(0, (s, t) => s + t.amt);
    }
    return data.openingReal +
        data.transactions
            .where((t) => t.rec)
            .fold(0, (s, t) => s + t.amt);
  }

  /// Retorna todos os lançamentos pertencentes à fatura `key` de um cartão de crédito,
  /// independentemente da data de compra (`t.date`).
  List<Transaction> invoiceTransactions(String cardId, String key) {
    final cardAcc = accById(cardId);
    if (cardAcc == null ||
        cardAcc.type != kCardType ||
        cardAcc.card == null) {
      return [];
    }
    final cardCfg = cardAcc.card!;
    rebuildIndexesIfNeeded();
    final cardTxs = _cachedTxsByAccount[cardId] ?? [];
    final list = cardTxs.where((t) {
      if (t.auto == true) return false;
      final ik = t.ik ?? t.inv ?? invKeyFor(cardCfg, t.date);
      return ik == key;
    }).toList();
    list.sort((a, b) {
      final dc = a.date.compareTo(b.date);
      if (dc != 0) return dc;
      final tA = a.createdAt ?? 0.0;
      final tB = b.createdAt ?? 0.0;
      if (tA != tB) return tA.compareTo(tB);
      return a.id.compareTo(b.id);
    });
    return list;
  }

  CategoryItem? categoryByPath(String path) {
    final clean = path.trim();
    if (clean.isEmpty) return null;
    rebuildIndexesIfNeeded();
    return _cachedCatsByPath[clean.toLowerCase()];
  }

  List<CategoryItem> topCategories({String? type}) {
    final list = db.cats
        .where((c) =>
            (c.parent == null || c.parent!.isEmpty) &&
            (type == null || c.type == type))
        .toList();
    list.sort((a, b) => cmpPt(a.name, b.name));
    return list;
  }

  List<CategoryItem> subCategories(String parent, {String? type}) {
    final list = db.cats
        .where((c) => c.parent == parent && (type == null || c.type == type))
        .toList();
    list.sort((a, b) => cmpPt(a.name, b.name));
    return list;
  }

  List<String> allCategoryPaths(String type, {bool includeBlocked = false}) {
    final result = <String>[];
    for (final top in topCategories(type: type)) {
      if (!includeBlocked && top.isBlocked) continue;
      final subs = subCategories(top.name, type: type);
      if (subs.isEmpty) {
        result.add(top.path);
      } else {
        if (includeBlocked || !top.isBlocked) {
          result.add(top.path);
        }
        for (final sub in subs) {
          if (!includeBlocked && (sub.isBlocked || top.isBlocked)) continue;
          result.add(sub.path);
        }
      }
    }
    return result;
  }

  List<({String label, String value})> allCategoryOptions(String type, {bool includeBlocked = false}) {
    final result = <({String label, String value})>[];
    for (final top in topCategories(type: type)) {
      if (!includeBlocked && top.isBlocked) continue;
      final subs = subCategories(top.name, type: type);
      if (subs.isEmpty) {
        result.add((label: top.name, value: top.path));
      } else {
        if (includeBlocked || !top.isBlocked) {
          result.add((label: top.name, value: top.path));
        }
        for (final sub in subs) {
          if (!includeBlocked && (sub.isBlocked || top.isBlocked)) continue;
          result.add((label: '   ↳ ${sub.name}', value: sub.path));
        }
      }
    }
    return result;
  }

  /// Retorna 'Despesa' ou 'Receita' para um caminho de categoria cadastrado,
  /// ou null caso não esteja no catálogo.
  String? categoryTypeForPath(String catPath) {
    final clean = catPath.trim();
    if (clean.isEmpty) return null;
    final lower = clean.toLowerCase();
    final rootLower = clean.split(':').first.trim().toLowerCase();

    for (final c in db.cats) {
      if (c.path.trim().toLowerCase() == lower) {
        return c.type;
      }
    }
    for (final c in db.cats) {
      if (c.parent == null && c.name.trim().toLowerCase() == rootLower) {
        return c.type;
      }
    }
    return null;
  }

  // MARK: - Account Actions

  String? saveAccount({
    String? editingId,
    required String name,
    required String type,
    required int openingCents,
    required int closeDay,
    required int dueDay,
    required String payAccId,
    bool inactive = false,
    bool favorite = false,
    String? business,
    String? bankCode,
    String? agency,
    String? accountNumber,
    String? comments,
    int? minBalance,
    String? logo,
    List<String>? walletAliases,
    String? currency,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Informe o nome da conta.';

    final cleanCurrency =
        (currency != null && currency.trim().isNotEmpty)
            ? currency.trim().toUpperCase()
            : 'BRL';
    final effectiveCurrencyField = cleanCurrency == 'BRL' ? null : cleanCurrency;

    final trimmedBiz = business?.trim();
    final cleanBiz =
        (trimmedBiz != null && trimmedBiz.isNotEmpty) ? trimmedBiz : null;

    final cleanLogo = (logo != null && logo.trim().isNotEmpty) ? logo.trim() : null;
    final cleanAliases = walletAliases
        ?.map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final effectiveAliases =
        (cleanAliases != null && cleanAliases.isNotEmpty) ? cleanAliases : null;

    CardConfig? cardCfg;
    if (type == kCardType) {
      final cd = closeDay.clamp(1, 31);
      final dd = dueDay.clamp(1, 31);
      if (payAccId.isEmpty) {
        return 'Selecione a conta que pagará a fatura.';
      }
      cardCfg = CardConfig(closeDay: cd, dueDay: dd, pay: payAccId);
    }

    if (editingId != null) {
      final idx = db.accounts.indexWhere((a) => a.id == editingId);
      if (idx != -1) {
        final oldName = db.accounts[idx].name;
        db.accounts[idx].name = trimmed;
        db.accounts[idx].type = type;
        db.accounts[idx].opening = type == kCardType ? 0 : openingCents;
        db.accounts[idx].card = cardCfg;
        db.accounts[idx].inactive = inactive ? true : null;
        db.accounts[idx].favorite = favorite ? true : null;
        db.accounts[idx].business = cleanBiz;
        db.accounts[idx].bankCode = bankCode?.trim().isEmpty == true ? null : bankCode?.trim();
        db.accounts[idx].agency = agency?.trim().isEmpty == true ? null : agency?.trim();
        db.accounts[idx].accountNumber = accountNumber?.trim().isEmpty == true ? null : accountNumber?.trim();
        db.accounts[idx].comments = comments?.trim().isEmpty == true ? null : comments?.trim();
        db.accounts[idx].minBalance = minBalance;
        db.accounts[idx].logo = cleanLogo;
        db.accounts[idx].currency = effectiveCurrencyField;
        if (walletAliases != null) {
          db.accounts[idx].walletAliases = effectiveAliases;
        }
        if (type == kCardType && db.accounts[idx].invoices == null) {
          db.accounts[idx].invoices = {};
        }
        AuditLogManager.instance.logAsync(
          dbPath: dbPath,
          action: AuditAction.update,
          entity: AuditEntity.account,
          id: editingId,
          summary: 'Conta atualizada: "$trimmed" (tipo: $type, anterior: "$oldName")',
        );
      }
    } else {
      final newId = uid();
      final acc = Account(
        id: newId,
        name: trimmed,
        type: type,
        opening: type == kCardType ? 0 : openingCents,
        card: cardCfg,
        invoices: type == kCardType ? {} : null,
        inactive: inactive ? true : null,
        favorite: favorite ? true : null,
        business: cleanBiz,
        bankCode: bankCode?.trim().isEmpty == true ? null : bankCode?.trim(),
        agency: agency?.trim().isEmpty == true ? null : agency?.trim(),
        accountNumber: accountNumber?.trim().isEmpty == true ? null : accountNumber?.trim(),
        comments: comments?.trim().isEmpty == true ? null : comments?.trim(),
        minBalance: minBalance,
        logo: cleanLogo,
        walletAliases: effectiveAliases,
        currency: effectiveCurrencyField,
      );
      db.accounts.add(acc);
      selectedAccountId = newId;
      activeModule = NavModule.account;
      AuditLogManager.instance.logAsync(
        dbPath: dbPath,
        action: AuditAction.create,
        entity: AuditEntity.account,
        id: newId,
        summary: 'Nova conta cadastrada: "$trimmed" (tipo: $type, moeda: $cleanCurrency, saldo inicial: ${formatCurrency(openingCents, cleanCurrency)})',
      );
    }

    syncCards();
    markIndexesDirty();
    save();
    if (cleanCurrency != baseCurrency) {
      checkAndRefreshRatesDaily();
    }
    return null;
  }

  void addWalletAlias(String alias, String accountId) {
    final trimmed = alias.trim();
    if (trimmed.isEmpty) return;
    final norm = removeDiacritics(trimmed).toLowerCase();

    bool changed = false;
    for (int i = 0; i < db.accounts.length; i++) {
      final acc = db.accounts[i];
      if (acc.id == accountId) {
        if (removeDiacritics(acc.name.trim()).toLowerCase() == norm) {
          continue;
        }
        final aliases = List<String>.from(acc.walletAliases ?? []);
        final exists = aliases.any(
          (a) => removeDiacritics(a.trim()).toLowerCase() == norm,
        );
        if (!exists) {
          aliases.add(trimmed);
          acc.walletAliases = aliases;
          changed = true;
        }
      } else {
        if (acc.walletAliases != null && acc.walletAliases!.isNotEmpty) {
          final before = acc.walletAliases!.length;
          acc.walletAliases!.removeWhere(
            (a) => removeDiacritics(a.trim()).toLowerCase() == norm,
          );
          if (acc.walletAliases!.length != before) {
            if (acc.walletAliases!.isEmpty) {
              acc.walletAliases = null;
            }
            changed = true;
          }
        }
      }
    }
    if (changed) {
      save();
    }
  }

  void toggleAccountInactive(String id) {
    final idx = db.accounts.indexWhere((a) => a.id == id);
    if (idx == -1) return;
    db.accounts[idx].inactive = !db.accounts[idx].isInactive ? true : null;
    syncCards();
    markIndexesDirty();
    save();
  }

  void toggleAccountFavorite(String id) {
    final idx = db.accounts.indexWhere((a) => a.id == id);
    if (idx == -1) return;
    db.accounts[idx].favorite = !db.accounts[idx].isFavorite ? true : null;
    markIndexesDirty();
    save();
  }

  void moveAccountWithinGroup(List<Account> group, int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= group.length) return;
    if (newIndex < 0 || newIndex >= group.length) return;
    if (oldIndex == newIndex) return;

    final movedAcc = group[oldIndex];
    final targetAcc = group[newIndex];

    final fromGlobalIdx = db.accounts.indexWhere((a) => a.id == movedAcc.id);
    if (fromGlobalIdx == -1) return;

    final item = db.accounts.removeAt(fromGlobalIdx);
    final toGlobalIdx = db.accounts.indexWhere((a) => a.id == targetAcc.id);
    if (toGlobalIdx == -1) {
      db.accounts.insert(fromGlobalIdx, item);
      return;
    }

    final insertIdx = oldIndex < newIndex ? toGlobalIdx + 1 : toGlobalIdx;
    db.accounts.insert(insertIdx, item);
    markIndexesDirty();
    save();
  }

  void moveAccountStepWithinGroup(List<Account> group, String id, int delta) {
    final idx = group.indexWhere((a) => a.id == id);
    if (idx == -1) return;
    final newIdx = idx + delta;
    if (newIdx < 0 || newIdx >= group.length) return;
    moveAccountWithinGroup(group, idx, newIdx);
  }

  void moveAccount(String draggedId, String targetId) {
    if (draggedId == targetId) return;
    final fromIdx = db.accounts.indexWhere((a) => a.id == draggedId);
    final toIdx = db.accounts.indexWhere((a) => a.id == targetId);
    if (fromIdx == -1 || toIdx == -1) return;

    final item = db.accounts.removeAt(fromIdx);
    final newToIdx = db.accounts.indexWhere((a) => a.id == targetId);
    final insertIdx = fromIdx < toIdx ? newToIdx + 1 : newToIdx;
    db.accounts.insert(insertIdx, item);
    markIndexesDirty();
    save();
  }

  int transactionCount(String accountId) {
    rebuildIndexesIfNeeded();
    return (_cachedTxsByAccount[accountId] ?? []).length;
  }

  bool deleteAccount(String id) {
    if (db.accounts.length <= 1) return false;
    if (transactionCount(id) > 0) return false;
    final acc = accById(id);
    final accName = acc?.name ?? id;
    db.accounts.removeWhere((a) => a.id == id);
    db.recs.removeWhere((r) => r.acc == id || r.peer == id);
    syncCards();
    if (db.accounts.isNotEmpty) {
      selectedAccountId = db.accounts.first.id;
      if (startupView == 'dashboard') {
        activeModule = NavModule.dashboard;
      }
    }
    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.account,
      id: id,
      summary: 'Conta excluída: "$accName"',
    );
    return true;
  }

  // MARK: - Payee Suggestions

  String? get payeeSuggestionCutoffDate {
    if (payeeSuggestionLookbackDays <= 0) return null;
    final now = DateTime.now();
    final cutoff = now.subtract(Duration(days: payeeSuggestionLookbackDays));
    return isoFromDate(cutoff);
  }

  List<PayeeSuggestion> payeeSuggestions(String query, {int limit = 6, bool? isExpense}) {
    final cleanQ = query.trim();
    if (cleanQ.isEmpty || isPredictionPayee(cleanQ)) return [];
    rebuildIndexesIfNeeded();
    final qFolded = removeDiacritics(cleanQ).toLowerCase();
    final cutoff = payeeSuggestionCutoffDate;

    final prefixMatches = <PayeeSuggestion>[];
    final containsMatches = <PayeeSuggestion>[];

    for (final v in _cachedPayeeSuggestions.values) {
      if (isPredictionPayee(v.name)) continue;
      if (isExpense != null && v.isExpense != isExpense) continue;
      if (cutoff != null && v.lastDate.compareTo(cutoff) < 0) continue;

      final nameFolded = removeDiacritics(v.name).toLowerCase();
      if (nameFolded == qFolded) continue;
      if (nameFolded.startsWith(qFolded)) {
        prefixMatches.add(
          PayeeSuggestion(
            name: v.name,
            category: v.cat,
            isExpense: v.isExpense,
            count: v.count,
            lastDate: v.lastDate,
            accountId: v.accId,
          ),
        );
      } else if (nameFolded.contains(qFolded)) {
        containsMatches.add(
          PayeeSuggestion(
            name: v.name,
            category: v.cat,
            isExpense: v.isExpense,
            count: v.count,
            lastDate: v.lastDate,
            accountId: v.accId,
          ),
        );
      }
    }

    int sortFn(PayeeSuggestion a, PayeeSuggestion b) {
      if (a.count != b.count) return b.count.compareTo(a.count);
      return b.lastDate.compareTo(a.lastDate);
    }

    prefixMatches.sort(sortFn);
    containsMatches.sort(sortFn);

    final combined = [...prefixMatches, ...containsMatches];
    return combined.length > limit ? combined.sublist(0, limit) : combined;
  }

  /// Busca exata O(1) da última categoria/tipo/conta de um favorecido, sem fuzzy match.
  ({String category, bool isExpense, String accountId})? exactPayeeLastCategory(
    String payee, {
    bool? isExpense,
  }) {
    final cleanQ = stripInstallmentFromPayee(payee).trim().toLowerCase();
    if (cleanQ.isEmpty || isPredictionPayee(cleanQ)) return null;
    rebuildIndexesIfNeeded();

    if (isExpense != null) {
      final v = _cachedPayeeSuggestions['${isExpense ? "exp" : "inc"}:$cleanQ'];
      if (v != null && !isPredictionPayee(v.name)) {
        return (category: v.cat, isExpense: v.isExpense, accountId: v.accId);
      }
      return null;
    }

    final vExp = _cachedPayeeSuggestions['exp:$cleanQ'];
    final vInc = _cachedPayeeSuggestions['inc:$cleanQ'];
    final best = (vExp != null && vInc != null)
        ? (vExp.lastDate.compareTo(vInc.lastDate) >= 0 ? vExp : vInc)
        : (vExp ?? vInc);
    if (best != null && !isPredictionPayee(best.name)) {
      return (category: best.cat, isExpense: best.isExpense, accountId: best.accId);
    }
    return null;
  }

  ({String category, bool isExpense, String accountId})? lastCategoryAndType(
    String payee, {
    bool? isExpense,
  }) {
    final cleanQ = stripInstallmentFromPayee(payee).toLowerCase();
    if (cleanQ.isEmpty || isPredictionPayee(cleanQ)) return null;
    rebuildIndexesIfNeeded();
    final cutoff = payeeSuggestionCutoffDate;

    // 1. Busca exata (com e sem filtro de tipo)
    if (isExpense != null) {
      final key = '${isExpense ? "exp" : "inc"}:$cleanQ';
      final v = _cachedPayeeSuggestions[key];
      if (v != null) {
        if (!isPredictionPayee(v.name) && (cutoff == null || v.lastDate.compareTo(cutoff) >= 0)) {
          return (category: v.cat, isExpense: v.isExpense, accountId: v.accId);
        }
      }
    } else {
      final vExp = _cachedPayeeSuggestions['exp:$cleanQ'];
      final vInc = _cachedPayeeSuggestions['inc:$cleanQ'];
      final best = (vExp != null && vInc != null)
          ? (vExp.lastDate.compareTo(vInc.lastDate) >= 0 ? vExp : vInc)
          : (vExp ?? vInc);
      if (best != null && !isPredictionPayee(best.name)) {
        if (cutoff == null || best.lastDate.compareTo(cutoff) >= 0) {
          return (category: best.cat, isExpense: best.isExpense, accountId: best.accId);
        }
      }
    }

    // 2. Fuzzy match por substring ou palavras com 4+ letras
    final searchWords = cleanQ.split(' ').where((w) => w.length >= 4).toList();
    for (final entry in _cachedPayeeSuggestions.entries) {
      final v = entry.value;
      if (isPredictionPayee(v.name)) continue;
      if (isExpense != null && v.isExpense != isExpense) continue;
      if (cutoff != null && v.lastDate.compareTo(cutoff) < 0) continue;

      final nameClean = v.name.toLowerCase();
      if (cleanQ.contains(nameClean) || nameClean.contains(cleanQ)) {
        return (category: v.cat, isExpense: v.isExpense, accountId: v.accId);
      }
      final keyWords = nameClean.split(' ').where((w) => w.length >= 4).toList();
      if (searchWords.any((w) => keyWords.contains(w))) {
        return (category: v.cat, isExpense: v.isExpense, accountId: v.accId);
      }
    }
    return null;
  }

  // MARK: - Budget Verification

  BudgetCheckResult? checkBudgetExceeded({
    required String accId,
    required String date,
    required String catSelection,
    required int signedAmt,
    String? payee,
    String mode = 'single',
    int installments = 1,
    double? txRate,
  }) {
    // Only evaluate expenses (signedAmt < 0). Ignore income, zero, transfers, and predictions.
    if (signedAmt >= 0 ||
        catSelection.startsWith('xfer:') ||
        catSelection.contains('Transferência')) {
      return null;
    }

    if (payee != null && isPredictionPayee(payee)) {
      return null;
    }

    // Identify applicable budget category and target limit
    int targetBudget = 0;
    String budgetCategoryPath = '';
    bool isTopLevelParent = false;

    final directBudget = db.budgets[catSelection] ?? 0;
    if (directBudget > 0) {
      targetBudget = directBudget;
      budgetCategoryPath = catSelection;
      isTopLevelParent = !catSelection.contains(kCategorySep) && !catSelection.contains(' > ');
    } else if (catSelection.contains(kCategorySep) || catSelection.contains(' > ')) {
      final sep = catSelection.contains(kCategorySep) ? kCategorySep : ' > ';
      final parent = catSelection.split(sep)[0];
      final parentBudget = db.budgets[parent] ?? 0;
      if (parentBudget > 0) {
        targetBudget = parentBudget;
        budgetCategoryPath = parent;
        isTopLevelParent = true;
      }
    }

    if (targetBudget <= 0) return null;

    // Determine month
    final targetMonth = date.length >= 7 ? date.substring(0, 7) : month;
    final monthTxs = monthTransactions(targetMonth);
    final baseCur = baseCurrency;

    int currentSpentCents = 0;
    for (final t in monthTxs) {
      if (t.amt >= 0 ||
          t.xfer != null ||
          t.peer != null ||
          t.auto == true ||
          isPredictionPayee(t.payee) ||
          !isCategoryIncludedInReports(t.cat)) {
        continue;
      }

      final bool matches;
      if (isTopLevelParent) {
        matches = t.cat == budgetCategoryPath ||
            t.cat.startsWith('$budgetCategoryPath$kCategorySep') ||
            t.cat.startsWith('$budgetCategoryPath > ');
      } else {
        matches = t.cat == budgetCategoryPath;
      }

      if (matches) {
        currentSpentCents += convertTxToCurrency(t, baseCur).abs();
      }
    }

    // Calculate this transaction's expense impact for this month
    final count = mode == 'installment' ? installments.clamp(2, 120) : 1;
    final thisMonthSigned = count > 1 ? splitAmt(signedAmt, count)[0] : signedAmt;
    final accCur = accById(accId)?.effectiveCurrency ?? 'BRL';
    final effectiveRate = txRate != null && txRate > 0
        ? txRate
        : (accCur != 'BRL' ? resolveDefaultRateToBrl(accId, date) : null);
    final newInBase = convertToBase(thisMonthSigned.abs(), accCur, txRateToBrl: effectiveRate).abs();

    final projected = currentSpentCents + newInBase;
    if (projected > targetBudget) {
      return BudgetCheckResult(
        categoryPath: budgetCategoryPath,
        budgetCents: targetBudget,
        currentSpentCents: currentSpentCents,
        newAmountCents: newInBase,
        currency: baseCur,
        month: targetMonth,
      );
    }

    return null;
  }

  // MARK: - Transaction Actions

  bool _shouldStartReconciled({
    required Account? acc,
    required String date,
    required String today,
    String? txIk,
    bool isTransfer = false,
  }) {
    return date.compareTo(today) <= 0;
  }

  void addTransaction({
    required String accId,
    required String date,
    required String payee,
    required String catSelection,
    required String memo,
    required int signedAmt,
    String mode = 'single', // 'single', 'installment', 'recurring'
    String freq = 'monthly',
    int installments = 2,
    String? endDate,
    String? customIk,
    int? peerSignedAmt,
    double? txRate,
    List<String>? tags,
    bool isFromAi = false,
  }) {
    setLastUsedAccount(accId);
    final isXfer = catSelection.startsWith('xfer:');
    final cleanedPayee = stripInstallmentFromPayee(payee);
    final effectivePayee = cleanedPayee.isNotEmpty ? cleanedPayee : payee.trim();
    if (!isXfer) {
      _registerPayeeInCatalog(effectivePayee);
    }
    final normalizedTags = normalizeTagList(tags ?? const []);
    if (normalizedTags.isNotEmpty) {
      _registerTagsInCatalog(normalizedTags);
    }
    final List<String>? txTags = normalizedTags.isEmpty ? null : normalizedTags;
    final peerId = isXfer ? catSelection.substring(5) : null;
    final peerAcc = accById(peerId);
    final curAcc = accById(accId);
    final curCurrency = curAcc?.effectiveCurrency ?? 'BRL';
    final peerCurrency = peerAcc?.effectiveCurrency ?? 'BRL';
    final catLabel =
        isXfer ? 'Transferência: ${peerAcc?.name ?? ""}' : catSelection;
    final count = mode == 'installment' ? installments.clamp(2, 120) : 1;

    final isCard = curAcc?.type == kCardType && curAcc?.card != null;
    final cardCfg = curAcc?.card;
    String? baseIk;
    if (customIk != null && customIk.isNotEmpty) {
      baseIk = customIk;
    } else if (isCard && cardCfg != null) {
      baseIk = invKeyFor(cardCfg, date);
    }

    final today = todayISO();
    final targetMonth = (isCard && baseIk != null && baseIk.isNotEmpty)
        ? baseIk
        : (date.length >= 7 ? date.substring(0, 7) : _month);

    double? resolvedCurRate;
    if (txRate != null && txRate > 0) {
      resolvedCurRate = txRate;
    } else if (curCurrency != 'BRL') {
      resolvedCurRate = resolveDefaultRateToBrl(accId, date);
    }

    if (mode == 'recurring') {
      final rule = RecurrenceRule(
        id: uid(),
        acc: accId,
        peer: isXfer ? peerId : null,
        start: date,
        freq: freq,
        payee: payee,
        cat: catLabel,
        memo: memo,
        amt: isXfer ? -signedAmt.abs() : signedAmt,
        nextSeq: 1,
        end: endDate,
      );
      db.recs.add(rule);
      _month = targetMonth;
      syncRecs();
    } else if (count > 1 && !isXfer) {
      final pid = uid();
      final parts = splitAmt(signedAmt, count);
      for (int i = 0; i < count; i++) {
        final d = addMonthsDate(date, i);
        final ik = baseIk != null ? addMonthsYM(baseIk, i) : null;
        db.txs.add(
          Transaction(
            id: uid(),
            acc: accId,
            date: d,
            payee: effectivePayee,
            cat: catLabel,
            memo: memo,
            amt: parts[i],
            rec: i == 0 &&
                _shouldStartReconciled(
                  acc: curAcc,
                  date: d,
                  today: today,
                  txIk: ik,
                  isTransfer: isXfer,
                ),
            ik: ik,
            plan: pid,
            pn: i + 1,
            pt: count,
            rate: (d.compareTo(today) <= 0) ? resolvedCurRate : null,
            tags: txTags == null ? null : List<String>.from(txTags),
          ),
        );
      }
      _month = targetMonth;
    } else {
      final xid = isXfer ? uid() : null;
      final rec = _shouldStartReconciled(
        acc: curAcc,
        date: date,
        today: today,
        txIk: baseIk,
        isTransfer: isXfer,
      );

      int? computedPeerAmt;
      double? curTxRate = resolvedCurRate;
      double? peerTxRate;

      if (isXfer && peerId != null) {
        if (curCurrency == peerCurrency) {
          computedPeerAmt = -signedAmt;
          peerTxRate = resolvedCurRate;
        } else {
          computedPeerAmt = peerSignedAmt ??
              -convertCents(
                signedAmt,
                fromCurrency: curCurrency,
                toCurrency: peerCurrency,
                rates: db.rates,
              );
          if (curCurrency == 'BRL' &&
              peerCurrency != 'BRL' &&
              signedAmt != 0 &&
              computedPeerAmt != 0) {
            peerTxRate = signedAmt.abs() / computedPeerAmt.abs();
            curTxRate = null;
          } else if (curCurrency != 'BRL' &&
              peerCurrency == 'BRL' &&
              signedAmt != 0 &&
              computedPeerAmt != 0) {
            curTxRate = computedPeerAmt.abs() / signedAmt.abs();
            peerTxRate = null;
          } else {
            curTxRate = curCurrency == 'BRL' ? null : (txRate ?? rateToBrl(curCurrency));
            peerTxRate = peerCurrency == 'BRL' ? null : rateToBrl(peerCurrency);
          }
        }
      }

      db.txs.add(
        Transaction(
          id: uid(),
          acc: accId,
          peer: peerId,
          date: date,
          payee: payee,
          cat: catLabel,
          memo: memo,
          amt: signedAmt,
          rec: rec,
          xfer: xid,
          ik: baseIk,
          rate: curTxRate,
          tags: txTags == null ? null : List<String>.from(txTags),
        ),
      );
      if (isXfer && peerId != null) {
        final peerIsCard = peerAcc?.type == kCardType && peerAcc?.card != null;
        String? peerIk;
        if (customIk != null && customIk.isNotEmpty) {
          peerIk = customIk;
        } else if (peerIsCard && peerAcc?.card != null) {
          peerIk = invKeyFor(peerAcc!.card!, date);
        }
        db.txs.add(
          Transaction(
            id: uid(),
            acc: peerId,
            peer: accId,
            date: date,
            payee: payee,
            cat: 'Transferência: ${curAcc?.name ?? ""}',
            memo: memo,
            amt: computedPeerAmt ?? -signedAmt,
            rec: rec,
            xfer: xid,
            ik: peerIk,
            rate: peerTxRate,
            tags: txTags == null ? null : List<String>.from(txTags),
          ),
        );
      }
      _month = targetMonth;
    }

    syncCards();
    markIndexesDirty();
    save();

    final accName = curAcc?.name ?? accId;
    final typeLabel = isXfer ? 'Transferência' : (signedAmt < 0 ? 'Despesa' : 'Receita');
    final formattedAmt = formatCurrency(signedAmt, curCurrency);
    final prefix = isFromAi ? '[Assistente IA] ' : '';
    final desc = mode == 'installment'
        ? '$prefix$typeLabel parcelado ($count x): "$payee" em $accName, total: $formattedAmt'
        : '$prefix$typeLabel: "$payee" em $accName, $formattedAmt ($catLabel)';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.create,
      entity: AuditEntity.transaction,
      summary: desc,
      details: isFromAi ? {'source': 'ai_assistant'} : null,
    );
  }

  void payInvoice({
    required String cardId,
    required String invoiceKey,
    required int amountCents,
    required String paymentDate,
    required String sourceAccountId,
    String memo = '',
  }) {
    final cardAcc = accById(cardId);
    if (cardAcc == null || cardAcc.type != kCardType) return;
    final sourceAcc = accById(sourceAccountId);
    final cardName = cardAcc.name;
    final sourceName = sourceAcc?.name ?? '';
    final defaultMemo =
        memo.isEmpty ? 'Pagamento da Fatura ${fmtMonth(invoiceKey)}' : memo;

    final xid = uid();
    final rec = paymentDate.compareTo(todayISO()) <= 0;

    final cardCurrency = cardAcc.effectiveCurrency;
    final sourceCurrency = sourceAcc?.effectiveCurrency ?? 'BRL';
    final int sourceDebitCents;
    double? cardRate;
    double? sourceRate;

    if (cardCurrency == sourceCurrency) {
      sourceDebitCents = -amountCents.abs();
      if (cardCurrency != 'BRL') {
        cardRate = rateToBrl(cardCurrency);
        sourceRate = cardRate;
      }
    } else {
      sourceDebitCents = -convertCents(
        amountCents.abs(),
        fromCurrency: cardCurrency,
        toCurrency: sourceCurrency,
        rates: db.rates,
      );
      if (cardCurrency != 'BRL') cardRate = rateToBrl(cardCurrency);
      if (sourceCurrency != 'BRL') sourceRate = rateToBrl(sourceCurrency);
    }

    db.txs.add(
      Transaction(
        id: uid(),
        acc: sourceAccountId,
        peer: cardId,
        date: paymentDate,
        payee: 'Pagamento de Fatura: $cardName',
        cat: 'Transferência: $cardName',
        memo: defaultMemo,
        amt: sourceDebitCents,
        rec: rec,
        xfer: xid,
        rate: sourceRate,
      ),
    );

    db.txs.add(
      Transaction(
        id: uid(),
        acc: cardId,
        peer: sourceAccountId,
        date: paymentDate,
        payee:
            'Pagamento de Fatura${sourceName.isEmpty ? "" : " ($sourceName)"}',
        cat: 'Transferência: $sourceName',
        memo: defaultMemo,
        amt: amountCents.abs(),
        rec: rec,
        xfer: xid,
        ik: invoiceKey,
        rate: cardRate,
      ),
    );

    syncCards();
    markIndexesDirty();
    save();
  }

  void toggleReconciled(String txId, {bool isFromAi = false}) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    db.txs[idx].rec = !db.txs[idx].rec;
    final newRec = db.txs[idx].rec;
    final xfer = db.txs[idx].xfer;
    if (xfer != null) {
      for (int i = 0; i < db.txs.length; i++) {
        if (db.txs[i].xfer == xfer) {
          db.txs[i].rec = newRec;
        }
      }
    }
    markIndexesDirty();
    save();

    final tx = db.txs[idx];
    final prefix = isFromAi ? '[Assistente IA] ' : '';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.transaction,
      id: txId,
      summary:
          '$prefix${newRec ? "Conciliação marcada" : "Conciliação desmarcada"}: "${tx.payee}" (${formatCurrency(tx.amt, accById(tx.acc)?.effectiveCurrency ?? baseCurrency)})',
      details: isFromAi ? {'source': 'ai_assistant'} : null,
    );
  }

  void markTransactionRec(String txId, bool rec) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    if (db.txs[idx].rec == rec) return;
    db.txs[idx].rec = rec;
    final xfer = db.txs[idx].xfer;
    if (xfer != null) {
      for (int i = 0; i < db.txs.length; i++) {
        if (db.txs[i].xfer == xfer) {
          db.txs[i].rec = rec;
        }
      }
    }
    markIndexesDirty();
    save();

    final tx = db.txs[idx];
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.transaction,
      id: txId,
      summary:
          '${rec ? "Marcado como pago/recebido" : "Marcado como pendente"}: "${tx.payee}" (${formatCurrency(tx.amt, accById(tx.acc)?.effectiveCurrency ?? baseCurrency)})',
    );
  }

  void reconcileTransactionWithDate(
    String txId, {
    String? newDate,
    String? newIk,
  }) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final tx = db.txs[idx];
    final oldDate = tx.date;
    final oldIk = tx.ik;

    tx.rec = true;
    if (newDate != null && newDate.isNotEmpty) {
      tx.date = newDate;
    }
    if (newIk != null && newIk.isNotEmpty) {
      tx.ik = newIk;
    }

    final xfer = tx.xfer;
    if (xfer != null) {
      for (int i = 0; i < db.txs.length; i++) {
        if (i == idx) continue;
        if (db.txs[i].xfer == xfer) {
          db.txs[i].rec = true;
          if (newDate != null && newDate.isNotEmpty) {
            db.txs[i].date = newDate;
            final peerAcc = accById(db.txs[i].acc);
            if (peerAcc != null &&
                peerAcc.type == kCardType &&
                peerAcc.card != null &&
                (db.txs[i].ik == null || db.txs[i].ik!.isEmpty)) {
              db.txs[i].ik = invKeyFor(peerAcc.card!, newDate);
            }
          }
        }
      }
    }

    if (newDate != null || newIk != null) {
      syncCards();
    }
    markIndexesDirty();
    save();

    final accCur = accById(tx.acc)?.effectiveCurrency ?? baseCurrency;
    final dateNote = (newDate != null && newDate != oldDate)
        ? ' (data alterada de ${fmtDate(oldDate)} para ${fmtDate(newDate)}${newIk != null && newIk != oldIk ? ", fatura ${fmtMonth(newIk)}" : ""})'
        : '';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.transaction,
      id: txId,
      summary:
          'Conciliação marcada$dateNote: "${tx.payee}" (${formatCurrency(tx.amt, accCur)})',
    );
  }

  void quickAddTransaction({
    required String payee,
    required int amtCents,
    required String date,
    String? cat,
    String? accId,
  }) {
    final effectiveAccId = (accId != null && accId.isNotEmpty)
        ? accId
        : (db.accounts.isNotEmpty ? db.accounts.first.id : '');
    if (effectiveAccId.isEmpty) return;

    final defaultCat = (cat != null && cat.isNotEmpty)
        ? cat
        : (amtCents < 0 ? 'Despesas' : 'Receitas');

    final tx = Transaction(
      id: uid(),
      acc: effectiveAccId,
      date: date,
      payee: payee,
      cat: defaultCat,
      amt: amtCents,
      rec: false,
    );
    db.txs.add(tx);
    markIndexesDirty();
    save();

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.create,
      entity: AuditEntity.transaction,
      id: tx.id,
      summary:
          'Adicionado via Agenda: "$payee" (${formatCurrency(amtCents, accById(effectiveAccId)?.effectiveCurrency ?? baseCurrency)})',
    );
  }

  void updateTransaction({
    required String txId,
    String? newAccId,
    required String newDate,
    required String newPayee,
    required String newCatSelection,
    required String newMemo,
    required int newSignedAmt,
    ScopeChoice scope = ScopeChoice.only,
    String? newIk,
    int? peerSignedAmt,
    double? txRate,
    List<String>? newTags,
    bool isFromAi = false,
  }) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final t = db.txs[idx];

    if (t.auto == true ||
        (t.xfer != null && t.xfer!.startsWith('invpay:'))) {
      if (t.card != null && t.inv != null) {
        final cIdx = db.accounts.indexWhere((a) => a.id == t.card);
        if (cIdx != -1) {
          final inv = db.accounts[cIdx].invoices?[t.inv!];
          if (inv != null) {
            inv.due = newDate;
            if (newAccId != null &&
                newAccId != t.acc &&
                t.acc != t.card) {
              inv.pay = newAccId;
            }
            inv.manual = true;
          }
        }
      }
      syncCards();
      markIndexesDirty();
      save();
      return;
    }

    final oldAccId = t.acc;
    final oldPeerId = t.peer;
    final oldXfer = t.xfer;
    final oldDate = t.date;
    final wasXfer = oldXfer != null;
    final targetAccId = newAccId ?? oldAccId;
    final accChanged = targetAccId != oldAccId;

    final cleanPayee =
        newPayee.replaceAll(RegExp(r'\s*\(\d+\/\d+\)$'), '').trim();
    final willBeXfer = newCatSelection.startsWith('xfer:');
    final newPeerId = willBeXfer ? newCatSelection.substring(5) : null;

    if (willBeXfer &&
        (newPeerId == null || newPeerId.isEmpty || newPeerId == targetAccId)) {
      return;
    }

    final cAcc = accById(targetAccId);
    final curCurrency = cAcc?.effectiveCurrency ?? 'BRL';
    final peerAcc = newPeerId != null ? accById(newPeerId) : null;
    final peerCurrency = peerAcc?.effectiveCurrency ?? 'BRL';

    final String newCat;
    if (willBeXfer) {
      newCat = 'Transferência: ${peerAcc?.name ?? ""}';
    } else {
      newCat = newCatSelection;
    }

    if (!willBeXfer) {
      _registerPayeeInCatalog(newPayee);
    }

    t.acc = targetAccId;
    t.date = newDate;
    t.memo = newMemo;
    t.amt = newSignedAmt;
    if (txRate != null && txRate > 0) {
      t.rate = txRate;
    }
    List<String>? resolvedTags;
    if (newTags != null) {
      final normalizedTags = normalizeTagList(newTags);
      if (normalizedTags.isNotEmpty) {
        _registerTagsInCatalog(normalizedTags);
      }
      resolvedTags = normalizedTags.isEmpty ? null : normalizedTags;
      t.tags = resolvedTags;
    }

    if (cAcc != null && cAcc.type == kCardType && cAcc.card != null) {
      if (newIk != null && newIk.isNotEmpty) {
        t.ik = newIk;
      } else if (accChanged || (newDate != oldDate && t.ik == null)) {
        t.ik = invKeyFor(cAcc.card!, newDate);
      }
    } else {
      t.ik = null;
    }

    if (wasXfer && willBeXfer) {
      final xfer = oldXfer;
      t.peer = newPeerId;
      t.cat = newCat;
      t.payee = newPayee;

      final int computedPeerAmt;
      double? curTxRate = t.rate;
      double? peerTxRate;

      if (curCurrency == peerCurrency) {
        computedPeerAmt = -newSignedAmt;
        if (curCurrency == 'BRL') {
          curTxRate = null;
          peerTxRate = null;
        } else {
          final resolvedRate = (txRate != null && txRate > 0)
              ? txRate
              : ((t.rate != null && t.rate! > 0)
                  ? t.rate!
                  : rateToBrl(curCurrency));
          curTxRate = resolvedRate;
          peerTxRate = resolvedRate;
        }
      } else {
        computedPeerAmt = peerSignedAmt ??
            -convertCents(
              newSignedAmt,
              fromCurrency: curCurrency,
              toCurrency: peerCurrency,
              rates: db.rates,
            );
        if (curCurrency == 'BRL' &&
            peerCurrency != 'BRL' &&
            newSignedAmt != 0 &&
            computedPeerAmt != 0) {
          peerTxRate = newSignedAmt.abs() / computedPeerAmt.abs();
          curTxRate = null;
        } else if (curCurrency != 'BRL' &&
            peerCurrency == 'BRL' &&
            newSignedAmt != 0 &&
            computedPeerAmt != 0) {
          curTxRate = computedPeerAmt.abs() / newSignedAmt.abs();
          peerTxRate = null;
        } else {
          curTxRate = curCurrency == 'BRL'
              ? null
              : (txRate ?? t.rate ?? rateToBrl(curCurrency));
          peerTxRate = peerCurrency == 'BRL' ? null : rateToBrl(peerCurrency);
        }
      }
      t.rate = curTxRate;

      for (int i = 0; i < db.txs.length; i++) {
        if (db.txs[i].xfer == xfer && db.txs[i].id != t.id) {
          final oldPeerAccId = db.txs[i].acc;
          final peerAccChanged = oldPeerAccId != newPeerId;
          db.txs[i].acc = newPeerId!;
          db.txs[i].peer = targetAccId;
          db.txs[i].cat = 'Transferência: ${cAcc?.name ?? ""}';
          db.txs[i].date = newDate;
          db.txs[i].payee = newPayee;
          db.txs[i].memo = newMemo;
          db.txs[i].amt = computedPeerAmt;
          db.txs[i].rate = peerTxRate;
          if (newTags != null) {
            db.txs[i].tags =
                resolvedTags == null ? null : List<String>.from(resolvedTags);
          }

          if (peerAcc != null &&
              peerAcc.type == kCardType &&
              peerAcc.card != null) {
            if (peerAccChanged ||
                newDate != oldDate ||
                db.txs[i].ik == null) {
              db.txs[i].ik = invKeyFor(peerAcc.card!, newDate);
            }
          } else {
            db.txs[i].ik = null;
          }
        }
      }
    } else if (wasXfer && !willBeXfer) {
      db.txs.removeWhere((x) => x.xfer == oldXfer && x.id != t.id);
      t.xfer = null;
      t.peer = null;
      t.cat = newCat;
    } else if (!wasXfer && willBeXfer) {
      final xid = uid();
      t.xfer = xid;
      t.peer = newPeerId;
      t.cat = newCat;
      t.payee = newPayee;

      final int computedPeerAmt;
      double? curTxRate = t.rate;
      double? peerTxRate;

      if (curCurrency == peerCurrency) {
        computedPeerAmt = -newSignedAmt;
        if (curCurrency == 'BRL') {
          curTxRate = null;
          peerTxRate = null;
        } else {
          final resolvedRate = (txRate != null && txRate > 0)
              ? txRate
              : ((t.rate != null && t.rate! > 0)
                  ? t.rate!
                  : rateToBrl(curCurrency));
          curTxRate = resolvedRate;
          peerTxRate = resolvedRate;
        }
      } else {
        computedPeerAmt = peerSignedAmt ??
            -convertCents(
              newSignedAmt,
              fromCurrency: curCurrency,
              toCurrency: peerCurrency,
              rates: db.rates,
            );
        if (curCurrency == 'BRL' &&
            peerCurrency != 'BRL' &&
            newSignedAmt != 0 &&
            computedPeerAmt != 0) {
          peerTxRate = newSignedAmt.abs() / computedPeerAmt.abs();
          curTxRate = null;
        } else if (curCurrency != 'BRL' &&
            peerCurrency == 'BRL' &&
            newSignedAmt != 0 &&
            computedPeerAmt != 0) {
          curTxRate = computedPeerAmt.abs() / newSignedAmt.abs();
          peerTxRate = null;
        } else {
          curTxRate = curCurrency == 'BRL'
              ? null
              : (txRate ?? t.rate ?? rateToBrl(curCurrency));
          peerTxRate = peerCurrency == 'BRL' ? null : rateToBrl(peerCurrency);
        }
      }
      t.rate = curTxRate;

      final peerIsCard = peerAcc?.type == kCardType && peerAcc?.card != null;
      final peerIk =
          peerIsCard ? invKeyFor(peerAcc!.card!, newDate) : null;
      db.txs.add(
        Transaction(
          id: uid(),
          acc: newPeerId!,
          peer: targetAccId,
          date: newDate,
          payee: newPayee,
          cat: 'Transferência: ${cAcc?.name ?? ""}',
          memo: newMemo,
          amt: computedPeerAmt,
          rec: t.rec,
          xfer: xid,
          ik: peerIk,
          rate: peerTxRate,
          tags: t.tags == null ? null : List<String>.from(t.tags!),
        ),
      );
    }

    if (scope == ScopeChoice.forward && t.recId != null && t.recSeq != null) {
      final recId = t.recId!;
      final baseSeq = t.recSeq!;
      final dateChanged = newDate != oldDate;
      t.payee = cleanPayee;
      t.cat = newCat;

      final rIdx = db.recs.indexWhere((r) => r.id == recId);
      if (rIdx != -1) {
        final freq = db.recs[rIdx].freq;
        db.recs[rIdx].acc = targetAccId;
        db.recs[rIdx].peer = willBeXfer ? newPeerId : null;
        db.recs[rIdx].payee = cleanPayee;
        db.recs[rIdx].cat = newCat;
        db.recs[rIdx].memo = newMemo;
        db.recs[rIdx].amt = newSignedAmt;
        if (dateChanged) {
          db.recs[rIdx].start = addFreqDate(newDate, freq, -(baseSeq - 1));
        }
      }

      final freq = (rIdx != -1 ? db.recs[rIdx].freq : t.recFreq) ?? 'monthly';
      final targetAccName = cAcc?.name ?? '';
      if (wasXfer && !willBeXfer) {
        db.txs.removeWhere((item) {
          if (item.recId != recId ||
              item.id == t.id ||
              (item.recSeq ?? 0) <= baseSeq ||
              item.rec) {
            return false;
          }
          return item.id.endsWith(':peer') ||
              (item.peer != null &&
                  oldPeerId != null &&
                  item.acc == oldPeerId &&
                  item.peer == oldAccId);
        });
      }

      final int futurePeerAmt = !willBeXfer
          ? -newSignedAmt
          : (curCurrency == peerCurrency
              ? -newSignedAmt
              : (peerSignedAmt ??
                  -convertCents(
                    newSignedAmt,
                    fromCurrency: curCurrency,
                    toCurrency: peerCurrency,
                    rates: db.rates,
                  )));

      for (int i = 0; i < db.txs.length; i++) {
        if (db.txs[i].recId == recId &&
            db.txs[i].id != t.id &&
            (db.txs[i].recSeq ?? 0) > baseSeq &&
            !db.txs[i].rec) {
          final isPeer = db.txs[i].id.endsWith(':peer') ||
              (wasXfer &&
                  db.txs[i].peer != null &&
                  oldPeerId != null &&
                  db.txs[i].acc == oldPeerId &&
                  db.txs[i].peer == oldAccId);
          if (isPeer && willBeXfer) {
            db.txs[i].acc = newPeerId!;
            db.txs[i].peer = targetAccId;
            db.txs[i].cat = 'Transferência: $targetAccName';
            db.txs[i].payee = cleanPayee;
            db.txs[i].memo = newMemo;
            db.txs[i].amt = futurePeerAmt;
            if (newTags != null) {
              db.txs[i].tags = resolvedTags == null
                  ? null
                  : List<String>.from(resolvedTags);
            }
          } else {
            db.txs[i].acc = targetAccId;
            db.txs[i].peer = willBeXfer ? newPeerId : null;
            if (!willBeXfer) {
              db.txs[i].xfer = null;
            }
            db.txs[i].payee = cleanPayee;
            db.txs[i].cat = newCat;
            db.txs[i].memo = newMemo;
            db.txs[i].amt = newSignedAmt;
            if (newTags != null) {
              db.txs[i].tags = resolvedTags == null
                  ? null
                  : List<String>.from(resolvedTags);
            }
          }
          if (dateChanged && db.txs[i].recSeq != null) {
            final step = db.txs[i].recSeq! - baseSeq;
            db.txs[i].date = addFreqDate(newDate, freq, step);
          }
          final itemAcc = accById(db.txs[i].acc);
          if (itemAcc != null &&
              itemAcc.type == kCardType &&
              itemAcc.card != null) {
            db.txs[i].ik = invKeyFor(itemAcc.card!, db.txs[i].date);
          } else {
            db.txs[i].ik = null;
          }
        }
      }
    } else if (scope == ScopeChoice.forward &&
        t.plan != null &&
        t.pn != null) {
      final plan = t.plan!;
      final basePn = t.pn!;
      final dateChanged = newDate != oldDate;
      t.payee = cleanPayee;
      t.cat = newCat;

      for (int i = 0; i < db.txs.length; i++) {
        if (db.txs[i].plan == plan &&
            db.txs[i].id != t.id &&
            (db.txs[i].pn ?? 0) > basePn &&
            !db.txs[i].rec) {
          if (accChanged) db.txs[i].acc = targetAccId;
          final opn = db.txs[i].pn ?? 1;
          db.txs[i].payee = cleanPayee;
          db.txs[i].cat = newCat;
          db.txs[i].memo = newMemo;
          db.txs[i].amt = newSignedAmt;
          if (newTags != null) {
            db.txs[i].tags =
                resolvedTags == null ? null : List<String>.from(resolvedTags);
          }
          if (dateChanged) {
            final step = opn - basePn;
            db.txs[i].date = addMonthsDate(newDate, step);
          }
          if (cAcc != null && cAcc.type == kCardType && cAcc.card != null) {
            final step = opn - basePn;
            final base =
                newIk ?? t.ik ?? invKeyFor(cAcc.card!, newDate);
            db.txs[i].ik = addMonthsYM(base, step);
          } else {
            db.txs[i].ik = null;
          }
        }
      }
    } else if (!willBeXfer) {
      if (t.pn != null && t.pt != null && t.plan != null) {
        t.payee = cleanPayee;
      } else {
        t.payee = newPayee;
      }
      t.cat = newCat;
    }

    syncRecs();
    syncCards();
    markIndexesDirty();
    save();

    final acc = accById(newAccId ?? t.acc);
    final accName = acc?.name ?? t.acc;
    final accCur = acc?.effectiveCurrency ?? baseCurrency;
    final prefix = isFromAi ? '[Assistente IA] ' : '';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.transaction,
      id: txId,
      summary:
          '${prefix}Lançamento alterado: "$newPayee" em $accName, ${formatCurrency(newSignedAmt, accCur)} ($newCatSelection)',
      details: isFromAi ? {'source': 'ai_assistant'} : null,
    );
  }

  void deleteTransaction(
    String txId,
    ScopeChoice scope, {
    bool isFromAi = false,
  }) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final t = db.txs[idx];
    if (t.auto == true) return;

    if (t.recId != null) {
      final recId = t.recId!;
      if (scope == ScopeChoice.all) {
        db.recs.removeWhere((r) => r.id == recId);
        db.txs.removeWhere((x) =>
            x.recId == recId &&
            (!x.rec || x.id == t.id || (t.xfer != null && x.xfer == t.xfer)));
      } else if (scope == ScopeChoice.forward && t.recSeq != null) {
        final seq = t.recSeq!;
        final rIdx = db.recs.indexWhere((r) => r.id == recId);
        if (rIdx != -1) {
          db.recs[rIdx].end = addDaysDate(t.date, -1);
        }
        db.txs.removeWhere((x) =>
            x.recId == recId &&
            (x.recSeq ?? 0) >= seq &&
            (!x.rec || x.id == t.id || (t.xfer != null && x.xfer == t.xfer)));
      } else {
        if (t.xfer != null) {
          db.txs.removeWhere((x) => x.xfer == t.xfer);
        } else {
          db.txs.removeWhere((x) => x.id == t.id);
        }
      }
    } else if (t.plan != null) {
      final plan = t.plan!;
      if (scope == ScopeChoice.all) {
        db.txs.removeWhere((x) => x.plan == plan && (!x.rec || x.id == t.id));
      } else if (scope == ScopeChoice.forward && t.pn != null) {
        final pn = t.pn!;
        db.txs.removeWhere((x) =>
            x.plan == plan && (x.pn ?? 0) >= pn && (!x.rec || x.id == t.id));
      } else {
        db.txs.removeWhere((x) => x.id == t.id);
      }
    } else if (t.xfer != null) {
      db.txs.removeWhere((x) => x.xfer == t.xfer);
    } else {
      db.txs.removeWhere((x) => x.id == t.id);
    }

    syncCards();
    markIndexesDirty();
    save();

    final acc = accById(t.acc);
    final accName = acc?.name ?? t.acc;
    final accCur = acc?.effectiveCurrency ?? baseCurrency;
    final scopeLabel = scope == ScopeChoice.all
        ? ' (todos do plano/recorrência)'
        : (scope == ScopeChoice.forward ? ' (este e futuros)' : '');
    final prefix = isFromAi ? '[Assistente IA] ' : '';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.transaction,
      id: txId,
      summary:
          '${prefix}Lançamento excluído: "${t.payee}" em $accName, ${formatCurrency(t.amt, accCur)}$scopeLabel',
      details: isFromAi ? {'source': 'ai_assistant'} : null,
    );
  }

  BatchDeletePreview previewBatchDelete({
    String? accountId,
    required bool isAllTime,
    required String startDate,
    required String endDate,
    bool deleteTransferCounterparts = true,
  }) {
    final matchingIds = <String>{};
    final transferKeys = <String>{};

    final cleanStart =
        startDate.compareTo(endDate) <= 0 ? startDate : endDate;
    final cleanEnd = startDate.compareTo(endDate) <= 0 ? endDate : startDate;

    for (final tx in db.txs) {
      if (tx.auto == true) continue;
      final accMatches =
          (accountId == null || accountId.isEmpty) || (tx.acc == accountId);
      final dateMatches = isAllTime ||
          (tx.date.compareTo(cleanStart) >= 0 &&
              tx.date.compareTo(cleanEnd) <= 0);
      if (accMatches && dateMatches) {
        matchingIds.add(tx.id);
        if (deleteTransferCounterparts && tx.xfer != null) {
          transferKeys.add(tx.xfer!);
        }
      }
    }

    if (deleteTransferCounterparts && transferKeys.isNotEmpty) {
      for (final tx in db.txs) {
        if (tx.auto == true) continue;
        if (tx.xfer != null && transferKeys.contains(tx.xfer!)) {
          matchingIds.add(tx.id);
        }
      }
    }

    int income = 0;
    int expense = 0;
    final accSet = <String>{};

    for (final tx in db.txs) {
      if (matchingIds.contains(tx.id)) {
        accSet.add(tx.acc);
        if (tx.amt > 0) {
          income += tx.amt;
        } else {
          expense += tx.amt;
        }
      }
    }

    return BatchDeletePreview(
      count: matchingIds.length,
      incomeCents: income,
      expenseCents: expense,
      netCents: income + expense,
      affectedAccountsCount: accSet.length,
    );
  }

  int executeBatchDelete({
    String? accountId,
    required bool isAllTime,
    required String startDate,
    required String endDate,
    bool deleteTransferCounterparts = true,
  }) {
    final matchingIds = <String>{};
    final transferKeys = <String>{};

    final cleanStart =
        startDate.compareTo(endDate) <= 0 ? startDate : endDate;
    final cleanEnd = startDate.compareTo(endDate) <= 0 ? endDate : startDate;

    for (final tx in db.txs) {
      if (tx.auto == true) continue;
      final accMatches =
          (accountId == null || accountId.isEmpty) || (tx.acc == accountId);
      final dateMatches = isAllTime ||
          (tx.date.compareTo(cleanStart) >= 0 &&
              tx.date.compareTo(cleanEnd) <= 0);
      if (accMatches && dateMatches) {
        matchingIds.add(tx.id);
        if (tx.xfer != null) {
          transferKeys.add(tx.xfer!);
        }
      }
    }

    if (deleteTransferCounterparts && transferKeys.isNotEmpty) {
      for (final tx in db.txs) {
        if (tx.auto == true) continue;
        if (tx.xfer != null && transferKeys.contains(tx.xfer!)) {
          matchingIds.add(tx.id);
        }
      }
    } else if (!deleteTransferCounterparts && transferKeys.isNotEmpty) {
      for (int i = 0; i < db.txs.length; i++) {
        if (!matchingIds.contains(db.txs[i].id) &&
            db.txs[i].xfer != null &&
            transferKeys.contains(db.txs[i].xfer!)) {
          db.txs[i].xfer = null;
          db.txs[i].peer = null;
        }
      }
    }

    if (matchingIds.isEmpty) return 0;

    final initialCount = db.txs.length;
    db.txs.removeWhere((t) => matchingIds.contains(t.id));
    final deletedCount = initialCount - db.txs.length;

    syncCards();
    markIndexesDirty();
    rebuildIndexes();
    save(immediate: true);

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.batchDelete,
      entity: AuditEntity.transaction,
      summary: 'Limpeza em lote: $deletedCount lançamentos excluídos '
          '(Período: ${isAllTime ? "Todo o histórico" : "$cleanStart a $cleanEnd"})',
    );

    return deletedCount;
  }

  // MARK: - Smart Predictions Adjustment

  void setPredMode(String mode) {
    if (db.predMode == mode) return;
    db.predMode = mode;
    save();
    notifyListeners();
  }

  void setPredMonths(int months) {
    if (db.predMonths == months) return;
    db.predMonths = months;
    save();
    notifyListeners();
  }

  /// Retorna o mês atual real do calendário no formato 'YYYY-MM'.
  String get realCurrentMonthYM => todayISO().substring(0, 7);

  /// Retorna o último mês ('YYYY-MM') coberto pelo horizonte `db.predMonths`
  /// quando iniciado a partir de [baseMonthYM] (padrão: `realCurrentMonthYM`).
  String predictionsHorizonEndMonth({String? baseMonthYM}) {
    final start = (baseMonthYM != null && baseMonthYM.trim().isNotEmpty)
        ? baseMonthYM.trim()
        : realCurrentMonthYM;
    final count = db.predMonths > 0 ? db.predMonths : 3;
    return addMonthsYM(start, count - 1);
  }

  /// Verifica se o [selectedMonthYM] ultrapassa o horizonte de `db.predMonths`
  /// meses configurados a partir do mês atual real ([currentMonthOverride] para testes).
  bool isSelectedMonthBeyondPredictionsHorizon(
    String selectedMonthYM, {
    String? currentMonthOverride,
  }) {
    final currentYM =
        (currentMonthOverride != null && currentMonthOverride.trim().isNotEmpty)
            ? currentMonthOverride.trim()
            : realCurrentMonthYM;
    final horizonEnd = predictionsHorizonEndMonth(baseMonthYM: currentYM);
    return selectedMonthYM.trim().compareTo(horizonEnd) > 0;
  }

  /// Resolve o mês inicial para a rotina de abatimento de previsões:
  /// Por padrão retorna sempre o mês atual real ([currentMonthOverride] ou `realCurrentMonthYM`).
  /// Caso [selectedMonthYM] seja maior que o horizonte `predMonths` e [useSelectedWhenBeyond]
  /// seja `true`, retorna [selectedMonthYM].
  String resolvePredictionsStartMonth({
    String? selectedMonthYM,
    String? currentMonthOverride,
    bool useSelectedWhenBeyond = false,
  }) {
    final currentYM =
        (currentMonthOverride != null && currentMonthOverride.trim().isNotEmpty)
            ? currentMonthOverride.trim()
            : realCurrentMonthYM;
    if (selectedMonthYM != null &&
        selectedMonthYM.trim().isNotEmpty &&
        useSelectedWhenBeyond &&
        isSelectedMonthBeyondPredictionsHorizon(
          selectedMonthYM,
          currentMonthOverride: currentYM,
        )) {
      return selectedMonthYM.trim();
    }
    return currentYM;
  }

  PredictionsAdjustResult adjustPredictions([String? targetMonth]) {
    final startMonth = (targetMonth != null && targetMonth.trim().isNotEmpty)
        ? targetMonth.trim()
        : realCurrentMonthYM;
    final invoiceMode = db.predMode == 'invoice';
    final count = db.predMonths > 0 ? db.predMonths : 3;
    final months = List.generate(count, (i) => addMonthsYM(startMonth, i));

    // Grupos de abatimento: previsões + lançamentos que as abatem
    final groups = <({String cat, List<Transaction> preds, List<Transaction> spent, String label})>[];
    var allPredCount = 0;
    final cardCfgs = <String, CardConfig>{
      for (final a in db.accounts)
        if (a.card != null) a.id: a.card!,
    };

    for (final m in months) {
      final monthTxs =
          db.txs.where((t) => t.date.startsWith(m) && t.auto != true).toList();
      final predTxs =
          monthTxs.where((t) => isPredictionPayee(t.payee)).toList();
      allPredCount += predTxs.length;
      if (predTxs.isEmpty) continue;

      final predsByCategory = <String, List<Transaction>>{};
      for (final pt in predTxs) {
        predsByCategory.putIfAbsent(pt.cat, () => []).add(pt);
      }

      final monthLabel =
          (months.length > 1 && m != startMonth) ? ' • ${fmtMonth(m)}' : '';

      predsByCategory.forEach((cat, preds) {
        final List<Transaction> spent;
        if (invoiceMode) {
          // No modo por fatura: despesas bancárias com data do mês + compras de cartão cuja fatura vence no mês
          spent = db.txs.where((t) {
            if (t.auto == true || t.cat != cat || t.xfer != null) return false;
            if (isPredictionPayee(t.payee)) return false;
            final cfg = cardCfgs[t.acc];
            if (cfg != null) {
              return (t.ik ?? invKeyFor(cfg, t.date)) == m;
            } else {
              return t.date.startsWith(m);
            }
          }).toList();
        } else {
          // No modo por mês: todas as despesas com data do mês
          spent = monthTxs
              .where((t) =>
                  t.cat == cat && !isPredictionPayee(t.payee) && t.xfer == null)
              .toList();
        }
        groups.add((cat: cat, preds: preds, spent: spent, label: monthLabel));
      });
    }

    if (allPredCount == 0) {
      final periodLabel = months.length > 1
          ? '${fmtMonth(months.first)} a ${fmtMonth(months.last)}'
          : fmtMonth(startMonth);
      final res = PredictionsAdjustResult(
        title: 'Ajustar Previsões',
        message:
            'Nenhum lançamento com descrição iniciando por "Previsão" foi encontrado em $periodLabel.',
        hasExhausted: false,
        items: const [],
        month: startMonth,
        totalDeductedCents: 0,
      );
      lastPredictionsResult = res;
      notifyListeners();
      return res;
    }

    final adjustedItems = <String>[];
    final exhaustedItems = <String>[];
    final unchangedItems = <String>[];
    final detailedItems = <PredictionAdjustItem>[];
    int totalDeductedCents = 0;
    final idsToDelete = <String>{};

    for (final group in groups) {
      final cat = group.cat;
      final catPreds = group.preds;
      final otherTxs = group.spent;

      int netSpent = 0;
      for (final ot in otherTxs) {
        if (ot.amt < 0) {
          netSpent += ot.amt.abs();
        } else if (ot.amt > 0) {
          netSpent -= ot.amt;
        }
      }
      if (netSpent < 0) netSpent = 0;

      int remainingExpensesToAbate = netSpent;

      for (final pred in catPreds) {
        final idx = db.txs.indexWhere((t) => t.id == pred.id);
        if (idx == -1) continue;
        // Se a previsão já está com valor R$ 0,00 (zerada pela rotina ou manualmente
        // pelo usuário), não faz nenhum ajuste nem recalcula/restaura o saldo.
        if (db.txs[idx].amt == 0) {
          final zeroedBase = parseBaseFromMemo(pred.memo) ?? 0;
          final consumed = zeroedBase < remainingExpensesToAbate
              ? zeroedBase
              : remainingExpensesToAbate;
          remainingExpensesToAbate -= consumed;
          continue;
        }
        final base = parseBaseFromMemo(pred.memo) ?? pred.amt.abs();
        final deduction =
            base < remainingExpensesToAbate ? base : remainingExpensesToAbate;
        final newRemaining = base - deduction;
        remainingExpensesToAbate -= deduction;
        totalDeductedCents += deduction;

        final accName = accById(pred.acc)?.name ?? 'Conta';
        final catLabel =
            (cat.isEmpty ? 'Sem categoria' : cat) + group.label;

        if (newRemaining > 0) {
          final sign = pred.amt < 0 ? -1 : 1;
          final newSigned = sign * newRemaining;
          final newMemo = memoWithBaseTag(pred.memo, base);
          final wasChanged =
              (db.txs[idx].amt != newSigned || db.txs[idx].memo != newMemo);

          db.txs[idx].amt = newSigned;
          db.txs[idx].memo = newMemo;

          final predCur = accById(pred.acc)?.effectiveCurrency ?? baseCurrency;
          if (wasChanged) {
            adjustedItems.add(
              '• ${pred.payee} (${fmtDate(pred.date)} • $accName • $catLabel):\n  Ajustada para ${formatCurrency(newRemaining, predCur)} (Base original: ${formatCurrency(base, predCur)} − Gastos da categoria: ${formatCurrency(netSpent, predCur)})',
            );
            detailedItems.add(
              PredictionAdjustItem(
                payee: pred.payee,
                date: pred.date,
                accountName: accName,
                category: catLabel,
                baseCents: base,
                spentCents: netSpent,
                remainingCents: newRemaining,
                status: PredictionAdjustStatus.adjusted,
              ),
            );
          } else {
            unchangedItems.add(
              '• ${pred.payee} (${fmtDate(pred.date)} • $accName • $catLabel):\n  Mantida em ${formatCurrency(newRemaining, predCur)} (Base: ${formatCurrency(base, predCur)} − Gastos: ${formatCurrency(netSpent, predCur)})',
            );
            detailedItems.add(
              PredictionAdjustItem(
                payee: pred.payee,
                date: pred.date,
                accountName: accName,
                category: catLabel,
                baseCents: base,
                spentCents: netSpent,
                remainingCents: newRemaining,
                status: PredictionAdjustStatus.unchanged,
              ),
            );
          }
        } else {
          final predCur = accById(pred.acc)?.effectiveCurrency ?? baseCurrency;
          final idx = db.txs.indexWhere((t) => t.id == pred.id);
          if (idx != -1) {
            final sign = pred.amt < 0 ? -1 : 1;
            db.txs[idx].amt = sign * 0;
            db.txs[idx].memo = memoWithBaseTag(pred.memo, base);
          }
          exhaustedItems.add(
            '• ${pred.payee} (${fmtDate(pred.date)} • $accName • $catLabel):\n  Previsão esgotada (zerada)! Teto atingido (Base: ${formatCurrency(base, predCur)} atingida por ${formatCurrency(netSpent, predCur)} em gastos).',
          );
          detailedItems.add(
            PredictionAdjustItem(
              payee: pred.payee,
              date: pred.date,
              accountName: accName,
              category: catLabel,
              baseCents: base,
              spentCents: netSpent,
              remainingCents: 0,
              status: PredictionAdjustStatus.exhausted,
            ),
          );
        }
      }
    }

    if (idsToDelete.isNotEmpty) {
      db.txs.removeWhere((t) => idsToDelete.contains(t.id));
    }

    syncCards();
    markIndexesDirty();
    rebuildIndexes();
    save(immediate: true);

    final sections = <String>[];
    if (exhaustedItems.isNotEmpty) {
      sections.add(
        '⚠️ PREVISÕES ESGOTADAS (ZERADAS):\n${exhaustedItems.join("\n\n")}',
      );
    }
    if (adjustedItems.isNotEmpty) {
      sections.add('✓ PREVISÕES AJUSTADAS:\n${adjustedItems.join("\n\n")}');
    }
    if (unchangedItems.isNotEmpty &&
        adjustedItems.isEmpty &&
        exhaustedItems.isEmpty) {
      sections.add(
        'ℹ️ PREVISÕES JÁ ATUALIZADAS:\n${unchangedItems.join("\n\n")}',
      );
    }
    if (sections.isEmpty) {
      sections.add(
        'Todas as previsões do período já estão atualizadas ou zeradas (R\$ 0,00). Nenhum ajuste necessário.',
      );
    }

    final String title;
    if (exhaustedItems.isNotEmpty) {
      title = 'Ajuste de Previsões — Previsão Esgotada';
    } else if (adjustedItems.isNotEmpty) {
      title = 'Previsões Ajustadas com Sucesso';
    } else {
      title = 'Previsões em Dia';
    }

    final result = PredictionsAdjustResult(
      title: title,
      message: sections.join('\n\n'),
      hasExhausted: exhaustedItems.isNotEmpty,
      items: detailedItems,
      month: startMonth,
      totalDeductedCents: totalDeductedCents,
    );
    lastPredictionsResult = result;
    notifyListeners();
    return result;
  }

  // MARK: - Category & Budget Actions

  String? saveCategory({
    String? editingPath,
    required String name,
    String? parent,
    required String type,
    bool includeInReports = true,
    bool? includeInCashFlow,
    bool? blocked,
    String? icon,
    String? color,
    bool updateIcon = false,
    bool updateColor = false,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Informe o nome da categoria.';
    if (trimmed.contains(kCategorySep)) {
      return 'O nome não pode conter "$kCategorySep".';
    }

    final cleanParent = (parent != null && parent.isEmpty) ? null : parent;
    final existing = editingPath != null
        ? db.cats.where((c) => c.path == editingPath).firstOrNull
        : null;
    bool? resolvedBlocked = blocked;
    if (resolvedBlocked == null && editingPath != null) {
      resolvedBlocked = existing?.blocked;
    }
    final bool? resolvedIncludeInCashFlow = includeInCashFlow ??
        (editingPath != null ? existing?.includeInCashFlow : true);
    final String? cleanIcon =
        (icon != null && icon.trim().isNotEmpty) ? icon.trim() : null;
    final String? cleanColor =
        (color != null && color.trim().isNotEmpty) ? color.trim() : null;
    final String? resolvedIcon = (editingPath == null || updateIcon)
        ? cleanIcon
        : existing?.icon;
    final String? resolvedColor = (editingPath == null || updateColor)
        ? cleanColor
        : existing?.color;
    final newItem = CategoryItem(
      name: trimmed,
      parent: cleanParent,
      type: type,
      includeInReports: includeInReports,
      includeInCashFlow: resolvedIncludeInCashFlow,
      blocked: (resolvedBlocked == true) ? true : null,
      icon: resolvedIcon,
      color: resolvedColor,
    );
    final newPath = newItem.path;

    if (db.cats.any((c) =>
        c.path.toLowerCase() == newPath.toLowerCase() &&
        c.path != editingPath)) {
      return 'Essa categoria já existe.';
    }

    if (editingPath != null) {
      final idx = db.cats.indexWhere((c) => c.path == editingPath);
      if (idx != -1) {
        final oldCat = db.cats[idx];
        if (oldCat.parent == null &&
            cleanParent != null &&
            db.cats.any((c) => c.parent == oldCat.name)) {
          return 'Esta categoria possui subcategorias e não pode virar subcategoria.';
        }

        db.cats[idx] = newItem;

        if (resolvedBlocked == true) {
          if (editingPath != null) {
            db.budgets.remove(editingPath);
          }
          db.budgets.remove(newPath);
        }

        if (oldCat.parent == null) {
          final blockChanged = oldCat.isBlocked != (resolvedBlocked == true);
          for (int i = 0; i < db.cats.length; i++) {
            if (db.cats[i].parent == oldCat.name) {
              db.cats[i].parent = cleanParent ?? trimmed;
              db.cats[i].type = type;
              if (blockChanged) {
                db.cats[i].blocked = (resolvedBlocked == true) ? true : null;
              }
              if (resolvedBlocked == true) {
                db.budgets.remove(db.cats[i].path);
              }
            }
          }
        }

        if (editingPath != newPath) {
          for (int i = 0; i < db.txs.length; i++) {
            if (db.txs[i].cat == editingPath) {
              db.txs[i].cat = newPath;
            } else if (oldCat.parent == null &&
                db.txs[i].cat.startsWith('${oldCat.name}$kCategorySep')) {
              final suffix = db.txs[i].cat
                  .substring('${oldCat.name}$kCategorySep'.length);
              db.txs[i].cat = '$trimmed$kCategorySep$suffix';
            }
          }
          for (int i = 0; i < db.recs.length; i++) {
            if (db.recs[i].cat == editingPath) {
              db.recs[i].cat = newPath;
            } else if (oldCat.parent == null &&
                db.recs[i].cat.startsWith('${oldCat.name}$kCategorySep')) {
              final suffix = db.recs[i].cat
                  .substring('${oldCat.name}$kCategorySep'.length);
              db.recs[i].cat = '$trimmed$kCategorySep$suffix';
            }
          }
          final bVal = db.budgets.remove(editingPath);
          if (bVal != null) {
            db.budgets[newPath] = bVal;
          }
          if (oldCat.parent == null) {
            final oldPrefix = '${oldCat.name}$kCategorySep';
            final newPrefix = '$trimmed$kCategorySep';
            final subBudgetsToMigrate = <String, int>{};
            db.budgets.removeWhere((k, v) {
              if (k.startsWith(oldPrefix)) {
                final suffix = k.substring(oldPrefix.length);
                subBudgetsToMigrate['$newPrefix$suffix'] = v;
                return true;
              }
              return false;
            });
            db.budgets.addAll(subBudgetsToMigrate);
          }
        }
      }
    } else {
      db.cats.add(newItem);
    }

    db.cats.sort(byCatSort);
    rebuildIndexes();
    save();

    final actionType = editingPath != null ? AuditAction.update : AuditAction.create;
    final summaryStr = editingPath != null
        ? 'Categoria alterada: "$newPath" (anterior: "$editingPath", tipo: $type)'
        : 'Nova categoria criada: "$newPath" (tipo: $type)';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: actionType,
      entity: AuditEntity.category,
      summary: summaryStr,
    );

    return null;
  }

  Set<String> affectedCategoryPaths(String path) {
    final target = db.cats.where((c) => c.path == path).firstOrNull;
    if (target == null) return {path};
    final isTop = target.parent == null || target.parent!.isEmpty;
    return db.cats
        .where((c) => c.path == path || (isTop && c.parent == target.name))
        .map((c) => c.path)
        .toSet();
  }

  int categoryUsageCount(String path) {
    final affected = affectedCategoryPaths(path);
    return db.txs.where((t) => affected.contains(t.cat)).length;
  }

  void deleteCategory(String path, {String replacement = 'Outros'}) {
    final target = db.cats.where((c) => c.path == path).firstOrNull;
    if (target == null) return;
    final affected = affectedCategoryPaths(path);

    final usedInTxs = db.txs.any((t) => affected.contains(t.cat)) ||
        db.recs.any((r) => affected.contains(r.cat));
    if (usedInTxs &&
        replacement.isNotEmpty &&
        !db.cats
            .any((c) => c.path == replacement && !affected.contains(c.path))) {
      final parts = replacement.split(kCategorySep);
      if (parts.length > 1) {
        db.cats.add(
          CategoryItem(
              name: parts[1], parent: parts[0], type: target.type),
        );
      } else {
        db.cats.add(
          CategoryItem(name: replacement, parent: null, type: target.type),
        );
      }
    }

    for (int i = 0; i < db.txs.length; i++) {
      if (affected.contains(db.txs[i].cat)) {
        db.txs[i].cat = replacement;
      }
    }
    for (int i = 0; i < db.recs.length; i++) {
      if (affected.contains(db.recs[i].cat)) {
        db.recs[i].cat = replacement;
      }
    }
    for (final ap in affected) {
      db.budgets.remove(ap);
    }
    db.cats.removeWhere((c) => affected.contains(c.path));
    db.cats.sort(byCatSort);
    rebuildIndexes();
    save();

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.category,
      summary: 'Categoria excluída: "$path" (lançamentos movidos para "$replacement")',
    );
  }

  void setBudget(String categoryPath, int cents) {
    if (cents > 0) {
      db.budgets[categoryPath] = cents;
    } else {
      db.budgets.remove(categoryPath);
    }
    save();
  }

  /// Sanitiza e reconcilia limites de gastos (budgets) órfãos após renomeações
  /// de categorias principais ou exclusões legadas.
  int sanitizeAndReconcileBudgets() {
    int modified = 0;

    // Remove qualquer limite de categoria que esteja bloqueada
    for (final cat in db.cats) {
      if (cat.isBlocked) {
        if (db.budgets.remove(cat.path) != null) {
          modified++;
        }
      }
    }

    final validPaths = db.cats.map((c) => c.path).toSet();
    final topCatNames =
        db.cats.where((c) => c.parent == null).map((c) => c.name).toSet();
    final orphanKeys =
        db.budgets.keys.where((k) => !validPaths.contains(k)).toList();

    for (final orphan in orphanKeys) {
      final val = db.budgets[orphan];
      if (val == null) continue;

      if (orphan.contains(kCategorySep)) {
        final parts = orphan.split(kCategorySep);
        final oldParent = parts[0].trim();
        final subName = parts.sublist(1).join(kCategorySep).trim();

        // Se a categoria principal antiga não existe mais:
        if (!topCatNames.contains(oldParent)) {
          // Busca subcategoria correspondente pelo nome
          final candidates = db.cats
              .where((c) =>
                  c.parent != null &&
                  c.name.toLowerCase() == subName.toLowerCase())
              .toList();

          CategoryItem? target;
          if (candidates.length == 1) {
            target = candidates.first;
          } else if (candidates.length > 1) {
            // Se houver mais de uma, prioriza a que tem transações cadastradas
            final withTxs = candidates
                .where((c) => db.txs.any((t) => t.cat == c.path))
                .toList();
            if (withTxs.length == 1) {
              target = withTxs.first;
            } else {
              // Ou a única candidata que ainda não tem limite definido
              final withoutBudget = candidates
                  .where((c) => (db.budgets[c.path] ?? 0) == 0)
                  .toList();
              if (withoutBudget.length == 1) {
                target = withoutBudget.first;
              }
            }
          }

          if (target != null) {
            // Migra o limite para a nova categoria se ainda estiver zerado/indefinido
            if ((db.budgets[target.path] ?? 0) == 0) {
              db.budgets[target.path] = val;
            }
            db.budgets.remove(orphan);
            modified++;
            continue;
          }
        }
      }

      // Se não há categoria correspondente ativa no sistema, remove chave órfã
      db.budgets.remove(orphan);
      modified++;
    }

    return modified;
  }

  String? commentForPeriod(String periodKey) => db.comments[periodKey];

  void setCommentForPeriod(String periodKey, String? comment) {
    final text = comment?.trim() ?? '';
    if (text.isEmpty) {
      if (db.comments.containsKey(periodKey)) {
        db.comments.remove(periodKey);
        save();
      }
    } else {
      if (db.comments[periodKey] != text) {
        db.comments[periodKey] = text;
        save();
      }
    }
  }

  bool isCategoryIncludedInReports(String catPath) {
    rebuildIndexesIfNeeded();
    final exact = _cachedCatsByPath[catPath.toLowerCase()];
    if (exact != null) return exact.effectiveIncludeInReports;
    final parts = catPath.split(kCategorySep);
    if (parts.length > 1) {
      final parent = _cachedCatsByPath[parts[0].trim().toLowerCase()];
      if (parent != null &&
          parent.parent == null &&
          !parent.effectiveIncludeInReports) {
        return false;
      }
    }
    final norm = removeDiacritics(catPath).toLowerCase();
    if (norm.contains('transferencia') || norm.contains('transferencias')) {
      return false;
    }
    return true;
  }

  bool isCategoryIncludedInCashFlow(String catPath) {
    rebuildIndexesIfNeeded();
    final exact = _cachedCatsByPath[catPath.toLowerCase()];
    if (exact != null) return exact.effectiveIncludeInCashFlow;
    final parts = catPath.split(kCategorySep);
    if (parts.length > 1) {
      final parent = _cachedCatsByPath[parts[0].trim().toLowerCase()];
      if (parent != null &&
          parent.parent == null &&
          !parent.effectiveIncludeInCashFlow) {
        return false;
      }
    }
    return true;
  }

  bool isCategoryBlocked(String catPath) {
    for (final cat in db.cats) {
      if (cat.path.toLowerCase() == catPath.toLowerCase()) {
        return cat.isBlocked;
      }
    }
    final parts = catPath.split(kCategorySep);
    if (parts.length > 1) {
      final parentName = parts[0].trim();
      for (final cat in db.cats) {
        if (cat.name.toLowerCase() == parentName.toLowerCase() &&
            cat.parent == null) {
          if (cat.isBlocked) return true;
        }
      }
    }
    return false;
  }

  void toggleCategoryBlocked(String catPath) {
    final idx = db.cats.indexWhere((c) => c.path == catPath);
    if (idx == -1) return;
    final cat = db.cats[idx];
    final newBlocked = !cat.isBlocked;
    cat.blocked = newBlocked ? true : null;

    if (newBlocked) {
      db.budgets.remove(cat.path);
    }

    // Se bloquear uma categoria pai, bloqueia recursivamente suas subcategorias
    if (cat.parent == null) {
      for (int i = 0; i < db.cats.length; i++) {
        if (db.cats[i].parent == cat.name) {
          db.cats[i].blocked = newBlocked ? true : null;
          if (newBlocked) {
            db.budgets.remove(db.cats[i].path);
          }
        }
      }
    }

    save();
    notifyListeners();

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.category,
      summary: 'Categoria "${cat.path}" ${newBlocked ? "bloqueada" : "desbloqueada"} para novos lançamentos',
    );
  }

  // MARK: - Monthly Report Builder

  MonthlyReportData buildMonthlyReport(
    String monthYM, {
    Set<String>? accountFilterIds,
    bool isAnnual = false,
    CashFlowStatusFilter statusFilter = CashFlowStatusFilter.all,
    String? tagFilter,
  }) {
    String reportCurrency = baseCurrency;
    if (accountFilterIds != null && accountFilterIds.isNotEmpty) {
      final filteredCurrencies = db.accounts
          .where((a) => accountFilterIds.contains(a.id))
          .map((a) => a.effectiveCurrency)
          .toSet();
      if (filteredCurrencies.length == 1) {
        reportCurrency = filteredCurrencies.first;
      }
    }

    int convertToReport(Transaction t, int rawCents) {
      final fromCur = accById(t.acc)?.effectiveCurrency ?? 'BRL';
      if (fromCur == reportCurrency) return rawCents;
      if (t.rate != null && t.rate! > 0) {
        final toBrl = reportCurrency == 'BRL' ? 1.0 : rateToBrl(reportCurrency);
        if (toBrl > 0) {
          return (rawCents * (t.rate! / toBrl)).round();
        }
      }
      return convertCents(
        rawCents,
        fromCurrency: fromCur,
        toCurrency: reportCurrency,
        rates: db.rates,
      );
    }

    final rawTxs = isAnnual
        ? db.txs.where((t) => t.date.startsWith('${monthYM.substring(0, 4)}-')).toList()
        : monthTransactions(monthYM);
    final txs = rawTxs.where((tx) {
      if (accountFilterIds != null &&
          accountFilterIds.isNotEmpty &&
          !accountFilterIds.contains(tx.acc)) {
        return false;
      }
      if (tx.xfer != null || tx.peer != null) return false;
      if (!isCategoryIncludedInReports(tx.cat)) return false;
      switch (statusFilter) {
        case CashFlowStatusFilter.all:
          break;
        case CashFlowStatusFilter.reconciledOnly:
          if (!tx.rec) return false;
          break;
        case CashFlowStatusFilter.pendingOnly:
          if (tx.rec) return false;
          break;
      }
      if (tagFilter != null && tagFilter.isNotEmpty && tagFilter != 'all') {
        final txTags = tx.tags ?? const <String>[];
        if (tagFilter == '__untagged__') {
          if (txTags.isNotEmpty) return false;
        } else {
          final normTag = tagFilter.trim().toLowerCase();
          if (!txTags.any((t) => t.trim().toLowerCase() == normTag)) {
            return false;
          }
        }
      }
      return true;
    }).toList();

    ({List<CategoryGroupStat> groups, int grandTotal}) buildSection(
        bool positive) {
      final filtered =
          txs.where((t) => positive ? t.amt > 0 : t.amt < 0).toList();
      final map = <String, ({int total, Map<String, int> subs})>{};
      int grand = 0;

      for (final t in filtered) {
        final v = convertToReport(t, t.amt.abs());
        grand += v;
        final parts =
            t.cat.isEmpty ? ['Sem categoria'] : t.cat.split(kCategorySep);
        final top = parts[0];
        final prev = map[top] ?? (total: 0, subs: <String, int>{});
        final newTotal = prev.total + v;
        final subs = Map<String, int>.from(prev.subs);
        if (parts.length > 1) {
          final sub = parts[1];
          subs[sub] = (subs[sub] ?? 0) + v;
        }
        map[top] = (total: newTotal, subs: subs);
      }

      final groups = map.entries.map((entry) {
        final key = entry.key;
        final val = entry.value;
        final topPct =
            grand > 0 ? ((val.total / grand) * 100.0).round() : 0;
        final subs = val.subs.entries.map((s) {
          final subPct =
              val.total > 0 ? ((s.value / val.total) * 100.0).round() : 0;
          return SubCategoryStat(
            name: s.key,
            amount: s.value,
            percentage: subPct,
          );
        }).toList()
          ..sort((a, b) => b.amount.compareTo(a.amount));

        return CategoryGroupStat(
          name: key,
          total: val.total,
          percentage: topPct,
          subs: subs,
        );
      }).toList()
        ..sort((a, b) => b.total.compareTo(a.total));

      return (groups: groups, grandTotal: grand);
    }

    final inc = buildSection(true);
    final exp = buildSection(false);
    final net = inc.grandTotal - exp.grandTotal;
    final rate = inc.grandTotal > 0
        ? ((net / inc.grandTotal) * 100.0).round()
        : 0;

    int incInBase = 0;
    int expInBase = 0;
    if (reportCurrency == baseCurrency) {
      incInBase = inc.grandTotal;
      expInBase = exp.grandTotal;
    } else {
      for (final t in txs) {
        final fromCur = accById(t.acc)?.effectiveCurrency ?? 'BRL';
        final conv = convertToBase(t.amt.abs(), fromCur, txRateToBrl: t.rate);
        if (t.amt > 0) {
          incInBase += conv;
        } else if (t.amt < 0) {
          expInBase += conv;
        }
      }
    }

    return MonthlyReportData(
      monthYM: monthYM,
      incomeGroups: inc.groups,
      expenseGroups: exp.groups,
      totalIncome: inc.grandTotal,
      totalExpense: exp.grandTotal,
      netTotal: net,
      savingsRate: rate,
      currency: reportCurrency,
      totalIncomeInBase: incInBase,
      totalExpenseInBase: expInBase,
      netTotalInBase: incInBase - expInBase,
    );
  }

  // MARK: - Importers & Exporters Integration

  ImportSummary importCSVBytes(
    Uint8List bytes, {
    String? targetAccountId,
    bool allowDuplicates = false,
  }) {
    final content = readTextBytesWithEncoding(bytes);
    final result = CSVImporter.parse(
      content: content,
      targetAccountId: targetAccountId,
      existingAccounts: db.accounts,
      existingCats: db.cats,
      existingTxs: db.txs,
      allowDuplicates: allowDuplicates,
      baseCurrency: baseCurrency,
      rates: db.rates,
    );

    for (final acc in result.newAccounts) {
      if (!db.accounts.any((a) => a.id == acc.id || cmpPt(a.name, acc.name) == 0)) {
        db.accounts.add(acc);
      }
    }
    for (final cat in result.newCats) {
      if (!db.cats.any((c) => c.path == cat.path)) {
        db.cats.add(cat);
      }
    }
    db.cats.sort(byCatSort);
    db.txs.addAll(result.newTxs);
    migrate();
    syncRecs();
    syncCards(settleCardInvoices: true);
    rebuildIndexes();
    save(immediate: true);

    final summary = ImportSummary(
      title: 'Importação CSV Concluída',
      importedCount: result.newTxs.length,
      skippedCount: result.skippedCount,
      newCategoriesCount: result.newCats.length,
      newAccountsCount: result.newAccounts.length,
    );
    lastImportSummary = summary;
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.importBatch,
      entity: AuditEntity.transaction,
      summary: 'Importação CSV: ${result.newTxs.length} lançamentos adicionados, '
          '${result.skippedCount} duplicados ignorados',
    );
    notifyListeners();
    return summary;
  }

  ImportSummary importQIFBytes(
    Uint8List bytes, {
    String? targetAccountId,
  }) {
    final content = readTextBytesWithEncoding(bytes);
    final result = QIFImporter.parse(
      content: content,
      targetAccountId: targetAccountId,
      existingAccounts: db.accounts,
      existingCats: db.cats,
      existingTxs: db.txs,
    );

    for (final acc in result.newAccounts) {
      if (!db.accounts.any((a) => a.id == acc.id)) {
        db.accounts.add(acc);
      }
    }
    for (final cat in result.newCats) {
      if (!db.cats.any((c) => c.path == cat.path)) {
        db.cats.add(cat);
      }
    }
    db.cats.sort(byCatSort);
    db.txs.addAll(result.newTxs);
    migrate();
    syncRecs();
    syncCards(settleCardInvoices: true);
    rebuildIndexes();
    save(immediate: true);

    final summary = ImportSummary(
      title: 'Importação QIF Concluída',
      importedCount: result.newTxs.length,
      skippedCount: result.skippedCount,
      newCategoriesCount: result.newCats.length,
      newAccountsCount: result.newAccounts.length,
    );
    lastImportSummary = summary;
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.importBatch,
      entity: AuditEntity.transaction,
      summary: 'Importação QIF: ${result.newTxs.length} lançamentos adicionados, '
          '${result.skippedCount} ignorados',
    );
    notifyListeners();
    return summary;
  }

  ImportSummary applyOfxReconciliation({
    required OfxStatement statement,
    required String targetAccountId,
    String? targetInvoiceKey,
    required List<OfxReconcileDraftItem> drafts,
    bool rememberAccountMapping = true,
    bool includeBalanceAdjustment = false,
    int adjustmentCents = 0,
    String? adjustmentDate,
    String adjustmentCategory = 'Outros',
  }) {
    final targetAccIdx = db.accounts.indexWhere((a) => a.id == targetAccountId);
    final targetAcc = targetAccIdx != -1 ? db.accounts[targetAccIdx] : null;
    final isCard = targetAcc?.type == kCardType && targetAcc?.card != null;
    final accCur = targetAcc?.effectiveCurrency ?? 'BRL';

    if (rememberAccountMapping && targetAccIdx != -1) {
      final acc = db.accounts[targetAccIdx];
      final aliasKey = statement.ofxAccountAliasKey.trim();
      if (aliasKey.isNotEmpty) {
        final normAlias = removeDiacritics(aliasKey).toLowerCase();
        final aliases = List<String>.from(acc.walletAliases ?? []);
        if (!aliases.any((a) => removeDiacritics(a.trim()).toLowerCase() == normAlias)) {
          aliases.add(aliasKey);
          acc.walletAliases = aliases;
        }
        // Remove de outras contas caso existisse
        for (int i = 0; i < db.accounts.length; i++) {
          if (i == targetAccIdx) continue;
          final otherAliases = db.accounts[i].walletAliases;
          if (otherAliases != null && otherAliases.isNotEmpty) {
            otherAliases.removeWhere((a) => removeDiacritics(a.trim()).toLowerCase() == normAlias);
            if (otherAliases.isEmpty) db.accounts[i].walletAliases = null;
          }
        }
      }
      if (!statement.isCreditCard) {
        if ((acc.bankCode == null || acc.bankCode!.trim().isEmpty) &&
            statement.effectiveBankCode.isNotEmpty) {
          acc.bankCode = statement.effectiveBankCode.padLeft(3, '0');
        }
        if ((acc.agency == null || acc.agency!.trim().isEmpty) &&
            statement.branchId.trim().isNotEmpty) {
          acc.agency = statement.branchId.trim();
        }
        if ((acc.accountNumber == null || acc.accountNumber!.trim().isEmpty) &&
            statement.accountId.trim().isNotEmpty) {
          acc.accountNumber = statement.accountId.trim();
        }
      }
    }

    int newlyReconciledCount = 0;
    int linkedAlreadyRecCount = 0;
    int createdCount = 0;
    int ignoredCount = 0;

    final txById = <String, Transaction>{
      for (final tx in db.txs) tx.id: tx,
    };

    for (final draft in drafts) {
      if (draft.action == OfxReconcileAction.ignore) {
        ignoredCount++;
        continue;
      }

      if (draft.action == OfxReconcileAction.reconcileExisting) {
        final tx = draft.matchedTxId != null ? txById[draft.matchedTxId!] : null;
        if (tx == null) {
          ignoredCount++;
          continue;
        }

        final wasPending = !tx.rec;
        tx.rec = true;
        tx.fitid = draft.raw.compositeFitId;

        if (tx.xfer != null && tx.xfer!.isNotEmpty) {
          for (final peerTx in db.txs) {
            if (peerTx.xfer == tx.xfer && peerTx.id != tx.id) {
              peerTx.rec = true;
            }
          }
        }

        if (draft.updateDateOnMatch) {
          if (tx.auto == true && tx.card != null && tx.inv != null) {
            final cardIdx = db.accounts.indexWhere((a) => a.id == tx.card);
            if (cardIdx != -1) {
              final cardAcc = db.accounts[cardIdx];
              cardAcc.invoices ??= {};
              final existingInv = cardAcc.invoices![tx.inv!];
              if (existingInv != null) {
                existingInv.due = draft.date;
                existingInv.manual = true;
              } else if (cardAcc.card != null) {
                final d = invDates(cardAcc.card!, tx.inv!);
                cardAcc.invoices![tx.inv!] = InvoiceInfo(
                  close: d.close,
                  due: draft.date,
                  pay: cardAcc.card!.pay,
                  manual: true,
                );
              }
            }
            tx.date = draft.date;
            if (tx.xfer != null && tx.xfer!.isNotEmpty) {
              for (final peerTx in db.txs) {
                if (peerTx.xfer == tx.xfer && peerTx.id != tx.id) {
                  peerTx.date = draft.date;
                }
              }
            }
          } else {
            tx.date = draft.date;
            if (tx.xfer != null && tx.xfer!.isNotEmpty) {
              for (final peerTx in db.txs) {
                if (peerTx.xfer == tx.xfer && peerTx.id != tx.id) {
                  peerTx.date = draft.date;
                }
              }
            }
          }
        }

        if (draft.updateAmountOnMatch &&
            tx.auto != true &&
            tx.amt != draft.effectiveAmountCents) {
          tx.amt = draft.effectiveAmountCents;
          if (tx.xfer != null && tx.xfer!.isNotEmpty) {
            for (final peerTx in db.txs) {
              if (peerTx.xfer == tx.xfer && peerTx.id != tx.id) {
                final peerCur = accById(peerTx.acc)?.effectiveCurrency ?? 'BRL';
                if (peerCur == accCur) {
                  peerTx.amt = -draft.effectiveAmountCents;
                }
              }
            }
          }
        }

        if (wasPending) {
          newlyReconciledCount++;
        } else {
          linkedAlreadyRecCount++;
        }
        continue;
      }

      // Ação: createNew
      final signedAmt = draft.effectiveAmountCents;
      if (signedAmt == 0) {
        ignoredCount++;
        continue;
      }

      final cleanPayee = draft.payee.trim().isEmpty
          ? (draft.raw.cleanPayee.isEmpty ? 'Lançamento OFX' : draft.raw.cleanPayee)
          : draft.payee.trim();
      final cleanMemo = draft.memo.trim();
      final normalizedTags = normalizeTagList(draft.tags);
      if (normalizedTags.isNotEmpty) {
        _registerTagsInCatalog(normalizedTags);
      }
      final txTags = normalizedTags.isEmpty ? null : normalizedTags;

      final isXfer = draft.categorySelection.startsWith('xfer:');
      final peerId = isXfer ? draft.categorySelection.substring(5) : null;
      final peerAcc = accById(peerId);
      final peerCurrency = peerAcc?.effectiveCurrency ?? 'BRL';

      String? resolvedIk;
      if (isCard) {
        resolvedIk = (targetInvoiceKey != null && targetInvoiceKey.isNotEmpty)
            ? targetInvoiceKey
            : invKeyFor(targetAcc!.card!, draft.date);
      }

      final resolvedRate = accCur != 'BRL'
          ? resolveDefaultRateToBrl(targetAccountId, draft.date)
          : null;

      if (isXfer && peerId != null && peerAcc != null) {
        final xid = uid();
        final int peerAmt;
        double? curRate = resolvedRate;
        double? peerRate =
            peerCurrency != 'BRL' ? resolveDefaultRateToBrl(peerId, draft.date) : null;

        if (accCur == peerCurrency) {
          peerAmt = -signedAmt;
          peerRate = curRate;
        } else {
          peerAmt = -convertCents(
            signedAmt,
            fromCurrency: accCur,
            toCurrency: peerCurrency,
            rates: db.rates,
          );
          if (accCur == 'BRL' && peerCurrency != 'BRL' && peerAmt != 0) {
            peerRate = signedAmt.abs() / peerAmt.abs();
            curRate = null;
          } else if (accCur != 'BRL' && peerCurrency == 'BRL' && signedAmt != 0) {
            curRate = peerAmt.abs() / signedAmt.abs();
            peerRate = null;
          }
        }

        final peerIsCard = peerAcc.type == kCardType && peerAcc.card != null;
        final peerIk = peerIsCard ? invKeyFor(peerAcc.card!, draft.date) : null;

        db.txs.add(
          Transaction(
            id: uid(),
            acc: targetAccountId,
            peer: peerId,
            date: draft.date,
            payee: cleanPayee,
            cat: 'Transferência: ${peerAcc.name}',
            memo: cleanMemo,
            amt: signedAmt,
            rec: true,
            xfer: xid,
            ik: resolvedIk,
            rate: curRate,
            tags: txTags == null ? null : List<String>.from(txTags),
            fitid: draft.raw.compositeFitId,
          ),
        );
        db.txs.add(
          Transaction(
            id: uid(),
            acc: peerId,
            peer: targetAccountId,
            date: draft.date,
            payee: cleanPayee,
            cat: 'Transferência: ${targetAcc?.name ?? ""}',
            memo: cleanMemo,
            amt: peerAmt,
            rec: true,
            xfer: xid,
            ik: peerIk,
            rate: peerRate,
            tags: txTags == null ? null : List<String>.from(txTags),
          ),
        );
        createdCount++;
      } else if (isCard &&
          draft.canProjectInstallments &&
          draft.projectFutureInstallments) {
        final pn = draft.raw.installmentCurrent!;
        final pt = draft.raw.installmentTotal!;
        final planId = uid();
        final basePayee = cleanPayee
            .replaceAll(
              RegExp(r'(?:\s*-\s*)?(?:parcela|parc\.?)\s*\d{1,2}\s*/\s*\d{1,2}', caseSensitive: false),
              '',
            )
            .replaceAll(RegExp(r'\s*\(\d{1,2}/\d{1,2}\)$'), '')
            .trim();
        final labelBase = basePayee.isEmpty ? cleanPayee : basePayee;
        final baseIk = resolvedIk ?? invKeyFor(targetAcc!.card!, draft.date);

        for (int k = pn; k <= pt; k++) {
          final offset = k - pn;
          final d = offset == 0 ? draft.date : addMonthsDate(draft.date, offset);
          final ik = offset == 0 ? baseIk : addMonthsYM(baseIk, offset);
          final isCurrent = k == pn;
          _registerPayeeInCatalog(labelBase);
          db.txs.add(
            Transaction(
              id: uid(),
              acc: targetAccountId,
              date: d,
              payee: labelBase,
              cat: draft.categorySelection.isEmpty ? 'Outros' : draft.categorySelection,
              memo: cleanMemo,
              amt: signedAmt,
              rec: isCurrent,
              ik: ik,
              plan: planId,
              pn: k,
              pt: pt,
              rate: isCurrent ? resolvedRate : null,
              tags: txTags == null ? null : List<String>.from(txTags),
              fitid: isCurrent ? draft.raw.compositeFitId : null,
            ),
          );
        }
        createdCount++;
      } else {
        db.txs.add(
          Transaction(
            id: uid(),
            acc: targetAccountId,
            date: draft.date,
            payee: cleanPayee,
            cat: draft.categorySelection.isEmpty ? 'Outros' : draft.categorySelection,
            memo: cleanMemo,
            amt: signedAmt,
            rec: true,
            ik: resolvedIk,
            rate: resolvedRate,
            tags: txTags == null ? null : List<String>.from(txTags),
            fitid: draft.raw.compositeFitId,
          ),
        );
        createdCount++;
      }
    }

    if (includeBalanceAdjustment && adjustmentCents != 0) {
      final refDate = (adjustmentDate != null && adjustmentDate.isNotEmpty)
          ? adjustmentDate
          : (statement.ledgerBalanceDate ??
              (statement.endDate.isNotEmpty ? statement.endDate : todayISO()));
      final adjCat = adjustmentCategory.trim().isNotEmpty
          ? adjustmentCategory.trim()
          : (adjustmentCents < 0 ? 'Outros' : 'Outras Rendas');
      final adjIk = isCard
          ? ((targetInvoiceKey != null && targetInvoiceKey.isNotEmpty)
              ? targetInvoiceKey
              : invKeyFor(targetAcc!.card!, refDate))
          : null;
      db.txs.add(
        Transaction(
          id: uid(),
          acc: targetAccountId,
          date: refDate,
          payee: 'Ajuste de Conciliação Bancária',
          cat: adjCat,
          memo: 'Ajuste automático para convergir com saldo OFX',
          amt: adjustmentCents,
          rec: true,
          ik: adjIk,
          rate: accCur != 'BRL' ? resolveDefaultRateToBrl(targetAccountId, refDate) : null,
        ),
      );
      createdCount++;
    }

    if (isCard && targetInvoiceKey != null && targetInvoiceKey.isNotEmpty) {
      _month = targetInvoiceKey;
    } else if (statement.endDate.length >= 7) {
      _month = statement.endDate.substring(0, 7);
    }

    migrate();
    syncRecs();
    syncCards(settleCardInvoices: true);
    markIndexesDirty();
    rebuildIndexes();
    save(immediate: true);

    final msgLines = <String>[
      if (newlyReconciledCount > 0)
        '✓ $newlyReconciledCount lançamento(s) pendente(s) conciliado(s).',
      if (createdCount > 0)
        '✓ $createdCount novo(s) lançamento(s) importado(s) como conciliado(s).',
      if (linkedAlreadyRecCount > 0)
        '• $linkedAlreadyRecCount lançamento(s) já conciliado(s) receberam vínculo FITID.',
      if (ignoredCount > 0)
        '• $ignoredCount item(ns) ignorado(s) ou já conciliado(s) anteriormente.',
    ];
    if (msgLines.isEmpty) {
      msgLines.add('Nenhuma alteração aplicada.');
    }

    final summary = ImportSummary(
      title: 'Conciliação OFX Concluída',
      importedCount: newlyReconciledCount + createdCount,
      skippedCount: ignoredCount,
      customMessage: msgLines.join('\n'),
    );
    lastImportSummary = summary;

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.importBatch,
      entity: AuditEntity.transaction,
      summary:
          'Conciliação OFX em ${targetAcc?.name ?? targetAccountId}: $newlyReconciledCount conciliados, $createdCount novos, $linkedAlreadyRecCount vínculos FITID, $ignoredCount ignorados',
    );

    notifyListeners();
    return summary;
  }

  ImportSummary importCategoriesCSVBytes(Uint8List bytes) {
    final content = readTextBytesWithEncoding(bytes);
    final result = CategoryCSVImporter.parse(
      content: content,
      existingCats: db.cats,
    );
    for (final cat in result.newCats) {
      if (!db.cats.any((c) => c.path.toLowerCase() == cat.path.toLowerCase())) {
        db.cats.add(cat);
      }
    }
    db.cats.sort(byCatSort);
    rebuildIndexes();
    save(immediate: true);

    final summary = ImportSummary(
      title: 'Importação de Categorias Concluída',
      importedCount: result.newCats.length,
      skippedCount: result.skippedCount,
      newCategoriesCount: result.newCats.length,
      newAccountsCount: 0,
    );
    lastImportSummary = summary;
    notifyListeners();
    return summary;
  }

  ImportSummary importAccountsCSVBytes(Uint8List bytes) {
    final content = readTextBytesWithEncoding(bytes);
    final result = AccountCSVImporter.parse(
      content: content,
      existingAccounts: db.accounts,
    );
    for (final acc in result.newAccounts) {
      db.accounts.add(acc);
    }
    for (final updated in result.updatedAccounts) {
      final idx = db.accounts.indexWhere((a) => a.id == updated.id);
      if (idx != -1) {
        db.accounts[idx] = updated;
      }
    }
    rebuildIndexes();
    save(immediate: true);

    final summary = ImportSummary(
      title: 'Importação de Contas Concluída',
      importedCount: result.newAccounts.length + result.updatedAccounts.length,
      skippedCount: result.skippedCount,
      newCategoriesCount: 0,
      newAccountsCount: result.newAccounts.length,
    );
    lastImportSummary = summary;
    notifyListeners();
    return summary;
  }

  MobileInboxImportResult importMobileInboxBytes(Uint8List bytes) {
    final result = MobileInboxImporter.parse(
      bytes: bytes,
      existingAccounts: db.accounts,
      existingCats: db.cats,
      existingTxs: db.txs,
    );

    for (final cat in result.newCats) {
      if (!db.cats.any((c) => c.path.toLowerCase() == cat.path.toLowerCase())) {
        db.cats.add(cat);
      }
    }
    if (result.newCats.isNotEmpty) {
      db.cats.sort(byCatSort);
    }

    db.txs.addAll(result.newTxs);
    migrate();
    syncRecs();
    syncCards(settleCardInvoices: true);
    rebuildIndexes();
    save(immediate: true);

    final reviewItems = <MobileInboxImportItem>[];
    for (final tx in result.newTxs) {
      final accObj = accById(tx.acc);
      final accName = accObj?.name ?? 'Conta';
      final accCur = accObj?.effectiveCurrency ?? 'BRL';
      reviewItems.add(
        MobileInboxImportItem(
          txId: tx.id,
          accountName: accName,
          currency: accCur,
          date: tx.date,
          payee: tx.payee,
          cat: tx.cat,
          memo: tx.memo,
          amt: tx.amt,
          rec: tx.rec,
        ),
      );
    }

    final sheetResult = MobileInboxImportResult(
      items: reviewItems,
      skippedCount: result.skippedCount,
      newCatsCount: result.newCats.length,
      source: 'OpenMoney Coletor Mobile',
    );

    lastImportSummary = ImportSummary(
      title: 'Lançamentos do Celular Importados',
      importedCount: result.newTxs.length,
      skippedCount: result.skippedCount,
      newCategoriesCount: result.newCats.length,
      newAccountsCount: 0,
      details: 'Origem: OpenMoney Coletor Mobile',
    );
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.importBatch,
      entity: AuditEntity.transaction,
      summary: 'Importação Celular: ${result.newTxs.length} lançamentos adicionados, '
          '${result.skippedCount} duplicados ignorados',
    );
    notifyListeners();
    return sheetResult;
  }

  String exportCSVString({
    String? accountFilterId,
    String? startDate,
    String? endDate,
  }) {
    return CSVExporter.generateCSV(
      transactions: db.txs,
      accounts: db.accounts,
      baseCurrency: baseCurrency,
      rates: db.rates,
      allTransactionsForPairs: db.txs,
      accountFilterId: accountFilterId,
      startDate: startDate,
      endDate: endDate,
    );
  }

  int countTransactionsForExport({
    String? accountFilterId,
    String? startDate,
    String? endDate,
  }) {
    var list = (accountFilterId != null && accountFilterId.isNotEmpty)
        ? db.txs.where((t) => t.acc == accountFilterId)
        : db.txs;
    if (startDate != null && startDate.isNotEmpty) {
      list = list.where((t) => t.date.compareTo(startDate) >= 0);
    }
    if (endDate != null && endDate.isNotEmpty) {
      list = list.where((t) => t.date.compareTo(endDate) <= 0);
    }
    return list.length;
  }

  String exportCategoriesCSVString() {
    return CategoryCSVExporter.generateCSV(db.cats);
  }

  String exportAccountsCSVString() {
    return AccountCSVExporter.generateCSV(db.accounts);
  }

  String exportCashFlowCSVString(CashFlowMatrix matrix) {
    return CashFlowEngine.generateCSV(matrix);
  }

  // MARK: - Navigation & Global Search

  void navigateToTransaction(Transaction tx) {
    selectedAccountId = tx.acc;
    activeModule = NavModule.account;
    final acc = accById(tx.acc);
    final isCard = acc?.type == kCardType && acc?.card != null;
    if (isCard && tx.ik != null && tx.ik!.isNotEmpty) {
      _month = tx.ik!;
    } else {
      _month = tx.date.length >= 7 ? tx.date.substring(0, 7) : _month;
    }
    highlightedTxId = tx.id;
    rebuildPredictedBalances();
    notifyListeners();

    Future.delayed(const Duration(seconds: 4), () {
      if (highlightedTxId == tx.id) {
        highlightedTxId = null;
        notifyListeners();
      }
    });
  }

  List<int> allYearsInDatabase() {
    final currentY = int.tryParse(todayISO().substring(0, 4)) ?? 2026;
    final years = <int>{currentY - 1, currentY, currentY + 1};
    for (final tx in db.txs) {
      if (tx.date.length >= 4) {
        final y = int.tryParse(tx.date.substring(0, 4));
        if (y != null) years.add(y);
      }
    }
    return years.toList()..sort();
  }

  String targetCurrencyForAccounts(Set<String>? accountIds) {
    if (accountIds != null && accountIds.isNotEmpty) {
      final currencies = db.accounts
          .where((a) => accountIds.contains(a.id))
          .map((a) => a.effectiveCurrency)
          .toSet();
      if (currencies.length == 1) return currencies.first;
    }
    return baseCurrency;
  }

  int convertTxToCurrency(Transaction tx, String targetCurrency,
      {int? overrideAbsCents}) {
    final raw = overrideAbsCents ?? tx.amt;
    final fromCur = accById(tx.acc)?.effectiveCurrency ?? 'BRL';
    if (fromCur == targetCurrency) return raw;
    if (tx.rate != null && tx.rate! > 0) {
      final toBrl = exchangeRateBetween(
        fromCurrency: targetCurrency,
        toCurrency: 'BRL',
        rates: db.rates,
      );
      if (toBrl > 0) {
        return (raw * (tx.rate! / toBrl)).round();
      }
    }
    return convertCents(
      raw,
      fromCurrency: fromCur,
      toCurrency: targetCurrency,
      rates: db.rates,
    );
  }

  /// Retorna lançamentos consolidados para a visão multi-contas, filtrados por
  /// dia, mês ou ano, respeitando a modalidade de cartão (data do lançamento vs. fatura).
  ({
    List<Transaction> transactions,
    int incomeCents,
    int expenseCents,
    int netCents,
    String currency,
  }) consolidatedTransactions({
    String? dayIso, // Ex: '2026-11-09'
    String? monthYM, // Ex: '2026-11'
    int? year, // Ex: 2026
    bool cardByInvoice = false,
    Set<String>? accountFilterIds,
    String searchQuery = '',
    String? categoryFilter,
    String? tagFilter,
    String? typeFilter,
    String? reconciledFilter,
  }) {
    rebuildIndexesIfNeeded();

    final targetCurrency = targetCurrencyForAccounts(accountFilterIds);
    final cardAccounts = {
      for (final a in db.accounts.where((a) => a.type == kCardType)) a.id: a
    };

    final query = removeDiacritics(searchQuery.trim()).toLowerCase();
    final tokens = query.isEmpty
        ? const <String>[]
        : query.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();

    final accNames = {
      for (final a in db.accounts) a.id: removeDiacritics(a.name).toLowerCase()
    };

    final filtered = <Transaction>[];
    int income = 0;
    int expense = 0;

    for (final tx in db.txs) {
      if (accountFilterIds != null &&
          accountFilterIds.isNotEmpty &&
          !accountFilterIds.contains(tx.acc)) {
        continue;
      }

      final isCard = cardAccounts.containsKey(tx.acc);

      // No modo de cartão por fatura, lançamentos automáticos de pagamento de fatura
      // (tx.auto == true) são desconsiderados para não duplicar compras e pagamentos.
      if (cardByInvoice && tx.auto == true && isCard) {
        continue;
      }

      String effectiveDate = tx.date;
      if (cardByInvoice && isCard) {
        final card = cardAccounts[tx.acc]?.card;
        if (card != null) {
          final ik = tx.ik ?? invKeyFor(card, tx.date);
          effectiveDate = cardAccounts[tx.acc]?.invoices?[ik]?.due ??
              invDates(card, ik).due;
        }
      }

      // Verificação temporal baseada na data efetiva
      if (dayIso != null && dayIso.isNotEmpty) {
        if (effectiveDate != dayIso) {
          continue;
        }
      } else if (monthYM != null && monthYM.isNotEmpty) {
        if (!effectiveDate.startsWith('$monthYM-')) {
          continue;
        }
      } else if (year != null) {
        final yearPrefix = '$year-';
        if (!effectiveDate.startsWith(yearPrefix)) {
          continue;
        }
      }

      // Filtro de Categoria
      if (categoryFilter != null &&
          categoryFilter.isNotEmpty &&
          categoryFilter != 'all') {
        if (categoryFilter == '__uncategorized__') {
          if (tx.cat.trim().isNotEmpty) continue;
        } else {
          final normFilter = removeDiacritics(categoryFilter).toLowerCase();
          final normTxCat = removeDiacritics(tx.cat).toLowerCase();
          if (normTxCat != normFilter &&
              !normTxCat.startsWith('$normFilter:') &&
              !normTxCat.startsWith('$normFilter ›')) {
            continue;
          }
        }
      }

      // Filtro de Tag
      if (tagFilter != null && tagFilter.isNotEmpty && tagFilter != 'all') {
        final txTags = tx.tags ?? const <String>[];
        if (tagFilter == '__untagged__') {
          if (txTags.isNotEmpty) continue;
        } else {
          final normTag = tagFilter.trim().toLowerCase();
          if (!txTags.any((t) => t.trim().toLowerCase() == normTag)) {
            continue;
          }
        }
      }

      // Filtro de Tipo
      if (typeFilter != null && typeFilter.isNotEmpty && typeFilter != 'all') {
        final isXfer = tx.xfer != null || tx.peer != null;
        if (typeFilter == 'transfer') {
          if (!isXfer) continue;
        } else if (typeFilter == 'income') {
          if (isXfer || tx.amt <= 0) continue;
        } else if (typeFilter == 'expense') {
          if (isXfer || tx.amt >= 0) continue;
        }
      }

      // Filtro de Conciliação
      if (reconciledFilter != null &&
          reconciledFilter.isNotEmpty &&
          reconciledFilter != 'all') {
        if (reconciledFilter == 'reconciled' && !tx.rec) continue;
        if (reconciledFilter == 'pending' && tx.rec) continue;
      }

      // Filtro de busca textual
      if (tokens.isNotEmpty) {
        final payee = removeDiacritics(tx.payee).toLowerCase();
        final cat = removeDiacritics(tx.cat).toLowerCase();
        final memo = removeDiacritics(tx.memo).toLowerCase();
        final tagsText =
            removeDiacritics((tx.tags ?? const []).join(' ')).toLowerCase();
        final accName = accNames[tx.acc] ?? '';
        final dateStr = tx.date;
        final effDateStr = effectiveDate;
        final formattedDate = fmtDate(tx.date).toLowerCase();
        final formattedEffDate = fmtDate(effectiveDate).toLowerCase();
        final accCur = accById(tx.acc)?.effectiveCurrency ?? baseCurrency;
        final amtFormatted = formatCurrency(tx.amt, accCur).toLowerCase();

        bool matchAll = true;
        for (final token in tokens) {
          if (!(payee.contains(token) ||
              cat.contains(token) ||
              memo.contains(token) ||
              tagsText.contains(token) ||
              accName.contains(token) ||
              dateStr.contains(token) ||
              effDateStr.contains(token) ||
              formattedDate.contains(token) ||
              formattedEffDate.contains(token) ||
              amtFormatted.contains(token))) {
            matchAll = false;
            break;
          }
        }
        if (!matchAll) continue;
      }

      final txToDisplay = (cardByInvoice && isCard && effectiveDate != tx.date)
          ? tx.copyWith(date: effectiveDate)
          : tx;

      filtered.add(txToDisplay);

      // Soma de Receitas e Despesas (ignora transferências entre contas e auto faturas)
      if (tx.xfer == null && tx.peer == null && tx.auto != true) {
        final conv = convertTxToCurrency(tx, targetCurrency);
        if (conv > 0) {
          income += conv;
        } else if (conv < 0) {
          expense += conv.abs();
        }
      }
    }

    filtered.sort((a, b) {
      final dc = a.date.compareTo(b.date);
      if (dc != 0) return dc;
      final tA = a.createdAt ?? 0.0;
      final tB = b.createdAt ?? 0.0;
      if (tA != tB) return tA.compareTo(tB);
      return a.id.compareTo(b.id);
    });

    return (
      transactions: filtered,
      incomeCents: income,
      expenseCents: expense,
      netCents: income - expense,
      currency: targetCurrency,
    );
  }

  // MARK: - Tags & Edição em Massa

  static List<String> normalizeTagList(Iterable<String> raw) {
    final seen = <String>{};
    final result = <String>[];
    for (final item in raw) {
      final clean = item.trim();
      if (clean.isEmpty) continue;
      final key = clean.toLowerCase();
      if (seen.add(key)) {
        result.add(clean);
      }
    }
    return result;
  }

  void _registerTagsInCatalog(Iterable<String> raw) {
    final existingKeys = db.tags.map((e) => e.toLowerCase()).toSet();
    bool changed = false;
    for (final tag in raw) {
      final clean = tag.trim();
      if (clean.isEmpty) continue;
      final key = clean.toLowerCase();
      if (existingKeys.add(key)) {
        db.tags.add(clean);
        changed = true;
      }
    }
    if (changed) {
      db.tags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    }
  }

  List<String> allCatNames() {
    final list = db.cats.map((c) => c.path).toSet().toList();
    list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  List<String> get allTags {
    final map = <String, String>{};
    for (final t in db.tags) {
      final clean = t.trim();
      if (clean.isEmpty) continue;
      map.putIfAbsent(clean.toLowerCase(), () => clean);
    }
    for (final tx in db.txs) {
      for (final t in tx.tags ?? const <String>[]) {
        final clean = t.trim();
        if (clean.isEmpty) continue;
        map.putIfAbsent(clean.toLowerCase(), () => clean);
      }
    }
    final list = map.values.toList();
    list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  int transactionCountForTag(String tag) {
    final key = tag.trim().toLowerCase();
    if (key.isEmpty) return 0;
    int count = 0;
    for (final tx in db.txs) {
      final tags = tx.tags;
      if (tags != null && tags.any((t) => t.trim().toLowerCase() == key)) {
        count++;
      }
    }
    return count;
  }

  bool addTag(String rawName) {
    final clean = rawName.trim();
    if (clean.isEmpty) return false;
    final key = clean.toLowerCase();
    if (db.tags.any((t) => t.trim().toLowerCase() == key)) {
      return false;
    }
    db.tags.add(clean);
    db.tags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.create,
      entity: AuditEntity.tag,
      id: clean,
      summary: 'Tag criada: "#$clean"',
    );
    return true;
  }

  bool renameTag(String oldName, String newRawName) {
    final oldKey = oldName.trim().toLowerCase();
    final newClean = newRawName.trim();
    if (oldKey.isEmpty || newClean.isEmpty) return false;
    final newKey = newClean.toLowerCase();

    if (oldKey != newKey &&
        allTags.any((t) => t.trim().toLowerCase() == newKey)) {
      return false;
    }

    db.tags.removeWhere((t) => t.trim().toLowerCase() == oldKey);
    if (!db.tags.any((t) => t.trim().toLowerCase() == newKey)) {
      db.tags.add(newClean);
    }
    db.tags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    int affected = 0;
    for (int i = 0; i < db.txs.length; i++) {
      final current = db.txs[i].tags;
      if (current == null || current.isEmpty) continue;
      bool hadOld = false;
      final updated = <String>[];
      final seen = <String>{};
      for (final item in current) {
        final k = item.trim().toLowerCase();
        if (k == oldKey) {
          hadOld = true;
          if (seen.add(newKey)) updated.add(newClean);
        } else if (seen.add(k)) {
          updated.add(item.trim());
        }
      }
      if (hadOld) {
        db.txs[i].tags = updated.isEmpty ? null : updated;
        affected++;
      }
    }

    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.tag,
      id: newClean,
      summary: 'Tag renomeada: "#$oldName" → "#$newClean" ($affected lançamento(s))',
    );
    return true;
  }

  void deleteTag(String tagName) {
    final key = tagName.trim().toLowerCase();
    if (key.isEmpty) return;

    db.tags.removeWhere((t) => t.trim().toLowerCase() == key);
    int affected = 0;
    for (int i = 0; i < db.txs.length; i++) {
      final current = db.txs[i].tags;
      if (current == null || current.isEmpty) continue;
      final filtered =
          current.where((t) => t.trim().toLowerCase() != key).toList();
      if (filtered.length != current.length) {
        db.txs[i].tags = filtered.isEmpty ? null : filtered;
        affected++;
      }
    }

    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.tag,
      id: tagName,
      summary: 'Tag excluída: "#$tagName" ($affected lançamento(s) atualizado(s))',
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Catálogo e Gestão de Favorecidos
  // ═══════════════════════════════════════════════════════════════════════════

  void _registerPayeeInCatalog(String rawName) {
    final clean = stripInstallmentFromPayee(rawName).trim();
    if (clean.isEmpty || isPredictionPayee(clean)) return;
    final key = clean.toLowerCase();
    if (db.payees.any((p) => p.trim().toLowerCase() == key)) return;
    db.payees.add(clean);
    db.payees.sort(
      (a, b) => removeDiacritics(a)
          .toLowerCase()
          .compareTo(removeDiacritics(b).toLowerCase()),
    );
  }

  List<String> get allPayees {
    rebuildIndexesIfNeeded();
    return _cachedAllPayees;
  }

  Map<String, int> payeeTransactionCounts({bool? isExpense}) {
    rebuildIndexesIfNeeded();
    if (isExpense == true) return _cachedExpensePayeeTxCounts;
    if (isExpense == false) return _cachedIncomePayeeTxCounts;
    return _cachedPayeeTxCounts;
  }

  List<String> payeesForType({bool? isExpense}) {
    rebuildIndexesIfNeeded();
    if (isExpense == null) return _cachedAllPayees;
    final typeCounts =
        isExpense ? _cachedExpensePayeeTxCounts : _cachedIncomePayeeTxCounts;
    return _cachedAllPayees.where((p) {
      final key = p.trim().toLowerCase();
      return (typeCounts[key] ?? 0) > 0 || (_cachedPayeeTxCounts[key] ?? 0) == 0;
    }).toList();
  }

  String normalizedPayeeName(String payee) {
    rebuildIndexesIfNeeded();
    return _cachedPayeeNorm[payee] ?? removeDiacritics(payee).toLowerCase();
  }

  int transactionCountForPayee(String payee) {
    final key = stripInstallmentFromPayee(payee).trim().toLowerCase();
    if (key.isEmpty) return 0;
    rebuildIndexesIfNeeded();
    return _cachedPayeeTxCounts[key] ?? 0;
  }

  int recurrenceCountForPayee(String payee) {
    final key = stripInstallmentFromPayee(payee).trim().toLowerCase();
    if (key.isEmpty) return 0;
    int count = 0;
    for (final rec in db.recs) {
      if (isPredictionPayee(rec.payee)) continue;
      if (stripInstallmentFromPayee(rec.payee).trim().toLowerCase() == key) {
        count++;
      }
    }
    return count;
  }

  String? addPayee(String rawName) {
    final clean = stripInstallmentFromPayee(rawName).trim();
    if (clean.isEmpty) return 'Informe um nome válido.';
    if (isPredictionPayee(clean)) {
      return 'Nomes iniciados por "Previsão" são reservados.';
    }
    final key = clean.toLowerCase();
    if (allPayees.any((p) => p.trim().toLowerCase() == key)) {
      return 'Já existe um favorecido com esse nome.';
    }
    db.payees.add(clean);
    db.payees.sort(
      (a, b) => removeDiacritics(a)
          .toLowerCase()
          .compareTo(removeDiacritics(b).toLowerCase()),
    );
    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.create,
      entity: AuditEntity.payee,
      id: clean,
      summary: 'Favorecido criado: "$clean"',
    );
    return null;
  }

  String? renamePayee(String oldName, String newRawName) {
    final oldKey = stripInstallmentFromPayee(oldName).trim().toLowerCase();
    final newClean = stripInstallmentFromPayee(newRawName).trim();
    if (oldKey.isEmpty || newClean.isEmpty) {
      return 'Informe um nome válido.';
    }
    if (isPredictionPayee(newClean)) {
      return 'Nomes iniciados por "Previsão" são reservados.';
    }
    final newKey = newClean.toLowerCase();
    if (oldKey != newKey &&
        allPayees.any((p) => p.trim().toLowerCase() == newKey)) {
      return 'Já existe outro favorecido com esse nome.';
    }

    db.payees.removeWhere((p) => p.trim().toLowerCase() == oldKey);
    if (!db.payees.any((p) => p.trim().toLowerCase() == newKey)) {
      db.payees.add(newClean);
    }
    db.payees.sort(
      (a, b) => removeDiacritics(a)
          .toLowerCase()
          .compareTo(removeDiacritics(b).toLowerCase()),
    );

    int affected = 0;
    for (int i = 0; i < db.txs.length; i++) {
      final tx = db.txs[i];
      if (tx.auto == true || tx.xfer != null || isPredictionPayee(tx.payee)) {
        continue;
      }
      if (stripInstallmentFromPayee(tx.payee).trim().toLowerCase() == oldKey) {
        tx.payee = newClean;
        affected++;
      }
    }
    for (int i = 0; i < db.recs.length; i++) {
      final rec = db.recs[i];
      if (isPredictionPayee(rec.payee)) continue;
      if (stripInstallmentFromPayee(rec.payee).trim().toLowerCase() == oldKey) {
        rec.payee = newClean;
      }
    }

    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.payee,
      id: newClean,
      summary:
          'Favorecido renomeado: "$oldName" → "$newClean" ($affected lançamento(s))',
    );
    return null;
  }

  String? deletePayee(String payeeName, {String? replacement}) {
    final oldKey = stripInstallmentFromPayee(payeeName).trim().toLowerCase();
    if (oldKey.isEmpty) return 'Favorecido inválido.';

    final txCount = transactionCountForPayee(payeeName);
    final recCount = recurrenceCountForPayee(payeeName);
    final cleanRep = replacement != null
        ? stripInstallmentFromPayee(replacement).trim()
        : '';

    if (txCount > 0 || recCount > 0) {
      if (cleanRep.isEmpty) {
        return 'Selecione um favorecido substituto para mover os lançamentos.';
      }
      if (isPredictionPayee(cleanRep)) {
        return 'Nomes iniciados por "Previsão" são reservados.';
      }
      if (cleanRep.toLowerCase() == oldKey) {
        return 'O favorecido substituto deve ser diferente do excluído.';
      }
      for (int i = 0; i < db.txs.length; i++) {
        final tx = db.txs[i];
        if (tx.auto == true || tx.xfer != null || isPredictionPayee(tx.payee)) {
          continue;
        }
        if (stripInstallmentFromPayee(tx.payee).trim().toLowerCase() == oldKey) {
          tx.payee = cleanRep;
        }
      }
      for (int i = 0; i < db.recs.length; i++) {
        final rec = db.recs[i];
        if (isPredictionPayee(rec.payee)) continue;
        if (stripInstallmentFromPayee(rec.payee).trim().toLowerCase() == oldKey) {
          rec.payee = cleanRep;
        }
      }
      _registerPayeeInCatalog(cleanRep);
    }

    db.payees.removeWhere((p) => p.trim().toLowerCase() == oldKey);
    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.payee,
      id: payeeName,
      summary: (txCount > 0 || recCount > 0)
          ? 'Favorecido excluído: "$payeeName" ($txCount lançamento(s) movido(s) para "$cleanRep")'
          : 'Favorecido excluído: "$payeeName"',
    );
    return null;
  }

  int batchUpdateTransactions({
    required Set<String> ids,
    required BatchTransactionEditPayload payload,
    bool isFromAi = false,
  }) {
    if (ids.isEmpty || !payload.hasAnyChange) return 0;

    final normalizedPayloadTags =
        payload.applyTags ? normalizeTagList(payload.tags) : const <String>[];
    if (payload.applyTags &&
        payload.tagMode != BatchTagMode.remove &&
        normalizedPayloadTags.isNotEmpty) {
      _registerTagsInCatalog(normalizedPayloadTags);
    }

    int updatedCount = 0;
    final targetAcc = payload.applyAccount ? accById(payload.accountId) : null;
    final targetCatType =
        payload.applyCategory ? categoryTypeForPath(payload.category) : null;

    for (int i = 0; i < db.txs.length; i++) {
      final tx = db.txs[i];
      if (!ids.contains(tx.id) || tx.auto == true) continue;
      final isXfer = (tx.xfer != null && tx.xfer!.isNotEmpty) ||
          (tx.peer != null && tx.peer!.isNotEmpty);
      bool txModified = false;

      if (payload.applyPayee) {
        tx.payee = payload.payee.trim();
        txModified = true;
      }
      if (payload.applyCategory && !isXfer) {
        final isExpenseTx = tx.amt < 0;
        final isIncompatible = (isExpenseTx && targetCatType == 'Receita') ||
            (!isExpenseTx && targetCatType == 'Despesa');
        if (!isIncompatible) {
          tx.cat = payload.category;
          txModified = true;
        }
      }
      if (payload.applyMemo) {
        tx.memo = payload.memo;
        txModified = true;
      }
      if (payload.applyDate) {
        tx.date = payload.date;
        txModified = true;
      }
      if (payload.applyAccount &&
          !isXfer &&
          targetAcc != null) {
        tx.acc = targetAcc.id;
        txModified = true;
      }
      if (payload.applyReconciled) {
        tx.rec = payload.reconciled;
        txModified = true;
      }
      if (payload.applyAmount && !isXfer) {
        final absVal = payload.absAmountCents.abs();
        switch (payload.amountSignMode) {
          case BatchAmountSignMode.keepOriginal:
            tx.amt = tx.amt < 0 ? -absVal : absVal;
            txModified = true;
            break;
          case BatchAmountSignMode.expense:
            if (tx.amt < 0) {
              tx.amt = -absVal;
              txModified = true;
            }
            break;
          case BatchAmountSignMode.income:
            if (tx.amt >= 0) {
              tx.amt = absVal;
              txModified = true;
            }
            break;
        }
      }
      if (payload.applyTags) {
        final current = tx.tags ?? const <String>[];
        switch (payload.tagMode) {
          case BatchTagMode.add:
            final merged = normalizeTagList([...current, ...normalizedPayloadTags]);
            tx.tags = merged.isEmpty ? null : merged;
            break;
          case BatchTagMode.replace:
            tx.tags = normalizedPayloadTags.isEmpty
                ? null
                : List<String>.from(normalizedPayloadTags);
            break;
          case BatchTagMode.remove:
            final removeKeys =
                normalizedPayloadTags.map((e) => e.toLowerCase()).toSet();
            final remaining = current
                .where((t) => !removeKeys.contains(t.trim().toLowerCase()))
                .toList();
            tx.tags = remaining.isEmpty ? null : remaining;
            break;
        }
        txModified = true;
      }

      if (!txModified) continue;

      // Atualiza invoice key para cartão quando conta/data mudar
      final effectiveAcc = accById(tx.acc);
      if (effectiveAcc != null &&
          effectiveAcc.type == kCardType &&
          effectiveAcc.card != null) {
        if (payload.applyAccount || payload.applyDate) {
          tx.ik = invKeyFor(effectiveAcc.card!, tx.date);
        }
      } else {
        tx.ik = null;
      }

      updatedCount++;
    }

    if (updatedCount > 0) {
      syncCards();
      markIndexesDirty();
      rebuildIndexes();
      save(immediate: true);

      final fields = <String>[
        if (payload.applyPayee) 'Favorecido',
        if (payload.applyCategory) 'Categoria',
        if (payload.applyTags) 'Tags',
        if (payload.applyMemo) 'Nota',
        if (payload.applyAmount) 'Valor',
        if (payload.applyDate) 'Data',
        if (payload.applyAccount) 'Conta',
        if (payload.applyReconciled) 'Conciliação',
      ];
      final prefix = isFromAi ? '[Assistente IA] ' : '';
      AuditLogManager.instance.logAsync(
        dbPath: dbPath,
        action: AuditAction.batchEdit,
        entity: AuditEntity.transaction,
        summary:
            '${prefix}Edição em lote: $updatedCount lançamento(s) atualizado(s) (${fields.join(", ")})',
        details: isFromAi ? {'source': 'ai_assistant'} : null,
      );
    }

    return updatedCount;
  }

  int batchDeleteTransactionsByIds(
    Set<String> ids, {
    bool isFromAi = false,
  }) {
    if (ids.isEmpty) return 0;

    final toDelete = <String>{};
    final transferKeys = <String>{};

    for (final tx in db.txs) {
      if (tx.auto == true) continue;
      if (ids.contains(tx.id)) {
        toDelete.add(tx.id);
        if (tx.xfer != null && tx.xfer!.isNotEmpty) {
          transferKeys.add(tx.xfer!);
        }
      }
    }

    if (transferKeys.isNotEmpty) {
      for (final tx in db.txs) {
        if (tx.auto == true) continue;
        if (tx.xfer != null && transferKeys.contains(tx.xfer!)) {
          toDelete.add(tx.id);
        }
      }
    }

    if (toDelete.isEmpty) return 0;

    if (!kIsWeb && dbPath.isNotEmpty) {
      BackupManager.instance.createSafetyBackup(
        appSupportDirPath: _appSupportDirPath,
        reason: 'pre-batch-delete-selection',
        databasePath: dbPath,
      );
    }

    final before = db.txs.length;
    db.txs.removeWhere((t) => toDelete.contains(t.id));
    final deletedCount = before - db.txs.length;

    syncCards();
    markIndexesDirty();
    rebuildIndexes();
    save(immediate: true);

    final prefix = isFromAi ? '[Assistente IA] ' : '';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.batchDelete,
      entity: AuditEntity.transaction,
      summary:
          '${prefix}Exclusão em lote: $deletedCount lançamento(s) excluído(s) via seleção múltipla',
      details: isFromAi ? {'source': 'ai_assistant'} : null,
    );

    return deletedCount;
  }

  List<Transaction> searchTransactions({
    required String query,
    String? accountId,
    int signFilter = 0, // 0: all, 1: positive, -1: negative
  }) {
    final trimmed = query.trim();
    var candidates = List<Transaction>.from(db.txs);
    if (accountId != null && accountId.isNotEmpty && accountId != 'all') {
      candidates = candidates.where((t) => t.acc == accountId).toList();
    }
    if (signFilter > 0) {
      candidates = candidates.where((t) => t.amt > 0).toList();
    } else if (signFilter < 0) {
      candidates = candidates.where((t) => t.amt < 0).toList();
    }

    if (trimmed.isEmpty) {
      candidates.sort((a, b) => b.date.compareTo(a.date));
      return candidates.length > 100
          ? candidates.sublist(0, 100)
          : candidates;
    }

    final tokens = removeDiacritics(trimmed)
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();

    final accNames = {
      for (final a in db.accounts) a.id: removeDiacritics(a.name).toLowerCase()
    };

    final filtered = candidates.where((tx) {
      final payee = removeDiacritics(tx.payee).toLowerCase();
      final cat = removeDiacritics(tx.cat).toLowerCase();
      final memo = removeDiacritics(tx.memo).toLowerCase();
      final accName = accNames[tx.acc] ?? '';
      final dateStr = tx.date;
      final formattedDate = fmtDate(tx.date).toLowerCase();

      final absCents = tx.amt.abs();
      final accCur = accById(tx.acc)?.effectiveCurrency ?? baseCurrency;
      final formattedCur = formatCurrency(tx.amt, accCur).toLowerCase();
      final formattedAbsCur = formatCurrency(absCents, accCur).toLowerCase();
      final inputCents = formatInputCents(absCents).toLowerCase();
      final intPart = (absCents ~/ 100).toString();
      final centsStr = absCents.toString();

      for (final token in tokens) {
        final match = payee.contains(token) ||
            cat.contains(token) ||
            memo.contains(token) ||
            accName.contains(token) ||
            dateStr.contains(token) ||
            formattedDate.contains(token) ||
            formattedCur.contains(token) ||
            formattedAbsCur.contains(token) ||
            inputCents.contains(token) ||
            intPart == token ||
            (token.length >= 3 && centsStr.contains(token));
        if (!match) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) => b.date.compareTo(a.date));
    return filtered;
  }

  // MARK: - Due & Reconciliation Engine (Contas a Pagar & Receber)

  List<DueBillItem> dueBillItems(
      {int? withinDays, String? accountId, Set<String>? accountIds}) {
    final horizon = withinDays ?? reminderDaysAhead;
    final today = todayISO();
    final cardConfigs = <String, ({CardConfig cfg, Account acc})>{};
    for (final a in db.accounts) {
      if (a.type == kCardType && a.card != null) {
        cardConfigs[a.id] = (cfg: a.card!, acc: a);
      }
    }

    final items = <DueBillItem>[];

    for (final tx in db.txs) {
      if (tx.rec) continue;
      if (accountId != null && accountId.isNotEmpty && tx.acc != accountId) {
        continue;
      }
      if (accountIds != null &&
          accountIds.isNotEmpty &&
          !accountIds.contains(tx.acc)) {
        continue;
      }

      final String effectiveDueDate;
      final bool isOverdue;

      final cardInfo = cardConfigs[tx.acc];
      if (cardInfo != null) {
        final ik = tx.ik ?? invKeyFor(cardInfo.cfg, tx.date);
        final dueDate = cardInfo.acc.invoices?[ik]?.due ??
            invDates(cardInfo.cfg, ik).due;
        effectiveDueDate = dueDate;
        final isVigente = isVigenteInvoice(
          cardCfg: cardInfo.cfg,
          invoiceKey: ik,
          account: cardInfo.acc,
          today: today,
        );
        final cardDiff = daysBetween(today, effectiveDueDate);
        isOverdue = (cardDiff < 0) && isVigente;
      } else {
        effectiveDueDate = tx.date;
        final accDiff = daysBetween(today, effectiveDueDate);
        isOverdue = accDiff < 0;
      }

      final diff = daysBetween(today, effectiveDueDate);

      if (withinDays != null) {
        if (withinDays >= 0) {
          if (diff < 0) {
            // Na janela finita (ex: reminderDaysAhead), itens com data passada só entram se forem atrasados
            if (withinDays < 9000 && !isOverdue) {
              continue;
            }
          } else {
            if (diff > withinDays) continue;
          }
        }
      } else {
        if (diff < 0) {
          if (!isOverdue) continue;
        } else {
          if (diff > horizon) continue;
        }
      }

      final accName = accById(tx.acc)?.name ?? 'Conta';
      items.add(
        DueBillItem(
          tx: tx,
          accountName: accName,
          daysUntilDue: diff,
          isOverdue: isOverdue,
          effectiveDueDate: effectiveDueDate,
        ),
      );
    }

    items.sort((a, b) {
      if (a.daysUntilDue != b.daysUntilDue) {
        return a.daysUntilDue.compareTo(b.daysUntilDue);
      }
      final dc = a.effectiveDueDate.compareTo(b.effectiveDueDate);
      if (dc != 0) return dc;
      final dt = a.tx.date.compareTo(b.tx.date);
      if (dt != 0) return dt;
      return a.tx.payee.compareTo(b.tx.payee);
    });

    return items;
  }

  ({
    int totalCount,
    int payCount,
    int payTotal,
    int receiveCount,
    int receiveTotal,
    int netTotal,
    int overdueCount,
    int dueTodayCount,
    String currency,
  }) dueBillsSummary(
      {int? withinDays, String? accountId, Set<String>? accountIds}) {
    final filterSet = accountIds != null && accountIds.isNotEmpty
        ? accountIds
        : (accountId != null && accountId.isNotEmpty ? {accountId} : null);
    final targetCurrency = targetCurrencyForAccounts(filterSet);
    final items = dueBillItems(
        withinDays: withinDays, accountId: accountId, accountIds: accountIds);
    int payCount = 0;
    int payTotal = 0;
    int recCount = 0;
    int recTotal = 0;
    int overdueCount = 0;
    int dueTodayCount = 0;

    for (final item in items) {
      if (item.isOverdue) overdueCount++;
      if (item.isDueToday) dueTodayCount++;
      final convAbs = convertTxToCurrency(item.tx, targetCurrency).abs();
      if (item.isPayable) {
        payCount++;
        payTotal += convAbs;
      } else {
        recCount++;
        recTotal += convAbs;
      }
    }

    return (
      totalCount: items.length,
      payCount: payCount,
      payTotal: payTotal,
      receiveCount: recCount,
      receiveTotal: recTotal,
      netTotal: recTotal - payTotal,
      overdueCount: overdueCount,
      dueTodayCount: dueTodayCount,
      currency: targetCurrency,
    );
  }

  /// Despesas parceladas em aberto (não conciliadas), sem limite de antecedência.
  List<DueBillItem> installmentItems({Set<String>? accountIds}) {
    final today = todayISO();
    final items = <DueBillItem>[];
    for (final tx in db.txs) {
      if (tx.rec || tx.amt >= 0) continue;
      if (tx.pt == null || tx.pt! <= 1) continue;
      if (accountIds != null &&
          accountIds.isNotEmpty &&
          !accountIds.contains(tx.acc)) {
        continue;
      }
      final acc = accById(tx.acc);
      String target = tx.date;
      bool? overdue;
      if (acc != null && acc.type == kCardType && acc.card != null) {
        final ik = tx.ik ?? tx.inv ?? invKeyFor(acc.card!, tx.date);
        final info = acc.invoices?[ik];
        target = (info != null && info.due.isNotEmpty)
            ? info.due
            : invDates(acc.card!, ik).due;
        overdue = daysBetween(today, target) < 0 &&
            isVigenteInvoice(
              cardCfg: acc.card!,
              invoiceKey: ik,
              account: acc,
              today: today,
            );
      }
      items.add(DueBillItem(
        tx: tx,
        accountName: acc?.name ?? 'Conta',
        daysUntilDue: daysBetween(today, target),
        isOverdue: overdue,
        effectiveDueDate: target,
      ));
    }
    items.sort((a, b) {
      final dc = a.effectiveDueDate.compareTo(b.effectiveDueDate);
      return dc != 0 ? dc : a.tx.payee.compareTo(b.tx.payee);
    });
    return items;
  }

  /// CSV (`;`, BOM UTF-8, vírgula decimal) para itens de vencimento/parcelas.
  String dueBillsCSVString(List<DueBillItem> items) {
    String q(String v) => '"${v.replaceAll('"', '""')}"';
    const header =
        'Vencimento;Data da Compra;Conta;Moeda;Negócio;Favorecido;Categoria;Parcela;Valor;Situação;Moeda Padrão;Valor Moeda Padrão';
    final baseCur = baseCurrency;
    final rows = items.map((i) {
      final t = i.tx;
      final accObj = accById(t.acc);
      final accCur = accObj?.effectiveCurrency ?? 'BRL';
      final valor = (t.amt / 100.0).toStringAsFixed(2).replaceAll('.', ',');
      final baseCents = convertToBase(t.amt, accCur, txRateToBrl: t.rate);
      final baseValor =
          (baseCents / 100.0).toStringAsFixed(2).replaceAll('.', ',');
      final parcela = (t.pn != null && t.pt != null) ? '${t.pn}/${t.pt}' : '';
      return [
        fmtDate(i.effectiveDueDate),
        fmtDate(t.date),
        q(i.accountName),
        accCur,
        q(accObj?.business ?? ''),
        q(t.payee),
        q(t.cat),
        parcela,
        valor,
        i.statusDescription,
        baseCur,
        baseValor,
      ].join(';');
    }).join('\r\n');
    return '\uFEFF$header\r\n$rows';
  }

  int pendingCountForAccount(String accountId) {
    return dueBillItems(
      withinDays: reminderDaysAhead,
      accountId: accountId,
    ).length;
  }

  void reconcileAllDueBills(
      {int? withinDays, Set<String>? accountIds}) {
    final items =
        dueBillItems(withinDays: withinDays, accountIds: accountIds);
    if (items.isEmpty) return;
    final ids = items.map((i) => i.tx.id).toSet();
    for (int i = 0; i < db.txs.length; i++) {
      if (ids.contains(db.txs[i].id)) {
        db.txs[i].rec = true;
        final xfer = db.txs[i].xfer;
        if (xfer != null) {
          for (int j = 0; j < db.txs.length; j++) {
            if (db.txs[j].xfer == xfer) {
              db.txs[j].rec = true;
            }
          }
        }
      }
    }
    markIndexesDirty();
    save();
  }

  // MARK: - Predictions Management Helpers
  PredictionsSummaryReport getPredictionsReport(String targetMonth) {
    final invoiceMode = db.predMode == 'invoice';
    final monthTxs = db.txs.where((t) => t.date.startsWith(targetMonth) && t.auto != true).toList();
    final predTxs = monthTxs.where((t) => isPredictionPayee(t.payee)).toList();

    final cardCfgs = <String, CardConfig>{};
    for (final a in db.accounts) {
      if (a.card != null) {
        cardCfgs[a.id] = a.card!;
      }
    }

    final predsByCategory = <String, List<Transaction>>{};
    for (final pt in predTxs) {
      predsByCategory.putIfAbsent(pt.cat, () => []).add(pt);
    }

    final groups = <PredictionCategoryGroup>[];
    final allPredItems = <PredictionItemDetail>[];

    var grandBase = 0;
    var grandCurrent = 0;
    var grandSpent = 0;
    var grandDeducted = 0;
    var grandCategoriesRemaining = 0;
    var grandOverrun = 0;
    var overrunCount = 0;

    final sortedCategories = predsByCategory.keys.toList()..sort();

    for (final cat in sortedCategories) {
      final preds = predsByCategory[cat]!;
      List<Transaction> spentTxs;
      if (invoiceMode) {
        spentTxs = db.txs.where((t) {
          if (t.auto == true || t.cat != cat || isPredictionPayee(t.payee) || t.xfer != null) return false;
          final cfg = cardCfgs[t.acc];
          if (cfg != null) {
            return (t.ik ?? invKeyFor(cfg, t.date)) == targetMonth;
          } else {
            return t.date.startsWith(targetMonth);
          }
        }).toList();
      } else {
        spentTxs = monthTxs.where((t) => t.cat == cat && !isPredictionPayee(t.payee) && t.xfer == null).toList();
      }

      var netSpentInBase = 0;
      for (final ot in spentTxs) {
        final convAmt = convertTxToCurrency(ot, baseCurrency);
        if (convAmt < 0) {
          netSpentInBase += convAmt.abs();
        } else if (convAmt > 0) {
          netSpentInBase -= convAmt;
        }
      }
      if (netSpentInBase < 0) netSpentInBase = 0;

      var catBase = 0;
      var catCurrent = 0;
      final itemDetails = <PredictionItemDetail>[];

      for (final p in preds) {
        final pAcc = accById(p.acc);
        final pCur = pAcc?.effectiveCurrency ?? 'BRL';
        final base = parseBaseFromMemo(p.memo) ?? p.amt.abs();
        final current = p.amt.abs();
        final deducted = (base - current) > 0 ? (base - current) : 0;
        final isExhausted = current == 0;

        catBase += base;
        catCurrent += current;

        final item = PredictionItemDetail(
          tx: p,
          accountName: pAcc?.name ?? 'Conta',
          accountCurrency: pCur,
          baseCents: base,
          currentCents: current,
          deductedCents: deducted,
          isExhausted: isExhausted,
        );
        itemDetails.add(item);
        allPredItems.add(item);
      }

      final catDeducted = catBase < netSpentInBase ? catBase : netSpentInBase;
      final catRemaining = (catBase - netSpentInBase) > 0 ? (catBase - netSpentInBase) : 0;
      final catOverrun = netSpentInBase > catBase ? netSpentInBase - catBase : 0;
      final pct = catBase > 0 ? (netSpentInBase / catBase).clamp(0.0, 1.0) : 0.0;

      grandBase += catBase;
      grandCurrent += catCurrent;
      grandSpent += netSpentInBase;
      grandDeducted += catDeducted;
      grandCategoriesRemaining += catRemaining;
      grandOverrun += catOverrun;
      if (catOverrun > 0) overrunCount++;

      groups.add(PredictionCategoryGroup(
        category: cat,
        totalBaseCents: catBase,
        totalCurrentCents: catCurrent,
        totalSpentCents: netSpentInBase,
        totalDeductedCents: catDeducted,
        remainingCents: catRemaining,
        percentSpent: pct,
        predictions: itemDetails,
        spentTransactions: spentTxs,
      ));
    }

    final globalRemaining = grandBase - grandSpent;

    return PredictionsSummaryReport(
      periodLabel: fmtMonth(targetMonth),
      totalPlannedBaseCents: grandBase,
      totalCurrentCents: grandCurrent,
      totalSpentCents: grandSpent,
      totalDeductedCents: grandDeducted,
      totalRemainingCents: grandCategoriesRemaining,
      totalOverrunCents: grandOverrun,
      overrunCategoriesCount: overrunCount,
      globalRemainingCents: globalRemaining,
      groups: groups,
      allPredictions: allPredItems,
    );
  }

  void restorePredictionBase(String txId) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final tx = db.txs[idx];
    final base = parseBaseFromMemo(tx.memo);
    if (base == null) return;
    final sign = tx.amt <= 0 ? -1 : 1;
    tx.amt = sign * base;
    save();
  }

  // =========================================================================
  // CARTEIRA DE INVESTIMENTOS
  // =========================================================================

  void setInvestDividendCategory(String cat) {
    final trimmed = cat.trim();
    if (trimmed.isEmpty) return;
    investDividendCategory = trimmed;
    final cfg = _readConfig();
    cfg['investDividendCategory'] = trimmed;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  void setInvestIrCategory(String cat) {
    final trimmed = cat.trim();
    if (trimmed.isEmpty) return;
    investIrCategory = trimmed;
    final cfg = _readConfig();
    cfg['investIrCategory'] = trimmed;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    notifyListeners();
  }

  /// Garante que a categoria (e seu pai, se houver ` › `) exista em `db.cats`.
  void ensureCategoryPath(String path, {String type = 'Despesa'}) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return;
    final parts = trimmed.split(kCategorySep);
    final parentName = parts[0].trim();
    if (parentName.isEmpty) return;
    bool changed = false;

    final hasParent = db.cats.any(
      (c) =>
          c.parent == null &&
          c.type == type &&
          c.name.toLowerCase() == parentName.toLowerCase(),
    );
    if (!hasParent) {
      db.cats.add(CategoryItem(name: parentName, parent: null, type: type));
      changed = true;
    }

    if (parts.length > 1) {
      final subName = parts[1].trim();
      if (subName.isNotEmpty) {
        final hasSub = db.cats.any(
          (c) =>
              c.parent != null &&
              c.parent!.toLowerCase() == parentName.toLowerCase() &&
              c.type == type &&
              c.name.toLowerCase() == subName.toLowerCase(),
        );
        if (!hasSub) {
          db.cats.add(
            CategoryItem(name: subName, parent: parentName, type: type),
          );
          changed = true;
        }
      }
    }

    if (changed) {
      db.cats.sort(byCatSort);
      save();
    }
  }

  PortfolioSummary portfolioSummary({String? accountId, String? targetCurrency}) {
    return InvestmentEngine.computePortfolio(
      db,
      accountId: accountId,
      targetCurrency: targetCurrency,
    );
  }

  /// Valor atualizado bruto da carteira na moeda base (ou da conta especificada).
  int portfolioMarketValue({String? accountId, String? targetCurrency}) {
    return portfolioSummary(
      accountId: accountId,
      targetCurrency: targetCurrency,
    ).totalMarketValueGrossCents;
  }

  /// Caixa livre somado nas contas de Investimento (ou em uma conta específica).
  int investmentCashBalance({String? accountId, bool predicted = false}) {
    int sum = 0;
    for (final a in db.accounts) {
      if (accountId != null) {
        if (a.id == accountId) sum += balance(a, predicted: predicted);
      } else if (a.type == 'Investimento' && a.isActive) {
        sum += convertToBase(balance(a, predicted: predicted), a.effectiveCurrency);
      }
    }
    return sum;
  }

  /// Saldo total atualizado da conta: para contas 'Investimento' com ativos,
  /// retorna Caixa Livre + Valor Atualizado dos Ativos (convertido para moeda da conta).
  int accountTotalBalance(Account a, {bool predicted = false}) {
    final cash = balance(a, predicted: predicted);
    if (a.type != 'Investimento') return cash;
    final hasAssets = db.investAssets.any((ast) => ast.accountId == a.id) ||
        db.investOps.any((op) => op.accountId == a.id);
    if (!hasAssets) return cash;
    final market = portfolioMarketValue(
      accountId: a.id,
      targetCurrency: a.effectiveCurrency,
    );
    return cash + market;
  }

  InvestAsset? investAssetById(String? id) {
    if (id == null) return null;
    for (final a in db.investAssets) {
      if (a.id == id) return a;
    }
    return null;
  }

  void addOrUpdateInvestAsset(InvestAsset asset) {
    final idx = db.investAssets.indexWhere((a) => a.id == asset.id);
    if (idx >= 0) {
      final oldAsset = db.investAssets[idx];
      db.investAssets[idx] = asset;
      if (oldAsset.accountId != asset.accountId) {
        for (int i = 0; i < db.investOps.length; i++) {
          final op = db.investOps[i];
          if (op.assetId == asset.id && op.accountId == oldAsset.accountId) {
            db.investOps[i] = op.copyWith(accountId: asset.accountId);
            if (op.linkedTxId != null) {
              final txIdx = db.txs.indexWhere((t) => t.id == op.linkedTxId);
              if (txIdx >= 0) {
                db.txs[txIdx] = db.txs[txIdx].copyWith(acc: asset.accountId);
              }
            }
            if (op.linkedTaxTxId != null) {
              final taxIdx = db.txs.indexWhere((t) => t.id == op.linkedTaxTxId);
              if (taxIdx >= 0) {
                db.txs[taxIdx] = db.txs[taxIdx].copyWith(acc: asset.accountId);
              }
            }
          }
        }
        _indexesDirty = true;
      }
    } else {
      db.investAssets.add(asset);
    }
    save();
  }

  void deleteInvestAsset(String assetId, {bool deleteLinkedTxs = true}) {
    final ops = db.investOps.where((o) => o.assetId == assetId).toList();
    for (final op in ops) {
      if (deleteLinkedTxs && op.linkedTxId != null) {
        db.txs.removeWhere((t) => t.id == op.linkedTxId);
      }
      if (deleteLinkedTxs && op.linkedTaxTxId != null) {
        db.txs.removeWhere((t) => t.id == op.linkedTaxTxId);
      }
    }
    db.investOps.removeWhere((o) => o.assetId == assetId);
    db.investAssets.removeWhere((a) => a.id == assetId);
    _indexesDirty = true;
    save();
  }

  void updateAssetManualPrice(
    String assetId,
    int priceCents, {
    bool manual = true,
  }) {
    final idx = db.investAssets.indexWhere((a) => a.id == assetId);
    if (idx < 0) return;
    db.investAssets[idx] = db.investAssets[idx].copyWith(
      currentPriceCents: priceCents,
      manualPrice: manual,
      priceUpdatedAt: DateTime.now().toIso8601String(),
      priceSource: manual ? 'Manual' : db.investAssets[idx].priceSource,
    );
    save();
  }

  void addInvestOperation(
    InvestOperation op, {
    bool affectAccountCash = true,
    String? dividendCategory,
    String? irCategory,
    bool? forceReconciled,
  }) {
    InvestOperation finalOp = op;
    if (affectAccountCash &&
        (op.type.isCashOut ||
            op.type.isCashIn ||
            op.type == InvestOpType.initialPosition) &&
        op.totalCents > 0) {
      final asset = investAssetById(op.assetId);
      final ticker = asset?.displayCode ?? 'Ativo';
      final isOut =
          op.type == InvestOpType.buy || op.type == InvestOpType.initialPosition;
      final isIncome = op.type.isIncome;
      final effDivCat =
          (dividendCategory != null && dividendCategory.trim().isNotEmpty)
              ? dividendCategory.trim()
              : investDividendCategory;
      if (isIncome) {
        ensureCategoryPath(effDivCat, type: 'Receita');
      }
      final cat = isIncome
          ? effDivCat
          : (isOut ? 'Transferência (-)' : 'Transferência (+)');
      final signedAmt = isOut ? -op.totalCents.abs() : op.totalCents.abs();
      final txId = uid();
      final tx = Transaction(
        id: txId,
        acc: op.accountId,
        date: op.date,
        payee: '${op.type.label} $ticker',
        cat: cat,
        memo: op.memo.isNotEmpty
            ? op.memo
            : 'Carteira: ${op.type.label} de $ticker',
        amt: signedAmt,
        rec: forceReconciled ?? (op.date.compareTo(todayISO()) <= 0),
        investOpId: op.id,
      );
      db.txs.add(tx);
      finalOp = op.copyWith(linkedTxId: txId);

      if (op.type == InvestOpType.sell && op.taxCents > 0) {
        final effIrCat =
            (irCategory != null && irCategory.trim().isNotEmpty)
                ? irCategory.trim()
                : investIrCategory;
        ensureCategoryPath(effIrCat, type: 'Despesa');
        final taxTxId = uid();
        db.txs.add(Transaction(
          id: taxTxId,
          acc: op.accountId,
          date: op.date,
          payee: 'IR Resgate $ticker',
          cat: effIrCat,
          memo: 'IR retido na fonte · Venda $ticker',
          amt: -op.taxCents.abs(),
          rec: op.date.compareTo(todayISO()) <= 0,
          investOpId: op.id,
        ));
        finalOp = finalOp.copyWith(linkedTaxTxId: taxTxId);
      }
    }

    db.investOps.add(finalOp);
    _indexesDirty = true;
    save();
  }

  void updateInvestOperation(
    InvestOperation updatedOp, {
    bool affectAccountCash = true,
    String? dividendCategory,
    String? irCategory,
  }) {
    final idx = db.investOps.indexWhere((o) => o.id == updatedOp.id);
    if (idx < 0) return;
    final oldOp = db.investOps[idx];
    final existingTxId = oldOp.linkedTxId ?? updatedOp.linkedTxId;
    final existingTaxTxId = oldOp.linkedTaxTxId ?? updatedOp.linkedTaxTxId;

    final shouldHaveCashTx = affectAccountCash &&
        (updatedOp.type.isCashOut ||
            updatedOp.type.isCashIn ||
            updatedOp.type == InvestOpType.initialPosition) &&
        updatedOp.totalCents > 0;

    InvestOperation finalOp = updatedOp;

    if (shouldHaveCashTx) {
      final asset = investAssetById(updatedOp.assetId);
      final ticker = asset?.displayCode ?? 'Ativo';
      final isOut = updatedOp.type == InvestOpType.buy ||
          updatedOp.type == InvestOpType.initialPosition;
      final isIncome = updatedOp.type.isIncome;
      final effDivCat =
          (dividendCategory != null && dividendCategory.trim().isNotEmpty)
              ? dividendCategory.trim()
              : investDividendCategory;
      if (isIncome) {
        ensureCategoryPath(effDivCat, type: 'Receita');
      }
      final cat = isIncome
          ? effDivCat
          : (isOut ? 'Transferência (-)' : 'Transferência (+)');
      final signedAmt =
          isOut ? -updatedOp.totalCents.abs() : updatedOp.totalCents.abs();
      final memoText = updatedOp.memo.isNotEmpty
          ? updatedOp.memo
          : 'Carteira: ${updatedOp.type.label} de $ticker';

      if (existingTxId != null) {
        final txIdx = db.txs.indexWhere((t) => t.id == existingTxId);
        if (txIdx >= 0) {
          db.txs[txIdx] = db.txs[txIdx].copyWith(
            acc: updatedOp.accountId,
            date: updatedOp.date,
            payee: '${updatedOp.type.label} $ticker',
            cat: cat,
            memo: memoText,
            amt: signedAmt,
            rec: updatedOp.date.compareTo(todayISO()) <= 0,
            investOpId: updatedOp.id,
          );
          finalOp = updatedOp.copyWith(linkedTxId: existingTxId);
        } else {
          final newTxId = uid();
          db.txs.add(Transaction(
            id: newTxId,
            acc: updatedOp.accountId,
            date: updatedOp.date,
            payee: '${updatedOp.type.label} $ticker',
            cat: cat,
            memo: memoText,
            amt: signedAmt,
            rec: updatedOp.date.compareTo(todayISO()) <= 0,
            investOpId: updatedOp.id,
          ));
          finalOp = updatedOp.copyWith(linkedTxId: newTxId);
        }
      } else {
        final newTxId = uid();
        db.txs.add(Transaction(
          id: newTxId,
          acc: updatedOp.accountId,
          date: updatedOp.date,
          payee: '${updatedOp.type.label} $ticker',
          cat: cat,
          memo: memoText,
          amt: signedAmt,
          rec: updatedOp.date.compareTo(todayISO()) <= 0,
          investOpId: updatedOp.id,
        ));
        finalOp = updatedOp.copyWith(linkedTxId: newTxId);
      }

      if (updatedOp.type == InvestOpType.sell && updatedOp.taxCents > 0) {
        final effIrCat =
            (irCategory != null && irCategory.trim().isNotEmpty)
                ? irCategory.trim()
                : investIrCategory;
        ensureCategoryPath(effIrCat, type: 'Despesa');
        final taxAmt = -updatedOp.taxCents.abs();
        if (existingTaxTxId != null) {
          final taxIdx = db.txs.indexWhere((t) => t.id == existingTaxTxId);
          if (taxIdx >= 0) {
            db.txs[taxIdx] = db.txs[taxIdx].copyWith(
              acc: updatedOp.accountId,
              date: updatedOp.date,
              payee: 'IR Resgate $ticker',
              cat: effIrCat,
              memo: 'IR retido na fonte · Venda $ticker',
              amt: taxAmt,
              rec: updatedOp.date.compareTo(todayISO()) <= 0,
              investOpId: updatedOp.id,
            );
            finalOp = finalOp.copyWith(linkedTaxTxId: existingTaxTxId);
          } else {
            final newTaxTxId = uid();
            db.txs.add(Transaction(
              id: newTaxTxId,
              acc: updatedOp.accountId,
              date: updatedOp.date,
              payee: 'IR Resgate $ticker',
              cat: effIrCat,
              memo: 'IR retido na fonte · Venda $ticker',
              amt: taxAmt,
              rec: updatedOp.date.compareTo(todayISO()) <= 0,
              investOpId: updatedOp.id,
            ));
            finalOp = finalOp.copyWith(linkedTaxTxId: newTaxTxId);
          }
        } else {
          final newTaxTxId = uid();
          db.txs.add(Transaction(
            id: newTaxTxId,
            acc: updatedOp.accountId,
            date: updatedOp.date,
            payee: 'IR Resgate $ticker',
            cat: effIrCat,
            memo: 'IR retido na fonte · Venda $ticker',
            amt: taxAmt,
            rec: updatedOp.date.compareTo(todayISO()) <= 0,
            investOpId: updatedOp.id,
          ));
          finalOp = finalOp.copyWith(linkedTaxTxId: newTaxTxId);
        }
      } else {
        if (existingTaxTxId != null) {
          db.txs.removeWhere((t) => t.id == existingTaxTxId);
        }
        finalOp = finalOp.copyWith(clearLinkedTaxTx: true);
      }
    } else {
      if (existingTxId != null) {
        db.txs.removeWhere((t) => t.id == existingTxId);
      }
      if (existingTaxTxId != null) {
        db.txs.removeWhere((t) => t.id == existingTaxTxId);
      }
      finalOp = updatedOp.copyWith(clearLinkedTx: true, clearLinkedTaxTx: true);
    }

    db.investOps[idx] = finalOp;
    _indexesDirty = true;
    save();
  }

  void deleteInvestOperation(String opId, {bool deleteLinkedTx = true}) {
    final idx = db.investOps.indexWhere((o) => o.id == opId);
    if (idx < 0) return;
    final op = db.investOps[idx];
    if (deleteLinkedTx && op.linkedTxId != null) {
      db.txs.removeWhere((t) => t.id == op.linkedTxId);
    }
    if (deleteLinkedTx && op.linkedTaxTxId != null) {
      db.txs.removeWhere((t) => t.id == op.linkedTaxTxId);
    }
    db.investOps.removeAt(idx);
    _indexesDirty = true;
    save();
  }

  /// Importa itens parseados da B3 (Posição Inicial ou Operações).
  /// Se `convertCashBalance` for true no modo Posição Inicial, gera uma única
  /// `Transferência (-)` no valor total aplicado para converter o saldo da conta.
  int importB3Items(
    List<B3ImportItem> items, {
    required String accountId,
    bool convertCashBalance = false,
  }) {
    final selected = items.where((i) => i.selected).toList();
    if (selected.isEmpty) return 0;

    int importedCount = 0;
    int totalAppliedCents = 0;

    for (final item in selected) {
      InvestAsset? asset;
      for (final existing in db.investAssets) {
        if (existing.accountId == accountId &&
            existing.displayCode == item.ticker.toUpperCase()) {
          asset = existing;
          break;
        }
      }
      if (asset == null) {
        asset = InvestAsset(
          ticker: item.ticker.toUpperCase(),
          name: item.name,
          assetClass: item.assetClass,
          subType: item.subType,
          accountId: accountId,
          currentPriceCents: item.currentPriceCents,
          priceUpdatedAt: item.currentPriceCents != null
              ? DateTime.now().toIso8601String()
              : null,
          priceSource: item.currentPriceCents != null ? 'B3 Import' : null,
        );
        db.investAssets.add(asset);
      } else if (item.currentPriceCents != null && !asset.manualPrice) {
        final aIdx = db.investAssets.indexWhere((a) => a.id == asset!.id);
        if (aIdx >= 0) {
          db.investAssets[aIdx] = asset.copyWith(
            currentPriceCents: item.currentPriceCents,
            priceUpdatedAt: DateTime.now().toIso8601String(),
            priceSource: 'B3 Import',
          );
        }
      }

      final op = InvestOperation(
        assetId: asset.id,
        accountId: accountId,
        type: item.opType,
        date: item.dateIso,
        quantity: item.quantity,
        unitPriceCents: item.unitPriceCents,
        totalCents: item.totalCents,
        memo: 'Importado B3${item.institution.isNotEmpty ? " (${item.institution})" : ""}',
      );
      db.investOps.add(op);
      totalAppliedCents += item.totalCents;
      importedCount++;
    }

    if (convertCashBalance && totalAppliedCents > 0) {
      db.txs.add(Transaction(
        acc: accountId,
        date: todayISO(),
        payee: 'Posição Inicial Carteira (B3)',
        cat: 'Transferência (-)',
        memo: 'Conversão de saldo da conta para $importedCount ativo(s) importado(s) da B3',
        amt: -totalAppliedCents.abs(),
        rec: true,
      ));
    }

    _indexesDirty = true;
    save();
    return importedCount;
  }

  Future<int> refreshInvestmentQuotes({bool force = false}) async {
    if (db.investAssets.isEmpty) return 0;
    final quotes = await InvestmentQuoteService.fetchQuotes(db.investAssets);
    int updated = 0;
    for (int i = 0; i < db.investAssets.length; i++) {
      final a = db.investAssets[i];
      if (a.manualPrice && !force) continue;
      final q = quotes[a.id];
      if (q != null) {
        db.investAssets[i] = a.copyWith(
          currentPriceCents: q.priceCents,
          priceUpdatedAt: q.updatedAt,
          priceSource: q.source,
          manualPrice: false,
        );
        updated++;
      }
    }
    String? oldestFixedIncomeIso;
    final fixedAssetIds = db.investAssets
        .where((a) => a.isFixedIncome)
        .map((a) => a.id)
        .toSet();
    if (fixedAssetIds.isNotEmpty) {
      for (final op in db.investOps) {
        if (!fixedAssetIds.contains(op.assetId) || op.date.length < 10) {
          continue;
        }
        if (oldestFixedIncomeIso == null ||
            op.date.compareTo(oldestFixedIncomeIso) < 0) {
          oldestFixedIncomeIso = op.date;
        }
      }
    }
    final indicators = await InvestmentQuoteService.fetchIndicators(
      cdiFromIso: oldestFixedIncomeIso,
    );
    if (indicators != null && !(db.investIndicators?.manual ?? false)) {
      final mergedSeries = <String, double>{
        ...?db.investIndicators?.cdiDailySeries,
        ...indicators.cdiDailySeries,
      };
      db.investIndicators = indicators.copyWith(cdiDailySeries: mergedSeries);
    }
    if (updated > 0 || indicators != null) {
      save();
    }
    return updated;
  }

  /// Consulta proventos anunciados na B3 para FIIs e Ações ativos (Dividendos, JCP e Rendimentos),
  /// calcula `cotas na Data-Com × valor/cota` (aplicando 15% IR na fonte para JCP)
  /// e agenda os proventos ainda não registrados na categoria configurada.
  Future<({
    int scheduledCount,
    int skippedCount,
    int queriedAssetsCount,
    int assetsWithB3DataCount,
    int noQtyOnComDateCount,
    List<String> details,
  })>
      syncAndScheduleFiiDividends({
    String? dividendCategory,
    int lookbackDays = 15,
    Map<String, List<FiiDividendEvent>>? preloadedEvents,
  }) async {
    if (dividendCategory != null && dividendCategory.trim().isNotEmpty) {
      setInvestDividendCategory(dividendCategory.trim());
    }
    ensureCategoryPath(investDividendCategory, type: 'Receita');

    final eligibleAssets = db.investAssets
        .where((a) =>
            !a.inactive &&
            (a.assetClass == InvestAssetClass.fii ||
                (a.assetClass == InvestAssetClass.stock &&
                    a.currency.toUpperCase() == 'BRL')))
        .toList();
    if (eligibleAssets.isEmpty) {
      return (
        scheduledCount: 0,
        skippedCount: 0,
        queriedAssetsCount: 0,
        assetsWithB3DataCount: 0,
        noQtyOnComDateCount: 0,
        details: const <String>[],
      );
    }

    final eventsByAsset = preloadedEvents ??
        await InvestmentQuoteService.fetchFiiDividends(eligibleAssets);

    final minPayDate = DateTime.now().subtract(Duration(days: lookbackDays));
    final minPayIso =
        '${minPayDate.year}-${minPayDate.month.toString().padLeft(2, '0')}-${minPayDate.day.toString().padLeft(2, '0')}';

    int scheduled = 0;
    int skipped = 0;
    int assetsWithB3Data = 0;
    int noQtyOnComDate = 0;
    final details = <String>[];

    for (final asset in eligibleAssets) {
      final events = eventsByAsset[asset.id] ?? const <FiiDividendEvent>[];
      if (events.isNotEmpty) assetsWithB3Data++;
      for (final ev in events) {
        if (ev.paymentDateIso.compareTo(minPayIso) < 0) continue;

        final qtyByAcc = InvestmentEngine.openQtyByAccountOnDate(
          assetId: asset.id,
          ops: db.investOps,
          asOfDateIso: ev.lastDatePriorIso,
        );
        if (qtyByAcc.isEmpty) {
          noQtyOnComDate++;
          continue;
        }

        final InvestOpType opType;
        if (ev.isAmortization) {
          opType = InvestOpType.amortization;
        } else if (ev.isJcp) {
          opType = InvestOpType.jcp;
        } else if (asset.assetClass == InvestAssetClass.stock || ev.isDividend) {
          opType = InvestOpType.dividend;
        } else {
          opType = InvestOpType.fiiYield;
        }

        for (final entry in qtyByAcc.entries) {
          final accId = entry.key;
          final qty = entry.value;
          final grossCents = (qty * ev.ratePerQuota * 100.0).round();
          if (grossCents <= 0) continue;

          final irCents = opType == InvestOpType.jcp
              ? (grossCents * 0.15).round()
              : 0;
          final netCents = grossCents > irCents ? grossCents - irCents : 0;
          if (netCents <= 0) continue;

          final alreadyExists = db.investOps.any((o) =>
              o.assetId == asset.id &&
              o.accountId == accId &&
              o.date == ev.paymentDateIso &&
              o.type == opType);
          if (alreadyExists) {
            skipped++;
            continue;
          }

          final rateCents = (ev.ratePerQuota * 100.0).round();
          final irNote = irCents > 0
              ? ' · Bruto ${formatCurrency(grossCents, asset.currency)} - IR 15% ${formatCurrency(irCents, asset.currency)}'
              : '';
          final memo =
              'B3 ${opType.label} ${ev.relatedTo.isNotEmpty ? "(${ev.relatedTo}) " : ""}· Data-Com ${fmtDate(ev.lastDatePriorIso)} · ${formatInvestQty(qty, asset.assetClass)} × ${formatCurrency(rateCents, asset.currency)}$irNote';
          addInvestOperation(
            InvestOperation(
              assetId: asset.id,
              accountId: accId,
              type: opType,
              date: ev.paymentDateIso,
              quantity: qty,
              unitPriceCents: rateCents,
              taxCents: irCents,
              totalCents: netCents,
              memo: memo,
            ),
            affectAccountCash: true,
            dividendCategory: investDividendCategory,
            forceReconciled: false,
          );
          scheduled++;
          details.add(
            '${asset.displayCode} (${opType.label}) · ${fmtDate(ev.paymentDateIso)} · ${formatCurrency(netCents, asset.currency)}',
          );
        }
      }
    }

    return (
      scheduledCount: scheduled,
      skippedCount: skipped,
      queriedAssetsCount: eligibleAssets.length,
      assetsWithB3DataCount: assetsWithB3Data,
      noQtyOnComDateCount: noQtyOnComDate,
      details: details,
    );
  }

  // MARK: - Planos de Aporte Mensal (Investimentos & Reservas)

  Transaction? findPendingProvisionedTransferForPlan(
    InvestContributionPlan plan,
    String ym,
  ) {
    final ruleId = plan.recurrenceRuleId;
    if (ruleId == null || ruleId.isEmpty) return null;
    for (final t in db.txs) {
      if (t.recId == ruleId &&
          !t.rec &&
          t.acc == plan.sourceAccountId &&
          t.date.startsWith(ym)) {
        return t;
      }
    }
    return null;
  }

  void _removeFuturePendingForRule(String ruleId) {
    final xferIds = <String>{};
    for (final t in db.txs) {
      if (t.recId == ruleId && !t.rec && t.xfer != null) {
        xferIds.add(t.xfer!);
      }
    }
    db.txs.removeWhere((t) =>
        (t.recId == ruleId && !t.rec) ||
        (t.xfer != null && xferIds.contains(t.xfer) && !t.rec));
  }

  void saveInvestPlan(InvestContributionPlan plan) {
    var updated = plan.copyWith(
      name: plan.name.trim().isEmpty ? 'Aporte Mensal' : plan.name.trim(),
      dayOfMonth: plan.dayOfMonth.clamp(1, 28),
    );

    final shouldProvision = updated.active &&
        updated.provisionTransfer &&
        updated.amountCents > 0 &&
        updated.sourceAccountId.isNotEmpty &&
        updated.destAccountId.isNotEmpty &&
        updated.sourceAccountId != updated.destAccountId;

    if (shouldProvision) {
      final oldRuleId = updated.recurrenceRuleId;
      if (oldRuleId != null && oldRuleId.isNotEmpty) {
        _removeFuturePendingForRule(oldRuleId);
      }

      final today = todayISO();
      final dayStr = updated.dayOfMonth.toString().padLeft(2, '0');
      final baseYm = (updated.startMonth != null &&
              updated.startMonth!.length >= 7)
          ? updated.startMonth!.substring(0, 7)
          : today.substring(0, 7);
      var startIso = '$baseYm-$dayStr';

      if (oldRuleId != null && oldRuleId.isNotEmpty) {
        String? latestRecMonth;
        for (final t in db.txs) {
          if (t.recId == oldRuleId && t.rec && t.date.length >= 7) {
            final ym = t.date.substring(0, 7);
            if (latestRecMonth == null || ym.compareTo(latestRecMonth) > 0) {
              latestRecMonth = ym;
            }
          }
        }
        if (latestRecMonth != null &&
            latestRecMonth.compareTo(startIso.substring(0, 7)) >= 0) {
          final nextMonthIso = addMonthsDate('$latestRecMonth-$dayStr', 1);
          startIso = '${nextMonthIso.substring(0, 7)}-$dayStr';
        }
      }

      final ruleIdx = (oldRuleId != null && oldRuleId.isNotEmpty)
          ? db.recs.indexWhere((r) => r.id == oldRuleId)
          : -1;
      if (ruleIdx != -1) {
        db.recs[ruleIdx]
          ..acc = updated.sourceAccountId
          ..peer = updated.destAccountId
          ..start = startIso
          ..freq = 'monthly'
          ..payee = 'Aporte: ${updated.name}'
          ..cat = 'Transferência (-)'
          ..memo = updated.memo ?? ''
          ..amt = -updated.amountCents.abs()
          ..nextSeq = 1;
      } else {
        final newRule = RecurrenceRule(
          id: uid(),
          acc: updated.sourceAccountId,
          peer: updated.destAccountId,
          start: startIso,
          freq: 'monthly',
          payee: 'Aporte: ${updated.name}',
          cat: 'Transferência (-)',
          memo: updated.memo ?? '',
          amt: -updated.amountCents.abs(),
          nextSeq: 1,
        );
        db.recs.add(newRule);
        updated = updated.copyWith(recurrenceRuleId: newRule.id);
      }
      syncRecs();
      final curYm = today.substring(0, 7);
      if (oldRuleId == null && !updated.isExecutedForMonth(curYm)) {
        final rId = updated.recurrenceRuleId;
        if (rId != null) {
          for (final t in db.txs) {
            if (t.recId == rId && t.date.startsWith(curYm)) {
              t.rec = false;
            }
          }
        }
      }
    } else if (updated.recurrenceRuleId != null &&
        updated.recurrenceRuleId!.isNotEmpty) {
      final oldRuleId = updated.recurrenceRuleId!;
      _removeFuturePendingForRule(oldRuleId);
      db.recs.removeWhere((r) => r.id == oldRuleId);
      updated = updated.copyWith(clearRecurrenceRuleId: true);
    }

    final idx = db.investPlans.indexWhere((p) => p.id == updated.id);
    if (idx != -1) {
      db.investPlans[idx] = updated;
    } else {
      db.investPlans.add(updated);
    }
    markIndexesDirty();
    save();
  }

  void deleteInvestPlan(String planId) {
    final idx = db.investPlans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final ruleId = db.investPlans[idx].recurrenceRuleId;
    if (ruleId != null && ruleId.isNotEmpty) {
      _removeFuturePendingForRule(ruleId);
      db.recs.removeWhere((r) => r.id == ruleId);
    }
    db.investPlans.removeAt(idx);
    markIndexesDirty();
    save();
  }

  void executeInvestPlan({
    required InvestContributionPlan plan,
    required String dateIso,
    required bool includeTransfer,
    required int transferAmountCents,
    required List<({String assetId, double quantity, int unitPriceCents, int feesCents})> buys,
  }) {
    final ym = dateIso.length >= 7 ? dateIso.substring(0, 7) : todayISO().substring(0, 7);

    if (includeTransfer && transferAmountCents > 0) {
      final pendingOut = findPendingProvisionedTransferForPlan(plan, ym);
      if (pendingOut != null) {
        final srcAcc = accById(plan.sourceAccountId);
        final dstAcc = accById(plan.destAccountId);
        final srcCur = srcAcc?.effectiveCurrency ?? baseCurrency;
        final dstCur = dstAcc?.effectiveCurrency ?? baseCurrency;
        final destAmt = (srcCur == dstCur)
            ? transferAmountCents
            : convertCents(
                transferAmountCents,
                fromCurrency: srcCur,
                toCurrency: dstCur,
                rates: db.rates,
              );
        pendingOut
          ..date = dateIso
          ..amt = -transferAmountCents.abs()
          ..rec = true;
        if (pendingOut.xfer != null) {
          for (final t in db.txs) {
            if (t.id != pendingOut.id && t.xfer == pendingOut.xfer) {
              t
                ..date = dateIso
                ..amt = destAmt.abs()
                ..rec = true;
            }
          }
        }
      } else {
        addTransaction(
          accId: plan.sourceAccountId,
          date: dateIso,
          payee: 'Aporte: ${plan.name}',
          catSelection: 'xfer:${plan.destAccountId}',
          memo: plan.memo ?? '',
          signedAmt: -transferAmountCents.abs(),
        );
        final lastXfer = db.txs.lastOrNull?.xfer;
        if (lastXfer != null) {
          for (final t in db.txs) {
            if (t.xfer == lastXfer) t.rec = true;
          }
        }
      }
    }

    for (final b in buys) {
      if (b.quantity <= 0 || b.unitPriceCents <= 0) continue;
      addInvestOperation(
        InvestOperation(
          assetId: b.assetId,
          accountId: plan.destAccountId,
          type: InvestOpType.buy,
          date: dateIso,
          quantity: b.quantity,
          unitPriceCents: b.unitPriceCents,
          feesCents: b.feesCents,
          memo: 'Aporte: ${plan.name}',
        ),
        affectAccountCash: true,
        forceReconciled: true,
      );
    }

    final idx = db.investPlans.indexWhere((p) => p.id == plan.id);
    if (idx != -1) {
      final execs = List<String>.from(db.investPlans[idx].executedMonths);
      if (!execs.contains(ym)) {
        execs.add(ym);
        execs.sort();
      }
      db.investPlans[idx] = db.investPlans[idx].copyWith(executedMonths: execs);
    }

    markIndexesDirty();
    save();
  }

  @override
  void dispose() {
    _debounceSaveTimer?.cancel();
    _stopLocalBackupTimer();
    _fileWatcherSub?.cancel();
    super.dispose();
  }
}
