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

part 'investments_positions_tab.dart';
part 'investments_operations_tab.dart';
part 'investments_summary_bar.dart';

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
    _tabCtrl = TabController(length: 4, vsync: this);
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
    final isPension = pos.asset.isPension;
    final isFund = pos.asset.isFund;
    final initialText = isPension
        ? formatInputCents(pos.currentGrossValueCents)
        : (isFund && pos.asset.quotaValue != null && pos.asset.quotaValue! > 0
            ? pos.asset.quotaValue!
                .toStringAsFixed(6)
                .replaceAll(RegExp(r'0+$'), '')
                .replaceAll(RegExp(r'\.$'), '')
                .replaceAll('.', ',')
            : formatInputCents(pos.currentUnitPriceCents));
    final ctrl = TextEditingController(text: initialText);
    final result = await showDialog<({int? priceCents, double? quotaVal, bool setAuto})>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isPension
              ? 'Atualizar Saldo Bruto · ${pos.asset.displayCode}'
              : (isFund
                  ? 'Atualizar Cota · ${pos.asset.displayCode}'
                  : 'Preço Atualizado · ${pos.asset.displayCode}'),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: isPension
                ? 'Saldo Bruto Atual (${pos.asset.currency})'
                : (isFund
                    ? 'Valor da Cota (até 8 casas)'
                    : 'Novo Preço Unitário'),
            helperText: isPension
                ? 'Informe o saldo bruto atual exibido pelo banco ou seguradora.'
                : null,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          if (pos.asset.manualPrice && !isPension)
            TextButton(
              onPressed: () => Navigator.of(ctx)
                  .pop((priceCents: null, quotaVal: null, setAuto: true)),
              child: const Text('Voltar p/ Automático'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (isFund) {
                final q = double.tryParse(
                  ctrl.text.trim().replaceAll('.', '').replaceAll(',', '.'),
                );
                if (q != null && q > 0) {
                  Navigator.of(ctx).pop((
                    priceCents: (q * 100.0).round(),
                    quotaVal: q,
                    setAuto: false,
                  ));
                }
              } else {
                final c = parseCents(ctrl.text);
                if (c != null && c >= 0) {
                  Navigator.of(ctx).pop((
                    priceCents: c,
                    quotaVal: null,
                    setAuto: false,
                  ));
                }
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
      } else if (result.quotaVal != null) {
        widget.store.addOrUpdateInvestAsset(
          pos.asset.copyWith(
            quotaValue: result.quotaVal,
            currentPriceCents: result.priceCents,
            manualPrice: true,
            priceUpdatedAt: DateTime.now().toIso8601String(),
            priceSource: 'Manual',
          ),
        );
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
            ],
          ),
        ),
      ],
    );
      },
    );
  }

  void _updateState(VoidCallback fn) => setState(fn);
}
