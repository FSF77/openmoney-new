import 'package:flutter/material.dart';
import '../../models/openmoney_models.dart';
import '../../services/currency_rate_service.dart';
import '../../services/date_validator.dart';
import '../../services/math_expression_evaluator.dart';
import '../../services/simples_nacional_engine.dart';
import '../../store/money_store.dart';
import '../theme/liquid_glass.dart';
import '../views/pj_simples_view.dart';
import '../widgets/category_select_form_field.dart';
import '../widgets/date_input_formatter.dart';
import '../widgets/mini_calculator_dialog.dart';
import '../widgets/payee_select_form_field.dart';
import '../widgets/tag_input_field.dart';
import '../widgets/transaction_splits_editor.dart';

part 'transaction_edit_dialog.dart';
part 'transaction_create_dialog.dart';
part 'transaction_copy_dialog.dart';
part 'transaction_currency_boxes.dart';

Future<void> showTransactionCreateModal(
  BuildContext context,
  MoneyStore store, {
  String? initialAccountId,
  String? initialDateIso,
  String? initialPayee,
  int? initialAmountCents,
  String? initialCategory,
  String? initialMemo,
  bool? initialIsExpense,
  String? initialTxType,
  String? shortcutRawAccountName,
  bool fromShortcut = false,
}) async {
  await showDialog(
    context: context,
    builder: (ctx) => _TransactionCreateDialog(
      store: store,
      initialAccountId: initialAccountId,
      initialDateIso: initialDateIso,
      initialPayee: initialPayee,
      initialAmountCents: initialAmountCents,
      initialCategory: initialCategory,
      initialMemo: initialMemo,
      initialIsExpense: initialIsExpense,
      initialTxType: initialTxType,
      shortcutRawAccountName: shortcutRawAccountName,
      fromShortcut: fromShortcut,
    ),
  );
}

Future<void> showTransactionEditModal(
  BuildContext context,
  MoneyStore store,
  Transaction tx,
) async {
  await showDialog(
    context: context,
    builder: (ctx) => _TransactionEditDialog(store: store, tx: tx),
  );
}

Future<void> showTransactionCopyModal(
  BuildContext context,
  MoneyStore store,
  Transaction tx,
) async {
  await showDialog(
    context: context,
    builder: (ctx) => _TransactionCopyDialog(store: store, sourceTx: tx),
  );
}

Future<void> showDeleteTransactionDialog(
  BuildContext context,
  MoneyStore store,
  Transaction tx,
) async {
  if (tx.auto == true) return;
  final isSeries = tx.recId != null || tx.plan != null;
  final txCur =
      store.accById(tx.acc)?.effectiveCurrency ?? store.baseCurrency;

  if (!isSeries) {
    String investNote = '';
    if (tx.investOpId != null && tx.investOpId!.isNotEmpty) {
      final linkedOp = store.db.investOps
          .where((o) => o.id == tx.investOpId)
          .firstOrNull;
      if (linkedOp != null) {
        investNote = (linkedOp.type.isIncome || linkedOp.isEstimated)
            ? '\n\nEste lançamento está vinculado a um provento na Carteira de Investimentos, que também será removido.'
            : '\n\nEste lançamento está vinculado a uma operação na Carteira de Investimentos (a posição na carteira será preservada e apenas desvinculada do caixa).';
      }
    }
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir Lançamento'),
        content: Text(
          'Confirma a exclusão de "${tx.payee}" (${formatCurrency(tx.amt, txCur)}) em ${fmtDate(tx.date)}?$investNote',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              store.deleteTransaction(tx.id, ScopeChoice.only);
              Navigator.pop(ctx);
            },
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    return;
  }

  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Excluir Lançamento em Série'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '"${tx.payee}" (${formatCurrency(tx.amt, txCur)}) faz parte de uma série ${tx.recId != null ? "recorrente" : "parcelada"}.\n\nNota: Lançamentos já conciliados nunca são excluídos em lote.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        OutlinedButton(
          onPressed: () {
            store.deleteTransaction(tx.id, ScopeChoice.only);
            Navigator.pop(ctx);
          },
          child: const Text('Apenas este'),
        ),
        OutlinedButton(
          onPressed: () {
            store.deleteTransaction(tx.id, ScopeChoice.forward);
            Navigator.pop(ctx);
          },
          child: const Text('Este e futuros não conciliados'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
          onPressed: () {
            store.deleteTransaction(tx.id, ScopeChoice.all);
            Navigator.pop(ctx);
          },
          child: const Text('Toda a série'),
        ),
      ],
    ),
  );
}

