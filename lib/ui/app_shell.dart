import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/openmoney_models.dart';
import '../services/bank_logo_registry.dart';
import '../services/cloud_sync_service.dart';
import '../services/native_file_picker.dart';
import '../services/platform_io.dart';
import '../services/shortcut_url_service.dart';
import '../services/sync_engine.dart';
import '../services/update_service.dart';
import '../store/money_store.dart';
import 'modals/about_modal.dart';
import 'modals/account_modal.dart';
import 'modals/audit_logs_modal.dart';
import 'modals/backups_history_modal.dart';
import 'modals/batch_delete_modal.dart';
import 'modals/cloud_account_modal.dart';
import 'modals/csv_qif_modal.dart';
import 'modals/help_modal.dart';
import 'modals/ofx_reconciliation_modal.dart';
import 'modals/transaction_modal.dart';
import 'modals/welcome_database_modal.dart';
import 'theme/liquid_glass.dart';
import 'views/account_ledger_view.dart';
import 'views/all_transactions_view.dart';
import 'views/budget_view.dart';
import 'views/predictions_management_view.dart';
import 'views/cash_flow_view.dart';
import 'views/categories_view.dart';
import 'views/payees_view.dart';
import 'views/tags_view.dart';
import 'views/charts_dashboard_view.dart';
import 'views/dashboard_overview_view.dart';
import 'views/agenda_view.dart';
import 'views/due_bills_view.dart';
import 'views/installments_view.dart';
import 'views/global_search_view.dart';
import 'views/investments_view.dart';
import 'views/reports_view.dart';
import 'views/settings_view.dart';
import 'views/tax_irpf_view.dart';
import 'views/pj_simples_view.dart';
import 'widgets/ai_assistant_drawer.dart';
import 'widgets/command_palette_modal.dart';
import 'widgets/zoom_control_pill.dart';
import '../workspace/workspace_manager.dart';
import 'workspace_tab_bar.dart';

part 'app_shell_sidebar.dart';
part 'app_shell_screens.dart';
part 'app_shell_topbar.dart';

class OpenMoneyAppShell extends StatefulWidget {
  final MoneyStore store;
  final WorkspaceManager? workspaceManager;
  const OpenMoneyAppShell({
    super.key,
    required this.store,
    this.workspaceManager,
  });

  @override
  State<OpenMoneyAppShell> createState() => _OpenMoneyAppShellState();
}

class _OpenMoneyAppShellState extends State<OpenMoneyAppShell> {
  static bool _hasCheckedUpdatesThisSession = false;
  late final Listenable _shortcutReadinessListenable;
  late final ValueNotifier<bool> _cloudLoadingGate;
  final GlobalKey<PopupMenuButtonState<String>> _addWorkspaceMenuKey =
      GlobalKey<PopupMenuButtonState<String>>();

  bool _computeCloudLoadingGate() =>
      widget.store.isCloudMode &&
      CloudSyncService.instance.isAuthenticated &&
      !SyncEngine.instance.hasLoadedRemoteState;

