import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../models/openmoney_models.dart';
import '../../services/investment_engine.dart';
import '../../services/investment_insights_engine.dart';
import '../../services/pdf_report_generator.dart';
import '../../store/money_store.dart';
import '../modals/investment_modals.dart';
import '../modals/investment_plan_modals.dart';
import '../theme/liquid_glass.dart';
import '../widgets/ai_assistant_drawer.dart';
import '../widgets/csv_export.dart';

class InvestmentsView extends StatefulWidget {
  final MoneyStore store;
  const InvestmentsView({super.key, required this.store});

  @override
  State<InvestmentsView> createState() => _InvestmentsViewState();
}

class _InvestmentsViewState extends State<InvestmentsView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  InvestAssetClass? _classFilter;
  String? _accountFilter;
  String _search = '';
  bool _hideZeroPositions = true;
  bool _showInactive = false;
  bool _refreshing = false;

  int _sortColumnIndex = 0; // Ativo (padrão crescente A -> Z)
  bool _sortAscending = true;
  bool? _filtersExpandedOverride;
  bool _summaryExpanded = true;
  final ScrollController _tableHScrollCtrl = ScrollController();
  final ScrollController _tableVScrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 6, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _tableHScrollCtrl.dispose();
    _tableVScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshQuotes() async {
    setState(() => _refreshing = true);
    try {
      final manualCount = widget.store.db.investAssets
          .where((a) =>
              a.manualPrice &&
              (a.assetClass.isVariableIncome ||
                  a.assetClass == InvestAssetClass.tesouro))
          .length;
      final count = await widget.store.refreshInvestmentQuotes();
      if (mounted) {
        final manualNote =
            manualCount > 0 ? ' ($manualCount em modo Manual)' : '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              count > 0
                  ? '✓ $count cotação(ões) e indicadores atualizados.$manualNote'
                  : 'Indicadores verificados. Nenhuma cotação automática alterada.$manualNote',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _editPriceInline(AssetPositionSummary pos) async {
    final ctrl = TextEditingController(
      text: formatInputCents(pos.currentUnitPriceCents),
    );
    final result = await showDialog<({int? priceCents, bool setAuto})>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Preço Atualizado · ${pos.asset.displayCode}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Novo Preço Unitário',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          if (pos.asset.manualPrice)
            TextButton(
              onPressed: () =>
                  Navigator.of(ctx).pop((priceCents: null, setAuto: true)),
              child: const Text('Voltar p/ Automático'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final c = parseCents(ctrl.text);
              if (c != null && c >= 0) {
                Navigator.of(ctx).pop((priceCents: c, setAuto: false));
              }
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (result != null) {
      if (result.setAuto) {
        widget.store.addOrUpdateInvestAsset(
          pos.asset.copyWith(manualPrice: false),
        );
        await _refreshQuotes();
      } else if (result.priceCents != null) {
        widget.store.updateAssetManualPrice(
          pos.asset.id,
          result.priceCents!,
          manual: true,
        );
      }
    }
  }

  String _custodyNamesForAsset(InvestAsset asset) {
    if (_accountFilter != null) {
      return widget.store.accById(_accountFilter)?.name ?? '';
    }
    final accIds = <String>{};
    for (final op in widget.store.db.investOps) {
      if (op.assetId == asset.id && op.accountId.isNotEmpty) {
        accIds.add(op.accountId);
      }
    }
    if (accIds.isEmpty && asset.accountId.isNotEmpty) {
      accIds.add(asset.accountId);
    }
    final names = accIds
        .map((id) => widget.store.accById(id)?.name)
        .whereType<String>()
        .where((n) => n.isNotEmpty)
        .toList();
    return names.join(' / ');
  }

  String _encodeCsvRows(List<List<String>> rows) {
    return '\uFEFF${rows.map((r) => r.map((c) => '"${c.replaceAll('"', '""')}"').join(';')).join('\r\n')}';
  }

  void _exportConsolidatedCsv(PortfolioSummary summary) {
    final rows = <List<String>>[
      [
        'Corretora / Conta',
        'Ativo',
        'Nome',
        'Classe',
        'Subtipo',
        'Moeda',
        'Qtde',
        'Valor Compra (Aplicado)',
        'PM Compra',
        'PM Venda',
        'Preço Atualizado',
        'Valor Atual Bruto',
        'IR Estimado',
        'Valor Atual Líquido',
        'Rentabilidade R\$',
        'Rentabilidade %',
        'Lucro Realizado',
        'Proventos',
        'Yield on Cost %',
        'Retorno Total',
        'Indexador',
        'Vencimento',
        'Fonte Cotação',
        'Atualizado em',
      ],
      ...summary.positions.map((p) => [
            _custodyNamesForAsset(p.asset),
            p.asset.displayCode,
            p.asset.name,
            p.asset.assetClass.label,
            p.asset.subType ?? '',
            p.asset.currency,
            formatInvestQty(p.currentQty, p.asset.assetClass),
            formatInputCents(p.currentCostBasisCents),
            formatInputCents(p.avgBuyPriceCents),
            p.avgSellPriceCents > 0 ? formatInputCents(p.avgSellPriceCents) : '',
            formatInputCents(p.currentUnitPriceCents),
            formatInputCents(p.currentGrossValueCents),
            formatInputCents(p.estimatedTaxCents),
            formatInputCents(p.currentNetValueCents),
            formatInputCents(p.unrealizedPnlCents),
            p.unrealizedPnlPct.toStringAsFixed(2),
            formatInputCents(p.realizedPnlCents),
            formatInputCents(p.totalDividendsCents),
            p.yieldOnCostPct.toStringAsFixed(2),
            formatInputCents(p.totalReturnCents),
            p.asset.indexerSummary,
            p.asset.maturityDate != null ? fmtDate(p.asset.maturityDate!) : '',
            p.asset.priceSource ?? '',
            p.asset.priceUpdatedAt ?? '',
          ]),
    ];
    exportCsvWithFeedback(
      context,
      csv: _encodeCsvRows(rows),
      defaultName: 'posicao_investimentos_${todayISO()}.csv',
      title: 'Exportar Posição de Investimentos (CSV)',
    );
  }

  void _exportOperationsCsv() {
    final ops = widget.store.db.investOps
        .where((op) => _accountFilter == null || op.accountId == _accountFilter)
        .toList()
      ..sort((a, b) {
        final d = a.date.compareTo(b.date);
        return d != 0 ? d : a.createdAt.compareTo(b.createdAt);
      });

    if (ops.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nenhuma operação encontrada para exportar.'),
        ),
      );
      return;
    }

    final rows = <List<String>>[
      [
        'Data',
        'Data ISO',
        'Tipo',
        'Corretora / Conta',
        'Ativo',
        'Nome',
        'Classe',
        'Subtipo',
        'Moeda',
        'Qtde',
        'Preço Unitário',
        'Taxas / Corretagem',
        'IR Retido',
        'Valor Total',
        'Movimentou Caixa',
        'Observação',
        'Indexador',
        'Vencimento',
        'Fonte Cotação',
        'Atualizado em',
      ],
      ...ops.map((op) {
        final asset = widget.store.investAssetById(op.assetId);
        final accName = widget.store.accById(op.accountId)?.name ?? '';
        final cls = asset?.assetClass ?? InvestAssetClass.stock;
        return [
          fmtDate(op.date),
          op.date,
          op.type.label,
          accName,
          asset?.displayCode ?? op.assetId,
          asset?.name ?? '',
          cls.label,
          asset?.subType ?? '',
          asset?.currency ?? widget.store.baseCurrency,
          formatInvestQty(op.quantity, cls),
          formatInputCents(op.unitPriceCents),
          formatInputCents(op.feesCents),
          formatInputCents(op.taxCents),
          formatInputCents(op.totalCents),
          (op.linkedTxId != null && op.linkedTxId!.isNotEmpty) ? 'Sim' : 'Não',
          op.memo,
          asset?.indexerSummary ?? '',
          (asset?.maturityDate != null && asset!.maturityDate!.isNotEmpty)
              ? fmtDate(asset.maturityDate!)
              : '',
          asset?.priceSource ?? '',
          asset?.priceUpdatedAt ?? '',
        ];
      }),
    ];

    exportCsvWithFeedback(
      context,
      csv: _encodeCsvRows(rows),
      defaultName: 'operacoes_investimentos_${todayISO()}.csv',
      title: 'Exportar Operações de Investimentos (CSV)',
    );
  }

  Future<void> _showExportCsvDialog(PortfolioSummary summary) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surfaceCard,
        title: const Text('Exportar Investimentos (CSV)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.borderGlass),
              ),
              child: ListTile(
                leading: Icon(Icons.summarize_outlined, color: colors.accent),
                title: const Text(
                  'Posição Consolidada',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Resumo atual por ativo (quantidades, PM, rentabilidade e proventos).',
                  style: TextStyle(fontSize: 11.5),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _exportConsolidatedCsv(summary);
                },
              ),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.borderGlass),
              ),
              child: ListTile(
                leading: Icon(Icons.receipt_long_outlined, color: colors.income),
                title: const Text(
                  'Operações Detalhadas',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Histórico completo de compras, vendas, proventos, taxas e IR por data.',
                  style: TextStyle(fontSize: 11.5),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _exportOperationsCsv();
                },
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }

  void _onSort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
    });
  }

  void _sortPositions(List<AssetPositionSummary> list) {
    list.sort((a, b) {
      int cmp;
      switch (_sortColumnIndex) {
        case 0:
          cmp = a.asset.displayCode
              .toLowerCase()
              .compareTo(b.asset.displayCode.toLowerCase());
          break;
        case 1:
          cmp = a.asset.assetClass.label
              .toLowerCase()
              .compareTo(b.asset.assetClass.label.toLowerCase());
          break;
        case 2:
          cmp = a.currentQty.compareTo(b.currentQty);
          break;
        case 3:
          cmp = a.currentCostBasisCents.compareTo(b.currentCostBasisCents);
          break;
        case 4:
          cmp = a.avgBuyPriceCents.compareTo(b.avgBuyPriceCents);
          break;
        case 5:
          cmp = a.avgSellPriceCents.compareTo(b.avgSellPriceCents);
          break;
        case 6:
          cmp = a.currentUnitPriceCents.compareTo(b.currentUnitPriceCents);
          break;
        case 7:
          cmp = a.currentGrossValueCents.compareTo(b.currentGrossValueCents);
          break;
        case 8:
          cmp = a.unrealizedPnlCents.compareTo(b.unrealizedPnlCents);
          break;
        case 9:
          cmp = a.totalDividendsCents.compareTo(b.totalDividendsCents);
          break;
        default:
          cmp = a.currentGrossValueCents.compareTo(b.currentGrossValueCents);
      }
      if (cmp == 0) {
        cmp = a.asset.displayCode
            .toLowerCase()
            .compareTo(b.asset.displayCode.toLowerCase());
      }
      return _sortAscending ? cmp : -cmp;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final baseCur = widget.store.baseCurrency;

    final summary = widget.store.portfolioSummary(accountId: _accountFilter);
    final cashBalance =
        widget.store.investmentCashBalance(accountId: _accountFilter);
    final totalPatrimony = cashBalance + summary.totalMarketValueGrossCents;

    final filteredPositions = summary.positions.where((p) {
      if (!_showInactive && p.asset.inactive) return false;
      if (_hideZeroPositions && !p.hasOpenPosition) return false;
      if (_classFilter != null && p.asset.assetClass != _classFilter) {
        return false;
      }
      if (_search.trim().isNotEmpty) {
        final q = _search.trim().toLowerCase();
        if (!p.asset.ticker.toLowerCase().contains(q) &&
            !p.asset.name.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
    _sortPositions(filteredPositions);

    final investAccounts = widget.store.db.accounts
        .where((a) => a.isActive && a.type == 'Investimento')
        .toList();

    return LayoutBuilder(
      builder: (context, viewport) {
        final availWidth = viewport.maxWidth;
        final isMobile = availWidth < 720;
        final isCompactHeader = availWidth < 640;
        final useIconOnlyActions = availWidth < 1320;
        final isCompactKpi = availWidth < 900;

        final titleRow = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          Icons.candlestick_chart_rounded,
          size: isMobile ? 20 : 26,
          color: colors.income,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            'Investimentos',
            style: TextStyle(
              fontSize: isMobile ? 16 : 20,
              fontWeight: FontWeight.w900,
              color: colors.textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (availWidth >= 380) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'Carteira',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: colors.accent,
              ),
            ),
          ),
        ],
        const SizedBox(width: 4),
        Tooltip(
          message: _summaryExpanded ? 'Ocultar resumo' : 'Mostrar resumo',
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => setState(() => _summaryExpanded = !_summaryExpanded),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                _summaryExpanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: colors.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );

    final actionButtons = <Widget>[
      _CompactActionBtn(
        icon: Icons.add,
        label: 'Nova Operação',
        tooltip: 'Nova Operação',
        filled: true,
        iconOnly: useIconOnlyActions,
        colors: colors,
        onPressed: () => showInvestmentOperationModal(context, widget.store),
      ),
      _CompactActionBtn(
        icon: Icons.add_box_outlined,
        label: 'Novo Ativo',
        tooltip: 'Novo Ativo',
        iconOnly: useIconOnlyActions,
        colors: colors,
        onPressed: () => showInvestmentAssetModal(context, widget.store),
      ),
      _CompactActionBtn(
        icon: Icons.upload_file,
        label: 'Importar B3',
        tooltip: 'Importar B3',
        iconOnly: useIconOnlyActions,
        colors: colors,
        onPressed: () => showB3ImportModal(context, widget.store),
      ),
      _CompactActionBtn(
        icon: Icons.refresh,
        label: 'Cotações',
        tooltip: 'Atualizar Cotações',
        loading: _refreshing,
        iconOnly: useIconOnlyActions,
        colors: colors,
        onPressed: _refreshing ? null : _refreshQuotes,
      ),
      _CompactActionBtn(
        icon: Icons.event_repeat_rounded,
        label: 'Proventos B3',
        tooltip: 'Agendar Proventos B3 (FIIs e Ações)',
        iconOnly: useIconOnlyActions,
        colors: colors,
        onPressed: () => showFiiDividendScheduleModal(context, widget.store),
      ),
      _CompactActionBtn(
        icon: Icons.picture_as_pdf_outlined,
        label: 'PDF',
        tooltip: 'Exportar PDF',
        iconOnly: useIconOnlyActions,
        colors: colors,
        onPressed: () => PdfReportGenerator.exportInvestmentPositionPdf(
          context,
          widget.store,
          summary,
        ),
      ),
      _CompactActionBtn(
        icon: Icons.table_view_outlined,
        label: 'CSV',
        tooltip: 'Exportar CSV',
        iconOnly: useIconOnlyActions,
        colors: colors,
        onPressed: () => _showExportCsvDialog(summary),
      ),
    ];

    final kpiPatrimony = _KpiChip(
      colors: colors,
      compact: isCompactKpi,
      label: isCompactKpi ? 'Patrimônio' : 'Patrimônio (Caixa + Ativos)',
      value: formatCurrency(totalPatrimony, baseCur),
      sub: 'Caixa: ${formatCurrency(cashBalance, baseCur)}',
      accent: colors.accent,
    );
    final kpiApplied = _KpiChip(
      colors: colors,
      compact: isCompactKpi,
      label: isCompactKpi ? 'Aplicado' : 'Aplicado (Custo)',
      value: formatCurrency(summary.totalCostBasisCents, baseCur),
      sub: 'Atual: ${formatCurrency(summary.totalMarketValueGrossCents, baseCur)}',
      accent: colors.textPrimary,
    );
    final kpiRentability = _KpiChip(
      colors: colors,
      compact: isCompactKpi,
      label: isCompactKpi ? 'Rentabilidade' : 'Rentabilidade Aberta',
      value: formatCurrency(summary.totalUnrealizedPnlCents, baseCur),
      sub:
          '${summary.totalUnrealizedPnlPct >= 0 ? "+" : ""}${summary.totalUnrealizedPnlPct.toStringAsFixed(2)}%',
      accent:
          summary.totalUnrealizedPnlCents >= 0 ? colors.income : colors.expense,
    );
    final kpiRealized = _KpiChip(
      colors: colors,
      compact: isCompactKpi,
      label: isCompactKpi ? 'Realiz. + Prov.' : 'Realizado + Proventos',
      value: formatCurrency(
        summary.totalRealizedPnlCents + summary.totalDividendsCents,
        baseCur,
      ),
      sub:
          'R: ${formatCurrency(summary.totalRealizedPnlCents, baseCur)} · P: ${formatCurrency(summary.totalDividendsCents, baseCur)}',
      accent: colors.income,
    );

    return Column(
      children: [
        // 1. Cabeçalho Executivo compacto e responsivo
        Padding(
          padding: EdgeInsets.fromLTRB(
            isMobile ? 10 : 16,
            isMobile ? 6 : 12,
            isMobile ? 10 : 16,
            isMobile ? 4 : 6,
          ),
          child: GlassCard(
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? 10 : 14,
              vertical: isMobile ? 8 : 10,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isCompactHeader) ...[
                  titleRow,
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: actionButtons,
                  ),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: titleRow),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (int i = 0; i < actionButtons.length; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            actionButtons[i],
                          ],
                        ],
                      ),
                    ],
                  ),
                if (_summaryExpanded) ...[
                  SizedBox(height: isCompactKpi ? 6 : 10),
                  if (isCompactKpi)
                    Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: kpiPatrimony),
                            const SizedBox(width: 6),
                            Expanded(child: kpiApplied),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(child: kpiRentability),
                            const SizedBox(width: 6),
                            Expanded(child: kpiRealized),
                          ],
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(child: kpiPatrimony),
                        const SizedBox(width: 8),
                        Expanded(child: kpiApplied),
                        const SizedBox(width: 8),
                        Expanded(child: kpiRentability),
                        const SizedBox(width: 8),
                        Expanded(child: kpiRealized),
                      ],
                    ),
                ],
              ],
            ),
          ),
        ),

        // 2. Abas compactas
        Padding(
          padding: EdgeInsets.symmetric(horizontal: isMobile ? 10 : 16),
          child: TabBar(
            controller: _tabCtrl,
            isScrollable: isMobile,
            tabAlignment: isMobile ? TabAlignment.start : TabAlignment.fill,
            labelColor: colors.accent,
            unselectedLabelColor: colors.textSecondary,
            indicatorColor: colors.accent,
            labelStyle:
                const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            tabs: const [
              Tab(height: 34, text: 'Posição Atual'),
              Tab(height: 34, text: 'Análise & Alocação'),
              Tab(height: 34, text: 'Aportes'),
              Tab(height: 34, text: 'Operações'),
              Tab(height: 34, text: 'Renda Fixa'),
              Tab(height: 34, text: 'Tesouro Direto'),
            ],
          ),
        ),

        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              _buildPositionsTab(
                  colors, availWidth, isMobile, filteredPositions, investAccounts),
              _buildAnalyticsTab(colors, summary, baseCur),
              _buildPlansTab(colors, isMobile, baseCur),
              _buildOperationsTab(colors, isMobile),
              _buildFixedIncomeListTab(
                colors,
                summary,
                isMobile,
                assetClass: InvestAssetClass.fixedIncome,
                emptyMessage: 'Nenhum título de Renda Fixa ativo.',
              ),
              _buildFixedIncomeListTab(
                colors,
                summary,
                isMobile,
                assetClass: InvestAssetClass.tesouro,
                emptyMessage: 'Nenhum título do Tesouro Direto ativo.',
              ),
            ],
          ),
        ),
      ],
    );
      },
    );
  }

  Widget _buildPlansTab(
    OpenMoneyColors colors,
    bool isMobile,
    String baseCur,
  ) {
    final plans = widget.store.db.investPlans;
    final currentYM = todayISO().substring(0, 7);
    final currentYearPrefix = '${currentYM.substring(0, 4)}-';
    final activePlans = plans.where((p) => p.active).toList();
    int metaMensal = 0;
    int aportadoMes = 0;
    final monthsWithAporte = <String>{};

    for (final p in activePlans) {
      final srcAcc = widget.store.accById(p.sourceAccountId);
      final cur = srcAcc?.effectiveCurrency ?? baseCur;
      final valBase = widget.store.convertToBase(p.amountCents, cur);
      metaMensal += valBase;
      if (p.isExecutedForMonth(currentYM)) {
        aportadoMes += valBase;
      }
      for (final m in p.executedMonths) {
        if (m.startsWith(currentYearPrefix)) monthsWithAporte.add(m);
      }
    }
    final pct = metaMensal > 0 ? (aportadoMes / metaMensal).clamp(0.0, 1.0) : 0.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 10 : 16,
        8,
        isMobile ? 10 : 16,
        18,
      ),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Planos de Aporte Mensal',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Meta ${fmtMonth(currentYM)}: ${formatCurrency(aportadoMes, baseCur)} / ${formatCurrency(metaMensal, baseCur)} · ${monthsWithAporte.length} mês(es) cumpridos no ano',
                          style: TextStyle(
                              fontSize: 11.5, color: colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(isMobile ? 'Novo' : 'Novo Plano'),
                    onPressed: () =>
                        showInvestPlanFormModal(context, widget.store),
                  ),
                ],
              ),
              if (metaMensal > 0) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: pct,
                    minHeight: 7,
                    backgroundColor: colors.borderGlass.withValues(alpha: 0.3),
                    valueColor: AlwaysStoppedAnimation(
                      pct >= 1.0 ? colors.income : colors.accent,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (plans.isEmpty)
          GlassCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(Icons.auto_graph_rounded, size: 36, color: colors.accent),
                const SizedBox(height: 8),
                Text(
                  'Automatize seus aportes mensais',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Configure origem, destino (Corretora ou Caixinha/Poupança), dia do mês e divisão nos ativos. O sistema provisiona no extrato e executa as compras em 1 clique.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: colors.textSecondary),
                ),
              ],
            ),
          )
        else
          for (final p in plans)
            _buildPlanCard(colors, p, currentYM, isMobile, baseCur),
      ],
    );
  }

  Widget _buildPlanCard(
    OpenMoneyColors colors,
    InvestContributionPlan plan,
    String currentYM,
    bool isMobile,
    String baseCur,
  ) {
    final srcName =
        widget.store.accById(plan.sourceAccountId)?.name ?? 'Origem';
    final dstAcc = widget.store.accById(plan.destAccountId);
    final dstName = dstAcc?.name ?? 'Destino';
    final cur = dstAcc?.effectiveCurrency ?? baseCur;
    final doneThisMonth = plan.isExecutedForMonth(currentYM);

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          plan.name,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: plan.active
                                ? colors.textPrimary
                                : colors.textMuted,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: (doneThisMonth
                                    ? colors.income
                                    : (plan.active
                                        ? colors.warning
                                        : colors.textMuted))
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            !plan.active
                                ? 'PAUSADO'
                                : (doneThisMonth
                                    ? '✓ Aportado (${fmtMonth(currentYM)})'
                                    : 'Pendente · Dia ${plan.dayOfMonth}'),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: !plan.active
                                  ? colors.textMuted
                                  : (doneThisMonth
                                      ? colors.income
                                      : colors.warning),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$srcName → $dstName · ${formatCurrency(plan.amountCents, cur)}/mês${plan.provisionTransfer ? " · Provisionado no extrato" : ""}',
                      style: TextStyle(
                          fontSize: 11.5, color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Editar Plano',
                icon: const Icon(Icons.edit_outlined, size: 17),
                visualDensity: VisualDensity.compact,
                onPressed: () => showInvestPlanFormModal(
                  context,
                  widget.store,
                  existing: plan,
                ),
              ),
              IconButton(
                tooltip: 'Excluir Plano',
                icon: Icon(Icons.delete_outline,
                    size: 17, color: colors.expense),
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: colors.surfaceCard,
                      title: const Text('Excluir plano de aporte?'),
                      content: Text(
                        'Deseja excluir "${plan.name}"?\n\n'
                        'Isso removerá o plano e as transferências futuras ainda não conciliadas. Lançamentos e compras já conciliados serão preservados.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancelar'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: colors.expense,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Excluir'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    widget.store.deleteInvestPlan(plan.id);
                  }
                },
              ),
            ],
          ),
          if (plan.allocations.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final a in plan.allocations)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: colors.accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                          color: colors.borderGlass.withValues(alpha: 0.6)),
                    ),
                    child: Text(
                      '${widget.store.investAssetById(a.assetId)?.displayCode ?? a.assetId}: ${plan.allocationMode == InvestPlanAllocationMode.percent ? "${a.percent.toStringAsFixed(a.percent % 1 == 0 ? 0 : 1)}%" : formatCurrency(a.fixedAmountCents, cur)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (plan.active) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor:
                      doneThisMonth ? colors.surfaceCard : colors.income,
                  foregroundColor:
                      doneThisMonth ? colors.textPrimary : Colors.white,
                ),
                icon: Icon(
                  doneThisMonth ? Icons.replay : Icons.bolt_rounded,
                  size: 15,
                ),
                label: Text(
                  doneThisMonth ? 'Aportar Novamente' : 'Executar Aporte',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700),
                ),
                onPressed: () => showExecuteInvestPlanModal(
                  context,
                  widget.store,
                  plan: plan,
                  targetYM: currentYM,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPositionsTab(
    OpenMoneyColors colors,
    double screenWidth,
    bool isMobile,
    List<AssetPositionSummary> positions,
    List<Account> investAccounts,
  ) {
    const sortOptions = <(int, String)>[
      (0, 'Ativo'),
      (1, 'Classe'),
      (2, 'Qtde'),
      (3, 'Valor Compra'),
      (4, 'PM Compra'),
      (5, 'PM Venda'),
      (6, 'Preço Atual'),
      (7, 'Valor Atual'),
      (8, 'Rentabilidade'),
      (9, 'Proventos'),
    ];
    final filtersExpanded = _filtersExpandedOverride ?? !isMobile;
    final activeFilterCount = (_classFilter != null ? 1 : 0) +
        (_accountFilter != null ? 1 : 0) +
        (!_hideZeroPositions ? 1 : 0) +
        (_showInactive ? 1 : 0);

    final accountDropdown = investAccounts.length > 1
        ? SizedBox(
            height: 34,
            child: DropdownButtonFormField<String?>(
              initialValue: _accountFilter,
              isExpanded: true,
              style: TextStyle(fontSize: 12, color: colors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'Corretora',
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text(
                    'Todas as corretoras',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ...investAccounts.map((a) => DropdownMenuItem<String?>(
                      value: a.id,
                      child: Text(
                        a.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    )),
              ],
              onChanged: (v) => setState(() => _accountFilter = v),
            ),
          )
        : null;

    final sortDropdown = SizedBox(
      height: 34,
      child: DropdownButtonFormField<int>(
        initialValue: _sortColumnIndex,
        isExpanded: true,
        style: TextStyle(fontSize: 12, color: colors.textPrimary),
        decoration: const InputDecoration(
          labelText: 'Ordenar por',
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          border: OutlineInputBorder(),
        ),
        items: sortOptions
            .map((opt) => DropdownMenuItem<int>(
                  value: opt.$1,
                  child: Text(
                    opt.$2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ))
            .toList(),
        onChanged: (v) {
          if (v != null) _onSort(v, _sortAscending);
        },
      ),
    );

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            isMobile ? 10 : 16,
            6,
            isMobile ? 10 : 16,
            4,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 34,
                      child: TextField(
                        style: const TextStyle(fontSize: 12.5),
                        decoration: const InputDecoration(
                          hintText: 'Buscar ticker ou nome...',
                          prefixIcon: Icon(Icons.search, size: 16),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => setState(() => _search = v),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: filtersExpanded
                        ? 'Ocultar filtros'
                        : 'Mostrar filtros',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => setState(
                          () => _filtersExpandedOverride = !filtersExpanded),
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: (filtersExpanded || activeFilterCount > 0)
                              ? colors.accent.withValues(alpha: 0.12)
                              : colors.surfaceCard,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: (filtersExpanded || activeFilterCount > 0)
                                ? colors.accent
                                : colors.borderGlass,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              size: 15,
                              color: (filtersExpanded || activeFilterCount > 0)
                                  ? colors.accent
                                  : colors.textPrimary,
                            ),
                            if (screenWidth >= 400) ...[
                              const SizedBox(width: 4),
                              Text(
                                'Filtros',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: (filtersExpanded ||
                                          activeFilterCount > 0)
                                      ? colors.accent
                                      : colors.textPrimary,
                                ),
                              ),
                            ],
                            if (activeFilterCount > 0) ...[
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: colors.accent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '$activeFilterCount',
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 2),
                            Icon(
                              filtersExpanded
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 16,
                              color: (filtersExpanded || activeFilterCount > 0)
                                  ? colors.accent
                                  : colors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: _sortAscending
                        ? 'Ordem crescente'
                        : 'Ordem decrescente',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => _onSort(_sortColumnIndex, !_sortAscending),
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: colors.surfaceCard,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: colors.borderGlass),
                        ),
                        child: Icon(
                          _sortAscending
                              ? Icons.arrow_upward_rounded
                              : Icons.arrow_downward_rounded,
                          size: 16,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (filtersExpanded) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.surfaceCard,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.borderGlass),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isMobile)
                        Row(
                          children: [
                            if (accountDropdown != null) ...[
                              Expanded(child: accountDropdown),
                              const SizedBox(width: 6),
                            ],
                            Expanded(child: sortDropdown),
                          ],
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (accountDropdown != null)
                              SizedBox(width: 200, child: accountDropdown),
                            SizedBox(width: 175, child: sortDropdown),
                          ],
                        ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          _CompactFilterChip(
                            label: 'Todas',
                            selected: _classFilter == null,
                            colors: colors,
                            onSelected: (_) =>
                                setState(() => _classFilter = null),
                          ),
                          ...InvestAssetClass.values.map((c) =>
                              _CompactFilterChip(
                                label: c.label,
                                selected: _classFilter == c,
                                colors: colors,
                                onSelected: (_) => setState(() =>
                                    _classFilter = _classFilter == c ? null : c),
                              )),
                          _CompactFilterChip(
                            label: 'Ocultar zerados',
                            selected: _hideZeroPositions,
                            colors: colors,
                            onSelected: (v) =>
                                setState(() => _hideZeroPositions = v),
                          ),
                          _CompactFilterChip(
                            label: 'Mostrar inativos',
                            selected: _showInactive,
                            colors: colors,
                            onSelected: (v) =>
                                setState(() => _showInactive = v),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: positions.isEmpty
              ? Center(
                  child: Text(
                    'Nenhum ativo encontrado. Clique em "+ Novo Ativo" ou "Importar B3".',
                    style:
                        TextStyle(fontSize: 13, color: colors.textSecondary),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final availW = constraints.maxWidth;
                    if (availW < 960) {
                      final cols = availW >= 620 ? 2 : 1;
                      if (cols == 1) {
                        return ListView.builder(
                          padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
                          itemCount: positions.length,
                          itemBuilder: (ctx, i) =>
                              _buildMobilePositionCard(colors, positions[i]),
                        );
                      }
                      final cardW = (availW - 32) / 2;
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 0,
                          children: positions
                              .map((p) => SizedBox(
                                    width: cardW,
                                    child: _buildMobilePositionCard(colors, p),
                                  ))
                              .toList(),
                        ),
                      );
                    }

                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: GlassCard(
                        padding: EdgeInsets.zero,
                        child: LayoutBuilder(
                          builder: (context, tableBox) {
                            const double minTableWidth = 1134.0;
                            final innerW = tableBox.maxWidth;
                            final innerH = tableBox.maxHeight;
                            final needsHScroll = innerW < minTableWidth;

                            Widget headerCell(
                              String label,
                              int colIndex, {
                              double? width,
                              bool numeric = false,
                              bool sortable = true,
                            }) {
                              final isSorted =
                                  sortable && _sortColumnIndex == colIndex;
                              final content = Row(
                                mainAxisAlignment: numeric
                                    ? MainAxisAlignment.end
                                    : MainAxisAlignment.start,
                                mainAxisSize: MainAxisSize.max,
                                children: [
                                  if (isSorted && numeric) ...[
                                    Icon(
                                      _sortAscending
                                          ? Icons.arrow_upward
                                          : Icons.arrow_downward,
                                      size: 13,
                                      color: colors.accent,
                                    ),
                                    const SizedBox(width: 2),
                                  ],
                                  Flexible(
                                    child: Text(
                                      label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: isSorted
                                            ? colors.accent
                                            : colors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  if (isSorted && !numeric) ...[
                                    const SizedBox(width: 2),
                                    Icon(
                                      _sortAscending
                                          ? Icons.arrow_upward
                                          : Icons.arrow_downward,
                                      size: 13,
                                      color: colors.accent,
                                    ),
                                  ],
                                ],
                              );

                              final cell = sortable
                                  ? InkWell(
                                      onTap: () => _onSort(
                                        colIndex,
                                        _sortColumnIndex == colIndex
                                            ? !_sortAscending
                                            : true,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 8),
                                        child: content,
                                      ),
                                    )
                                  : Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      child: content,
                                    );

                              return width != null
                                  ? SizedBox(width: width, child: cell)
                                  : Expanded(child: cell);
                            }

                            Widget numCell(
                              double width,
                              Widget child,
                            ) {
                              return SizedBox(
                                width: width,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: child,
                                  ),
                                ),
                              );
                            }

                            final headerRow = Container(
                              height: 36,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
                                color:
                                    colors.borderGlass.withValues(alpha: 0.14),
                                border: Border(
                                  bottom: BorderSide(
                                    color: colors.borderGlass,
                                    width: 1,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  headerCell('Ativo', 0),
                                  headerCell('Classe', 1, width: 58),
                                  headerCell('Qtde', 2,
                                      width: 72, numeric: true),
                                  headerCell('Valor Compra', 3,
                                      width: 108, numeric: true),
                                  headerCell('PM Compra', 4,
                                      width: 96, numeric: true),
                                  headerCell('PM Venda', 5,
                                      width: 90, numeric: true),
                                  headerCell('Preço Atual', 6,
                                      width: 118, numeric: true),
                                  headerCell('Valor Atual', 7,
                                      width: 114, numeric: true),
                                  headerCell('Rentab.', 8,
                                      width: 102, numeric: true),
                                  headerCell('Proventos', 9,
                                      width: 96, numeric: true),
                                  headerCell('Ações', 10,
                                      width: 72,
                                      numeric: true,
                                      sortable: false),
                                ],
                              ),
                            );

                            final dataTextStyle = TextStyle(
                              fontSize: 12,
                              color: colors.textPrimary,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            );

                            final bodyList = Expanded(
                              child: Scrollbar(
                                controller: _tableVScrollCtrl,
                                thumbVisibility: true,
                                interactive: true,
                                notificationPredicate: (n) =>
                                    n.metrics.axis == Axis.vertical,
                                child: DefaultTextStyle(
                                  style: dataTextStyle,
                                  child: ListView.separated(
                                    controller: _tableVScrollCtrl,
                                    physics: const ClampingScrollPhysics(),
                                    itemCount: positions.length,
                                    separatorBuilder: (_, _) => Divider(
                                      height: 1,
                                      thickness: 0.6,
                                      color: colors.borderGlass
                                          .withValues(alpha: 0.55),
                                    ),
                                    itemBuilder: (ctx, i) {
                                      final p = positions[i];
                                      final cur = p.asset.currency;
                                      final pnlColor =
                                          p.unrealizedPnlCents >= 0
                                              ? colors.income
                                              : colors.expense;
                                      return Container(
                                        constraints:
                                            const BoxConstraints(minHeight: 42),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 4,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: InkWell(
                                                onTap: () =>
                                                    showAssetOperationsModal(
                                                  context,
                                                  widget.store,
                                                  p.asset,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                child: Tooltip(
                                                  message:
                                                      'Ver movimentações de ${p.asset.displayCode}',
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      Text(
                                                        p.asset.displayCode,
                                                        style: TextStyle(
                                                          fontSize: 12.5,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: colors.accent,
                                                        ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                      Text(
                                                        p.asset.name,
                                                        style: TextStyle(
                                                          fontSize: 10.5,
                                                          color: colors
                                                              .textSecondary,
                                                        ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                            SizedBox(
                                              width: 58,
                                              child: Text(
                                                p.asset.assetClass.shortLabel,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            numCell(
                                              72,
                                              Text(formatInvestQty(p.currentQty,
                                                  p.asset.assetClass)),
                                            ),
                                            numCell(
                                              108,
                                              Text(formatCurrency(
                                                  p.currentCostBasisCents,
                                                  cur)),
                                            ),
                                            numCell(
                                              96,
                                              Text(formatCurrency(
                                                  p.avgBuyPriceCents, cur)),
                                            ),
                                            numCell(
                                              90,
                                              Text(p.avgSellPriceCents > 0
                                                  ? formatCurrency(
                                                      p.avgSellPriceCents, cur)
                                                  : '—'),
                                            ),
                                            numCell(
                                              118,
                                              InkWell(
                                                onTap: () =>
                                                    _editPriceInline(p),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(formatCurrency(
                                                        p.currentUnitPriceCents,
                                                        cur)),
                                                    if (p.asset.manualPrice) ...[
                                                      const SizedBox(width: 4),
                                                      Tooltip(
                                                        message:
                                                            'Preço em modo Manual (clique para editar ou voltar ao automático)',
                                                        child: Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal: 4,
                                                                  vertical: 1),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: colors
                                                                .warning
                                                                .withValues(
                                                                    alpha:
                                                                        0.18),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        4),
                                                          ),
                                                          child: Text(
                                                            'M',
                                                            style: TextStyle(
                                                              fontSize: 9.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color: colors
                                                                  .warning,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                    const SizedBox(width: 4),
                                                    Icon(Icons.edit_outlined,
                                                        size: 12,
                                                        color:
                                                            colors.textMuted),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            numCell(
                                              114,
                                              Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    formatCurrency(
                                                        p.currentGrossValueCents,
                                                        cur),
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700),
                                                  ),
                                                  if (p.estimatedTaxCents > 0)
                                                    Text(
                                                      'Líq. ${formatCurrency(p.currentNetValueCents, cur)}',
                                                      style: TextStyle(
                                                        fontSize: 9.5,
                                                        color: colors.textMuted,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            numCell(
                                              102,
                                              Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    formatCurrency(
                                                        p.unrealizedPnlCents,
                                                        cur),
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: pnlColor,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  Text(
                                                    '${p.unrealizedPnlPct >= 0 ? "+" : ""}${p.unrealizedPnlPct.toStringAsFixed(2)}%',
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      color: pnlColor,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            numCell(
                                              96,
                                              Text(formatCurrency(
                                                  p.totalDividendsCents, cur)),
                                            ),
                                            SizedBox(
                                              width: 72,
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.end,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  IconButton(
                                                    tooltip: 'Nova Operação',
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    padding: EdgeInsets.zero,
                                                    style: IconButton.styleFrom(
                                                      tapTargetSize:
                                                          MaterialTapTargetSize
                                                              .shrinkWrap,
                                                    ),
                                                    constraints:
                                                        const BoxConstraints(
                                                      minWidth: 32,
                                                      minHeight: 32,
                                                    ),
                                                    icon: const Icon(
                                                        Icons
                                                            .add_circle_outline,
                                                        size: 16),
                                                    onPressed: () =>
                                                        showInvestmentOperationModal(
                                                      context,
                                                      widget.store,
                                                      initialAsset: p.asset,
                                                    ),
                                                  ),
                                                  IconButton(
                                                    tooltip: 'Editar Ativo',
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    padding: EdgeInsets.zero,
                                                    style: IconButton.styleFrom(
                                                      tapTargetSize:
                                                          MaterialTapTargetSize
                                                              .shrinkWrap,
                                                    ),
                                                    constraints:
                                                        const BoxConstraints(
                                                      minWidth: 32,
                                                      minHeight: 32,
                                                    ),
                                                    icon: const Icon(
                                                        Icons.edit_outlined,
                                                        size: 16),
                                                    onPressed: () =>
                                                        showInvestmentAssetModal(
                                                      context,
                                                      widget.store,
                                                      existing: p.asset,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            );

                            final tableContent = Column(
                              children: [
                                headerRow,
                                bodyList,
                              ],
                            );

                            if (!needsHScroll) {
                              return tableContent;
                            }

                            return Scrollbar(
                              controller: _tableHScrollCtrl,
                              thumbVisibility: true,
                              trackVisibility: true,
                              interactive: true,
                              notificationPredicate: (n) =>
                                  n.metrics.axis == Axis.horizontal,
                              child: SingleChildScrollView(
                                controller: _tableHScrollCtrl,
                                scrollDirection: Axis.horizontal,
                                physics: const ClampingScrollPhysics(),
                                padding: const EdgeInsets.only(bottom: 12),
                                child: SizedBox(
                                  width: minTableWidth,
                                  height: (innerH - 12)
                                      .clamp(120.0, double.infinity),
                                  child: tableContent,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (positions.isNotEmpty)
          _buildPositionsTotalsFooter(colors, isMobile, positions),
      ],
    );
  }

  Widget _buildPositionsTotalsFooter(
    OpenMoneyColors colors,
    bool isMobile,
    List<AssetPositionSummary> positions,
  ) {
    final baseCur = widget.store.baseCurrency;
    int totalCost = 0;
    int totalGross = 0;
    int totalNet = 0;
    int totalTax = 0;
    for (final p in positions) {
      final cur = p.asset.currency;
      totalCost += widget.store.convertToBase(p.currentCostBasisCents, cur);
      totalGross += widget.store.convertToBase(p.currentGrossValueCents, cur);
      totalNet += widget.store.convertToBase(p.currentNetValueCents, cur);
      totalTax += widget.store.convertToBase(p.estimatedTaxCents, cur);
    }
    final totalPnl = totalGross - totalCost;
    final totalPnlPct = totalCost > 0 ? (totalPnl / totalCost) * 100.0 : 0.0;
    final pnlColor = totalPnl >= 0 ? colors.income : colors.expense;

    Widget stat(String label, String val, {Color? color, String? sub}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10, color: colors.textSecondary),
          ),
          Wrap(
            spacing: 4,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                val,
                style: TextStyle(
                  fontSize: isMobile ? 12 : 13,
                  fontWeight: FontWeight.w800,
                  color: color ?? colors.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (sub != null)
                Text(
                  sub,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: color ?? colors.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 20,
        vertical: isMobile ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        border: Border(top: BorderSide(color: colors.borderGlass)),
      ),
      child: Wrap(
        spacing: isMobile ? 14 : 24,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(
            'Totais (${positions.length} ativo${positions.length == 1 ? "" : "s"})',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: colors.textSecondary,
            ),
          ),
          Wrap(
            spacing: isMobile ? 14 : 24,
            runSpacing: 6,
            children: [
              stat('Valor Compra', formatCurrency(totalCost, baseCur)),
              stat(
                'Valor Atual',
                formatCurrency(totalGross, baseCur),
                sub: totalTax > 0
                    ? '(Líq. ${formatCurrency(totalNet, baseCur)})'
                    : null,
              ),
              stat(
                'Rentabilidade',
                formatCurrency(totalPnl, baseCur),
                color: pnlColor,
                sub:
                    '(${totalPnlPct >= 0 ? "+" : ""}${totalPnlPct.toStringAsFixed(2)}%)',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMobilePositionCard(
      OpenMoneyColors colors, AssetPositionSummary p) {
    final cur = p.asset.currency;
    final pnlColor =
        p.unrealizedPnlCents >= 0 ? colors.income : colors.expense;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showAssetOperationsModal(context, widget.store, p.asset),
      child: GlassCard(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p.asset.displayCode} · ${p.asset.assetClass.shortLabel}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: colors.accent,
                        ),
                      ),
                      Text(
                        p.asset.name,
                        style: TextStyle(
                            fontSize: 11, color: colors.textSecondary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatCurrency(p.currentGrossValueCents, cur),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: colors.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      '${formatCurrency(p.unrealizedPnlCents, cur)} (${p.unrealizedPnlPct.toStringAsFixed(2)}%)',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: pnlColor),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                    'Qtde: ${formatInvestQty(p.currentQty, p.asset.assetClass)}',
                    style: const TextStyle(fontSize: 11.5)),
                Text(
                    'Compra: ${formatCurrency(p.currentCostBasisCents, cur)}',
                    style: const TextStyle(fontSize: 11.5)),
                Text('PM Compra: ${formatCurrency(p.avgBuyPriceCents, cur)}',
                    style: const TextStyle(fontSize: 11.5)),
                if (p.avgSellPriceCents > 0)
                  Text('PM Venda: ${formatCurrency(p.avgSellPriceCents, cur)}',
                      style: const TextStyle(fontSize: 11.5)),
                InkWell(
                  onTap: () => _editPriceInline(p),
                  child: Text(
                    'Atual: ${formatCurrency(p.currentUnitPriceCents, cur)} ✎',
                    style: TextStyle(
                        fontSize: 11.5,
                        color: colors.accent,
                        fontWeight: FontWeight.w700),
                  ),
                ),
                if (p.estimatedTaxCents > 0)
                  Text(
                    'Líq.: ${formatCurrency(p.currentNetValueCents, cur)} · IR est.: ${formatCurrency(p.estimatedTaxCents, cur)}',
                    style: TextStyle(
                        fontSize: 11, color: colors.textSecondary),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOperationsTab(OpenMoneyColors colors, bool isMobile) {
    final ops = List<InvestOperation>.from(widget.store.db.investOps)
      ..sort((a, b) => b.date.compareTo(a.date));
    if (ops.isEmpty) {
      return Center(
        child: Text('Nenhuma operação registrada ainda.',
            style: TextStyle(fontSize: 13, color: colors.textSecondary)),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 10 : 16,
        8,
        isMobile ? 10 : 16,
        14,
      ),
      itemCount: ops.length,
      itemBuilder: (ctx, i) {
        final op = ops[i];
        final asset = widget.store.investAssetById(op.assetId);
        final accName = widget.store.accById(op.accountId)?.name ?? '';
        final cur = asset?.currency ?? widget.store.baseCurrency;
        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: isMobile
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
              : null,
          decoration: BoxDecoration(
            color: colors.surfaceCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.borderGlass),
          ),
          child: isMobile
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            '${op.type.label} · ${asset?.displayCode ?? "Ativo"}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: colors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatCurrency(op.totalCents, cur),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: op.type.isCashIn
                                ? colors.income
                                : colors.textPrimary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${fmtDate(op.date)}${accName.isNotEmpty ? " · $accName" : ""}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: colors.accent,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Qtde: ${formatInvestQty(op.quantity, asset?.assetClass ?? InvestAssetClass.stock)} · Unit: ${formatCurrency(op.unitPriceCents, cur)}'
                                '${op.taxCents > 0 ? " · IR: ${formatCurrency(op.taxCents, cur)}" : ""}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: colors.textSecondary,
                                ),
                              ),
                              if (op.memo.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  op.memo,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colors.textMuted,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Editar operação',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(),
                          padding: const EdgeInsets.all(4),
                          icon: const Icon(Icons.edit_outlined, size: 17),
                          onPressed: () => showInvestmentOperationModal(
                            context,
                            widget.store,
                            existingOp: op,
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Excluir operação',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(),
                          padding: const EdgeInsets.all(4),
                          icon: Icon(Icons.delete_outline,
                              size: 17, color: colors.expense),
                          onPressed: () => confirmDeleteInvestOperation(
                            context,
                            widget.store,
                            op,
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : ListTile(
                  dense: true,
                  title: Text(
                    '${op.type.label} · ${asset?.displayCode ?? "Ativo"}${accName.isNotEmpty ? " · $accName" : ""}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: colors.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    '${fmtDate(op.date)} · Qtde: ${formatInvestQty(op.quantity, asset?.assetClass ?? InvestAssetClass.stock)} · Unit: ${formatCurrency(op.unitPriceCents, cur)}'
                    '${op.taxCents > 0 ? " · IR: ${formatCurrency(op.taxCents, cur)}" : ""}'
                    '${op.memo.isNotEmpty ? " · ${op.memo}" : ""}',
                    style: TextStyle(fontSize: 11.5, color: colors.textSecondary),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatCurrency(op.totalCents, cur),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: op.type.isCashIn
                              ? colors.income
                              : colors.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Editar operação',
                        visualDensity: VisualDensity.compact,
                        constraints:
                            const BoxConstraints(minWidth: 30, minHeight: 30),
                        padding: const EdgeInsets.all(4),
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        onPressed: () => showInvestmentOperationModal(
                          context,
                          widget.store,
                          existingOp: op,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Excluir operação',
                        visualDensity: VisualDensity.compact,
                        constraints:
                            const BoxConstraints(minWidth: 30, minHeight: 30),
                        padding: const EdgeInsets.all(4),
                        icon: Icon(Icons.delete_outline,
                            size: 17, color: colors.expense),
                        onPressed: () => confirmDeleteInvestOperation(
                          context,
                          widget.store,
                          op,
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }

  Widget _buildFixedIncomeListTab(
    OpenMoneyColors colors,
    PortfolioSummary summary,
    bool isMobile, {
    required InvestAssetClass assetClass,
    required String emptyMessage,
  }) {
    final rf = summary.positions
        .where((p) => p.asset.assetClass == assetClass && p.hasOpenPosition)
        .toList();
    if (rf.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            emptyMessage,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: colors.textSecondary),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 10 : 16,
        8,
        isMobile ? 10 : 16,
        14,
      ),
      itemCount: rf.length,
      itemBuilder: (ctx, i) {
        final p = rf[i];
        final cur = p.asset.currency;
        final title = p.asset.subType != null &&
                p.asset.subType!.trim().isNotEmpty &&
                !p.asset.displayCode
                    .toLowerCase()
                    .contains(p.asset.subType!.trim().toLowerCase())
            ? '${p.asset.displayCode} · ${p.asset.subType}'
            : p.asset.displayCode;
        final meta =
            '${p.asset.indexerSummary}${p.asset.maturityDate != null ? " · Vence ${fmtDate(p.asset.maturityDate!)}" : ""} · ${p.daysHeld} dias (${p.asset.taxExempt ? "Isento IR" : "IR ${p.irRatePct.toStringAsFixed(1)}%"})';
        final int? daysToMat = (p.asset.maturityDate != null &&
                p.asset.maturityDate!.length >= 10)
            ? DateTime.tryParse(p.asset.maturityDate!)
                ?.difference(DateTime.parse(todayISO()))
                .inDays
            : null;
        final bool isMaturedOrToday = daysToMat != null && daysToMat <= 0;
        final bool isSoon =
            daysToMat != null && daysToMat > 0 && daysToMat <= 90;

        Widget? maturityBadge;
        if (daysToMat != null && (isMaturedOrToday || isSoon)) {
          final Color bColor = daysToMat < 0 ? colors.expense : colors.warning;
          final String bText = daysToMat < 0
              ? 'VENCIDO (${daysToMat.abs()}d)'
              : (daysToMat == 0 ? 'VENCE HOJE' : 'VENCE EM ${daysToMat}d');
          maturityBadge = Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: bColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: bColor.withValues(alpha: 0.35)),
            ),
            child: Text(
              bText,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: bColor,
              ),
            ),
          );
        }

        Widget redeemBtn() => OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                foregroundColor:
                    daysToMat != null && daysToMat < 0 ? colors.expense : colors.accent,
                side: BorderSide(
                  color: (daysToMat != null && daysToMat < 0
                          ? colors.expense
                          : colors.accent)
                      .withValues(alpha: 0.5),
                ),
              ),
              icon: const Icon(Icons.savings_outlined, size: 14),
              label: const Text('Resgatar',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              onPressed: () => showInvestmentOperationModal(
                context,
                widget.store,
                initialAsset: p.asset,
                initialType: InvestOpType.sell,
                initialDateIso: p.asset.maturityDate,
                initialGrossCents: p.currentGrossValueCents,
              ),
            );

        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showAssetOperationsModal(context, widget.store, p.asset),
          child: GlassCard(
            margin: const EdgeInsets.only(bottom: 8),
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? 12 : 14,
              vertical: 10,
            ),
            child: isMobile
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: colors.accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            formatCurrency(p.currentGrossValueCents, cur),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: colors.textPrimary,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (maturityBadge != null) ...[
                        const SizedBox(height: 4),
                        maturityBadge,
                      ],
                      const SizedBox(height: 3),
                      Text(
                        meta,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.textSecondary,
                        ),
                      ),
                      const Divider(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Aplicado: ${formatCurrency(p.currentCostBasisCents, cur)}',
                            style: TextStyle(
                                fontSize: 11, color: colors.textSecondary),
                          ),
                          Text(
                            'Líq.: ${formatCurrency(p.currentNetValueCents, cur)}',
                            style: TextStyle(
                                fontSize: 11, color: colors.textSecondary),
                          ),
                          Text(
                            'IR est.: ${formatCurrency(p.estimatedTaxCents, cur)}',
                            style: TextStyle(
                                fontSize: 11, color: colors.textSecondary),
                          ),
                          if (isMaturedOrToday) redeemBtn(),
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                      color: colors.accent,
                                    ),
                                  ),
                                ),
                                if (maturityBadge != null) ...[
                                  const SizedBox(width: 8),
                                  maturityBadge,
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 11.5, color: colors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Bruto: ${formatCurrency(p.currentGrossValueCents, cur)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: colors.textPrimary,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                          Text(
                            'Líq.: ${formatCurrency(p.currentNetValueCents, cur)} · IR: ${formatCurrency(p.estimatedTaxCents, cur)} · Aplic.: ${formatCurrency(p.currentCostBasisCents, cur)}',
                            style: TextStyle(
                                fontSize: 11, color: colors.textSecondary),
                          ),
                        ],
                      ),
                      if (isMaturedOrToday) ...[
                        const SizedBox(width: 10),
                        redeemBtn(),
                      ],
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _buildAnalyticsTab(
      OpenMoneyColors colors, PortfolioSummary summary, String baseCur) {
    if (summary.byClass.isEmpty) {
      return Center(
        child: Text('Adicione ativos para visualizar a alocação.',
            style: TextStyle(fontSize: 13, color: colors.textSecondary)),
      );
    }
    final palette = [
      colors.accent,
      colors.income,
      colors.warning,
      colors.accentIndigo,
      Colors.teal,
      Colors.deepOrange,
      Colors.pink,
      Colors.blueGrey,
    ];
    final entries = summary.byClass.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = summary.totalMarketValueGrossCents;
    final cashBal = widget.store.investmentCashBalance(accountId: _accountFilter);
    final aiReport = InvestmentInsightsEngine.analyze(
      summary: summary,
      cashBalanceCents: cashBal,
      baseCurrency: baseCur,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          GlassCard(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Alocação por Classe',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      )),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 190,
                    child: PieChart(
                      PieChartData(
                        centerSpaceRadius: 40,
                        sectionsSpace: 2,
                        sections: [
                          for (int i = 0; i < entries.length; i++)
                            PieChartSectionData(
                              value: entries[i].value.toDouble(),
                              color: palette[i % palette.length],
                              title: total > 0
                                  ? '${((entries[i].value / total) * 100).toStringAsFixed(0)}%'
                                  : '',
                              titleStyle: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (int i = 0; i < entries.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: palette[i % palette.length],
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text(entries[i].key.label,
                                  style: const TextStyle(fontSize: 12))),
                          Text(formatCurrency(entries[i].value, baseCur),
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          GlassCard(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded,
                          size: 18, color: colors.accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Análise de IA Local',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (aiReport.diversificationScore >= 70
                                  ? colors.income
                                  : aiReport.diversificationScore >= 45
                                      ? colors.warning
                                      : colors.expense)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Score ${aiReport.diversificationScore}/100 · ${aiReport.scoreLabel}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: aiReport.diversificationScore >= 70
                                ? colors.income
                                : aiReport.diversificationScore >= 45
                                    ? colors.warning
                                    : colors.expense,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Diagnóstico 100% offline da carteira. Toque em um insight para aprofundar com a IA.',
                          style: TextStyle(
                              fontSize: 11.5, color: colors.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => showAiAssistantModal(
                          context,
                          widget.store,
                          initialPrompt:
                              'Faça uma análise completa da minha carteira de investimentos: diversificação, riscos, renda fixa/IR e oportunidades.',
                        ),
                        icon: const Icon(Icons.chat_bubble_outline_rounded,
                            size: 14),
                        label: const Text('Perguntar à IA'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          minimumSize: const Size(0, 30),
                          textStyle: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  if (aiReport.fixedIncomeByIndexer.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: aiReport.fixedIncomeByIndexer.entries
                          .map((e) => Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: colors.surfaceCard,
                                  borderRadius: BorderRadius.circular(6),
                                  border:
                                      Border.all(color: colors.borderGlass),
                                ),
                                child: Text(
                                  'RF ${e.key}: ${formatCurrency(e.value, baseCur)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ))
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (aiReport.insights.isEmpty)
                    Text(
                      'Nenhum alerta relevante identificado no momento.',
                      style: TextStyle(
                          fontSize: 12, color: colors.textSecondary),
                    )
                  else
                    for (final ins in aiReport.insights) ...[
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => showAiAssistantModal(
                          context,
                          widget.store,
                          initialPrompt: ins.aiPrompt,
                        ),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: colors.surfaceCard,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: ins.severity ==
                                      InvestmentInsightSeverity.critical
                                  ? colors.expense.withValues(alpha: 0.45)
                                  : ins.severity ==
                                          InvestmentInsightSeverity.warning
                                      ? colors.warning.withValues(alpha: 0.45)
                                      : ins.severity ==
                                              InvestmentInsightSeverity.positive
                                          ? colors.income
                                              .withValues(alpha: 0.40)
                                          : colors.borderGlass,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                ins.severity ==
                                        InvestmentInsightSeverity.critical
                                    ? Icons.error_outline_rounded
                                    : ins.severity ==
                                            InvestmentInsightSeverity.warning
                                        ? Icons.warning_amber_rounded
                                        : ins.severity ==
                                                InvestmentInsightSeverity
                                                    .positive
                                            ? Icons.trending_up_rounded
                                            : Icons.lightbulb_outline_rounded,
                                size: 16,
                                color: ins.severity ==
                                        InvestmentInsightSeverity.critical
                                    ? colors.expense
                                    : ins.severity ==
                                            InvestmentInsightSeverity.warning
                                        ? colors.warning
                                        : ins.severity ==
                                                InvestmentInsightSeverity
                                                    .positive
                                            ? colors.income
                                            : colors.accent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${ins.category} · ${ins.title}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      ins.detail,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded,
                                  size: 16, color: colors.textMuted),
                            ],
                          ),
                        ),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? tooltip;
  final bool filled;
  final bool loading;
  final bool iconOnly;
  final OpenMoneyColors colors;
  final VoidCallback? onPressed;

  const _CompactActionBtn({
    required this.icon,
    required this.label,
    this.tooltip,
    this.filled = false,
    this.loading = false,
    this.iconOnly = false,
    required this.colors,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tip = tooltip ?? label;
    final iconWidget = loading
        ? SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: filled ? Colors.white : colors.accent,
            ),
          )
        : Icon(
            icon,
            size: 15,
            color: filled ? Colors.white : colors.textPrimary,
          );

    if (iconOnly) {
      return Tooltip(
        message: tip,
        child: Material(
          color: filled ? colors.accent : colors.surfaceCard,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: filled ? null : Border.all(color: colors.borderGlass),
              ),
              alignment: Alignment.center,
              child: iconWidget,
            ),
          ),
        ),
      );
    }

    final style = filled
        ? ElevatedButton.styleFrom(
            backgroundColor: colors.accent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: const Size(0, 32),
            textStyle:
                const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          )
        : OutlinedButton.styleFrom(
            foregroundColor: colors.textPrimary,
            side: BorderSide(color: colors.borderGlass),
            backgroundColor: colors.surfaceCard,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: const Size(0, 32),
            textStyle:
                const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          );

    final btn = filled
        ? ElevatedButton.icon(
            onPressed: onPressed,
            style: style,
            icon: iconWidget,
            label: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: onPressed,
            style: style,
            icon: iconWidget,
            label: Text(label),
          );

    return Tooltip(message: tip, child: btn);
  }
}

class _CompactFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final OpenMoneyColors colors;
  final ValueChanged<bool> onSelected;

  const _CompactFilterChip({
    required this.label,
    required this.selected,
    required this.colors,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? colors.accent : colors.textPrimary,
        ),
      ),
      selected: selected,
      onSelected: onSelected,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
      backgroundColor: colors.surfaceCard,
      selectedColor: colors.accent.withValues(alpha: 0.14),
      checkmarkColor: colors.accent,
      side: BorderSide(
        color: selected ? colors.accent : colors.borderGlass,
      ),
    );
  }
}

class _KpiChip extends StatelessWidget {
  final OpenMoneyColors colors;
  final bool compact;
  final String label;
  final String value;
  final String sub;
  final Color accent;

  const _KpiChip({
    required this.colors,
    this.compact = false,
    required this.label,
    required this.value,
    required this.sub,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 11,
        vertical: compact ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.borderGlass),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 9.5 : 10.5,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 12.5 : 14,
              fontWeight: FontWeight.w800,
              color: accent,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 1),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 9 : 10,
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
