part of 'money_store.dart';

extension MoneyStorePlanning on MoneyStore {
  // MARK: - Budget Verification

  BudgetCheckResult? checkBudgetExceeded({
    required String accId,
    required String date,
    required String catSelection,
    required int signedAmt,
    String? payee,
    String mode = 'single',
    int installments = 1,
    double? txRate,
    List<TransactionSplit>? splits,
  }) {
    if (catSelection.startsWith('xfer:') ||
        catSelection.contains('Transferência')) {
      return null;
    }

    if (payee != null && isPredictionPayee(payee)) {
      return null;
    }

    final targetMonth = date.length >= 7 ? date.substring(0, 7) : month;
    final monthTxs = monthTransactions(targetMonth);
    final baseCur = baseCurrency;
    final count = mode == 'installment' ? installments.clamp(2, 120) : 1;
    final accCur = accById(accId)?.effectiveCurrency ?? 'BRL';
    final effectiveRate = txRate != null && txRate > 0
        ? txRate
        : (accCur != 'BRL' ? resolveDefaultRateToBrl(accId, date) : null);

    BudgetCheckResult? evalCategory(String categoryPath, int categorySignedAmt) {
      if (categorySignedAmt >= 0) return null;

      int targetBudget = 0;
      String budgetCategoryPath = '';
      bool isTopLevelParent = false;

      final directBudget = db.budgets[categoryPath] ?? 0;
      if (directBudget > 0) {
        targetBudget = directBudget;
        budgetCategoryPath = categoryPath;
        isTopLevelParent =
            !categoryPath.contains(kCategorySep) && !categoryPath.contains(' > ');
      } else if (categoryPath.contains(kCategorySep) ||
          categoryPath.contains(' > ')) {
        final sep = categoryPath.contains(kCategorySep) ? kCategorySep : ' > ';
        final parent = categoryPath.split(sep)[0];
        final parentBudget = db.budgets[parent] ?? 0;
        if (parentBudget > 0) {
          targetBudget = parentBudget;
          budgetCategoryPath = parent;
          isTopLevelParent = true;
        }
      }

      if (targetBudget <= 0) return null;

      int currentSpentCents = 0;
      for (final t in monthTxs) {
        if (t.xfer != null ||
            t.peer != null ||
            t.auto == true ||
            isPredictionPayee(t.payee)) {
          continue;
        }
        for (final s in t.effectiveSplits) {
          if (s.amt >= 0 || !isCategoryIncludedInReports(s.cat)) continue;
          final bool matches;
          if (isTopLevelParent) {
            matches = s.cat == budgetCategoryPath ||
                s.cat.startsWith('$budgetCategoryPath$kCategorySep') ||
                s.cat.startsWith('$budgetCategoryPath > ');
          } else {
            matches = s.cat == budgetCategoryPath;
          }
          if (matches) {
            currentSpentCents +=
                convertToBase(s.amt.abs(), accById(t.acc)?.effectiveCurrency ?? 'BRL', txRateToBrl: t.rate)
                    .abs();
          }
        }
      }

      final thisMonthSigned =
          count > 1 ? splitAmt(categorySignedAmt, count)[0] : categorySignedAmt;
      final newInBase = convertToBase(
        thisMonthSigned.abs(),
        accCur,
        txRateToBrl: effectiveRate,
      ).abs();

      final projected = currentSpentCents + newInBase;
      if (projected > targetBudget) {
        return BudgetCheckResult(
          categoryPath: budgetCategoryPath,
          budgetCents: targetBudget,
          currentSpentCents: currentSpentCents,
          newAmountCents: newInBase,
          currency: baseCur,
          month: targetMonth,
        );
      }
      return null;
    }

    if (splits != null && splits.isNotEmpty) {
      // Agrega fatias que incidem sobre o mesmo orçamento
      final byCat = <String, int>{};
      for (final s in splits) {
        if (s.amt < 0 && s.cat.trim().isNotEmpty) {
          byCat[s.cat.trim()] = (byCat[s.cat.trim()] ?? 0) + s.amt;
        }
      }
      BudgetCheckResult? worst;
      for (final entry in byCat.entries) {
        final res = evalCategory(entry.key, entry.value);
        if (res != null) {
          if (worst == null ||
              (res.currentSpentCents + res.newAmountCents - res.budgetCents) >
                  (worst.currentSpentCents +
                      worst.newAmountCents -
                      worst.budgetCents)) {
            worst = res;
          }
        }
      }
      return worst;
    }

    if (signedAmt >= 0) return null;
    return evalCategory(catSelection, signedAmt);
  }

