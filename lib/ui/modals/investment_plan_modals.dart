import 'package:flutter/material.dart';
import '../../models/openmoney_models.dart';
import '../../store/money_store.dart';
import '../theme/liquid_glass.dart';

bool _isReserveOrInvestDest(Account a) =>
    a.isActive &&
    (a.type == 'Investimento' || isSavingsOrReserveAccountType(a.type));

Future<bool?> showInvestPlanFormModal(
  BuildContext context,
  MoneyStore store, {
  InvestContributionPlan? existing,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => _InvestPlanFormDialog(store: store, existing: existing),
  );
}

class _AllocDraft {
  String assetId;
  final TextEditingController valueCtrl;
  _AllocDraft({required this.assetId, required String initialText})
      : valueCtrl = TextEditingController(text: initialText);
  void dispose() => valueCtrl.dispose();
}

class _InvestPlanFormDialog extends StatefulWidget {
  final MoneyStore store;
  final InvestContributionPlan? existing;
  const _InvestPlanFormDialog({required this.store, this.existing});

  @override
  State<_InvestPlanFormDialog> createState() => _InvestPlanFormDialogState();
}

class _InvestPlanFormDialogState extends State<_InvestPlanFormDialog> {
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _dayCtrl = TextEditingController(text: '5');
  final _memoCtrl = TextEditingController();

  late String _sourceAccountId;
  late String _destAccountId;
  late int _startMonth;
  late int _startYear;
  InvestPlanAllocationMode _mode = InvestPlanAllocationMode.percent;
  bool _provisionTransfer = true;
  bool _active = true;
  final List<_AllocDraft> _allocs = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    final todayParts = todayISO().split('-');
    final curY = int.tryParse(todayParts[0]) ?? DateTime.now().year;
    final curM = int.tryParse(todayParts[1]) ?? DateTime.now().month;
    if (ex?.startMonth != null && ex!.startMonth!.length >= 7) {
      final sp = ex.startMonth!.split('-');
      _startYear = int.tryParse(sp[0]) ?? curY;
      _startMonth = (int.tryParse(sp[1]) ?? curM).clamp(1, 12);
    } else {
      _startYear = curY;
      _startMonth = curM;
    }
    final srcAccounts = widget.store.db.accounts
        .where((a) => a.isActive && a.type != kCardType)
        .toList();
    final dstAccounts = widget.store.db.accounts
        .where(_isReserveOrInvestDest)
        .toList();