/// Alerta de confirmação exibido quando um lançamento ultrapassa o limite de gastos definido para o mês da categoria.
Future<bool> showBudgetExceededDialog(
  BuildContext context,
  BudgetCheckResult warning,
) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final colors = OpenMoneyColors(isDark);

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 24),
          SizedBox(width: 8),
          Text(
            'Limite de Gastos Excedido',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'A categoria "${warning.categoryPath}" ultrapassará o limite de gastos definido para o mês de ${warning.monthLabel}.',
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.borderGlass),
              ),
              child: Column(
                children: [
                  _budgetRow('Limite definido:', formatCurrency(warning.budgetCents, warning.currency)),
                  const SizedBox(height: 4),
                  _budgetRow('Gasto atual no mês:', formatCurrency(warning.currentSpentCents, warning.currency)),
                  const SizedBox(height: 4),
                  _budgetRow('Saldo disponível:', formatCurrency(warning.availableBeforeCents, warning.currency)),
                  const SizedBox(height: 4),
                  _budgetRow('Valor deste lançamento:', formatCurrency(warning.newAmountCents, warning.currency)),
                  const Divider(height: 14),
                  _budgetRow(
                    'Valor excedente:',
                    formatCurrency(warning.excessCents, warning.currency),
                    valueColor: Colors.redAccent,
                    isBold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Deseja realmente continuar com este lançamento?',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Continuar'),
        ),
      ],
    ),
  );
  return result ?? false;
}

Widget _budgetRow(String label, String value, {Color? valueColor, bool isBold = false}) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: isBold ? null : Colors.grey,
          fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      Text(
        value,
        style: TextStyle(
          fontSize: 12,
          fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
          color: valueColor,
        ),
      ),
    ],
  );
}


Future<void> showInvoicePaymentModal(
  BuildContext context,
  MoneyStore store, {
  required Account cardAccount,
  required InvoiceSummary summary,
}) async {
  final amtCtrl = TextEditingController(
    text: formatInputCents(
      summary.remainingCents > 0
          ? summary.remainingCents
          : summary.chargesCents,
    ),
  );
  final dateCtrl = TextEditingController(text: fmtDate(todayISO()));
  final memoCtrl = TextEditingController(
    text: 'Pagamento da Fatura ${fmtMonth(summary.key)}',
  );
  final sourceAccounts =
      store.db.accounts.where((a) => a.id != cardAccount.id).toList();
  String sourceAccId = summary.payAccountId.isNotEmpty &&
          sourceAccounts.any((a) => a.id == summary.payAccountId)
      ? summary.payAccountId
      : (sourceAccounts.isNotEmpty ? sourceAccounts.first.id : '');

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        return AlertDialog(
          title: Text('Pagar / Adiantar Fatura — ${cardAccount.name}'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fatura de ${fmtMonth(summary.key)} • Saldo Restante: ${formatCurrency(summary.remainingCents, cardAccount.effectiveCurrency)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 14),
                if (sourceAccounts.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: sourceAccId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Debitar da Conta',
                      border: OutlineInputBorder(),
                    ),
                    items: sourceAccounts
                        .map((a) => DropdownMenuItem(
                              value: a.id,
                              child: Text(a.name),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => sourceAccId = v);
                    },
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: amtCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              'Valor a Pagar (${currencyMetaFor(cardAccount.effectiveCurrency).symbol})',
                          prefixText:
                              '${currencyMetaFor(cardAccount.effectiveCurrency).symbol} ',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: dateCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [DateInputFormatter()],
                        decoration: const InputDecoration(
                          labelText: 'Data do Pagamento',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: memoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Observação',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.payments_outlined, size: 18),
              label: const Text('Confirmar Pagamento'),
              onPressed: () {
                final cents = (parseCents(amtCtrl.text) ?? 0).abs();
                if (cents <= 0 || sourceAccId.isEmpty) return;
                final rawD = dateCtrl.text.trim();
                final parts = rawD.split('/');
                final iso = parts.length == 3
                    ? '${parts[2].padLeft(4, '0')}-${parts[1].padLeft(2, '0')}-${parts[0].padLeft(2, '0')}'
                    : todayISO();
                store.payInvoice(
                  cardId: cardAccount.id,
                  invoiceKey: summary.key,
                  amountCents: cents,
                  paymentDate: iso,
                  sourceAccountId: sourceAccId,
                  memo: memoCtrl.text.trim(),
                );
                Navigator.pop(ctx);
              },
            ),
          ],
        );
      },
    ),
  );
}

bool _isCompleteDateInput(String raw) {
  final t = raw.trim();
  return RegExp(r'^\d{2}/\d{2}/\d{4}$').hasMatch(t) ||
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t);
}

double? _resolveNonXferRateToBrl(
  MoneyStore store,
  TextEditingController rateCtrl,
  String accId,
  String curCur,
  String isoDate,
) {
  if (curCur == 'BRL') return null;
  if (curCur != store.baseCurrency) {
    final parsed = _parseRateInput(rateCtrl.text);
    if (parsed != null && parsed > 0) {
      final baseCur = store.baseCurrency;
      final baseBrl = baseCur == 'BRL' ? 1.0 : store.rateToBrl(baseCur);
      return baseCur == 'BRL' ? parsed : (parsed * baseBrl);
    }
  }
  return store.resolveDefaultRateToBrl(accId, isoDate);
}

double? _parseRateInput(String raw) {
  final trimmed = raw.trim().replaceAll(' ', '');
  if (trimmed.isEmpty) return null;
  final normalized = trimmed.contains(',')
      ? trimmed.replaceAll('.', '').replaceAll(',', '.')
      : trimmed;
  final v = double.tryParse(normalized);
  if (v == null || v.isNaN || v <= 0) return null;
  return v;
}

