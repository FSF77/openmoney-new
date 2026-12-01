import 'package:flutter/material.dart';
import '../../models/openmoney_models.dart';
import '../../store/money_store.dart';
import '../modals/category_drill_down_modal.dart';
import '../theme/liquid_glass.dart';
import '../widgets/payee_select_form_field.dart';

enum _PayeeSortMode { alpha, usage }

class PayeesView extends StatefulWidget {
  final MoneyStore store;

  const PayeesView({super.key, required this.store});

  @override
  State<PayeesView> createState() => _PayeesViewState();
}

class _PayeesViewState extends State<PayeesView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  _PayeeSortMode _sortMode = _PayeeSortMode.alpha;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showAddPayeeDialog(
    BuildContext context,
    MoneyStore store,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _PayeeNameDialog(
        title: 'Novo Favorecido',
        subtitle:
            'Cadastre estabelecimentos, pessoas ou serviços para padronizar seus lançamentos.',
        hintText: 'Ex: Supermercado, Amazon, Uber',
        confirmLabel: 'Confirmar',
        showIcon: true,
        onSubmit: (value) => store.addPayee(value),
      ),
    );
  }

  Future<void> _showRenamePayeeDialog(
    BuildContext context,
    MoneyStore store,
    String oldName,
    int txCount,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _PayeeNameDialog(
        title: 'Editar Favorecido',
        subtitle: txCount > 0
            ? 'Esta alteração atualizará automaticamente $txCount lançamento(s) vinculado(s).'
            : null,
        initialValue: oldName,
        confirmLabel: 'Salvar',
        showIcon: false,
        onSubmit: (value) => store.renamePayee(oldName, value),
      ),
    );
  }

  Future<void> _confirmDeletePayee(
    BuildContext context,
    MoneyStore store,
    String payeeName,
    int txCount,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = OpenMoneyColors(isDark);
    final recCount = store.recurrenceCountForPayee(payeeName);

    if (txCount == 0 && recCount == 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: c.surfaceCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: c.borderGlass),
          ),
          title: Text(
            'Excluir Favorecido',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          content: Text(
            'Deseja realmente excluir o favorecido "$payeeName"?\nEste favorecido não possui lançamentos vinculados.',
            style: TextStyle(fontSize: 13, color: c.textMuted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Cancelar', style: TextStyle(color: c.textMuted)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: c.expense),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Excluir'),
            ),
          ],
        ),
      );

      if (confirmed == true) {
        store.deletePayee(payeeName);
      }
      return;
    }

    final candidates = store.allPayees
        .where((p) => p.trim().toLowerCase() != payeeName.trim().toLowerCase())
        .toList();
    String replacement = candidates.isNotEmpty ? candidates.first : '';
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return AlertDialog(
            backgroundColor: c.surfaceCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: c.borderGlass),
            ),
            title: Text(
              'Mover Lançamentos antes de Excluir',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'O favorecido "$payeeName" possui $txCount lançamento(s)${recCount > 0 ? " e $recCount recorrência(s)" : ""} vinculado(s).\nSelecione ou crie o favorecido substituto para mover esses registros antes de excluir:',
                    style: TextStyle(fontSize: 13, color: c.textMuted),
                  ),
                  const SizedBox(height: 14),
                  PayeeSelectFormField(
                    store: store,
                    currentValue: replacement,
                    labelText: 'Favorecido Substituto',
                    hintText: 'Selecione ou digite um novo favorecido',
                    excludePayee: payeeName,
                    registerOnCreate: false,
                    showCategorySubtitle: false,
                    allowInlineRename: false,
                    onChanged: (val) {
                      setModalState(() {
                        replacement = val;
                        errorMsg = null;
                      });
                    },
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: TextStyle(fontSize: 12, color: c.expense),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text('Cancelar', style: TextStyle(color: c.textMuted)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: c.expense),
                onPressed: replacement.trim().isEmpty
                    ? null
                    : () {
                        final err = store.deletePayee(
                          payeeName,
                          replacement: replacement,
                        );
                        if (err != null) {
                          setModalState(() => errorMsg = err);
                        } else {
                          Navigator.of(ctx).pop();
                        }
                      },
                child: const Text('Mover e Excluir'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final c = OpenMoneyColors(isDark);
        final isMobile = MediaQuery.sizeOf(context).width < 700;

        final counts = store.payeeTransactionCounts();
        final allPayees = store.allPayees;
        final query = removeDiacritics(_searchQuery.trim()).toLowerCase();
        final filtered = query.isEmpty
            ? List<String>.from(allPayees)
            : allPayees
                .where((p) => store.normalizedPayeeName(p).contains(query))
                .toList();

        if (_sortMode == _PayeeSortMode.usage) {
          filtered.sort((a, b) {
            final ca = counts[a.trim().toLowerCase()] ?? 0;
            final cb = counts[b.trim().toLowerCase()] ?? 0;
            if (ca != cb) return cb.compareTo(ca);
            return store
                .normalizedPayeeName(a)
                .compareTo(store.normalizedPayeeName(b));
          });
        }

        return Scaffold(
          backgroundColor: c.bgPrimary,
          body: Padding(
            padding: EdgeInsets.all(isMobile ? 12 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Favorecidos',
                              style: TextStyle(
                                fontSize: isMobile ? 20 : 24,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(
                              text: '${allPayees.length}',
                              color: c.accent,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Padronize estabelecimentos e descrições, visualize lançamentos ou mova registros antes de excluir.',
                          style: TextStyle(fontSize: 12.5, color: c.textMuted),
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _showAddPayeeDialog(context, store),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(isMobile ? 'Novo' : 'Novo Favorecido'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: c.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        style: TextStyle(fontSize: 13, color: c.textPrimary),
                        decoration: InputDecoration(
                          hintText: 'Buscar favorecido...',
                          hintStyle:
                              TextStyle(fontSize: 13, color: c.textMuted),
                          prefixIcon:
                              Icon(Icons.search, size: 18, color: c.textMuted),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: Icon(Icons.clear,
                                      size: 16, color: c.textMuted),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          isDense: true,
                          filled: true,
                          fillColor: c.surfaceCard,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: c.borderGlass),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: c.borderGlass),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SegmentedButton<_PayeeSortMode>(
                      segments: const [
                        ButtonSegment(
                          value: _PayeeSortMode.alpha,
                          label: Text('A–Z', style: TextStyle(fontSize: 12)),
                        ),
                        ButtonSegment(
                          value: _PayeeSortMode.usage,
                          label: Text(
                            'Mais usados',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                      selected: {_sortMode},
                      onSelectionChanged: (s) =>
                          setState(() => _sortMode = s.first),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Container(
                            padding: const EdgeInsets.all(28),
                            decoration: BoxDecoration(
                              color: c.surfaceCard,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: c.borderGlass),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.storefront_outlined,
                                    size: 42, color: c.textMuted),
                                const SizedBox(height: 12),
                                Text(
                                  allPayees.isEmpty
                                      ? 'Nenhum favorecido cadastrado ainda'
                                      : 'Nenhum favorecido encontrado para "$_searchQuery"',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: c.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Clique em "Novo Favorecido" acima ou crie um diretamente ao lançar uma despesa ou receita.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontSize: 12.5, color: c.textMuted),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (ctx, idx) {
                            final payee = filtered[idx];
                            final count =
                                counts[payee.trim().toLowerCase()] ?? 0;

                            return InkWell(
                              onTap: () => showCategoryDrillDownModal(
                                context,
                                store,
                                null,
                                payeeFilter: payee,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: c.surfaceCard,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: c.borderGlass),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.storefront_outlined,
                                      size: 18,
                                      color: c.accent,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              payee,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: c.textPrimary,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          StatusBadge(
                                            text: '$count lanç.',
                                            color: c.accent,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!isMobile)
                                      TextButton.icon(
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                        ),
                                        icon: const Icon(Icons.list_alt,
                                            size: 14),
                                        label: const Text('Lançamentos',
                                            style: TextStyle(fontSize: 12)),
                                        onPressed: () =>
                                            showCategoryDrillDownModal(
                                          context,
                                          store,
                                          null,
                                          payeeFilter: payee,
                                        ),
                                      )
                                    else
                                      IconButton(
                                        icon: Icon(Icons.list_alt,
                                            size: 18, color: c.accent),
                                        tooltip: 'Ver lançamentos',
                                        onPressed: () =>
                                            showCategoryDrillDownModal(
                                          context,
                                          store,
                                          null,
                                          payeeFilter: payee,
                                        ),
                                      ),
                                    IconButton(
                                      icon: Icon(Icons.edit_outlined,
                                          size: 18, color: c.textMuted),
                                      tooltip: 'Editar favorecido',
                                      onPressed: () => _showRenamePayeeDialog(
                                        context,
                                        store,
                                        payee,
                                        count,
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(Icons.delete_outline,
                                          size: 18, color: c.expense),
                                      tooltip: 'Excluir favorecido',
                                      onPressed: () => _confirmDeletePayee(
                                        context,
                                        store,
                                        payee,
                                        count,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PayeeNameDialog extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String initialValue;
  final String? hintText;
  final String confirmLabel;
  final bool showIcon;
  final String? Function(String value) onSubmit;

  const _PayeeNameDialog({
    required this.title,
    this.subtitle,
    this.initialValue = '',
    this.hintText,
    required this.confirmLabel,
    this.showIcon = false,
    required this.onSubmit,
  });

  @override
  State<_PayeeNameDialog> createState() => _PayeeNameDialogState();
}

class _PayeeNameDialogState extends State<_PayeeNameDialog> {
  late final TextEditingController _ctrl;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final err = widget.onSubmit(_ctrl.text);
    if (err == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _errorMsg = err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = OpenMoneyColors(isDark);

    return AlertDialog(
      backgroundColor: c.surfaceCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.borderGlass),
      ),
      title: widget.showIcon
          ? Row(
              children: [
                Icon(Icons.storefront_outlined, color: c.accent, size: 20),
                const SizedBox(width: 8),
                Text(
                  widget.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ],
            )
          : Text(
              widget.title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.subtitle != null) ...[
              Text(
                widget.subtitle!,
                style: TextStyle(fontSize: 12, color: c.textMuted),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _ctrl,
              autofocus: true,
              style: TextStyle(fontSize: 14, color: c.textPrimary),
              decoration: InputDecoration(
                labelText: 'Nome do favorecido',
                hintText: widget.hintText,
                errorText: _errorMsg,
                filled: true,
                fillColor: c.bgSecondary,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancelar', style: TextStyle(color: c.textMuted)),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: c.accent,
            foregroundColor: Colors.white,
          ),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