  // MARK: - Smart Predictions Adjustment

  void setPredMode(String mode) {
    if (db.predMode == mode) return;
    db.predMode = mode;
    save();
    _notify();
  }

  void setPredMonths(int months) {
    if (db.predMonths == months) return;
    db.predMonths = months;
    save();
    _notify();
  }

  /// Retorna o mês atual real do calendário no formato 'YYYY-MM'.
  String get realCurrentMonthYM => todayISO().substring(0, 7);

  /// Retorna o último mês ('YYYY-MM') coberto pelo horizonte `db.predMonths`
  /// quando iniciado a partir de [baseMonthYM] (padrão: `realCurrentMonthYM`).
  String predictionsHorizonEndMonth({String? baseMonthYM}) {
    final start = (baseMonthYM != null && baseMonthYM.trim().isNotEmpty)
        ? baseMonthYM.trim()
        : realCurrentMonthYM;
    final count = db.predMonths > 0 ? db.predMonths : 3;
    return addMonthsYM(start, count - 1);
  }

  /// Verifica se o [selectedMonthYM] ultrapassa o horizonte de `db.predMonths`
  /// meses configurados a partir do mês atual real ([currentMonthOverride] para testes).
  bool isSelectedMonthBeyondPredictionsHorizon(
    String selectedMonthYM, {
    String? currentMonthOverride,
  }) {
    final currentYM =
        (currentMonthOverride != null && currentMonthOverride.trim().isNotEmpty)
            ? currentMonthOverride.trim()
            : realCurrentMonthYM;
    final horizonEnd = predictionsHorizonEndMonth(baseMonthYM: currentYM);
    return selectedMonthYM.trim().compareTo(horizonEnd) > 0;
  }

  /// Resolve o mês inicial para a rotina de abatimento de previsões:
  /// Por padrão retorna sempre o mês atual real ([currentMonthOverride] ou `realCurrentMonthYM`).
  /// Caso [selectedMonthYM] seja maior que o horizonte `predMonths` e [useSelectedWhenBeyond]
  /// seja `true`, retorna [selectedMonthYM].
  String resolvePredictionsStartMonth({
    String? selectedMonthYM,
    String? currentMonthOverride,
    bool useSelectedWhenBeyond = false,
  }) {
    final currentYM =
        (currentMonthOverride != null && currentMonthOverride.trim().isNotEmpty)
            ? currentMonthOverride.trim()
            : realCurrentMonthYM;
    if (selectedMonthYM != null &&
        selectedMonthYM.trim().isNotEmpty &&
        useSelectedWhenBeyond &&
        isSelectedMonthBeyondPredictionsHorizon(
          selectedMonthYM,
          currentMonthOverride: currentYM,
        )) {
      return selectedMonthYM.trim();
    }
    return currentYM;
  }

