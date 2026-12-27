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
import '../services/irpf_annual_report_engine.dart';
import '../services/native_file_picker.dart';
import '../services/ofx_reconciliation_service.dart';
import '../services/pj_invoice_import_service.dart';
import '../services/platform_io.dart';
import '../services/simples_nacional_engine.dart';
import '../services/sync_engine.dart';
import '../services/tax_darf_engine.dart';
import '../services/tax_optimizer_engine.dart';
import '../services/update_service.dart';
import '../ui/theme/liquid_glass.dart';
part 'money_store_investments.dart';
part 'money_store_reports_io.dart';
part 'money_store_planning.dart';
part 'money_store_taxonomy.dart';
part 'money_store_transactions.dart';
part 'money_store_accounts.dart';
part 'money_store_cloud_backup.dart';
part 'money_store_preferences.dart';
part 'money_store_tax.dart';
part 'money_store_pj.dart';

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
  taxIrpf,
  pjSimples,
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
  final bool preserveSplitCategories;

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
    this.preserveSplitCategories = true,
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
  bool enableWorkspaceTabs = false;
  bool hasInitializedShellView = false;

  NavModule activeModule = NavModule.account;
  final ValueNotifier<NavModule> navNotifier =
      ValueNotifier<NavModule>(NavModule.account);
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
    'pjSimples',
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
    'pjSimples': true,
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
    if (module == NavModule.pjSimples && !isPjSimplesEnabled) {
      module = NavModule.dashboard;
    }
    activeModule = module;
    if (navNotifier.value != module) {
      navNotifier.value = module;
    }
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
    String? appSupportDirOverride,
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

  void boot() {
    AuditLogManager.instance.defaultAppSupportDirPath = _appSupportDirPath;
    final cfg = _readConfig();
    applyPreferencesMap(cfg);
    if (!kIsWeb && cfg['enableWorkspaceTabs'] is bool) {
      enableWorkspaceTabs = cfg['enableWorkspaceTabs'] as bool;
    }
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
    dataRevision++;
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
          String effectiveCatForSuggestion = tx.cat;
          if (tx.isSplit) {
            final sorted = List<TransactionSplit>.from(tx.splits!)
              ..sort((a, b) => b.amt.abs().compareTo(a.amt.abs()));
            effectiveCatForSuggestion = sorted.first.cat;
          }
          final entry = payeeMap[key];
          if (entry != null) {
            entry.count += 1;
            if (tx.date.compareTo(entry.lastDate) >= 0) {
              entry.name = clean;
              entry.lastDate = tx.date;
              if (!tx.isSplit && effectiveCatForSuggestion.isNotEmpty) {
                entry.cat = effectiveCatForSuggestion;
              }
              entry.isExpense = isExp;
              entry.accId = tx.acc;
            }
          } else {
            payeeMap[key] = _PayeeCacheEntry(
              name: clean,
              cat: effectiveCatForSuggestion,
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

  void flushPendingSave() {
    if (_debounceSaveTimer == null) return;
    _debounceSaveTimer!.cancel();
    _debounceSaveTimer = null;
    if (isCloudMode || kIsWeb) {
      SyncEngine.instance.onLocalSave(db, exportPreferencesMap(), from: this);
    } else if (dbPath.isNotEmpty) {
      _performDiskWrite();
    }
  }

  void reactivateLocalWorkspace() {
    SyncEngine.instance.stop();
    _storageMode = 'local';
    if (!kIsWeb && dbPath.isNotEmpty && !dbPath.startsWith('cloud://')) {
      _lastLocalDbPath = dbPath;
      final cfg = _readConfig();
      cfg['storageMode'] = 'local';
      cfg['dbPath'] = dbPath;
      cfg['lastLocalDbPath'] = dbPath;
      _writeConfig(cfg);
    }
    _notify();
  }

  void reactivateCloudWorkspace({required bool hasValidLocalCache}) {
    _storageMode = 'cloud';
    final cloud = CloudSyncService.instance;
    if (cloud.isAuthenticated) {
      dbPath = 'cloud://${cloud.userEmail}';
    }
    if (!kIsWeb) {
      final baseCfg = _readConfig();
      final cfg = cloud.isAuthenticated
          ? cloud.exportSessionToConfig(baseCfg)
          : baseCfg;
      cfg['storageMode'] = 'cloud';
      if (dbPath.isNotEmpty) {
        cfg['dbPath'] = dbPath;
      }
      _writeConfig(cfg);
    }
    SyncEngine.instance.start(this, hasValidLocalCache: hasValidLocalCache);
    _notify();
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
        SyncEngine.instance.onLocalSave(db, exportPreferencesMap(), from: this);
        return;
      }
      _debounceSaveTimer = Timer(const Duration(milliseconds: 350), () {
        SyncEngine.instance.onLocalSave(db, exportPreferencesMap(), from: this);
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
    if (activeModule == NavModule.pjSimples && !isPjSimplesEnabled) {
      activeModule = NavModule.dashboard;
      navNotifier.value = NavModule.dashboard;
    }
    ensureDailyLocalBackup();
    saveCloudSessionToConfig();
    notifyListeners();
  }

  Timer? _periodicSyncTimer;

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

  void _notify() => notifyListeners();

  @override
  void dispose() {
    _debounceSaveTimer?.cancel();
    _stopLocalBackupTimer();
    _fileWatcherSub?.cancel();
    navNotifier.dispose();
    super.dispose();
  }
}