    _sourceAccountId = ex?.sourceAccountId ??
        (srcAccounts.isNotEmpty ? srcAccounts.first.id : '');
    _destAccountId = ex?.destAccountId ??
        (dstAccounts.isNotEmpty
            ? dstAccounts.first.id
            : (srcAccounts.isNotEmpty ? srcAccounts.first.id : ''));
    if (ex != null) {
      _nameCtrl.text = ex.name;
      _amountCtrl.text = formatInputCents(ex.amountCents);
      _dayCtrl.text = '${ex.dayOfMonth}';
      _memoCtrl.text = ex.memo ?? '';
      _mode = ex.allocationMode;
      _provisionTransfer = ex.provisionTransfer;
      _active = ex.active;
      for (final a in ex.allocations) {
        _allocs.add(_AllocDraft(
          assetId: a.assetId,
          initialText: _mode == InvestPlanAllocationMode.percent
              ? _fmtPct(a.percent)
              : formatInputCents(a.fixedAmountCents),
        ));
      }
    } else {
      _amountCtrl.text = '1000,00';
    }
  }

  String _fmtPct(double v) =>
      (v % 1 == 0) ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  double _parseNum(String raw) =>
      double.tryParse(raw.trim().replaceAll('.', '').replaceAll(',', '.')) ??
      0.0;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _dayCtrl.dispose();
    _memoCtrl.dispose();
    for (final a in _allocs) {
      a.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final srcAccounts = widget.store.db.accounts
        .where((a) => a.isActive && a.type != kCardType)
        .toList();
    final dstAccounts =
        widget.store.db.accounts.where(_isReserveOrInvestDest).toList();
    final destAcc = widget.store.accById(_destAccountId);
    final isInvestDest = destAcc?.type == 'Investimento';
    final availAssets = widget.store.db.investAssets
        .where((a) => !a.inactive)
        .toList()
      ..sort((a, b) => a.displayCode.compareTo(b.displayCode));
    final amountCents = parseCents(_amountCtrl.text) ?? 0;
    final baseCur = destAcc?.effectiveCurrency ?? widget.store.baseCurrency;

    double totalPct = 0;
    int totalFixed = 0;
    for (final d in _allocs) {
      if (_mode == InvestPlanAllocationMode.percent) {
        totalPct += _parseNum(d.valueCtrl.text);
      } else {
        totalFixed += parseCents(d.valueCtrl.text) ?? 0;
      }
    }

    return AlertDialog(
      backgroundColor: colors.surfaceCard,
      title: Text(
        widget.existing == null
            ? 'Novo Plano de Aporte Mensal'
            : 'Editar Plano de Aporte',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nome do Plano',
                  hintText: 'Ex.: Aporte Mensal Principal',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Valor Mensal',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _dayCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Dia (1–28)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int>(
                      initialValue: _startMonth,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Mês Inicial',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('Janeiro')),
                        DropdownMenuItem(value: 2, child: Text('Fevereiro')),
                        DropdownMenuItem(value: 3, child: Text('Março')),
                        DropdownMenuItem(value: 4, child: Text('Abril')),
                        DropdownMenuItem(value: 5, child: Text('Maio')),
                        DropdownMenuItem(value: 6, child: Text('Junho')),
                        DropdownMenuItem(value: 7, child: Text('Julho')),
                        DropdownMenuItem(value: 8, child: Text('Agosto')),
                        DropdownMenuItem(value: 9, child: Text('Setembro')),
                        DropdownMenuItem(value: 10, child: Text('Outubro')),
                        DropdownMenuItem(value: 11, child: Text('Novembro')),
                        DropdownMenuItem(value: 12, child: Text('Dezembro')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _startMonth = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _startYear,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Ano Inicial',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (int y = DateTime.now().year - 1;
                            y <= DateTime.now().year + 5;
                            y++)
                          DropdownMenuItem(value: y, child: Text('$y')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _startYear = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: srcAccounts.any((a) => a.id == _sourceAccountId)
                    ? _sourceAccountId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Conta de Origem (de onde sai o dinheiro)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: srcAccounts
                    .map((a) => DropdownMenuItem(
                          value: a.id,
                          child: Text('${a.name} (${a.type})',
                              overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _sourceAccountId = v);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: dstAccounts.any((a) => a.id == _destAccountId)
                    ? _destAccountId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Conta de Destino (Investimento / Reserva)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: dstAccounts
                    .map((a) => DropdownMenuItem(
                          value: a.id,
                          child: Text('${a.name} (${a.type})',
                              overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _destAccountId = v);
                },
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Provisionar transferência recorrente no extrato',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Mantém os lançamentos futuros no extrato para acompanhar o Saldo Previsto dia a dia.',
                  style: TextStyle(fontSize: 11),
                ),
                value: _provisionTransfer,
                onChanged: (v) => setState(() => _provisionTransfer = v),
              ),
              if (widget.existing != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Plano ativo',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
              const Divider(height: 16),
              if (!isInvestDest)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Conta de reserva (${destAcc?.type ?? "Reserva"}): o aporte gerencia a transferência mensal provisionada sem precisar vincular ativos.',
                    style: TextStyle(fontSize: 11.5, color: colors.textSecondary),
                  ),
                )
              else ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text(
                      'Distribuição nos Ativos',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final m in InvestPlanAllocationMode.values)
                          ChoiceChip(
                            label: Text(
                              m == InvestPlanAllocationMode.percent ? '%' : 'R\$',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            selected: _mode == m,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setState(() => _mode = m),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (availAssets.isEmpty)
                  Text(
                    'Cadastre ativos na aba Posição Atual para incluí-los aqui (ou deixe sem ativos para apenas transferir à corretora).',
                    style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                  )
                else ...[
                  for (int i = 0; i < _allocs.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: DropdownButtonFormField<String>(
                              initialValue: availAssets
                                      .any((a) => a.id == _allocs[i].assetId)
                                  ? _allocs[i].assetId
                                  : availAssets.first.id,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                isDense: true,
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 8),
                              ),
                              items: availAssets
                                  .map((a) => DropdownMenuItem(
                                        value: a.id,
                                        child: Text(a.displayCode,
                                            overflow: TextOverflow.ellipsis,
                                            style:
                                                const TextStyle(fontSize: 12)),
                                      ))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _allocs[i].assetId = v);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _allocs[i].valueCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                isDense: true,
                                border: const OutlineInputBorder(),
                                suffixText:
                                    _mode == InvestPlanAllocationMode.percent
                                        ? '%'
                                        : null,
                                prefixText:
                                    _mode == InvestPlanAllocationMode.fixed
                                        ? 'R\$ '
                                        : null,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 78,
                            child: Text(
                              _mode == InvestPlanAllocationMode.percent
                                  ? formatCurrency(
                                      (amountCents *
                                              (_parseNum(
                                                      _allocs[i].valueCtrl.text) /
                                                  100.0))
                                          .round(),
                                      baseCur,
                                    )
                                  : '${amountCents > 0 ? (((parseCents(_allocs[i].valueCtrl.text) ?? 0) / amountCents) * 100).toStringAsFixed(1) : "0"}%',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                  fontSize: 11, color: colors.textSecondary),
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.close,
                                size: 16, color: colors.expense),
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              setState(() {
                                _allocs[i].dispose();
                                _allocs.removeAt(i);
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact),
                      icon: const Icon(Icons.add, size: 15),
                      label: const Text('Adicionar Ativo',
                          style: TextStyle(fontSize: 12)),
                      onPressed: () {
                        setState(() {
                          _allocs.add(_AllocDraft(
                            assetId: availAssets.first.id,
                            initialText:
                                _mode == InvestPlanAllocationMode.percent
                                    ? '100'
                                    : formatInputCents(amountCents),
                          ));
                        });
                      },
                    ),
                  ),
                  if (_allocs.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        _mode == InvestPlanAllocationMode.percent
                            ? 'Total alocado: ${_fmtPct(totalPct)}%${(totalPct - 100).abs() > 0.1 ? " (ajuste para 100%)" : " ✓"}'
                            : 'Total alocado: ${formatCurrency(totalFixed, baseCur)} de ${formatCurrency(amountCents, baseCur)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: (_mode == InvestPlanAllocationMode.percent &&
                                      (totalPct - 100).abs() <= 0.1) ||
                                  (_mode == InvestPlanAllocationMode.fixed &&
                                      totalFixed <= amountCents)
                              ? colors.income
                              : colors.warning,
                        ),
                      ),
                    ),
                ],
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!,
                      style: TextStyle(fontSize: 12, color: colors.expense)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final amt = parseCents(_amountCtrl.text) ?? 0;
            if (amt <= 0) {
              setState(() => _error = 'Informe um valor mensal maior que zero.');
              return;
            }
            if (_sourceAccountId == _destAccountId) {
              setState(() =>
                  _error = 'Origem e destino devem ser contas diferentes.');
              return;
            }
            final day = (int.tryParse(_dayCtrl.text.trim()) ?? 5).clamp(1, 28);
            final builtAllocs = <InvestPlanAllocation>[];
            if (isInvestDest) {
              for (final d in _allocs) {
                if (_mode == InvestPlanAllocationMode.percent) {
                  final pct = _parseNum(d.valueCtrl.text);
                  if (pct > 0) {
                    builtAllocs
                        .add(InvestPlanAllocation(assetId: d.assetId, percent: pct));
                  }
                } else {
                  final fx = parseCents(d.valueCtrl.text) ?? 0;
                  if (fx > 0) {
                    builtAllocs.add(InvestPlanAllocation(
                        assetId: d.assetId, fixedAmountCents: fx));
                  }
                }
              }
            }
            final startYm =
                '$_startYear-${_startMonth.toString().padLeft(2, '0')}';
            final plan = (widget.existing != null)
                ? widget.existing!.copyWith(
                    name: _nameCtrl.text.trim().isEmpty
                        ? 'Aporte Mensal'
                        : _nameCtrl.text.trim(),
                    sourceAccountId: _sourceAccountId,
                    destAccountId: _destAccountId,
                    dayOfMonth: day,
                    amountCents: amt,
                    allocationMode: _mode,
                    provisionTransfer: _provisionTransfer,
                    active: _active,
                    allocations: builtAllocs,
                    startMonth: startYm,
                    memo: _memoCtrl.text.trim(),
                  )
                : InvestContributionPlan(
                    name: _nameCtrl.text.trim().isEmpty
                        ? 'Aporte Mensal'
                        : _nameCtrl.text.trim(),
                    sourceAccountId: _sourceAccountId,
                    destAccountId: _destAccountId,
                    dayOfMonth: day,
                    amountCents: amt,
                    allocationMode: _mode,
                    provisionTransfer: _provisionTransfer,
                    active: _active,
                    allocations: builtAllocs,
                    startMonth: startYm,
                    memo: _memoCtrl.text.trim(),
                  );
            widget.store.saveInvestPlan(plan);
            Navigator.pop(context, true);
          },
          child: const Text('Salvar Plano'),
        ),
      ],
    );
  }
}

