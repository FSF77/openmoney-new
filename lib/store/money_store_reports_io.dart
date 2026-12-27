part of 'money_store.dart';

extension MoneyStoreReportsIo on MoneyStore {
  // MARK: - Monthly Report Builder

  MonthlyReportData buildMonthlyReport(
    String monthYM, {
    Set<String>? accountFilterIds,
    bool isAnnual = false,
    CashFlowStatusFilter statusFilter = CashFlowStatusFilter.all,
    String? tagFilter,
  }) {
    String reportCurrency = baseCurrency;
    if (accountFilterIds != null && accountFilterIds.isNotEmpty) {
      final filteredCurrencies = db.accounts
          .where((a) => accountFilterIds.contains(a.id))
          .map((a) => a.effectiveCurrency)
          .toSet();
      if (filteredCurrencies.length == 1) {
        reportCurrency = filteredCurrencies.first;
      }
    }

    int convertToReport(Transaction t, int rawCents) {
      final fromCur = accById(t.acc)?.effectiveCurrency ?? 'BRL';
      if (fromCur == reportCurrency) return rawCents;
      if (t.rate != null && t.rate! > 0) {
        final toBrl = reportCurrency == 'BRL' ? 1.0 : rateToBrl(reportCurrency);
        if (toBrl > 0) {
          return (rawCents * (t.rate! / toBrl)).round();
        }
      }
      return convertCents(
        rawCents,
        fromCurrency: fromCur,
        toCurrency: reportCurrency,
        rates: db.rates,
      );
    }

    final rawTxs = isAnnual
        ? db.txs.where((t) => t.date.startsWith('${monthYM.substring(0, 4)}-')).toList()
        : monthTransactions(monthYM);
    final txs = rawTxs.where((tx) {
      if (accountFilterIds != null &&
          accountFilterIds.isNotEmpty &&
          !accountFilterIds.contains(tx.acc)) {
        return false;
      }
      if (tx.xfer != null || tx.peer != null) return false;
      if (!tx.isSplit && !isCategoryIncludedInReports(tx.cat)) return false;
      switch (statusFilter) {
        case CashFlowStatusFilter.all:
          break;
        case CashFlowStatusFilter.reconciledOnly:
          if (!tx.rec) return false;
          break;
        case CashFlowStatusFilter.pendingOnly:
          if (tx.rec) return false;
          break;
      }
      if (tagFilter != null && tagFilter.isNotEmpty && tagFilter != 'all') {
        final txTags = tx.tags ?? const <String>[];
        if (tagFilter == '__untagged__') {
          if (txTags.isNotEmpty) return false;
        } else {
          final normTag = tagFilter.trim().toLowerCase();
          if (!txTags.any((t) => t.trim().toLowerCase() == normTag)) {
            return false;
          }
        }
      }
      return true;
    }).toList();

    ({List<CategoryGroupStat> groups, int grandTotal}) buildSection(
        bool positive) {
      final map = <String, ({int total, Map<String, int> subs})>{};
      int grand = 0;

      for (final t in txs) {
        for (final s in t.effectiveSplits) {
          if (!isCategoryIncludedInReports(s.cat)) continue;
          if (positive ? s.amt <= 0 : s.amt >= 0) continue;
          final v = convertToReport(t, s.amt.abs());
          grand += v;
          final parts =
              s.cat.isEmpty ? ['Sem categoria'] : s.cat.split(kCategorySep);
          final top = parts[0];
          final prev = map[top] ?? (total: 0, subs: <String, int>{});
          final newTotal = prev.total + v;
          final subs = Map<String, int>.from(prev.subs);
          if (parts.length > 1) {
            final sub = parts[1];
            subs[sub] = (subs[sub] ?? 0) + v;
          }
          map[top] = (total: newTotal, subs: subs);
        }
      }

      final groups = map.entries.map((entry) {
        final key = entry.key;
        final val = entry.value;
        final topPct =
            grand > 0 ? ((val.total / grand) * 100.0).round() : 0;
        final subs = val.subs.entries.map((s) {
          final subPct =
              val.total > 0 ? ((s.value / val.total) * 100.0).round() : 0;
          return SubCategoryStat(
            name: s.key,
            amount: s.value,
            percentage: subPct,
          );
        }).toList()
          ..sort((a, b) => b.amount.compareTo(a.amount));

        return CategoryGroupStat(
          name: key,
          total: val.total,
          percentage: topPct,
          subs: subs,
        );
      }).toList()
        ..sort((a, b) => b.total.compareTo(a.total));

      return (groups: groups, grandTotal: grand);
    }

    final inc = buildSection(true);
    final exp = buildSection(false);
    final net = inc.grandTotal - exp.grandTotal;
    final rate = inc.grandTotal > 0
        ? ((net / inc.grandTotal) * 100.0).round()
        : 0;

    int incInBase = 0;
    int expInBase = 0;
    if (reportCurrency == baseCurrency) {
      incInBase = inc.grandTotal;
      expInBase = exp.grandTotal;
    } else {
      for (final t in txs) {
        final fromCur = accById(t.acc)?.effectiveCurrency ?? 'BRL';
        for (final s in t.effectiveSplits) {
          if (!isCategoryIncludedInReports(s.cat)) continue;
          final conv = convertToBase(s.amt.abs(), fromCur, txRateToBrl: t.rate);
          if (s.amt > 0) {
            incInBase += conv;
          } else if (s.amt < 0) {
            expInBase += conv;
          }
        }
      }
    }

    return MonthlyReportData(
      monthYM: monthYM,
      incomeGroups: inc.groups,
      expenseGroups: exp.groups,
      totalIncome: inc.grandTotal,
      totalExpense: exp.grandTotal,
      netTotal: net,
      savingsRate: rate,
      currency: reportCurrency,
      totalIncomeInBase: incInBase,
      totalExpenseInBase: expInBase,
      netTotalInBase: incInBase - expInBase,
    );
  }

