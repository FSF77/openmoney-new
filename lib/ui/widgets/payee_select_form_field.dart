import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../models/openmoney_models.dart';
import '../../store/money_store.dart';
import '../theme/liquid_glass.dart';

/// Diálogo rápido para editar/corrigir o nome de um favorecido diretamente de um formulário.
Future<String?> showQuickRenamePayeeDialog(
  BuildContext context,
  MoneyStore store,
  String oldName,
) {
  return showDialog<String>(
    context: context,
    builder: (_) => _QuickRenamePayeeDialog(store: store, oldName: oldName),
  );
}

class _QuickRenamePayeeDialog extends StatefulWidget {
  final MoneyStore store;
  final String oldName;

  const _QuickRenamePayeeDialog({
    required this.store,
    required this.oldName,
  });

  @override
  State<_QuickRenamePayeeDialog> createState() =>
      _QuickRenamePayeeDialogState();
}

class _QuickRenamePayeeDialogState extends State<_QuickRenamePayeeDialog> {
  late final TextEditingController _ctrl;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.oldName);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final newClean = stripInstallmentFromPayee(_ctrl.text).trim();
    final err = widget.store.renamePayee(widget.oldName, newClean);
    if (err == null) {
      Navigator.of(context).pop(newClean);
    } else {
      setState(() => _errorMsg = err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = OpenMoneyColors(isDark);
    final txCount = widget.store.transactionCountForPayee(widget.oldName);

    return AlertDialog(
      backgroundColor: c.surfaceCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.borderGlass),
      ),
      title: Text(
        'Editar Favorecido',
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
            if (txCount > 0) ...[
              Text(
                'Esta alteração atualizará automaticamente $txCount lançamento(s) vinculado(s).',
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
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

/// Seletor pesquisável de Favorecido / Descrição com criação rápida inline.
class PayeeSelectFormField extends StatelessWidget {
  final MoneyStore store;
  final String currentValue;
  final ValueChanged<String> onChanged;
  final String labelText;
  final String? hintText;
  final double? width;
  final bool isOptional;
  final String? excludePayee;
  final bool registerOnCreate;
  final bool? isExpenseFilter;
  final bool showCategorySubtitle;
  final String? errorText;
  final bool allowInlineRename;

  const PayeeSelectFormField({
    super.key,
    required this.store,
    required this.currentValue,
    required this.onChanged,
    this.labelText = 'Favorecido / Descrição',
    this.hintText,
    this.width,
    this.isOptional = false,
    this.excludePayee,
    this.registerOnCreate = true,
    this.isExpenseFilter,
    this.showCategorySubtitle = true,
    this.errorText,
    this.allowInlineRename = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final trimmed = currentValue.trim();

    final formField = InputDecorator(
      decoration: InputDecoration(
        labelText: labelText,
        labelStyle: const TextStyle(fontSize: 13),
        errorText: errorText,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        border: const OutlineInputBorder(),
        suffixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (allowInlineRename &&
                trimmed.isNotEmpty &&
                !isPredictionPayee(trimmed))
              Tooltip(
                message: 'Editar/corrigir favorecido',
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    final renamed = await showQuickRenamePayeeDialog(
                      context,
                      store,
                      trimmed,
                    );
                    if (renamed != null && renamed.isNotEmpty) {
                      onChanged(renamed);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.edit_outlined,
                      size: 15,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ),
            if (isOptional && trimmed.isNotEmpty)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onChanged(''),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.close,
                    size: 16,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Icon(
                Icons.arrow_drop_down,
                size: 20,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.storefront_outlined,
            size: 16,
            color: trimmed.isEmpty ? colors.textMuted : colors.accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              trimmed.isEmpty
                  ? (hintText ?? 'Selecione ou digite um favorecido')
                  : trimmed,
              style: TextStyle(
                fontSize: 13,
                fontWeight: trimmed.isEmpty ? FontWeight.w400 : FontWeight.w500,
                color: trimmed.isEmpty ? colors.textMuted : colors.textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );

    void openMenu() {
      final RenderBox box = context.findRenderObject()! as RenderBox;
      final Offset position = box.localToGlobal(Offset.zero);
      final size = box.size;
      final screen = MediaQuery.sizeOf(context);
      final isMobile = screen.width < 600;

      final exclKey = excludePayee?.trim().toLowerCase();
      final counts = store.payeeTransactionCounts(isExpense: isExpenseFilter);
      final payees = store
          .payeesForType(isExpense: isExpenseFilter)
          .where((p) => exclKey == null || p.trim().toLowerCase() != exclKey)
          .toList();

      showGeneralDialog<String>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Fechar seletor de favorecido',
        barrierColor: isMobile ? Colors.black45 : Colors.transparent,
        transitionDuration: const Duration(milliseconds: 120),
        pageBuilder: (dialogCtx, _, __) {
          final popup = _PayeeSearchPopup(
            store: store,
            colors: colors,
            currentValue: currentValue,
            payees: payees,
            counts: counts,
            excludePayee: excludePayee,
            registerOnCreate: registerOnCreate,
            isExpenseFilter: isExpenseFilter,
            showCategorySubtitle: showCategorySubtitle,
            allowInlineRename: allowInlineRename,
          );

          if (isMobile) {
            return AnimatedPadding(
              duration: const Duration(milliseconds: 100),
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 24,
                bottom: math.max(
                  24,
                  MediaQuery.viewInsetsOf(dialogCtx).bottom + 12,
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 440,
                    maxHeight: screen.height * 0.72,
                  ),
                  child: popup,
                ),
              ),
            );
          }

          final double popupWidth = (size.width < 320 ? 320.0 : size.width)
              .clamp(280.0, math.min(440.0, screen.width - 16.0))
              .toDouble();
          final double left = position.dx
              .clamp(8.0, math.max(8.0, screen.width - popupWidth - 8.0))
              .toDouble();

          final spaceBelow =
              screen.height - (position.dy + size.height + 2) - 8.0;
          final spaceAbove = position.dy - 8.0;
          final openAbove = spaceBelow < 260 && spaceAbove > spaceBelow;
          final availableVertical = openAbove ? spaceAbove : spaceBelow;
          final double maxHeight = math
              .min(400.0, availableVertical - 12.0)
              .clamp(180.0, 400.0)
              .toDouble();

          final topPos = openAbove
              ? math.max(8.0, position.dy - maxHeight - 2)
              : position.dy + size.height + 2;

          return Stack(
            children: [
              Positioned(
                left: left,
                top: topPos,
                width: popupWidth,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: popup,
                ),
              ),
            ],
          );
        },
      ).then((selected) {
        if (selected != null) {
          onChanged(selected);
        }
      });
    }

    final clickable = InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: openMenu,
      child: formField,
    );

    if (width != null) {
      return SizedBox(width: width, child: clickable);
    }
    return clickable;
  }
}

class _PayeeSearchPopup extends StatefulWidget {
  final MoneyStore store;
  final OpenMoneyColors colors;
  final String currentValue;
  final List<String> payees;
  final Map<String, int> counts;
  final String? excludePayee;
  final bool registerOnCreate;
  final bool? isExpenseFilter;
  final bool showCategorySubtitle;
  final bool allowInlineRename;

  const _PayeeSearchPopup({
    required this.store,
    required this.colors,
    required this.currentValue,
    required this.payees,
    required this.counts,
    this.excludePayee,
    required this.registerOnCreate,
    this.isExpenseFilter,
    required this.showCategorySubtitle,
    required this.allowInlineRename,
  });

  @override
  State<_PayeeSearchPopup> createState() => _PayeeSearchPopupState();
}

class _PayeeSearchPopupState extends State<_PayeeSearchPopup> {
  final TextEditingController _searchCtrl = TextEditingController();
  late final Map<String, String> _normByPayee;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _normByPayee = {
      for (final p in widget.payees)
        p: widget.store.normalizedPayeeName(p),
    };
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _norm(String s) =>
      _normByPayee[s] ?? removeDiacritics(s).trim().toLowerCase();

  ({
    List<String> items,
    int dividerIndex,
    String? creatableName,
    String? firstMatch,
  }) _buildFiltered() {
    final cleanQ = stripInstallmentFromPayee(_query).trim();
    final normQ = _norm(cleanQ);
    final exclKey = widget.excludePayee?.trim().toLowerCase();

    final prefixMatches = <String>[];
    final containsMatches = <String>[];
    bool hasExactMatch = false;

    for (final p in widget.payees) {
      final normP = _norm(p);
      if (normQ.isEmpty) {
        prefixMatches.add(p);
      } else {
        if (p.trim().toLowerCase() == cleanQ.toLowerCase()) {
          hasExactMatch = true;
        }
        if (normP.startsWith(normQ)) {
          prefixMatches.add(p);
        } else if (normP.contains(normQ)) {
          containsMatches.add(p);
        }
      }
    }

    int cmpFrequentThenAlpha(String a, String b) {
      final fa = (widget.counts[a.trim().toLowerCase()] ?? 0) > 5;
      final fb = (widget.counts[b.trim().toLowerCase()] ?? 0) > 5;
      if (fa != fb) return fa ? -1 : 1;
      return _norm(a).compareTo(_norm(b));
    }

    prefixMatches.sort(cmpFrequentThenAlpha);
    containsMatches.sort(cmpFrequentThenAlpha);

    final items = [...prefixMatches, ...containsMatches];
    int dividerIndex = -1;
    if (normQ.isEmpty && items.isNotEmpty) {
      final frequentCount = items
          .where((p) => (widget.counts[p.trim().toLowerCase()] ?? 0) > 5)
          .length;
      if (frequentCount > 0 && frequentCount < items.length) {
        dividerIndex = frequentCount;
      }
    }

    final canCreate = cleanQ.isNotEmpty &&
        !hasExactMatch &&
        !isPredictionPayee(cleanQ) &&
        (exclKey == null || cleanQ.toLowerCase() != exclKey);

    return (
      items: items,
      dividerIndex: dividerIndex,
      creatableName: canCreate ? cleanQ : null,
      firstMatch: items.isNotEmpty ? items.first : null,
    );
  }

  void _createAndSelect(String name) {
    if (widget.registerOnCreate) {
      widget.store.addPayee(name);
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final filtered = _buildFiltered();
    final hasCreateRow = filtered.creatableName != null;
    final hasDivider = filtered.dividerIndex > 0;
    final totalRows =
        filtered.items.length + (hasCreateRow ? 1 : 0) + (hasDivider ? 1 : 0);
    final currentKey = widget.currentValue.trim().toLowerCase();

    return Material(
      color: c.bgSecondary,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: c.borderGlass),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            child: TextField(
              controller: _searchCtrl,
              autofocus: true,
              style: TextStyle(fontSize: 12.5, color: c.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Buscar ou criar favorecido...',
                hintStyle: TextStyle(fontSize: 12, color: c.textMuted),
                prefixIcon: Icon(Icons.search, size: 16, color: c.textMuted),
                prefixIconConstraints:
                    const BoxConstraints(minWidth: 32, minHeight: 30),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.close, size: 15, color: c.textMuted),
                        padding: EdgeInsets.zero,
                        constraints:
                            const BoxConstraints(minWidth: 28, minHeight: 28),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: c.borderGlass),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: c.borderGlass),
                ),
              ),
              onChanged: (val) => setState(() => _query = val),
              onSubmitted: (_) {
                if (filtered.firstMatch != null) {
                  Navigator.of(context).pop(filtered.firstMatch);
                } else if (filtered.creatableName != null) {
                  _createAndSelect(filtered.creatableName!);
                }
              },
            ),
          ),
          Divider(height: 1, color: c.borderGlass),
          Flexible(
            child: totalRows == 0
                ? Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 20,
                    ),
                    child: Text(
                      'Nenhum favorecido encontrado. Digite um nome para criar.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: c.textMuted),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: totalRows,
                    itemBuilder: (ctx, idx) {
                      if (hasCreateRow && idx == 0) {
                        final newName = filtered.creatableName!;
                        return InkWell(
                          onTap: () => _createAndSelect(newName),
                          child: Container(
                            color: c.accent.withValues(alpha: 0.10),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.add_circle_outline,
                                  size: 18,
                                  color: c.accent,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Adicionar novo favorecido: "$newName"',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: c.accent,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      var itemIdx = hasCreateRow ? idx - 1 : idx;
                      if (hasDivider) {
                        if (itemIdx == filtered.dividerIndex) {
                          return Divider(height: 10, color: c.borderGlass);
                        }
                        if (itemIdx > filtered.dividerIndex) {
                          itemIdx -= 1;
                        }
                      }
                      final payee = filtered.items[itemIdx];
                      final key = payee.trim().toLowerCase();
                      final isSelected = key == currentKey && key.isNotEmpty;
                      final count = widget.counts[key] ?? 0;
                      final last = widget.showCategorySubtitle
                          ? widget.store.exactPayeeLastCategory(
                              payee,
                              isExpense: widget.isExpenseFilter,
                            )
                          : null;

                      return InkWell(
                        onTap: () => Navigator.of(context).pop(payee),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.storefront_outlined,
                                size: 17,
                                color: isSelected ? c.accent : c.textMuted,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      payee,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isSelected
                                            ? c.accent
                                            : c.textPrimary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (last != null &&
                                        last.category.isNotEmpty)
                                      Text(
                                        last.category,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: c.textMuted,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                  ],
                                ),
                              ),
                              if (count > 0) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '$count lanç.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: c.textMuted,
                                  ),
                                ),
                              ],
                              if (isSelected) ...[
                                const SizedBox(width: 6),
                                Icon(Icons.check, size: 14, color: c.accent),
                              ],
                              if (widget.allowInlineRename) ...[
                                const SizedBox(width: 4),
                                Tooltip(
                                  message: 'Editar favorecido',
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () async {
                                      final renamed =
                                          await showQuickRenamePayeeDialog(
                                        context,
                                        widget.store,
                                        payee,
                                      );
                                      if (renamed != null &&
                                          renamed.isNotEmpty &&
                                          context.mounted) {
                                        Navigator.of(context).pop(renamed);
                                      }
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: Icon(
                                        Icons.edit_outlined,
                                        size: 15,
                                        color: c.textMuted,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