Future<bool?> showExecuteInvestPlanModal(
  BuildContext context,
  MoneyStore store, {
  required InvestContributionPlan plan,
  String? targetYM,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => _ExecuteInvestPlanDialog(
      store: store,
      plan: plan,
      targetYM: targetYM,
    ),
  );
}

class _BuyDraft {
  final InvestAsset asset;
  final TextEditingController qtyCtrl;
  final TextEditingController priceCtrl;
  _BuyDraft({
    required this.asset,
    required String qtyText,
    required String priceText,
  })  : qtyCtrl = TextEditingController(text: qtyText),
        priceCtrl = TextEditingController(text: priceText);
  void dispose() {
    qtyCtrl.dispose();
    priceCtrl.dispose();
  }
}

class _ExecuteInvestPlanDialog extends StatefulWidget {
  final MoneyStore store;
  final InvestContributionPlan plan;
  final String? targetYM;

  const _ExecuteInvestPlanDialog({
    required this.store,
    required this.plan,
    this.targetYM,
  });

  @override
  State<_ExecuteInvestPlanDialog> createState() =>
      _ExecuteInvestPlanDialogState();
}

class _ExecuteInvestPlanDialogState extends State<_ExecuteInvestPlanDialog> {
  late final TextEditingController _dateCtrl;
  late final TextEditingController _transferCtrl;
  late bool _includeTransfer;
  Transaction? _pendingProvisioned;
  final List<_BuyDraft> _buys = [];