  @override
  void initState() {
    super.initState();
    _cloudLoadingGate = ValueNotifier<bool>(_computeCloudLoadingGate());
    _shortcutReadinessListenable = Listenable.merge([
      widget.store,
      CloudSyncService.instance,
      SyncEngine.instance,
      ShortcutUrlService.instance,
    ]);
    _shortcutReadinessListenable.addListener(_onShortcutReadinessChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ShortcutUrlService.instance.captureFromCurrentUrl();
      _maybeOpenPendingShortcutModal();
      if (!_hasCheckedUpdatesThisSession) {
        _hasCheckedUpdatesThisSession = true;
        UpdateService.showUpdateDialog(context, manual: false);
      }
      if (!widget.store.hasInitializedShellView) {
        widget.store.hasInitializedShellView = true;
        final isSmall = MediaQuery.of(context).size.width < 760;
        if (isSmall || widget.store.startupView == 'dashboard') {
          widget.store.navigateTo(NavModule.dashboard);
        }
      }
    });
  }

  @override
  void dispose() {
    _shortcutReadinessListenable.removeListener(_onShortcutReadinessChanged);
    _cloudLoadingGate.dispose();
    super.dispose();
  }

  void _onShortcutReadinessChanged() {
    final nextGate = _computeCloudLoadingGate();
    if (_cloudLoadingGate.value != nextGate) {
      _cloudLoadingGate.value = nextGate;
    }
    _maybeOpenPendingShortcutModal();
  }

  void _maybeOpenPendingShortcutModal() {
    if (!mounted) return;
    final shortcutSvc = ShortcutUrlService.instance;
    if (shortcutSvc.isModalOpen) return;
    if (widget.store.showWelcomeScreen ||
        widget.store.showMissingDatabasePrompt) {
      return;
    }

    if (kIsWeb && CloudSyncService.instance.isAuthenticated) {
      final syncReady = SyncEngine.instance.hasLoadedRemoteState ||
          (!webIsOnline() && widget.store.db.accounts.isNotEmpty);
      if (!syncReady) return;
    } else if (widget.store.db.accounts.isEmpty) {
      return;
    }

    if (shortcutSvc.hasPendingAiPrompt) {
      final aiPrompt = shortcutSvc.consumePendingAiPrompt();
      if (aiPrompt != null && aiPrompt.trim().isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final isDesktop = MediaQuery.of(context).size.width >= 860;
          if (isDesktop) {
            widget.store.openAiAssistant(initialPrompt: aiPrompt);
          } else {
            showAiAssistantModal(
              context,
              widget.store,
              initialPrompt: aiPrompt,
            );
          }
        });
      }
      return;
    }

    if (!shortcutSvc.hasPendingDraft) return;

    final draft = shortcutSvc.consumePendingDraft();
    if (draft == null) return;

    shortcutSvc.setModalOpen(true);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        shortcutSvc.setModalOpen(false);
        return;
      }
      try {
        final resolved = ShortcutUrlService.resolveDraft(draft, widget.store);
        widget.store.navigateTo(
          NavModule.account,
          accountId: resolved.accountId,
        );
        final acc = widget.store.accById(resolved.accountId);
        if (acc != null && acc.type == kCardType && acc.card != null) {
          widget.store.month = invKeyFor(acc.card!, resolved.dateIso);
        } else if (resolved.dateIso.length >= 7) {
          widget.store.month = resolved.dateIso.substring(0, 7);
        }

        await showTransactionCreateModal(
          context,
          widget.store,
          initialAccountId: resolved.accountId,
          initialDateIso: resolved.dateIso,
          initialPayee: resolved.payee,
          initialAmountCents: resolved.amountCents,
          initialCategory: resolved.category,
          initialMemo: resolved.memo,
          initialIsExpense: resolved.isExpense,
          shortcutRawAccountName: resolved.rawAccountName,
          fromShortcut: true,
        );
      } finally {
        webClearUrlQueryParams();
        shortcutSvc.setModalOpen(false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _cloudLoadingGate,
      builder: (context, isCloudLoading, _) {
        if (isCloudLoading) {
          return ListenableBuilder(
            listenable: Listenable.merge([
              CloudSyncService.instance,
              SyncEngine.instance,
            ]),
            builder: (context, _) {
              final isDark = Theme.of(context).brightness == Brightness.dark;
              return _buildCloudLoadingScreen(context, OpenMoneyColors(isDark));
            },
          );
        }

        return ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final colors = OpenMoneyColors(isDark);
            final width = MediaQuery.of(context).size.width;
            final isDesktopOrTablet = width >= 860;

            if (widget.store.showWelcomeScreen) {
              return WelcomeDatabaseSelectionScreen(store: widget.store);
            }

            if (widget.store.showMissingDatabasePrompt) {
              return _buildMissingDatabaseRescueScreen(context, colors);
            }

            return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyF,
                control: true, shift: true): () {
              widget.store.navigateTo(NavModule.search);
            },
            const SingleActivator(LogicalKeyboardKey.keyF,
                meta: true, shift: true): () {
              widget.store.navigateTo(NavModule.search);
            },
            const SingleActivator(LogicalKeyboardKey.keyI,
                control: true, alt: true): () {
              showCsvQifCenterModal(context, widget.store);
            },
            const SingleActivator(LogicalKeyboardKey.keyI,
                meta: true, alt: true): () {
              showCsvQifCenterModal(context, widget.store);
            },
            const SingleActivator(LogicalKeyboardKey.keyO,
                control: true, shift: true): () {
              showOfxReconciliationModal(
                context,
                widget.store,
                preferredAccountId:
                    widget.store.activeModule == NavModule.account
                        ? widget.store.selectedAccountId
                        : null,
              );
            },
            const SingleActivator(LogicalKeyboardKey.keyO,
                meta: true, shift: true): () {
              showOfxReconciliationModal(
                context,
                widget.store,
                preferredAccountId:
                    widget.store.activeModule == NavModule.account
                        ? widget.store.selectedAccountId
                        : null,
              );
            },
            const SingleActivator(LogicalKeyboardKey.keyO, control: true): () {
              showDatabaseFileManagerModal(context, widget.store);
            },
            const SingleActivator(LogicalKeyboardKey.keyO, meta: true): () {
              showDatabaseFileManagerModal(context, widget.store);
            },
            const SingleActivator(LogicalKeyboardKey.keyB,
                control: true, shift: true): () {
              showBackupsHistoryModal(context, widget.store);
            },
            const SingleActivator(LogicalKeyboardKey.keyB,
                meta: true, shift: true): () {
              showBackupsHistoryModal(context, widget.store);
            },
            const SingleActivator(LogicalKeyboardKey.keyL,
                control: true, shift: true): () {
              showAuditLogsModal(context, widget.store);
            },
            const SingleActivator(LogicalKeyboardKey.keyL,
                meta: true, shift: true): () {
              showAuditLogsModal(context, widget.store);
            },
            // Atalhos de Zoom / Acessibilidade de Fontes
            const SingleActivator(LogicalKeyboardKey.equal, meta: true): () {
              widget.store.zoomIn();
            },
            const SingleActivator(LogicalKeyboardKey.equal, control: true): () {
              widget.store.zoomIn();
            },
            const SingleActivator(LogicalKeyboardKey.add, meta: true): () {
              widget.store.zoomIn();
            },
            const SingleActivator(LogicalKeyboardKey.add, control: true): () {
              widget.store.zoomIn();
            },
            const SingleActivator(LogicalKeyboardKey.minus, meta: true): () {
              widget.store.zoomOut();
            },
            const SingleActivator(LogicalKeyboardKey.minus, control: true): () {
              widget.store.zoomOut();
            },
            const SingleActivator(LogicalKeyboardKey.numpadSubtract, meta: true): () {
              widget.store.zoomOut();
            },
            const SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true): () {
              widget.store.zoomOut();
            },
            const SingleActivator(LogicalKeyboardKey.digit0, meta: true): () {
              widget.store.resetZoom();
            },
            const SingleActivator(LogicalKeyboardKey.digit0, control: true): () {
              widget.store.resetZoom();
            },
            const SingleActivator(LogicalKeyboardKey.numpad0, meta: true): () {
              widget.store.resetZoom();
            },
            const SingleActivator(LogicalKeyboardKey.numpad0, control: true): () {
              widget.store.resetZoom();
            },
            // Alternar menu lateral (Expandida <-> Mini Rail)
            const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () {
              if (widget.store.sidebarMode == 'expanded') {
                widget.store.setSidebarMode('miniRail');
              } else {
                widget.store.setSidebarMode('expanded');
              }
            },
            const SingleActivator(LogicalKeyboardKey.keyB, control: true): () {
              if (widget.store.sidebarMode == 'expanded') {
                widget.store.setSidebarMode('miniRail');
              } else {
                widget.store.setSidebarMode('expanded');
              }
            },
            // Command Palette (Spotlight / Raycast)
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () {
              showCommandPaletteModal(context, widget.store);
            },
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
              showCommandPaletteModal(context, widget.store);
            },
            // Assistente Financeira IA (Cmd/Ctrl + J)
            if (widget.store.isAiAssistantEnabled) ...{
              const SingleActivator(LogicalKeyboardKey.keyJ, meta: true): () {
                if (isDesktopOrTablet) {
                  widget.store.toggleAiAssistantPanel();
                } else {
                  showAiAssistantModal(context, widget.store);
                }
              },
              const SingleActivator(LogicalKeyboardKey.keyJ, control: true): () {
                if (isDesktopOrTablet) {
                  widget.store.toggleAiAssistantPanel();
                } else {
                  showAiAssistantModal(context, widget.store);
                }
              },
            },
            // Ajustes & Personalização (Cmd/Ctrl + ,)
            const SingleActivator(LogicalKeyboardKey.comma, meta: true): () {
              widget.store.navigateTo(NavModule.settings);
            },
            const SingleActivator(LogicalKeyboardKey.comma, control: true): () {
              widget.store.navigateTo(NavModule.settings);
            },
            // Fiscal & IRPF (Cmd/Ctrl + Option + 6)
            if (!widget.store.isPjSimplesEnabled) ...{
              const SingleActivator(LogicalKeyboardKey.digit6, meta: true, alt: true): () {
                widget.store.navigateTo(NavModule.taxIrpf);
              },
              const SingleActivator(LogicalKeyboardKey.digit6, control: true, alt: true): () {
                widget.store.navigateTo(NavModule.taxIrpf);
              },
            },
            // Empresa & Simples Nacional (Cmd/Ctrl + Option + 7)
            if (widget.store.isPjSimplesEnabled) ...{
              const SingleActivator(LogicalKeyboardKey.digit7, meta: true, alt: true): () {
                widget.store.navigateTo(NavModule.pjSimples);
              },
              const SingleActivator(LogicalKeyboardKey.digit7, control: true, alt: true): () {
                widget.store.navigateTo(NavModule.pjSimples);
              },
            },
            // Ajuda e Manual do OpenMoney
            const SingleActivator(LogicalKeyboardKey.f1): () {
              showHelpModal(context, widget.store);
            },
            const SingleActivator(LogicalKeyboardKey.slash, meta: true, shift: true): () {
              showHelpModal(context, widget.store);
            },
            const SingleActivator(LogicalKeyboardKey.slash, control: true, shift: true): () {
              showHelpModal(context, widget.store);
            },
            if (!kIsWeb &&
                widget.workspaceManager != null &&
                widget.workspaceManager!.isEnabled) ...{
              const SingleActivator(LogicalKeyboardKey.keyT, meta: true): () {
                if (Navigator.of(context).canPop()) return;
                _addWorkspaceMenuKey.currentState?.showButtonMenu();
              },
              const SingleActivator(LogicalKeyboardKey.keyT, control: true): () {
                if (Navigator.of(context).canPop()) return;
                _addWorkspaceMenuKey.currentState?.showButtonMenu();
              },
              const SingleActivator(LogicalKeyboardKey.keyW, meta: true): () {
                if (Navigator.of(context).canPop()) return;
                final mgr = widget.workspaceManager!;
                if (mgr.tabs.length > 1) {
                  mgr.close(mgr.activeId);
                }
              },
              const SingleActivator(LogicalKeyboardKey.keyW, control: true): () {
                if (Navigator.of(context).canPop()) return;
                final mgr = widget.workspaceManager!;
                if (mgr.tabs.length > 1) {
                  mgr.close(mgr.activeId);
                }
              },
              for (int i = 0; i < WorkspaceManager.maxTabs; i++) ...{
                SingleActivator(
                  LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
                  meta: true,
                ): () {
                  if (Navigator.of(context).canPop()) return;
                  final mgr = widget.workspaceManager!;
                  if (i < mgr.tabs.length) {
                    mgr.activate(mgr.tabs[i].id);
                  }
                },
                SingleActivator(
                  LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
                  control: true,
                ): () {
                  if (Navigator.of(context).canPop()) return;
                  final mgr = widget.workspaceManager!;
                  if (i < mgr.tabs.length) {
                    mgr.activate(mgr.tabs[i].id);
                  }
                },
              },
            },
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: colors.bgPrimary,
              appBar: isDesktopOrTablet
                  ? null
                  : AppBar(
                      backgroundColor: colors.bgSecondary,
                      leadingWidth: 100,
                      titleSpacing: 2,
                      leading: Builder(
                        builder: (ctx) => Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(width: 4),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Menu Lateral',
                              icon: Icon(
                                Icons.menu,
                                color: colors.textPrimary,
                              ),
                              onPressed: () => Scaffold.of(ctx).openDrawer(),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Dashboard Geral',
                              icon: _DashboardVectorIcon(
                                size: 21,
                                color: widget.store.activeModule == NavModule.dashboard
                                    ? colors.accent
                                    : colors.textPrimary,
                                filled: widget.store.activeModule == NavModule.dashboard,
                              ),
                              onPressed: () {
                                widget.store.navigateTo(NavModule.dashboard);
                              },
                            ),
                          ],
                        ),
                      ),
                      title: Text(
                        widget.store.activeModule == NavModule.dashboard
                            ? 'Dashboard Geral'
                            : widget.store.windowTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      actions: [
                        if (widget.store.isAiAssistantEnabled)
                          IconButton(
                            tooltip: 'Assistente Financeira IA (Cmd/Ctrl+J)',
                            icon: Icon(
                              Icons.auto_awesome,
                              color: colors.accent,
                            ),
                            onPressed: () =>
                                showAiAssistantModal(context, widget.store),
                          ),
                        ListenableBuilder(
                          listenable: CloudSyncService.instance,
                          builder: (context, _) {
                            if (kIsWeb &&
                                CloudSyncService.instance.isAuthenticated) {
                              return IconButton(
                                tooltip: 'Cloud & Sincronização',
                                icon: Icon(
                                  Icons.cloud_done_outlined,
                                  color: colors.income,
                                ),
                                onPressed: () =>
                                    showCloudAccountModal(context, widget.store),
                              );
                            }
                            return IconButton(
                              tooltip: 'Base de Dados Local',
                              icon: const Icon(Icons.folder_open_outlined),
                              onPressed: () => showDatabaseFileManagerModal(
                                context,
                                widget.store,
                              ),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: 'Alternar Tema Claro / Escuro',
                          icon: Icon(
                            widget.store.isDarkMode
                                ? Icons.light_mode_outlined
                                : Icons.dark_mode_outlined,
                          ),
                          onPressed: widget.store.toggleThemeMode,
                        ),
                      ],
                    ),
              drawer: isDesktopOrTablet
                  ? null
                  : Drawer(
                      backgroundColor: colors.bgSecondary,
                      child: SafeArea(
                        child: _buildSidebarContent(
                          context,
                          colors,
                          closeDrawerOnSelect: true,
                        ),
                      ),
                    ),
              body: SafeArea(
                child: Column(
                  children: [
                    if (!kIsWeb &&
                        isDesktopOrTablet &&
                        widget.workspaceManager != null &&
                        widget.workspaceManager!.isEnabled)
                      WorkspaceTabBar(
                        manager: widget.workspaceManager!,
                        addMenuKey: _addWorkspaceMenuKey,
                      ),
                    Expanded(
                      child: Row(
                        children: [
                    if (isDesktopOrTablet && widget.store.isSidebarVisible)
                      RepaintBoundary(
                        child: Container(
                          width: widget.store.sidebarMode == 'miniRail' ? 64 : 285,
                          decoration: BoxDecoration(
                            color: colors.bgSecondary,
                            border: Border(
                              right: BorderSide(color: colors.borderGlass),
                            ),
                          ),
                          child: widget.store.sidebarMode == 'miniRail'
                              ? _buildMiniRailContent(context, colors)
                              : _buildSidebarContent(
                                  context,
                                  colors,
                                  closeDrawerOnSelect: false,
                                ),
                        ),
                      ),
                    Expanded(
                      child: Column(
                        children: [
                          if (isDesktopOrTablet)
                            RepaintBoundary(
                              child: _buildDesktopTopBar(context, colors),
                            ),
                          Expanded(
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: RepaintBoundary(
                                    child: _buildActiveMainView(
                                      context,
                                      isDesktopOrTablet: isDesktopOrTablet,
                                      colors: colors,
                                    ),
                                  ),
                                ),
                                if (isDesktopOrTablet && !widget.store.isSidebarVisible)
                                  Positioned(
                                    top: 12,
                                    left: 12,
                                    child: Material(
                                      color: colors.bgSecondary.withValues(alpha: 0.92),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                        side: BorderSide(color: colors.borderGlass),
                                      ),
                                      elevation: 4,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: widget.store.toggleSidebar,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.menu,
                                                size: 16,
                                                color: colors.textPrimary,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                'Menu',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  color: colors.textPrimary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isDesktopOrTablet &&
                        widget.store.isAiAssistantEnabled &&
                        widget.store.isAiAssistantPanelOpen)
                      RepaintBoundary(
                        child: AiAssistantSidePanel(
                          store: widget.store,
                        ),
                      ),
                  ],
                ),
                    ),
                  ],
                ),
              ),
            ),
            ),
            );
          },
        );
      },
    );
  }
}
