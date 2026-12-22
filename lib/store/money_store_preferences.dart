part of 'money_store.dart';

extension MoneyStorePreferences on MoneyStore {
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
          'pjSimples',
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
            if (k == 'pjSimples' && patIdx != -1) {
              dashboardWidgetsOrder.insert(patIdx + 1, k);
            } else if (k == 'aiInsights' && patIdx != -1) {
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

  void _syncPreferencesOnWeb() {
    if (kIsWeb && CloudSyncService.instance.isAuthenticated) {
      SyncEngine.instance.onLocalSave(db, exportPreferencesMap(), from: this);
    }
  }

  void setEnableWorkspaceTabs(bool enabled) {
    if (kIsWeb) return;
    enableWorkspaceTabs = enabled;
    final cfg = _readConfig();
    cfg['enableWorkspaceTabs'] = enabled;
    _writeConfig(cfg);
    _notify();
  }

  void toggleThemeMode() {
    isDarkMode = !isDarkMode;
    final cfg = _readConfig();
    cfg['isDarkMode'] = isDarkMode;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setAccentColorKey(String key) {
    accentColorKey = key;
    OpenMoneyColors.activeAccentKey = key;
    final cfg = _readConfig();
    cfg['accentColorKey'] = key;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setIsFlatClean(bool value) {
    isFlatClean = value;
    OpenMoneyColors.activeIsFlatClean = value;
    final cfg = _readConfig();
    cfg['isFlatClean'] = value;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setUiDensityMode(String mode) {
    uiDensityMode = mode;
    final cfg = _readConfig();
    cfg['uiDensityMode'] = mode;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setSidebarMode(String mode) {
    sidebarMode = mode;
    isSidebarVisible = mode != 'hidden';
    final cfg = _readConfig();
    cfg['sidebarMode'] = mode;
    cfg['isSidebarVisible'] = isSidebarVisible;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setStartupView(String view) {
    startupView = view;
    final cfg = _readConfig();
    cfg['startupView'] = view;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setRequireBiometricUnlock(bool value) {
    if (requireBiometricUnlock == value) return;
    requireBiometricUnlock = value;
    final cfg = _readConfig();
    cfg['requireBiometricUnlock'] = value;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setChartsPrefs(Map<String, dynamic> prefs) {
    chartsPrefs = Map<String, dynamic>.from(prefs);
    final cfg = _readConfig();
    cfg['chartsPrefs'] = chartsPrefs;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setLedgerViewMode(String mode) {
    ledgerViewMode = mode;
    final cfg = _readConfig();
    cfg['ledgerViewMode'] = mode;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleSortAscendingDate() {
    sortAscendingDate = !sortAscendingDate;
    final cfg = _readConfig();
    cfg['sortAscendingDate'] = sortAscendingDate;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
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
    _notify();
  }

  void toggleDashboardAccountsShowActive() {
    dashboardAccountsShowActive = !dashboardAccountsShowActive;
    final cfg = _readConfig();
    cfg['dashboardAccountsShowActive'] = dashboardAccountsShowActive;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setDashboardAccountsShowActive(bool value) {
    dashboardAccountsShowActive = value;
    final cfg = _readConfig();
    cfg['dashboardAccountsShowActive'] = dashboardAccountsShowActive;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleDashboardAccountsShowZeroBalance() {
    dashboardAccountsShowZeroBalance = !dashboardAccountsShowZeroBalance;
    final cfg = _readConfig();
    cfg['dashboardAccountsShowZeroBalance'] = dashboardAccountsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setDashboardAccountsShowZeroBalance(bool value) {
    dashboardAccountsShowZeroBalance = value;
    final cfg = _readConfig();
    cfg['dashboardAccountsShowZeroBalance'] = dashboardAccountsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleDashboardInvestmentsShowZeroBalance() {
    dashboardInvestmentsShowZeroBalance = !dashboardInvestmentsShowZeroBalance;
    final cfg = _readConfig();
    cfg['dashboardInvestmentsShowZeroBalance'] = dashboardInvestmentsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setDashboardInvestmentsShowZeroBalance(bool value) {
    dashboardInvestmentsShowZeroBalance = value;
    final cfg = _readConfig();
    cfg['dashboardInvestmentsShowZeroBalance'] = dashboardInvestmentsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleDashboardCardsShowZeroBalance() {
    dashboardCardsShowZeroBalance = !dashboardCardsShowZeroBalance;
    final cfg = _readConfig();
    cfg['dashboardCardsShowZeroBalance'] = dashboardCardsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setDashboardCardsShowZeroBalance(bool value) {
    dashboardCardsShowZeroBalance = value;
    final cfg = _readConfig();
    cfg['dashboardCardsShowZeroBalance'] = dashboardCardsShowZeroBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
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
    _notify();
  }

  void setDashboardWidget(String key, bool enabled) {
    dashboardWidgets[key] = enabled;
    final cfg = _readConfig();
    cfg['dashboardWidgets'] = Map<String, bool>.from(dashboardWidgets);
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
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
    _notify();
  }

  void zoomIn() {
    for (final s in MoneyStore.kFontScales) {
      if (s > fontScale + 0.02) {
        setFontScale(s);
        return;
      }
    }
  }

  void zoomOut() {
    for (int i = MoneyStore.kFontScales.length - 1; i >= 0; i--) {
      final s = MoneyStore.kFontScales[i];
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
    _notify();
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
    _notify();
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
    _notify();
  }

  void toggleAiAssistantPanel() {
    if (!isAiAssistantEnabled) {
      isAiAssistantPanelOpen = false;
      _notify();
      return;
    }
    isAiAssistantPanelOpen = !isAiAssistantPanelOpen;
    _notify();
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
    _notify();
  }

  void closeAiAssistantPanel() {
    if (!isAiAssistantPanelOpen) return;
    isAiAssistantPanelOpen = false;
    _notify();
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
    _notify();
  }

  void toggleSidebarFavorites() {
    sidebarShowFavorites = !sidebarShowFavorites;
    final cfg = _readConfig();
    cfg['sidebarShowFavorites'] = sidebarShowFavorites;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleSidebarActiveAccounts() {
    sidebarShowActiveAccounts = !sidebarShowActiveAccounts;
    final cfg = _readConfig();
    cfg['sidebarShowActiveAccounts'] = sidebarShowActiveAccounts;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleSidebarInactiveAccounts() {
    sidebarShowInactiveAccounts = !sidebarShowInactiveAccounts;
    final cfg = _readConfig();
    cfg['sidebarShowInactiveAccounts'] = sidebarShowInactiveAccounts;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleSidebarPlanning() {
    sidebarShowPlanning = !sidebarShowPlanning;
    final cfg = _readConfig();
    cfg['sidebarShowPlanning'] = sidebarShowPlanning;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleSidebarModules() {
    sidebarShowModules = !sidebarShowModules;
    final cfg = _readConfig();
    cfg['sidebarShowModules'] = sidebarShowModules;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleHidePatrimonyBalance() {
    hidePatrimonyBalance = !hidePatrimonyBalance;
    final cfg = _readConfig();
    cfg['hidePatrimonyBalance'] = hidePatrimonyBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleHideAccountsBalance() {
    hideAccountsBalance = !hideAccountsBalance;
    final cfg = _readConfig();
    cfg['hideAccountsBalance'] = hideAccountsBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleHideInvestmentsBalance() {
    hideInvestmentsBalance = !hideInvestmentsBalance;
    final cfg = _readConfig();
    cfg['hideInvestmentsBalance'] = hideInvestmentsBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void toggleHideCardsBalance() {
    hideCardsBalance = !hideCardsBalance;
    final cfg = _readConfig();
    cfg['hideCardsBalance'] = hideCardsBalance;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setShowInlineTransactionEntry(bool value) {
    showInlineTransactionEntry = value;
    final cfg = _readConfig();
    cfg['showInlineTransactionEntry'] = showInlineTransactionEntry;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setPayeeSuggestionIncludeAccount(bool value) {
    payeeSuggestionIncludeAccount = value;
    final cfg = _readConfig();
    cfg['payeeSuggestionIncludeAccount'] = payeeSuggestionIncludeAccount;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setPayeeSuggestionLookbackDays(int days) {
    payeeSuggestionLookbackDays = days;
    final cfg = _readConfig();
    cfg['payeeSuggestionLookbackDays'] = payeeSuggestionLookbackDays;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setReminderDaysAhead(int days) {
    reminderDaysAhead = days.clamp(1, 60);
    final cfg = _readConfig();
    cfg['reminderDaysAhead'] = reminderDaysAhead;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }
}