  @override
  void initState() {
    super.initState();
    final today = todayISO();
    final ym = widget.targetYM ?? today.substring(0, 7);
    final dayStr = widget.plan.dayOfMonth.toString().padLeft(2, '0');
    final defaultIso = ym == today.substring(0, 7) ? today : '$ym-$dayStr';
    _dateCtrl = TextEditingController(text: fmtDate(defaultIso));
    _transferCtrl =
        TextEditingController(text: formatInputCents(widget.plan.amountCents));
    _pendingProvisioned =
        widget.store.findPendingProvisionedTransferForPlan(widget.plan, ym);
    _includeTransfer =
        _pendingProvisioned != null || widget.plan.provisionTransfer;

    final summary = widget.store.portfolioSummary();
    final posByAsset = {for (final p in summary.positions) p.asset.id: p};

    for (final alloc in widget.plan.allocations) {
      final asset = widget.store.investAssetById(alloc.assetId);
      if (asset == null) continue;
      final targetCents = widget.plan.allocatedCentsFor(alloc);
      if (targetCents <= 0) continue;

      final pos = posByAsset[asset.id];
      final refPrice = asset.currentPriceCents ??
          ((pos != null && pos.currentUnitPriceCents > 0)
              ? pos.currentUnitPriceCents
              : 0);

      double qty;
      int unitPrice;
      if (asset.assetClass.isFixedIncome ||
          asset.assetClass == InvestAssetClass.other) {
        qty = 1.0;
        unitPrice = targetCents;
      } else if (asset.isFund) {
        final quota = asset.quotaValue ?? (refPrice > 0 ? refPrice / 100.0 : 0.0);
        if (quota > 0) {
          qty = targetCents / (quota * 100.0);
          unitPrice = (quota * 100.0).round();
        } else {
          qty = 1.0;
          unitPrice = targetCents;
        }
      } else if (refPrice > 0) {
        if (asset.assetClass == InvestAssetClass.crypto) {
          qty = targetCents / refPrice;
          unitPrice = refPrice;
        } else {
          qty = (targetCents / refPrice).floorToDouble();
          unitPrice = refPrice;
        }
      } else {
        qty = 1.0;
        unitPrice = targetCents;
      }

      _buys.add(_BuyDraft(
        asset: asset,
        qtyText: formatInvestQty(qty, asset.assetClass),
        priceText: formatInputCents(unitPrice),
      ));
    }
  }

