part of 'tax_irpf_view.dart';

extension _TaxSettingsTabExt on _TaxIrpfViewState {
  Widget _buildTaxSettingsTab(
    BuildContext context,
    OpenMoneyColors colors,
  ) {
    final isMobile = MediaQuery.of(context).size.width < 760;
    final profile = widget.store.taxProfile;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 12 : 20,
        4,
        isMobile ? 12 : 20,
        24,
      ),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Perfil Fiscal & Prejuízos Acumulados Anteriores',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Editar Perfil'),
                    onPressed: () => _showEditTaxProfileDialog(context, profile),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 20,
                runSpacing: 10,
                children: [
                  _profileField(colors, 'Contribuinte',
                      profile.taxpayerName ?? 'Não informado'),
                  _profileField(colors, 'Prejuízo Ant. Swing Trade',
                      brl(profile.initialLossCommonCents)),
                  _profileField(colors, 'Prejuízo Ant. Day Trade',
                      brl(profile.initialLossDayTradeCents)),
                  _profileField(colors, 'Prejuízo Ant. FIIs',
                      brl(profile.initialLossFiiCents)),
                  _profileField(colors, 'Prejuízo Ant. Exterior',
                      brl(profile.initialLossForeignCents)),
                  _profileField(
                    colors,
                    'Renda Tributável Manual (PGBL)',
                    profile.annualTaxableIncomeOverrideCents != null
                        ? brl(profile.annualTaxableIncomeOverrideCents!)
                        : 'Automática pelas categorias',
                  ),
                  _profileField(colors, 'Alíquota Marginal IR',
                      '${profile.marginalIrRatePct.toStringAsFixed(1)}%'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Classificação IRPF das Categorias',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Defina quais categorias alimentam Rendimentos Tributáveis, Isentos ou Despesas Dedutíveis no Espelho IRPF.',
                style: TextStyle(fontSize: 12, color: colors.textSecondary),
              ),
              const SizedBox(height: 12),
              ...() {
                final visibleCats = widget.store.db.cats
                    .where((c) => c.effectiveIncludeInReports)
                    .toList();
                final incomeCats =
                    visibleCats.where((c) => c.type == 'Receita').toList();
                final expenseCats =
                    visibleCats.where((c) => c.type != 'Receita').toList();

                Widget buildCategoryRow(CategoryItem c) {
                  final effTag = c.effectiveIrpfTag;
                  return _TaxCategoryHoverRow(
                    hoverColor: colors.textPrimary.withValues(alpha: 0.06),
                    borderColor: colors.borderGlass.withValues(alpha: 0.45),
                    child: ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              c.path,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: c.isBlocked
                                    ? colors.textSecondary
                                    : colors.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (c.isBlocked) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: colors.warning.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                    color:
                                        colors.warning.withValues(alpha: 0.35)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.lock_outline_rounded,
                                      size: 10, color: colors.warning),
                                  const SizedBox(width: 3),
                                  Text(
                                    'BLOQUEADA',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: colors.warning,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      trailing: DropdownButton<IrpfCategoryTag>(
                        value: effTag,
                        isDense: true,
                        items: IrpfCategoryTag.values
                            .map((t) => DropdownMenuItem(
                                  value: t,
                                  child: Text(
                                    t.shortLabel,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            widget.store.setCategoryIrpfTag(c.path, v);
                          }
                        },
                      ),
                    ),
                  );
                }

                return [
                  if (incomeCats.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        'RECEITAS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: colors.income,
                        ),
                      ),
                    ),
                    ...incomeCats.map(buildCategoryRow),
                  ],
                  if (incomeCats.isNotEmpty && expenseCats.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Divider(
                        height: 1,
                        color: colors.borderGlass.withValues(alpha: 0.6),
                      ),
                    ),
                  if (expenseCats.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        'DESPESAS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: colors.expense,
                        ),
                      ),
                    ),
                    ...expenseCats.map(buildCategoryRow),
                  ],
                ];
              }(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _profileField(OpenMoneyColors colors, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: TextStyle(fontSize: 11, color: colors.textSecondary)),
        const SizedBox(height: 2),
        Text(value,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary)),
      ],
    );
  }

  Future<void> _showEditTaxProfileDialog(
    BuildContext context,
    TaxProfile current,
  ) async {
    final nameCtrl = TextEditingController(text: current.taxpayerName ?? '');
    final commonCtrl = TextEditingController(
        text: formatInputCents(current.initialLossCommonCents));
    final dtCtrl = TextEditingController(
        text: formatInputCents(current.initialLossDayTradeCents));
    final fiiCtrl = TextEditingController(
        text: formatInputCents(current.initialLossFiiCents));
    final foreignCtrl = TextEditingController(
        text: formatInputCents(current.initialLossForeignCents));
    final incomeCtrl = TextEditingController(
      text: current.annualTaxableIncomeOverrideCents != null
          ? formatInputCents(current.annualTaxableIncomeOverrideCents!)
          : '',
    );
    double marginalRate = current.marginalIrRatePct;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: const Text('Editar Perfil Fiscal'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nome do Contribuinte (para Dossiê PDF)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: commonCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Prejuízo Acumulado Swing Trade (R\$)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: dtCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Prejuízo Acumulado Day Trade (R\$)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: fiiCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Prejuízo Acumulado FIIs (R\$)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: foreignCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Prejuízo Acumulado Exterior (R\$)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: incomeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Renda Tributável Anual Manual (opcional)',
                      hintText: 'Deixe vazio para somar categorias autom.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<double>(
                    initialValue: [7.5, 15.0, 22.5, 27.5].contains(marginalRate)
                        ? marginalRate
                        : 27.5,
                    decoration: const InputDecoration(
                      labelText: 'Alíquota Marginal IR (para PGBL)',
                      border: OutlineInputBorder(),
                    ),
                    items: const [7.5, 15.0, 22.5, 27.5]
                        .map((r) => DropdownMenuItem(
                              value: r,
                              child: Text('${r.toStringAsFixed(1)}%'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setLocalState(() => marginalRate = v);
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final rawInc = incomeCtrl.text.trim();
                final parsedInc = rawInc.isEmpty ? null : parseCents(rawInc);
                widget.store.updateTaxProfile(
                  current.copyWith(
                    taxpayerName: nameCtrl.text.trim(),
                    clearTaxpayerName: nameCtrl.text.trim().isEmpty,
                    initialLossCommonCents:
                        parseCents(commonCtrl.text) ?? 0,
                    initialLossDayTradeCents: parseCents(dtCtrl.text) ?? 0,
                    initialLossFiiCents: parseCents(fiiCtrl.text) ?? 0,
                    initialLossForeignCents:
                        parseCents(foreignCtrl.text) ?? 0,
                    annualTaxableIncomeOverrideCents: parsedInc,
                    clearIncomeOverride: parsedInc == null,
                    marginalIrRatePct: marginalRate,
                  ),
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    commonCtrl.dispose();
    dtCtrl.dispose();
    fiiCtrl.dispose();
    foreignCtrl.dispose();
    incomeCtrl.dispose();
  }
}

class _TaxCategoryHoverRow extends StatefulWidget {
  final Widget child;
  final Color hoverColor;
  final Color borderColor;

  const _TaxCategoryHoverRow({
    required this.child,
    required this.hoverColor,
    required this.borderColor,
  });

  @override
  State<_TaxCategoryHoverRow> createState() => _TaxCategoryHoverRowState();
}

class _TaxCategoryHoverRowState extends State<_TaxCategoryHoverRow> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        decoration: BoxDecoration(
          color: _hovering ? widget.hoverColor : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: _hovering ? widget.borderColor : Colors.transparent,
          ),
        ),
        child: widget.child,
      ),
    );
  }
}