  // MARK: - Importers & Exporters Integration

  ImportSummary importCSVBytes(
    Uint8List bytes, {
    String? targetAccountId,
    bool allowDuplicates = false,
  }) {
    final content = readTextBytesWithEncoding(bytes);
    final result = CSVImporter.parse(
      content: content,
      targetAccountId: targetAccountId,
      existingAccounts: db.accounts,
      existingCats: db.cats,
      existingTxs: db.txs,
      allowDuplicates: allowDuplicates,
      baseCurrency: baseCurrency,
      rates: db.rates,
    );

    for (final acc in result.newAccounts) {
      if (!db.accounts.any((a) => a.id == acc.id || cmpPt(a.name, acc.name) == 0)) {
        db.accounts.add(acc);
      }
    }
    for (final cat in result.newCats) {
      if (!db.cats.any((c) => c.path == cat.path)) {
        db.cats.add(cat);
      }
    }
    db.cats.sort(byCatSort);
    db.txs.addAll(result.newTxs);
    migrate();
    syncRecs();
    syncCards(settleCardInvoices: true);
    rebuildIndexes();
    save(immediate: true);

    final summary = ImportSummary(
      title: 'Importação CSV Concluída',
      importedCount: result.newTxs.length,
      skippedCount: result.skippedCount,
      newCategoriesCount: result.newCats.length,
      newAccountsCount: result.newAccounts.length,
    );
    lastImportSummary = summary;
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.importBatch,
      entity: AuditEntity.transaction,
      summary: 'Importação CSV: ${result.newTxs.length} lançamentos adicionados, '
          '${result.skippedCount} duplicados ignorados',
    );
    _notify();
    return summary;
  }

  ImportSummary importQIFBytes(
    Uint8List bytes, {
    String? targetAccountId,
  }) {
    final content = readTextBytesWithEncoding(bytes);
    final result = QIFImporter.parse(
      content: content,
      targetAccountId: targetAccountId,
      existingAccounts: db.accounts,
      existingCats: db.cats,
      existingTxs: db.txs,
    );

    for (final acc in result.newAccounts) {
      if (!db.accounts.any((a) => a.id == acc.id)) {
        db.accounts.add(acc);
      }
    }
    for (final cat in result.newCats) {
      if (!db.cats.any((c) => c.path == cat.path)) {
        db.cats.add(cat);
      }
    }
    db.cats.sort(byCatSort);
    db.txs.addAll(result.newTxs);
    migrate();
    syncRecs();
    syncCards(settleCardInvoices: true);
    rebuildIndexes();
    save(immediate: true);

    final summary = ImportSummary(
      title: 'Importação QIF Concluída',
      importedCount: result.newTxs.length,
      skippedCount: result.skippedCount,
      newCategoriesCount: result.newCats.length,
      newAccountsCount: result.newAccounts.length,
    );
    lastImportSummary = summary;
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.importBatch,
      entity: AuditEntity.transaction,
      summary: 'Importação QIF: ${result.newTxs.length} lançamentos adicionados, '
          '${result.skippedCount} ignorados',
    );
    _notify();
    return summary;
  }

  ImportSummary applyOfxReconciliation({
    required OfxStatement statement,
    required String targetAccountId,
    String? targetInvoiceKey,
    required List<OfxReconcileDraftItem> drafts,
    bool rememberAccountMapping = true,
    bool includeBalanceAdjustment = false,
    int adjustmentCents = 0,
    String? adjustmentDate,
    String adjustmentCategory = 'Outros',
  }) {
    final targetAccIdx = db.accounts.indexWhere((a) => a.id == targetAccountId);
    final targetAcc = targetAccIdx != -1 ? db.accounts[targetAccIdx] : null;
    final isCard = targetAcc?.type == kCardType && targetAcc?.card != null;
    final accCur = targetAcc?.effectiveCurrency ?? 'BRL';

    if (rememberAccountMapping && targetAccIdx != -1) {
      final acc = db.accounts[targetAccIdx];
      final aliasKey = statement.ofxAccountAliasKey.trim();
      if (aliasKey.isNotEmpty) {
        final normAlias = removeDiacritics(aliasKey).toLowerCase();
        final aliases = List<String>.from(acc.walletAliases ?? []);
        if (!aliases.any((a) => removeDiacritics(a.trim()).toLowerCase() == normAlias)) {
          aliases.add(aliasKey);
          acc.walletAliases = aliases;
        }
        // Remove de outras contas caso existisse
        for (int i = 0; i < db.accounts.length; i++) {
          if (i == targetAccIdx) continue;
          final otherAliases = db.accounts[i].walletAliases;
          if (otherAliases != null && otherAliases.isNotEmpty) {
            otherAliases.removeWhere((a) => removeDiacritics(a.trim()).toLowerCase() == normAlias);
            if (otherAliases.isEmpty) db.accounts[i].walletAliases = null;
          }
        }
      }
      if (!statement.isCreditCard) {
        if ((acc.bankCode == null || acc.bankCode!.trim().isEmpty) &&
            statement.effectiveBankCode.isNotEmpty) {
          acc.bankCode = statement.effectiveBankCode.padLeft(3, '0');
        }
        if ((acc.agency == null || acc.agency!.trim().isEmpty) &&
            statement.branchId.trim().isNotEmpty) {
          acc.agency = statement.branchId.trim();
        }
        if ((acc.accountNumber == null || acc.accountNumber!.trim().isEmpty) &&
            statement.accountId.trim().isNotEmpty) {
          acc.accountNumber = statement.accountId.trim();
        }
      }
    }

    int newlyReconciledCount = 0;
    int linkedAlreadyRecCount = 0;
    int createdCount = 0;
    int ignoredCount = 0;

    final txById = <String, Transaction>{
      for (final tx in db.txs) tx.id: tx,
    };

    for (final draft in drafts) {
      if (draft.action == OfxReconcileAction.ignore) {
        ignoredCount++;
        continue;
      }

      if (draft.action == OfxReconcileAction.reconcileExisting) {
        final tx = draft.matchedTxId != null ? txById[draft.matchedTxId!] : null;
        if (tx == null) {
          ignoredCount++;
          continue;
        }

        final wasPending = !tx.rec;
        tx.rec = true;
        tx.fitid = draft.raw.compositeFitId;

        if (tx.xfer != null && tx.xfer!.isNotEmpty) {
          for (final peerTx in db.txs) {
            if (peerTx.xfer == tx.xfer && peerTx.id != tx.id) {
              peerTx.rec = true;
            }
          }
        }

        if (draft.updateDateOnMatch) {
          if (tx.auto == true && tx.card != null && tx.inv != null) {
            final cardIdx = db.accounts.indexWhere((a) => a.id == tx.card);
            if (cardIdx != -1) {
              final cardAcc = db.accounts[cardIdx];
              cardAcc.invoices ??= {};
              final existingInv = cardAcc.invoices![tx.inv!];
              if (existingInv != null) {
                existingInv.due = draft.date;
                existingInv.manual = true;
              } else if (cardAcc.card != null) {
                final d = invDates(cardAcc.card!, tx.inv!);
                cardAcc.invoices![tx.inv!] = InvoiceInfo(
                  close: d.close,
                  due: draft.date,
                  pay: cardAcc.card!.pay,
                  manual: true,
                );
              }
            }
            tx.date = draft.date;
            if (tx.xfer != null && tx.xfer!.isNotEmpty) {
              for (final peerTx in db.txs) {
                if (peerTx.xfer == tx.xfer && peerTx.id != tx.id) {
                  peerTx.date = draft.date;
                }
              }
            }
          } else {
            tx.date = draft.date;
            if (tx.xfer != null && tx.xfer!.isNotEmpty) {
              for (final peerTx in db.txs) {
                if (peerTx.xfer == tx.xfer && peerTx.id != tx.id) {
                  peerTx.date = draft.date;
                }
              }
            }
          }
        }

        if (draft.updateAmountOnMatch &&
            tx.auto != true &&
            tx.amt != draft.effectiveAmountCents) {
          tx.amt = draft.effectiveAmountCents;
          if (tx.xfer != null && tx.xfer!.isNotEmpty) {
            for (final peerTx in db.txs) {
              if (peerTx.xfer == tx.xfer && peerTx.id != tx.id) {
                final peerCur = accById(peerTx.acc)?.effectiveCurrency ?? 'BRL';
                if (peerCur == accCur) {
                  peerTx.amt = -draft.effectiveAmountCents;
                }
              }
            }
          }
        }

        if (wasPending) {
          newlyReconciledCount++;
        } else {
          linkedAlreadyRecCount++;
        }
        continue;
      }

      // Ação: createNew
      final signedAmt = draft.effectiveAmountCents;
      if (signedAmt == 0) {
        ignoredCount++;
        continue;
      }

      final cleanPayee = draft.payee.trim().isEmpty
          ? (draft.raw.cleanPayee.isEmpty ? 'Lançamento OFX' : draft.raw.cleanPayee)
          : draft.payee.trim();
      final cleanMemo = draft.memo.trim();
      final normalizedTags = MoneyStore.normalizeTagList(draft.tags);
      if (normalizedTags.isNotEmpty) {
        _registerTagsInCatalog(normalizedTags);
      }
      final txTags = normalizedTags.isEmpty ? null : normalizedTags;

      final isXfer = draft.categorySelection.startsWith('xfer:');
      final peerId = isXfer ? draft.categorySelection.substring(5) : null;
      final peerAcc = accById(peerId);
      final peerCurrency = peerAcc?.effectiveCurrency ?? 'BRL';

      String? resolvedIk;
      if (isCard) {
        resolvedIk = (targetInvoiceKey != null && targetInvoiceKey.isNotEmpty)
            ? targetInvoiceKey
            : invKeyFor(targetAcc!.card!, draft.date);
      }

      final resolvedRate = accCur != 'BRL'
          ? resolveDefaultRateToBrl(targetAccountId, draft.date)
          : null;

      if (isXfer && peerId != null && peerAcc != null) {
        final xid = uid();
        final int peerAmt;
        double? curRate = resolvedRate;
        double? peerRate =
            peerCurrency != 'BRL' ? resolveDefaultRateToBrl(peerId, draft.date) : null;

        if (accCur == peerCurrency) {
          peerAmt = -signedAmt;
          peerRate = curRate;
        } else {
          peerAmt = -convertCents(
            signedAmt,
            fromCurrency: accCur,
            toCurrency: peerCurrency,
            rates: db.rates,
          );
          if (accCur == 'BRL' && peerCurrency != 'BRL' && peerAmt != 0) {
            peerRate = signedAmt.abs() / peerAmt.abs();
            curRate = null;
          } else if (accCur != 'BRL' && peerCurrency == 'BRL' && signedAmt != 0) {
            curRate = peerAmt.abs() / signedAmt.abs();
            peerRate = null;
          }
        }

        final peerIsCard = peerAcc.type == kCardType && peerAcc.card != null;
        final peerIk = peerIsCard ? invKeyFor(peerAcc.card!, draft.date) : null;

        db.txs.add(
          Transaction(
            id: uid(),
            acc: targetAccountId,
            peer: peerId,
            date: draft.date,
            payee: cleanPayee,
            cat: 'Transferência: ${peerAcc.name}',
            memo: cleanMemo,
            amt: signedAmt,
            rec: true,
            xfer: xid,
            ik: resolvedIk,
            rate: curRate,
            tags: txTags == null ? null : List<String>.from(txTags),
            fitid: draft.raw.compositeFitId,
          ),
        );
        db.txs.add(
          Transaction(
            id: uid(),
            acc: peerId,
            peer: targetAccountId,
            date: draft.date,
            payee: cleanPayee,
            cat: 'Transferência: ${targetAcc?.name ?? ""}',
            memo: cleanMemo,
            amt: peerAmt,
            rec: true,
            xfer: xid,
            ik: peerIk,
            rate: peerRate,
            tags: txTags == null ? null : List<String>.from(txTags),
          ),
        );
        createdCount++;
      } else if (isCard &&
          draft.canProjectInstallments &&
          draft.projectFutureInstallments) {
        final pn = draft.raw.installmentCurrent!;
        final pt = draft.raw.installmentTotal!;
        final planId = uid();
        final basePayee = cleanPayee
            .replaceAll(
              RegExp(r'(?:\s*-\s*)?(?:parcela|parc\.?)\s*\d{1,2}\s*/\s*\d{1,2}', caseSensitive: false),
              '',
            )
            .replaceAll(RegExp(r'\s*\(\d{1,2}/\d{1,2}\)$'), '')
            .trim();
        final labelBase = basePayee.isEmpty ? cleanPayee : basePayee;
        final baseIk = resolvedIk ?? invKeyFor(targetAcc!.card!, draft.date);

        for (int k = pn; k <= pt; k++) {
          final offset = k - pn;
          final d = offset == 0 ? draft.date : addMonthsDate(draft.date, offset);
          final ik = offset == 0 ? baseIk : addMonthsYM(baseIk, offset);
          final isCurrent = k == pn;
          _registerPayeeInCatalog(labelBase);
          db.txs.add(
            Transaction(
              id: uid(),
              acc: targetAccountId,
              date: d,
              payee: labelBase,
              cat: draft.categorySelection.isEmpty ? 'Outros' : draft.categorySelection,
              memo: cleanMemo,
              amt: signedAmt,
              rec: isCurrent,
              ik: ik,
              plan: planId,
              pn: k,
              pt: pt,
              rate: isCurrent ? resolvedRate : null,
              tags: txTags == null ? null : List<String>.from(txTags),
              fitid: isCurrent ? draft.raw.compositeFitId : null,
            ),
          );
        }
        createdCount++;
      } else {
        db.txs.add(
          Transaction(
            id: uid(),
            acc: targetAccountId,
            date: draft.date,
            payee: cleanPayee,
            cat: draft.categorySelection.isEmpty ? 'Outros' : draft.categorySelection,
            memo: cleanMemo,
            amt: signedAmt,
            rec: true,
            ik: resolvedIk,
            rate: resolvedRate,
            tags: txTags == null ? null : List<String>.from(txTags),
            fitid: draft.raw.compositeFitId,
          ),
        );
        createdCount++;
      }
    }

    if (includeBalanceAdjustment && adjustmentCents != 0) {
      final refDate = (adjustmentDate != null && adjustmentDate.isNotEmpty)
          ? adjustmentDate
          : (statement.ledgerBalanceDate ??
              (statement.endDate.isNotEmpty ? statement.endDate : todayISO()));
      final adjCat = adjustmentCategory.trim().isNotEmpty
          ? adjustmentCategory.trim()
          : (adjustmentCents < 0 ? 'Outros' : 'Outras Rendas');
      final adjIk = isCard
          ? ((targetInvoiceKey != null && targetInvoiceKey.isNotEmpty)
              ? targetInvoiceKey
              : invKeyFor(targetAcc!.card!, refDate))
          : null;
      db.txs.add(
        Transaction(
          id: uid(),
          acc: targetAccountId,
          date: refDate,
          payee: 'Ajuste de Conciliação Bancária',
          cat: adjCat,
          memo: 'Ajuste automático para convergir com saldo OFX',
          amt: adjustmentCents,
          rec: true,
          ik: adjIk,
          rate: accCur != 'BRL' ? resolveDefaultRateToBrl(targetAccountId, refDate) : null,
        ),
      );
      createdCount++;
    }

    if (isCard && targetInvoiceKey != null && targetInvoiceKey.isNotEmpty) {
      _month = targetInvoiceKey;
    } else if (statement.endDate.length >= 7) {
      _month = statement.endDate.substring(0, 7);
    }

    migrate();
    syncRecs();
    syncCards(settleCardInvoices: true);
    markIndexesDirty();
    rebuildIndexes();
    save(immediate: true);

    final msgLines = <String>[
      if (newlyReconciledCount > 0)
        '✓ $newlyReconciledCount lançamento(s) pendente(s) conciliado(s).',
      if (createdCount > 0)
        '✓ $createdCount novo(s) lançamento(s) importado(s) como conciliado(s).',
      if (linkedAlreadyRecCount > 0)
        '• $linkedAlreadyRecCount lançamento(s) já conciliado(s) receberam vínculo FITID.',
      if (ignoredCount > 0)
        '• $ignoredCount item(ns) ignorado(s) ou já conciliado(s) anteriormente.',
    ];
    if (msgLines.isEmpty) {
      msgLines.add('Nenhuma alteração aplicada.');
    }

    final summary = ImportSummary(
      title: 'Conciliação OFX Concluída',
      importedCount: newlyReconciledCount + createdCount,
      skippedCount: ignoredCount,
      customMessage: msgLines.join('\n'),
    );
    lastImportSummary = summary;

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.importBatch,
      entity: AuditEntity.transaction,
      summary:
          'Conciliação OFX em ${targetAcc?.name ?? targetAccountId}: $newlyReconciledCount conciliados, $createdCount novos, $linkedAlreadyRecCount vínculos FITID, $ignoredCount ignorados',
    );

    _notify();
    return summary;
  }

  ImportSummary importCategoriesCSVBytes(Uint8List bytes) {
    final content = readTextBytesWithEncoding(bytes);
    final result = CategoryCSVImporter.parse(
      content: content,
      existingCats: db.cats,
    );
    for (final cat in result.newCats) {
      if (!db.cats.any((c) => c.path.toLowerCase() == cat.path.toLowerCase())) {
        db.cats.add(cat);
      }
    }
    db.cats.sort(byCatSort);
    rebuildIndexes();
    save(immediate: true);

    final summary = ImportSummary(
      title: 'Importação de Categorias Concluída',
      importedCount: result.newCats.length,
      skippedCount: result.skippedCount,
      newCategoriesCount: result.newCats.length,
      newAccountsCount: 0,
    );
    lastImportSummary = summary;
    _notify();
    return summary;
  }

  ImportSummary importAccountsCSVBytes(Uint8List bytes) {
    final content = readTextBytesWithEncoding(bytes);
    final result = AccountCSVImporter.parse(
      content: content,
      existingAccounts: db.accounts,
    );
    for (final acc in result.newAccounts) {
      db.accounts.add(acc);
    }
    for (final updated in result.updatedAccounts) {
      final idx = db.accounts.indexWhere((a) => a.id == updated.id);
      if (idx != -1) {
        db.accounts[idx] = updated;
      }
    }
    rebuildIndexes();
    save(immediate: true);

    final summary = ImportSummary(
      title: 'Importação de Contas Concluída',
      importedCount: result.newAccounts.length + result.updatedAccounts.length,
      skippedCount: result.skippedCount,
      newCategoriesCount: 0,
      newAccountsCount: result.newAccounts.length,
    );
    lastImportSummary = summary;
    _notify();
    return summary;
  }

  MobileInboxImportResult importMobileInboxBytes(Uint8List bytes) {
    final result = MobileInboxImporter.parse(
      bytes: bytes,
      existingAccounts: db.accounts,
      existingCats: db.cats,
      existingTxs: db.txs,
    );

    for (final cat in result.newCats) {
      if (!db.cats.any((c) => c.path.toLowerCase() == cat.path.toLowerCase())) {
        db.cats.add(cat);
      }
    }
    if (result.newCats.isNotEmpty) {
      db.cats.sort(byCatSort);
    }

    db.txs.addAll(result.newTxs);
    migrate();
    syncRecs();
    syncCards(settleCardInvoices: true);
    rebuildIndexes();
    save(immediate: true);

    final reviewItems = <MobileInboxImportItem>[];
    for (final tx in result.newTxs) {
      final accObj = accById(tx.acc);
      final accName = accObj?.name ?? 'Conta';
      final accCur = accObj?.effectiveCurrency ?? 'BRL';
      reviewItems.add(
        MobileInboxImportItem(
          txId: tx.id,
          accountName: accName,
          currency: accCur,
          date: tx.date,
          payee: tx.payee,
          cat: tx.cat,
          memo: tx.memo,
          amt: tx.amt,
          rec: tx.rec,
        ),
      );
    }

    final sheetResult = MobileInboxImportResult(
      items: reviewItems,
      skippedCount: result.skippedCount,
      newCatsCount: result.newCats.length,
      source: 'OpenMoney Coletor Mobile',
    );

    lastImportSummary = ImportSummary(
      title: 'Lançamentos do Celular Importados',
      importedCount: result.newTxs.length,
      skippedCount: result.skippedCount,
      newCategoriesCount: result.newCats.length,
      newAccountsCount: 0,
      details: 'Origem: OpenMoney Coletor Mobile',
    );
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.importBatch,
      entity: AuditEntity.transaction,
      summary: 'Importação Celular: ${result.newTxs.length} lançamentos adicionados, '
          '${result.skippedCount} duplicados ignorados',
    );
    _notify();
    return sheetResult;
  }

  String exportCSVString({
    String? accountFilterId,
    String? startDate,
    String? endDate,
  }) {
    return CSVExporter.generateCSV(
      transactions: db.txs,
      accounts: db.accounts,
      baseCurrency: baseCurrency,
      rates: db.rates,
      allTransactionsForPairs: db.txs,
      accountFilterId: accountFilterId,
      startDate: startDate,
      endDate: endDate,
    );
  }

  int countTransactionsForExport({
    String? accountFilterId,
    String? startDate,
    String? endDate,
  }) {
    var list = (accountFilterId != null && accountFilterId.isNotEmpty)
        ? db.txs.where((t) => t.acc == accountFilterId)
        : db.txs;
    if (startDate != null && startDate.isNotEmpty) {
      list = list.where((t) => t.date.compareTo(startDate) >= 0);
    }
    if (endDate != null && endDate.isNotEmpty) {
      list = list.where((t) => t.date.compareTo(endDate) <= 0);
    }
    return list.length;
  }

  String exportCategoriesCSVString() {
    return CategoryCSVExporter.generateCSV(db.cats);
  }

  String exportAccountsCSVString() {
    return AccountCSVExporter.generateCSV(db.accounts);
  }

  String exportCashFlowCSVString(CashFlowMatrix matrix) {
    return CashFlowEngine.generateCSV(matrix);
  }

  // MARK: - Navigation & Global Search

  void navigateToTransaction(Transaction tx) {
    selectedAccountId = tx.acc;
    activeModule = NavModule.account;
    final acc = accById(tx.acc);
    final isCard = acc?.type == kCardType && acc?.card != null;
    if (isCard && tx.ik != null && tx.ik!.isNotEmpty) {
      _month = tx.ik!;
    } else {
      _month = tx.date.length >= 7 ? tx.date.substring(0, 7) : _month;
    }
    highlightedTxId = tx.id;
    rebuildPredictedBalances();
    _notify();

    Future.delayed(const Duration(seconds: 4), () {
      if (highlightedTxId == tx.id) {
        highlightedTxId = null;
        _notify();
      }
    });
  }

  List<int> allYearsInDatabase() {
    final currentY = int.tryParse(todayISO().substring(0, 4)) ?? 2026;
    final years = <int>{currentY - 1, currentY, currentY + 1};
    for (final tx in db.txs) {
      if (tx.date.length >= 4) {
        final y = int.tryParse(tx.date.substring(0, 4));
        if (y != null) years.add(y);
      }
    }
    return years.toList()..sort();
  }

  String targetCurrencyForAccounts(Set<String>? accountIds) {
    if (accountIds != null && accountIds.isNotEmpty) {
      final currencies = db.accounts
          .where((a) => accountIds.contains(a.id))
          .map((a) => a.effectiveCurrency)
          .toSet();
      if (currencies.length == 1) return currencies.first;
    }
    return baseCurrency;
  }

  int convertTxToCurrency(Transaction tx, String targetCurrency,
      {int? overrideAbsCents}) {
    final raw = overrideAbsCents ?? tx.amt;
    final fromCur = accById(tx.acc)?.effectiveCurrency ?? 'BRL';
    if (fromCur == targetCurrency) return raw;
    if (tx.rate != null && tx.rate! > 0) {
      final toBrl = exchangeRateBetween(
        fromCurrency: targetCurrency,
        toCurrency: 'BRL',
        rates: db.rates,
      );
      if (toBrl > 0) {
        return (raw * (tx.rate! / toBrl)).round();
      }
    }
    return convertCents(
      raw,
      fromCurrency: fromCur,
      toCurrency: targetCurrency,
      rates: db.rates,
    );
  }

  /// Retorna lançamentos consolidados para a visão multi-contas, filtrados por
  /// dia, mês ou ano, respeitando a modalidade de cartão (data do lançamento vs. fatura).
  ({
    List<Transaction> transactions,
    int incomeCents,
    int expenseCents,
    int netCents,
    String currency,
  }) consolidatedTransactions({
    String? dayIso, // Ex: '2026-11-09'
    String? monthYM, // Ex: '2026-11'
    int? year, // Ex: 2026
    bool cardByInvoice = false,
    Set<String>? accountFilterIds,
    String searchQuery = '',
    String? categoryFilter,
    String? tagFilter,
    String? typeFilter,
    String? reconciledFilter,
  }) {
    rebuildIndexesIfNeeded();

    final targetCurrency = targetCurrencyForAccounts(accountFilterIds);
    final cardAccounts = {
      for (final a in db.accounts.where((a) => a.type == kCardType)) a.id: a
    };

    final query = removeDiacritics(searchQuery.trim()).toLowerCase();
    final tokens = query.isEmpty
        ? const <String>[]
        : query.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();

    final accNames = {
      for (final a in db.accounts) a.id: removeDiacritics(a.name).toLowerCase()
    };

    final filtered = <Transaction>[];
    int income = 0;
    int expense = 0;

    for (final tx in db.txs) {
      if (accountFilterIds != null &&
          accountFilterIds.isNotEmpty &&
          !accountFilterIds.contains(tx.acc)) {
        continue;
      }

      final isCard = cardAccounts.containsKey(tx.acc);

      // No modo de cartão por fatura, lançamentos automáticos de pagamento de fatura
      // (tx.auto == true) são desconsiderados para não duplicar compras e pagamentos.
      if (cardByInvoice && tx.auto == true && isCard) {
        continue;
      }

      String effectiveDate = tx.date;
      if (cardByInvoice && isCard) {
        final card = cardAccounts[tx.acc]?.card;
        if (card != null) {
          final ik = tx.ik ?? invKeyFor(card, tx.date);
          effectiveDate = cardAccounts[tx.acc]?.invoices?[ik]?.due ??
              invDates(card, ik).due;
        }
      }

      // Verificação temporal baseada na data efetiva
      if (dayIso != null && dayIso.isNotEmpty) {
        if (effectiveDate != dayIso) {
          continue;
        }
      } else if (monthYM != null && monthYM.isNotEmpty) {
        if (!effectiveDate.startsWith('$monthYM-')) {
          continue;
        }
      } else if (year != null) {
        final yearPrefix = '$year-';
        if (!effectiveDate.startsWith(yearPrefix)) {
          continue;
        }
      }

      // Filtro de Categoria
      if (categoryFilter != null &&
          categoryFilter.isNotEmpty &&
          categoryFilter != 'all') {
        if (categoryFilter == '__uncategorized__') {
          if (tx.isSplit || tx.cat.trim().isNotEmpty) continue;
        } else {
          final normFilter = removeDiacritics(categoryFilter).toLowerCase();
          final matchesAnySplit = tx.effectiveSplits.any((s) {
            final normTxCat = removeDiacritics(s.cat).toLowerCase();
            return normTxCat == normFilter ||
                normTxCat.startsWith('$normFilter:') ||
                normTxCat.startsWith('$normFilter ›');
          });
          if (!matchesAnySplit) continue;
        }
      }

      // Filtro de Tag
      if (tagFilter != null && tagFilter.isNotEmpty && tagFilter != 'all') {
        final txTags = tx.tags ?? const <String>[];
        if (tagFilter == '__untagged__') {
          if (txTags.isNotEmpty) continue;
        } else {
          final normTag = tagFilter.trim().toLowerCase();
          if (!txTags.any((t) => t.trim().toLowerCase() == normTag)) {
            continue;
          }
        }
      }

      // Filtro de Tipo
      if (typeFilter != null && typeFilter.isNotEmpty && typeFilter != 'all') {
        final isXfer = tx.peer != null || isTransferTransaction(tx);
        if (typeFilter == 'transfer') {
          if (!isXfer) continue;
        } else if (typeFilter == 'income') {
          if (isXfer || tx.amt <= 0) continue;
        } else if (typeFilter == 'expense') {
          if (isXfer || tx.amt >= 0) continue;
        }
      }

      // Filtro de Conciliação
      if (reconciledFilter != null &&
          reconciledFilter.isNotEmpty &&
          reconciledFilter != 'all') {
        if (reconciledFilter == 'reconciled' && !tx.rec) continue;
        if (reconciledFilter == 'pending' && tx.rec) continue;
      }

      // Filtro de busca textual
      if (tokens.isNotEmpty) {
        final payee = removeDiacritics(tx.payee).toLowerCase();
        final cat = removeDiacritics(tx.cat).toLowerCase();
        final memo = removeDiacritics(tx.memo).toLowerCase();
        final tagsText =
            removeDiacritics((tx.tags ?? const []).join(' ')).toLowerCase();
        final accName = accNames[tx.acc] ?? '';
        final dateStr = tx.date;
        final effDateStr = effectiveDate;
        final formattedDate = fmtDate(tx.date).toLowerCase();
        final formattedEffDate = fmtDate(effectiveDate).toLowerCase();
        final accCur = accById(tx.acc)?.effectiveCurrency ?? baseCurrency;
        final amtFormatted = formatCurrency(tx.amt, accCur).toLowerCase();

        bool matchAll = true;
        for (final token in tokens) {
          if (!(payee.contains(token) ||
              cat.contains(token) ||
              memo.contains(token) ||
              tagsText.contains(token) ||
              accName.contains(token) ||
              dateStr.contains(token) ||
              effDateStr.contains(token) ||
              formattedDate.contains(token) ||
              formattedEffDate.contains(token) ||
              amtFormatted.contains(token))) {
            matchAll = false;
            break;
          }
        }
        if (!matchAll) continue;
      }

      final txToDisplay = (cardByInvoice && isCard && effectiveDate != tx.date)
          ? tx.copyWith(date: effectiveDate)
          : tx;

      filtered.add(txToDisplay);

      // Soma de Receitas e Despesas (ignora transferências, aplicações, auto faturas e categorias fora do Fluxo de Caixa)
      if (tx.peer == null &&
          !isTransferTransaction(tx) &&
          isCategoryIncludedInCashFlow(tx.cat)) {
        final conv = convertTxToCurrency(tx, targetCurrency);
        if (conv > 0) {
          income += conv;
        } else if (conv < 0) {
          expense += conv.abs();
        }
      }
    }

    filtered.sort((a, b) {
      final dc = a.date.compareTo(b.date);
      if (dc != 0) return dc;
      final tA = a.createdAt ?? 0.0;
      final tB = b.createdAt ?? 0.0;
      if (tA != tB) return tA.compareTo(tB);
      return a.id.compareTo(b.id);
    });

    return (
      transactions: filtered,
      incomeCents: income,
      expenseCents: expense,
      netCents: income - expense,
      currency: targetCurrency,
    );
  }
}