  PredictionsAdjustResult adjustPredictions(
      [String? targetMonth, String? currentMonth]) {
    final startMonth = (targetMonth != null && targetMonth.trim().isNotEmpty)
        ? targetMonth.trim()
        : realCurrentMonthYM;
    final nowYM = (currentMonth != null && currentMonth.trim().isNotEmpty)
        ? currentMonth.trim()
        : realCurrentMonthYM;
    final invoiceMode = db.predMode == 'invoice';
    final count = db.predMonths > 0 ? db.predMonths : 3;
    final months = List.generate(count, (i) => addMonthsYM(startMonth, i));

    // Previsões de meses anteriores ao mês atual real que ainda tenham saldo em
    // aberto são zeradas (R$ 0,00): o mês já encerrou e o saldo não utilizado
    // não deve permanecer projetado no fluxo de caixa.
    final expiredItems = <String>[];
    final expiredDetails = <PredictionAdjustItem>[];
    for (final t in db.txs) {
      if (t.auto == true || t.amt == 0 || !isPredictionPayee(t.payee)) continue;
      if (t.date.length < 7 || t.date.substring(0, 7).compareTo(nowYM) >= 0) {
        continue;
      }
      final base = parseBaseFromMemo(t.memo) ?? t.amt.abs();
      final leftover = t.amt.abs();
      final accName = accById(t.acc)?.name ?? 'Conta';
      final cur = accById(t.acc)?.effectiveCurrency ?? baseCurrency;
      final catLabel =
          '${t.cat.isEmpty ? 'Sem categoria' : t.cat} • ${fmtMonth(t.date.substring(0, 7))}';
      t.memo = memoWithBaseTag(t.memo, base);
      t.amt = 0;
      expiredItems.add(
        '• ${t.payee} (${fmtDate(t.date)} • $accName • $catLabel):\n  Mês anterior encerrado: saldo em aberto de ${formatCurrency(leftover, cur)} zerado.',
      );
      expiredDetails.add(
        PredictionAdjustItem(
          payee: t.payee,
          date: t.date,
          accountName: accName,
          category: catLabel,
          baseCents: base,
          spentCents: base - leftover,
          remainingCents: 0,
          status: PredictionAdjustStatus.exhausted,
        ),
      );
    }

    // Grupos de abatimento: previsões + lançamentos que as abatem
    final groups = <({String cat, List<Transaction> preds, List<Transaction> spent, String label})>[];
    var allPredCount = 0;
    final cardCfgs = <String, CardConfig>{
      for (final a in db.accounts)
        if (a.card != null) a.id: a.card!,
    };

    for (final m in months) {
      final monthTxs =
          db.txs.where((t) => t.date.startsWith(m) && t.auto != true).toList();
      final predTxs =
          monthTxs.where((t) => isPredictionPayee(t.payee)).toList();
      allPredCount += predTxs.length;
      if (predTxs.isEmpty) continue;

      final predsByCategory = <String, List<Transaction>>{};
      for (final pt in predTxs) {
        predsByCategory.putIfAbsent(pt.cat, () => []).add(pt);
      }

      final monthLabel =
          (months.length > 1 && m != startMonth) ? ' • ${fmtMonth(m)}' : '';

      predsByCategory.forEach((cat, preds) {
        final List<Transaction> spent;
        if (invoiceMode) {
          // No modo por fatura: despesas bancárias com data do mês + compras de cartão cuja fatura vence no mês
          spent = db.txs.where((t) {
            if (t.auto == true || t.xfer != null) return false;
            if (!t.matchesCategoryPath(cat)) return false;
            if (isPredictionPayee(t.payee)) return false;
            final cfg = cardCfgs[t.acc];
            if (cfg != null) {
              return (t.ik ?? invKeyFor(cfg, t.date)) == m;
            } else {
              return t.date.startsWith(m);
            }
          }).toList();
        } else {
          // No modo por mês: todas as despesas com data do mês
          spent = monthTxs
              .where((t) =>
                  t.matchesCategoryPath(cat) &&
                  !isPredictionPayee(t.payee) &&
                  t.xfer == null)
              .toList();
        }
        groups.add((cat: cat, preds: preds, spent: spent, label: monthLabel));
      });
    }

    if (allPredCount == 0 && expiredDetails.isEmpty) {
      final periodLabel = months.length > 1
          ? '${fmtMonth(months.first)} a ${fmtMonth(months.last)}'
          : fmtMonth(startMonth);
      final res = PredictionsAdjustResult(
        title: 'Ajustar Previsões',
        message:
            'Nenhum lançamento com descrição iniciando por "Previsão" foi encontrado em $periodLabel.',
        hasExhausted: false,
        items: const [],
        month: startMonth,
        totalDeductedCents: 0,
      );
      lastPredictionsResult = res;
      _notify();
      return res;
    }

    final adjustedItems = <String>[];
    final exhaustedItems = <String>[...expiredItems];
    final unchangedItems = <String>[];
    final detailedItems = <PredictionAdjustItem>[...expiredDetails];
    int totalDeductedCents = 0;
    final idsToDelete = <String>{};

    for (final group in groups) {
      final cat = group.cat;
      final catPreds = group.preds;
      final otherTxs = group.spent;

      int netSpent = 0;
      for (final ot in otherTxs) {
        final catAmt = ot.amountForCategoryPath(cat);
        if (catAmt < 0) {
          netSpent += catAmt.abs();
        } else if (catAmt > 0) {
          netSpent -= catAmt;
        }
      }
      if (netSpent < 0) netSpent = 0;

      int remainingExpensesToAbate = netSpent;

      for (final pred in catPreds) {
        final idx = db.txs.indexWhere((t) => t.id == pred.id);
        if (idx == -1) continue;
        // Se a previsão já está com valor R$ 0,00 (zerada pela rotina ou manualmente
        // pelo usuário), não faz nenhum ajuste nem recalcula/restaura o saldo.
        if (db.txs[idx].amt == 0) {
          final zeroedBase = parseBaseFromMemo(pred.memo) ?? 0;
          final consumed = zeroedBase < remainingExpensesToAbate
              ? zeroedBase
              : remainingExpensesToAbate;
          remainingExpensesToAbate -= consumed;
          continue;
        }
        final base = parseBaseFromMemo(pred.memo) ?? pred.amt.abs();
        final deduction =
            base < remainingExpensesToAbate ? base : remainingExpensesToAbate;
        final newRemaining = base - deduction;
        remainingExpensesToAbate -= deduction;
        totalDeductedCents += deduction;

        final accName = accById(pred.acc)?.name ?? 'Conta';
        final catLabel =
            (cat.isEmpty ? 'Sem categoria' : cat) + group.label;

        if (newRemaining > 0) {
          final sign = pred.amt < 0 ? -1 : 1;
          final newSigned = sign * newRemaining;
          final newMemo = memoWithBaseTag(pred.memo, base);
          final wasChanged =
              (db.txs[idx].amt != newSigned || db.txs[idx].memo != newMemo);

          db.txs[idx].amt = newSigned;
          db.txs[idx].memo = newMemo;

          final predCur = accById(pred.acc)?.effectiveCurrency ?? baseCurrency;
          if (wasChanged) {
            adjustedItems.add(
              '• ${pred.payee} (${fmtDate(pred.date)} • $accName • $catLabel):\n  Ajustada para ${formatCurrency(newRemaining, predCur)} (Base original: ${formatCurrency(base, predCur)} − Gastos da categoria: ${formatCurrency(netSpent, predCur)})',
            );
            detailedItems.add(
              PredictionAdjustItem(
                payee: pred.payee,
                date: pred.date,
                accountName: accName,
                category: catLabel,
                baseCents: base,
                spentCents: netSpent,
                remainingCents: newRemaining,
                status: PredictionAdjustStatus.adjusted,
              ),
            );
          } else {
            unchangedItems.add(
              '• ${pred.payee} (${fmtDate(pred.date)} • $accName • $catLabel):\n  Mantida em ${formatCurrency(newRemaining, predCur)} (Base: ${formatCurrency(base, predCur)} − Gastos: ${formatCurrency(netSpent, predCur)})',
            );
            detailedItems.add(
              PredictionAdjustItem(
                payee: pred.payee,
                date: pred.date,
                accountName: accName,
                category: catLabel,
                baseCents: base,
                spentCents: netSpent,
                remainingCents: newRemaining,
                status: PredictionAdjustStatus.unchanged,
              ),
            );
          }
        } else {
          final predCur = accById(pred.acc)?.effectiveCurrency ?? baseCurrency;
          final idx = db.txs.indexWhere((t) => t.id == pred.id);
          if (idx != -1) {
            final sign = pred.amt < 0 ? -1 : 1;
            db.txs[idx].amt = sign * 0;
            db.txs[idx].memo = memoWithBaseTag(pred.memo, base);
          }
          exhaustedItems.add(
            '• ${pred.payee} (${fmtDate(pred.date)} • $accName • $catLabel):\n  Previsão esgotada (zerada)! Teto atingido (Base: ${formatCurrency(base, predCur)} atingida por ${formatCurrency(netSpent, predCur)} em gastos).',
          );
          detailedItems.add(
            PredictionAdjustItem(
              payee: pred.payee,
              date: pred.date,
              accountName: accName,
              category: catLabel,
              baseCents: base,
              spentCents: netSpent,
              remainingCents: 0,
              status: PredictionAdjustStatus.exhausted,
            ),
          );
        }
      }
    }

    if (idsToDelete.isNotEmpty) {
      db.txs.removeWhere((t) => idsToDelete.contains(t.id));
    }

    syncCards();
    markIndexesDirty();
    rebuildIndexes();
    save(immediate: true);

    final sections = <String>[];
    if (exhaustedItems.isNotEmpty) {
      sections.add(
        '⚠️ PREVISÕES ESGOTADAS (ZERADAS):\n${exhaustedItems.join("\n\n")}',
      );
    }
    if (adjustedItems.isNotEmpty) {
      sections.add('✓ PREVISÕES AJUSTADAS:\n${adjustedItems.join("\n\n")}');
    }
    if (unchangedItems.isNotEmpty &&
        adjustedItems.isEmpty &&
        exhaustedItems.isEmpty) {
      sections.add(
        'ℹ️ PREVISÕES JÁ ATUALIZADAS:\n${unchangedItems.join("\n\n")}',
      );
    }
    if (sections.isEmpty) {
      sections.add(
        'Todas as previsões do período já estão atualizadas ou zeradas (R\$ 0,00). Nenhum ajuste necessário.',
      );
    }

    final String title;
    if (exhaustedItems.isNotEmpty) {
      title = 'Ajuste de Previsões — Previsão Esgotada';
    } else if (adjustedItems.isNotEmpty) {
      title = 'Previsões Ajustadas com Sucesso';
    } else {
      title = 'Previsões em Dia';
    }

    final result = PredictionsAdjustResult(
      title: title,
      message: sections.join('\n\n'),
      hasExhausted: exhaustedItems.isNotEmpty,
      items: detailedItems,
      month: startMonth,
      totalDeductedCents: totalDeductedCents,
    );
    lastPredictionsResult = result;
    _notify();
    return result;
  }