  double _parseQty(String raw) =>
      double.tryParse(raw.trim().replaceAll('.', '').replaceAll(',', '.')) ??
      0.0;

  String _parseDateIso() {
    final parts = _dateCtrl.text.trim().split('/');
    if (parts.length == 3 &&
        parts[0].length == 2 &&
        parts[1].length == 2 &&
        parts[2].length == 4) {
      return '${parts[2]}-${parts[1]}-${parts[0]}';
    }
    return todayISO();
  }

  @override
  void dispose() {
    _dateCtrl.dispose();
    _transferCtrl.dispose();
    for (final b in _buys) {
      b.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final srcName =
        widget.store.accById(widget.plan.sourceAccountId)?.name ?? 'Origem';
    final dstAcc = widget.store.accById(widget.plan.destAccountId);
    final dstName = dstAcc?.name ?? 'Destino';
    final cur = dstAcc?.effectiveCurrency ?? widget.store.baseCurrency;

    final transferCents =
        _includeTransfer ? (parseCents(_transferCtrl.text) ?? 0) : 0;
    int buysTotal = 0;
    for (final b in _buys) {
      final q = _parseQty(b.qtyCtrl.text);
      final p = parseCents(b.priceCtrl.text) ?? 0;
      buysTotal += (q * p).round();
    }
    final remaining = transferCents - buysTotal;

    return AlertDialog(
      backgroundColor: colors.surfaceCard,
      title: Text('Executar: ${widget.plan.name}'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _dateCtrl,
                decoration: const InputDecoration(
                  labelText: 'Data da Execução (DD/MM/AAAA)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surfaceCard,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.borderGlass),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: _includeTransfer,
                      onChanged: (v) =>
                          setState(() => _includeTransfer = v ?? false),
                      title: Text(
                        _pendingProvisioned != null
                            ? 'Conciliar transferência provisionada ($srcName → $dstName)'
                            : 'Transferir ($srcName → $dstName)',
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      subtitle: _pendingProvisioned != null
                          ? Text(
                              'Provisionada para ${fmtDate(_pendingProvisioned!.date)} — será marcada como conciliada sem duplicar.',
                              style: TextStyle(
                                  fontSize: 11, color: colors.income),
                            )
                          : null,
                    ),
                    if (_includeTransfer)
                      TextField(
                        controller: _transferCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Valor da Transferência',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                  ],
                ),
              ),
              if (_buys.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Compras Pré-Calculadas',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                for (final b in _buys)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text(
                            b.asset.displayCode,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: colors.accent,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: b.qtyCtrl,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Qtde',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: b.priceCtrl,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Preço Unit.',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const Divider(height: 16),
              Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [
                  Text(
                    'Transferência: ${formatCurrency(transferCents, cur)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  if (_buys.isNotEmpty) ...[
                    Text(
                      'Compras: ${formatCurrency(buysTotal, cur)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.accent,
                      ),
                    ),
                    Text(
                      'Sobra em caixa: ${formatCurrency(remaining, cur)}',
                      style: TextStyle(
                        fontSize: 12,
                        color:
                            remaining >= 0 ? colors.income : colors.warning,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.check, size: 16),
          label: const Text('Confirmar Aporte'),
          onPressed: () {
            final buyItems = <({
              String assetId,
              double quantity,
              int unitPriceCents,
              int feesCents
            })>[];
            for (final b in _buys) {
              final q = _parseQty(b.qtyCtrl.text);
              final p = parseCents(b.priceCtrl.text) ?? 0;
              if (q > 0 && p > 0) {
                buyItems.add((
                  assetId: b.asset.id,
                  quantity: q,
                  unitPriceCents: p,
                  feesCents: 0,
                ));
              }
            }
            widget.store.executeInvestPlan(
              plan: widget.plan,
              dateIso: _parseDateIso(),
              includeTransfer: _includeTransfer,
              transferAmountCents: parseCents(_transferCtrl.text) ?? 0,
              buys: buyItems,
            );
            Navigator.pop(context, true);
          },
        ),
      ],
    );
  }
}