  // MARK: - Due & Reconciliation Engine (Contas a Pagar & Receber)

  List<DueBillItem> dueBillItems(
      {int? withinDays, String? accountId, Set<String>? accountIds}) {
    final horizon = withinDays ?? reminderDaysAhead;
    final today = todayISO();
    final cardConfigs = <String, ({CardConfig cfg, Account acc})>{};
    for (final a in db.accounts) {
      if (a.type == kCardType && a.card != null) {
        cardConfigs[a.id] = (cfg: a.card!, acc: a);
      }
    }

    final items = <DueBillItem>[];

    for (final tx in db.txs) {
      if (tx.rec) continue;
      if (accountId != null && accountId.isNotEmpty && tx.acc != accountId) {
        continue;
      }
      if (accountIds != null &&
          accountIds.isNotEmpty &&
          !accountIds.contains(tx.acc)) {
        continue;
      }

      final String effectiveDueDate;
      final bool isOverdue;

      final cardInfo = cardConfigs[tx.acc];
      if (cardInfo != null) {
        final ik = tx.ik ?? invKeyFor(cardInfo.cfg, tx.date);
        final dueDate = cardInfo.acc.invoices?[ik]?.due ??
            invDates(cardInfo.cfg, ik).due;
        effectiveDueDate = dueDate;
        final isVigente = isVigenteInvoice(
          cardCfg: cardInfo.cfg,
          invoiceKey: ik,
          account: cardInfo.acc,
          today: today,
        );
        final cardDiff = daysBetween(today, effectiveDueDate);
        isOverdue = (cardDiff < 0) && isVigente;
      } else {
        effectiveDueDate = tx.date;
        final accDiff = daysBetween(today, effectiveDueDate);
        isOverdue = accDiff < 0;
      }

      final diff = daysBetween(today, effectiveDueDate);

      if (withinDays != null) {
        if (withinDays >= 0) {
          if (diff < 0) {
            // Na janela finita (ex: reminderDaysAhead), itens com data passada só entram se forem atrasados
            if (withinDays < 9000 && !isOverdue) {
              continue;
            }
          } else {
            if (diff > withinDays) continue;
          }
        }
      } else {
        if (diff < 0) {
          if (!isOverdue) continue;
        } else {
          if (diff > horizon) continue;
        }
      }

      final accName = accById(tx.acc)?.name ?? 'Conta';
      items.add(
        DueBillItem(
          tx: tx,
          accountName: accName,
          daysUntilDue: diff,
          isOverdue: isOverdue,
          effectiveDueDate: effectiveDueDate,
        ),
      );
    }

    items.sort((a, b) {
      if (a.daysUntilDue != b.daysUntilDue) {
        return a.daysUntilDue.compareTo(b.daysUntilDue);
      }
      final dc = a.effectiveDueDate.compareTo(b.effectiveDueDate);
      if (dc != 0) return dc;
      final dt = a.tx.date.compareTo(b.tx.date);
      if (dt != 0) return dt;
      return a.tx.payee.compareTo(b.tx.payee);
    });

    return items;
  }

  ({
    int totalCount,
    int payCount,
    int payTotal,
    int receiveCount,
    int receiveTotal,
    int netTotal,
    int overdueCount,
    int dueTodayCount,
    String currency,
  }) dueBillsSummary(
      {int? withinDays, String? accountId, Set<String>? accountIds}) {
    final filterSet = accountIds != null && accountIds.isNotEmpty
        ? accountIds
        : (accountId != null && accountId.isNotEmpty ? {accountId} : null);
    final targetCurrency = targetCurrencyForAccounts(filterSet);
    final items = dueBillItems(
        withinDays: withinDays, accountId: accountId, accountIds: accountIds);
    int payCount = 0;
    int payTotal = 0;
    int recCount = 0;
    int recTotal = 0;
    int overdueCount = 0;
    int dueTodayCount = 0;

    for (final item in items) {
      if (item.isOverdue) overdueCount++;
      if (item.isDueToday) dueTodayCount++;
      final convAbs = convertTxToCurrency(item.tx, targetCurrency).abs();
      if (item.isPayable) {
        payCount++;
        payTotal += convAbs;
      } else {
        recCount++;
        recTotal += convAbs;
      }
    }

    return (
      totalCount: items.length,
      payCount: payCount,
      payTotal: payTotal,
      receiveCount: recCount,
      receiveTotal: recTotal,
      netTotal: recTotal - payTotal,
      overdueCount: overdueCount,
      dueTodayCount: dueTodayCount,
      currency: targetCurrency,
    );
  }

  /// Despesas parceladas em aberto (não conciliadas), sem limite de antecedência.
  List<DueBillItem> installmentItems({Set<String>? accountIds}) {
    final today = todayISO();
    final items = <DueBillItem>[];
    for (final tx in db.txs) {
      if (tx.rec || tx.amt >= 0) continue;
      if (tx.pt == null || tx.pt! <= 1) continue;
      if (accountIds != null &&
          accountIds.isNotEmpty &&
          !accountIds.contains(tx.acc)) {
        continue;
      }
      final acc = accById(tx.acc);
      String target = tx.date;
      bool? overdue;
      if (acc != null && acc.type == kCardType && acc.card != null) {
        final ik = tx.ik ?? tx.inv ?? invKeyFor(acc.card!, tx.date);
        final info = acc.invoices?[ik];
        target = (info != null && info.due.isNotEmpty)
            ? info.due
            : invDates(acc.card!, ik).due;
        overdue = daysBetween(today, target) < 0 &&
            isVigenteInvoice(
              cardCfg: acc.card!,
              invoiceKey: ik,
              account: acc,
              today: today,
            );
      }
      items.add(DueBillItem(
        tx: tx,
        accountName: acc?.name ?? 'Conta',
        daysUntilDue: daysBetween(today, target),
        isOverdue: overdue,
        effectiveDueDate: target,
      ));
    }
    items.sort((a, b) {
      final dc = a.effectiveDueDate.compareTo(b.effectiveDueDate);
      return dc != 0 ? dc : a.tx.payee.compareTo(b.tx.payee);
    });
    return items;
  }

  /// CSV (`;`, BOM UTF-8, vírgula decimal) para itens de vencimento/parcelas.
  String dueBillsCSVString(List<DueBillItem> items) {
    String q(String v) => '"${v.replaceAll('"', '""')}"';
    const header =
        'Vencimento;Data da Compra;Conta;Moeda;Negócio;Favorecido;Categoria;Parcela;Valor;Situação;Moeda Padrão;Valor Moeda Padrão';
    final baseCur = baseCurrency;
    final rows = items.map((i) {
      final t = i.tx;
      final accObj = accById(t.acc);
      final accCur = accObj?.effectiveCurrency ?? 'BRL';
      final valor = (t.amt / 100.0).toStringAsFixed(2).replaceAll('.', ',');
      final baseCents = convertToBase(t.amt, accCur, txRateToBrl: t.rate);
      final baseValor =
          (baseCents / 100.0).toStringAsFixed(2).replaceAll('.', ',');
      final parcela = (t.pn != null && t.pt != null) ? '${t.pn}/${t.pt}' : '';
      return [
        fmtDate(i.effectiveDueDate),
        fmtDate(t.date),
        q(i.accountName),
        accCur,
        q(accObj?.business ?? ''),
        q(t.payee),
        q(t.cat),
        parcela,
        valor,
        i.statusDescription,
        baseCur,
        baseValor,
      ].join(';');
    }).join('\r\n');
    return '\uFEFF$header\r\n$rows';
  }

  int pendingCountForAccount(String accountId) {
    return dueBillItems(
      withinDays: reminderDaysAhead,
      accountId: accountId,
    ).length;
  }

  void reconcileAllDueBills(
      {int? withinDays, Set<String>? accountIds}) {
    final items =
        dueBillItems(withinDays: withinDays, accountIds: accountIds);
    if (items.isEmpty) return;
    final ids = items.map((i) => i.tx.id).toSet();
    for (int i = 0; i < db.txs.length; i++) {
      if (ids.contains(db.txs[i].id)) {
        db.txs[i].rec = true;
        final xfer = db.txs[i].xfer;
        if (xfer != null) {
          for (int j = 0; j < db.txs.length; j++) {
            if (db.txs[j].xfer == xfer) {
              db.txs[j].rec = true;
            }
          }
        }
      }
    }
    markIndexesDirty();
    save();
  }

  // MARK: - Predictions Management Helpers
  PredictionsSummaryReport getPredictionsReport(String targetMonth) {
    final invoiceMode = db.predMode == 'invoice';
    final monthTxs = db.txs.where((t) => t.date.startsWith(targetMonth) && t.auto != true).toList();
    final predTxs = monthTxs.where((t) => isPredictionPayee(t.payee)).toList();

    final cardCfgs = <String, CardConfig>{};
    for (final a in db.accounts) {
      if (a.card != null) {
        cardCfgs[a.id] = a.card!;
      }
    }

    final predsByCategory = <String, List<Transaction>>{};
    for (final pt in predTxs) {
      predsByCategory.putIfAbsent(pt.cat, () => []).add(pt);
    }

    final groups = <PredictionCategoryGroup>[];
    final allPredItems = <PredictionItemDetail>[];

    var grandBase = 0;
    var grandCurrent = 0;
    var grandSpent = 0;
    var grandDeducted = 0;
    var grandCategoriesRemaining = 0;
    var grandOverrun = 0;
    var overrunCount = 0;

    final sortedCategories = predsByCategory.keys.toList()..sort();

    for (final cat in sortedCategories) {
      final preds = predsByCategory[cat]!;
      List<Transaction> spentTxs;
      if (invoiceMode) {
        spentTxs = db.txs.where((t) {
          if (t.auto == true ||
              !t.matchesCategoryPath(cat) ||
              isPredictionPayee(t.payee) ||
              t.xfer != null) {
            return false;
          }
          final cfg = cardCfgs[t.acc];
          if (cfg != null) {
            return (t.ik ?? invKeyFor(cfg, t.date)) == targetMonth;
          } else {
            return t.date.startsWith(targetMonth);
          }
        }).toList();
      } else {
        spentTxs = monthTxs
            .where((t) =>
                t.matchesCategoryPath(cat) &&
                !isPredictionPayee(t.payee) &&
                t.xfer == null)
            .toList();
      }

      var netSpentInBase = 0;
      for (final ot in spentTxs) {
        final rawCatAmt = ot.isSplit ? ot.amountForCategoryPath(cat) : ot.amt;
        final convAmt = ot.isSplit
            ? convertToBase(
                rawCatAmt,
                accById(ot.acc)?.effectiveCurrency ?? 'BRL',
                txRateToBrl: ot.rate,
              )
            : convertTxToCurrency(ot, baseCurrency);
        if (convAmt < 0) {
          netSpentInBase += convAmt.abs();
        } else if (convAmt > 0) {
          netSpentInBase -= convAmt;
        }
      }
      if (netSpentInBase < 0) netSpentInBase = 0;

      var catBase = 0;
      var catCurrent = 0;
      final itemDetails = <PredictionItemDetail>[];

      for (final p in preds) {
        final pAcc = accById(p.acc);
        final pCur = pAcc?.effectiveCurrency ?? 'BRL';
        final base = parseBaseFromMemo(p.memo) ?? p.amt.abs();
        final current = p.amt.abs();
        final deducted = (base - current) > 0 ? (base - current) : 0;
        final isExhausted = current == 0;

        catBase += base;
        catCurrent += current;

        final item = PredictionItemDetail(
          tx: p,
          accountName: pAcc?.name ?? 'Conta',
          accountCurrency: pCur,
          baseCents: base,
          currentCents: current,
          deductedCents: deducted,
          isExhausted: isExhausted,
        );
        itemDetails.add(item);
        allPredItems.add(item);
      }

      final catDeducted = catBase < netSpentInBase ? catBase : netSpentInBase;
      final catRemaining = (catBase - netSpentInBase) > 0 ? (catBase - netSpentInBase) : 0;
      final catOverrun = netSpentInBase > catBase ? netSpentInBase - catBase : 0;
      final pct = catBase > 0 ? (netSpentInBase / catBase).clamp(0.0, 1.0) : 0.0;

      grandBase += catBase;
      grandCurrent += catCurrent;
      grandSpent += netSpentInBase;
      grandDeducted += catDeducted;
      grandCategoriesRemaining += catRemaining;
      grandOverrun += catOverrun;
      if (catOverrun > 0) overrunCount++;

      groups.add(PredictionCategoryGroup(
        category: cat,
        totalBaseCents: catBase,
        totalCurrentCents: catCurrent,
        totalSpentCents: netSpentInBase,
        totalDeductedCents: catDeducted,
        remainingCents: catRemaining,
        percentSpent: pct,
        predictions: itemDetails,
        spentTransactions: spentTxs,
      ));
    }

    final globalRemaining = grandBase - grandSpent;

    return PredictionsSummaryReport(
      periodLabel: fmtMonth(targetMonth),
      totalPlannedBaseCents: grandBase,
      totalCurrentCents: grandCurrent,
      totalSpentCents: grandSpent,
      totalDeductedCents: grandDeducted,
      totalRemainingCents: grandCategoriesRemaining,
      totalOverrunCents: grandOverrun,
      overrunCategoriesCount: overrunCount,
      globalRemainingCents: globalRemaining,
      groups: groups,
      allPredictions: allPredItems,
    );
  }

  void restorePredictionBase(String txId) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final tx = db.txs[idx];
    final base = parseBaseFromMemo(tx.memo);
    if (base == null) return;
    final sign = tx.amt <= 0 ? -1 : 1;
    tx.amt = sign * base;
    save();
  }
}
