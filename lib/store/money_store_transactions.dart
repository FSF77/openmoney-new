part of 'money_store.dart';

extension MoneyStoreTransactions on MoneyStore {
  // MARK: - Transaction Actions

  bool _shouldStartReconciled({
    required Account? acc,
    required String date,
    required String today,
    String? txIk,
    bool isTransfer = false,
  }) {
    return date.compareTo(today) <= 0;
  }

  ({String catLabel, List<TransactionSplit>? splits}) _resolveSplits({
    required String fallbackCat,
    required int totalAmt,
    List<TransactionSplit>? rawSplits,
  }) {
    if (rawSplits == null || rawSplits.isEmpty) {
      return (catLabel: fallbackCat, splits: null);
    }
    final normalized = rawSplits
        .map((s) => TransactionSplit(
              cat: s.cat.trim(),
              amt: s.amt,
              memo: s.memo,
            ))
        .where((s) => s.cat.isNotEmpty)
        .toList();
    if (normalized.isEmpty) {
      return (catLabel: fallbackCat, splits: null);
    }
    if (normalized.length == 1) {
      return (catLabel: normalized.first.cat, splits: null);
    }
    final sum = normalized.fold<int>(0, (acc, s) => acc + s.amt);
    if (sum != totalAmt) {
      throw ArgumentError(
        'Soma do rateio ($sum) diverge do valor do lançamento ($totalAmt).',
      );
    }
    return (catLabel: kSplitCategoryLabel, splits: normalized);
  }

  List<List<TransactionSplit>> _distributeSplitsAcrossInstallments(
    List<TransactionSplit> baseSplits,
    List<int> parcelTotals,
  ) {
    final count = parcelTotals.length;
    final perSplitParts = <List<int>>[
      for (final s in baseSplits) splitAmt(s.amt, count),
    ];
    final result = <List<TransactionSplit>>[];
    for (int i = 0; i < count; i++) {
      final list = <TransactionSplit>[
        for (int j = 0; j < baseSplits.length; j++)
          TransactionSplit(
            cat: baseSplits[j].cat,
            amt: perSplitParts[j][i],
            memo: baseSplits[j].memo,
          ),
      ];
      final currentSum = list.fold<int>(0, (acc, s) => acc + s.amt);
      final diff = parcelTotals[i] - currentSum;
      if (diff != 0 && list.isNotEmpty) {
        int maxIdx = 0;
        for (int j = 1; j < list.length; j++) {
          if (list[j].amt.abs() > list[maxIdx].amt.abs()) {
            maxIdx = j;
          }
        }
        list[maxIdx].amt += diff;
      }
      result.add(list);
    }
    return result;
  }

  void addTransaction({
    required String accId,
    required String date,
    required String payee,
    required String catSelection,
    required String memo,
    required int signedAmt,
    String mode = 'single', // 'single', 'installment', 'recurring'
    String freq = 'monthly',
    int installments = 2,
    String? endDate,
    String? customIk,
    int? peerSignedAmt,
    double? txRate,
    List<String>? tags,
    List<TransactionSplit>? splits,
    bool isFromAi = false,
  }) {
    setLastUsedAccount(accId);
    final isXfer = catSelection.startsWith('xfer:');
    final cleanedPayee = stripInstallmentFromPayee(payee);
    final effectivePayee = cleanedPayee.isNotEmpty ? cleanedPayee : payee.trim();
    if (!isXfer) {
      _registerPayeeInCatalog(effectivePayee);
    }
    final normalizedTags = MoneyStore.normalizeTagList(tags ?? const []);
    if (normalizedTags.isNotEmpty) {
      _registerTagsInCatalog(normalizedTags);
    }
    final List<String>? txTags = normalizedTags.isEmpty ? null : normalizedTags;
    final peerId = isXfer ? catSelection.substring(5) : null;
    final peerAcc = accById(peerId);
    final curAcc = accById(accId);
    final curCurrency = curAcc?.effectiveCurrency ?? 'BRL';
    final peerCurrency = peerAcc?.effectiveCurrency ?? 'BRL';
    final resolved = isXfer
        ? (catLabel: 'Transferência: ${peerAcc?.name ?? ""}', splits: null)
        : _resolveSplits(
            fallbackCat: catSelection,
            totalAmt: signedAmt,
            rawSplits: splits,
          );
    final catLabel = resolved.catLabel;
    final resolvedSplits = resolved.splits;
    final count = mode == 'installment' ? installments.clamp(2, 120) : 1;

    final isCard = curAcc?.type == kCardType && curAcc?.card != null;
    final cardCfg = curAcc?.card;
    String? baseIk;
    if (customIk != null && customIk.isNotEmpty) {
      baseIk = customIk;
    } else if (isCard && cardCfg != null) {
      baseIk = invKeyFor(cardCfg, date);
    }

    final today = todayISO();
    final targetMonth = (isCard && baseIk != null && baseIk.isNotEmpty)
        ? baseIk
        : (date.length >= 7 ? date.substring(0, 7) : _month);

    double? resolvedCurRate;
    if (txRate != null && txRate > 0) {
      resolvedCurRate = txRate;
    } else if (curCurrency != 'BRL') {
      resolvedCurRate = resolveDefaultRateToBrl(accId, date);
    }

    if (mode == 'recurring') {
      final rule = RecurrenceRule(
        id: uid(),
        acc: accId,
        peer: isXfer ? peerId : null,
        start: date,
        freq: freq,
        payee: payee,
        cat: catLabel,
        memo: memo,
        amt: isXfer ? -signedAmt.abs() : signedAmt,
        nextSeq: 1,
        end: endDate,
        splits: isXfer
            ? null
            : resolvedSplits?.map((s) => s.copyWith()).toList(),
      );
      db.recs.add(rule);
      _month = targetMonth;
      syncRecs();
    } else if (count > 1 && !isXfer) {
      final pid = uid();
      final parts = splitAmt(signedAmt, count);
      final parcelSplitsList = resolvedSplits != null
          ? _distributeSplitsAcrossInstallments(resolvedSplits, parts)
          : null;
      for (int i = 0; i < count; i++) {
        final d = addMonthsDate(date, i);
        final ik = baseIk != null ? addMonthsYM(baseIk, i) : null;
        db.txs.add(
          Transaction(
            id: uid(),
            acc: accId,
            date: d,
            payee: effectivePayee,
            cat: catLabel,
            memo: memo,
            amt: parts[i],
            rec: i == 0 &&
                _shouldStartReconciled(
                  acc: curAcc,
                  date: d,
                  today: today,
                  txIk: ik,
                  isTransfer: isXfer,
                ),
            ik: ik,
            plan: pid,
            pn: i + 1,
            pt: count,
            rate: (d.compareTo(today) <= 0) ? resolvedCurRate : null,
            tags: txTags == null ? null : List<String>.from(txTags),
            splits: parcelSplitsList != null
                ? parcelSplitsList[i].map((s) => s.copyWith()).toList()
                : null,
          ),
        );
      }
      _month = targetMonth;
    } else {
      final xid = isXfer ? uid() : null;
      final rec = _shouldStartReconciled(
        acc: curAcc,
        date: date,
        today: today,
        txIk: baseIk,
        isTransfer: isXfer,
      );

      int? computedPeerAmt;
      double? curTxRate = resolvedCurRate;
      double? peerTxRate;

      if (isXfer && peerId != null) {
        if (curCurrency == peerCurrency) {
          computedPeerAmt = -signedAmt;
          peerTxRate = resolvedCurRate;
        } else {
          computedPeerAmt = peerSignedAmt ??
              -convertCents(
                signedAmt,
                fromCurrency: curCurrency,
                toCurrency: peerCurrency,
                rates: db.rates,
              );
          if (curCurrency == 'BRL' &&
              peerCurrency != 'BRL' &&
              signedAmt != 0 &&
              computedPeerAmt != 0) {
            peerTxRate = signedAmt.abs() / computedPeerAmt.abs();
            curTxRate = null;
          } else if (curCurrency != 'BRL' &&
              peerCurrency == 'BRL' &&
              signedAmt != 0 &&
              computedPeerAmt != 0) {
            curTxRate = computedPeerAmt.abs() / signedAmt.abs();
            peerTxRate = null;
          } else {
            curTxRate = curCurrency == 'BRL' ? null : (txRate ?? rateToBrl(curCurrency));
            peerTxRate = peerCurrency == 'BRL' ? null : rateToBrl(peerCurrency);
          }
        }
      }

      db.txs.add(
        Transaction(
          id: uid(),
          acc: accId,
          peer: peerId,
          date: date,
          payee: payee,
          cat: catLabel,
          memo: memo,
          amt: signedAmt,
          rec: rec,
          xfer: xid,
          ik: baseIk,
          rate: curTxRate,
          tags: txTags == null ? null : List<String>.from(txTags),
          splits: isXfer
              ? null
              : resolvedSplits?.map((s) => s.copyWith()).toList(),
        ),
      );
      if (isXfer && peerId != null) {
        final peerIsCard = peerAcc?.type == kCardType && peerAcc?.card != null;
        String? peerIk;
        if (customIk != null && customIk.isNotEmpty) {
          peerIk = customIk;
        } else if (peerIsCard && peerAcc?.card != null) {
          peerIk = invKeyFor(peerAcc!.card!, date);
        }
        db.txs.add(
          Transaction(
            id: uid(),
            acc: peerId,
            peer: accId,
            date: date,
            payee: payee,
            cat: 'Transferência: ${curAcc?.name ?? ""}',
            memo: memo,
            amt: computedPeerAmt ?? -signedAmt,
            rec: rec,
            xfer: xid,
            ik: peerIk,
            rate: peerTxRate,
            tags: txTags == null ? null : List<String>.from(txTags),
          ),
        );
      }
      _month = targetMonth;
    }

    syncCards();
    markIndexesDirty();
    save();

    final accName = curAcc?.name ?? accId;
    final typeLabel = isXfer ? 'Transferência' : (signedAmt < 0 ? 'Despesa' : 'Receita');
    final formattedAmt = formatCurrency(signedAmt, curCurrency);
    final prefix = isFromAi ? '[Assistente IA] ' : '';
    final desc = mode == 'installment'
        ? '$prefix$typeLabel parcelado ($count x): "$payee" em $accName, total: $formattedAmt'
        : '$prefix$typeLabel: "$payee" em $accName, $formattedAmt ($catLabel)';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.create,
      entity: AuditEntity.transaction,
      summary: desc,
      details: isFromAi ? {'source': 'ai_assistant'} : null,
    );
  }

  void payInvoice({
    required String cardId,
    required String invoiceKey,
    required int amountCents,
    required String paymentDate,
    required String sourceAccountId,
    String memo = '',
  }) {
    final cardAcc = accById(cardId);
    if (cardAcc == null || cardAcc.type != kCardType) return;
    final sourceAcc = accById(sourceAccountId);
    final cardName = cardAcc.name;
    final sourceName = sourceAcc?.name ?? '';
    final defaultMemo =
        memo.isEmpty ? 'Pagamento da Fatura ${fmtMonth(invoiceKey)}' : memo;

    final xid = uid();
    final rec = paymentDate.compareTo(todayISO()) <= 0;

    final cardCurrency = cardAcc.effectiveCurrency;
    final sourceCurrency = sourceAcc?.effectiveCurrency ?? 'BRL';
    final int sourceDebitCents;
    double? cardRate;
    double? sourceRate;

    if (cardCurrency == sourceCurrency) {
      sourceDebitCents = -amountCents.abs();
      if (cardCurrency != 'BRL') {
        cardRate = rateToBrl(cardCurrency);
        sourceRate = cardRate;
      }
    } else {
      sourceDebitCents = -convertCents(
        amountCents.abs(),
        fromCurrency: cardCurrency,
        toCurrency: sourceCurrency,
        rates: db.rates,
      );
      if (cardCurrency != 'BRL') cardRate = rateToBrl(cardCurrency);
      if (sourceCurrency != 'BRL') sourceRate = rateToBrl(sourceCurrency);
    }

    db.txs.add(
      Transaction(
        id: uid(),
        acc: sourceAccountId,
        peer: cardId,
        date: paymentDate,
        payee: 'Pagamento de Fatura: $cardName',
        cat: 'Transferência: $cardName',
        memo: defaultMemo,
        amt: sourceDebitCents,
        rec: rec,
        xfer: xid,
        rate: sourceRate,
      ),
    );

    db.txs.add(
      Transaction(
        id: uid(),
        acc: cardId,
        peer: sourceAccountId,
        date: paymentDate,
        payee:
            'Pagamento de Fatura${sourceName.isEmpty ? "" : " ($sourceName)"}',
        cat: 'Transferência: $sourceName',
        memo: defaultMemo,
        amt: amountCents.abs(),
        rec: rec,
        xfer: xid,
        ik: invoiceKey,
        rate: cardRate,
      ),
    );

    syncCards();
    markIndexesDirty();
    save();
  }

  void toggleReconciled(String txId, {bool isFromAi = false}) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    db.txs[idx].rec = !db.txs[idx].rec;
    final newRec = db.txs[idx].rec;
    final xfer = db.txs[idx].xfer;
    if (xfer != null) {
      for (int i = 0; i < db.txs.length; i++) {
        if (db.txs[i].xfer == xfer) {
          db.txs[i].rec = newRec;
        }
      }
    }
    markIndexesDirty();
    save();

    final tx = db.txs[idx];
    final prefix = isFromAi ? '[Assistente IA] ' : '';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.transaction,
      id: txId,
      summary:
          '$prefix${newRec ? "Conciliação marcada" : "Conciliação desmarcada"}: "${tx.payee}" (${formatCurrency(tx.amt, accById(tx.acc)?.effectiveCurrency ?? baseCurrency)})',
      details: isFromAi ? {'source': 'ai_assistant'} : null,
    );
  }

  void markTransactionRec(String txId, bool rec) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    if (db.txs[idx].rec == rec) return;
    db.txs[idx].rec = rec;
    final xfer = db.txs[idx].xfer;
    if (xfer != null) {
      for (int i = 0; i < db.txs.length; i++) {
        if (db.txs[i].xfer == xfer) {
          db.txs[i].rec = rec;
        }
      }
    }
    markIndexesDirty();
    save();

    final tx = db.txs[idx];
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.transaction,
      id: txId,
      summary:
          '${rec ? "Marcado como pago/recebido" : "Marcado como pendente"}: "${tx.payee}" (${formatCurrency(tx.amt, accById(tx.acc)?.effectiveCurrency ?? baseCurrency)})',
    );
  }

  void reconcileTransactionWithDate(
    String txId, {
    String? newDate,
    String? newIk,
  }) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final tx = db.txs[idx];
    final oldDate = tx.date;
    final oldIk = tx.ik;

    tx.rec = true;
    if (newDate != null && newDate.isNotEmpty) {
      tx.date = newDate;
    }
    if (newIk != null && newIk.isNotEmpty) {
      tx.ik = newIk;
    }

    final xfer = tx.xfer;
    if (xfer != null) {
      for (int i = 0; i < db.txs.length; i++) {
        if (i == idx) continue;
        if (db.txs[i].xfer == xfer) {
          db.txs[i].rec = true;
          if (newDate != null && newDate.isNotEmpty) {
            db.txs[i].date = newDate;
            final peerAcc = accById(db.txs[i].acc);
            if (peerAcc != null &&
                peerAcc.type == kCardType &&
                peerAcc.card != null &&
                (db.txs[i].ik == null || db.txs[i].ik!.isEmpty)) {
              db.txs[i].ik = invKeyFor(peerAcc.card!, newDate);
            }
          }
        }
      }
    }

    if (newDate != null || newIk != null) {
      syncCards();
    }
    markIndexesDirty();
    save();

    final accCur = accById(tx.acc)?.effectiveCurrency ?? baseCurrency;
    final dateNote = (newDate != null && newDate != oldDate)
        ? ' (data alterada de ${fmtDate(oldDate)} para ${fmtDate(newDate)}${newIk != null && newIk != oldIk ? ", fatura ${fmtMonth(newIk)}" : ""})'
        : '';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.transaction,
      id: txId,
      summary:
          'Conciliação marcada$dateNote: "${tx.payee}" (${formatCurrency(tx.amt, accCur)})',
    );
  }

  void quickAddTransaction({
    required String payee,
    required int amtCents,
    required String date,
    String? cat,
    String? accId,
  }) {
    final effectiveAccId = (accId != null && accId.isNotEmpty)
        ? accId
        : (db.accounts.isNotEmpty ? db.accounts.first.id : '');
    if (effectiveAccId.isEmpty) return;

    final defaultCat = (cat != null && cat.isNotEmpty)
        ? cat
        : (amtCents < 0 ? 'Despesas' : 'Receitas');

    final tx = Transaction(
      id: uid(),
      acc: effectiveAccId,
      date: date,
      payee: payee,
      cat: defaultCat,
      amt: amtCents,
      rec: false,
    );
    db.txs.add(tx);
    markIndexesDirty();
    save();

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.create,
      entity: AuditEntity.transaction,
      id: tx.id,
      summary:
          'Adicionado via Agenda: "$payee" (${formatCurrency(amtCents, accById(effectiveAccId)?.effectiveCurrency ?? baseCurrency)})',
    );
  }

  void updateTransaction({
    required String txId,
    String? newAccId,
    required String newDate,
    required String newPayee,
    required String newCatSelection,
    required String newMemo,
    required int newSignedAmt,
    ScopeChoice scope = ScopeChoice.only,
    String? newIk,
    int? peerSignedAmt,
    double? txRate,
    List<String>? newTags,
    List<TransactionSplit>? newSplits,
    bool clearSplits = false,
    bool isFromAi = false,
  }) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final t = db.txs[idx];

    if (t.auto == true ||
        (t.xfer != null && t.xfer!.startsWith('invpay:'))) {
      if (t.card != null && t.inv != null) {
        final cIdx = db.accounts.indexWhere((a) => a.id == t.card);
        if (cIdx != -1) {
          final inv = db.accounts[cIdx].invoices?[t.inv!];
          if (inv != null) {
            inv.due = newDate;
            if (newAccId != null &&
                newAccId != t.acc &&
                t.acc != t.card) {
              inv.pay = newAccId;
            }
            inv.manual = true;
          }
        }
      }
      syncCards();
      markIndexesDirty();
      save();
      return;
    }

    final oldAccId = t.acc;
    final oldPeerId = t.peer;
    final oldXfer = t.xfer;
    final oldDate = t.date;
    final wasXfer = oldXfer != null;
    final targetAccId = newAccId ?? oldAccId;
    final accChanged = targetAccId != oldAccId;

    final cleanPayee =
        newPayee.replaceAll(RegExp(r'\s*\(\d+\/\d+\)$'), '').trim();
    final willBeXfer = newCatSelection.startsWith('xfer:');
    final newPeerId = willBeXfer ? newCatSelection.substring(5) : null;

    if (willBeXfer &&
        (newPeerId == null || newPeerId.isEmpty || newPeerId == targetAccId)) {
      return;
    }

    final cAcc = accById(targetAccId);
    final curCurrency = cAcc?.effectiveCurrency ?? 'BRL';
    final peerAcc = newPeerId != null ? accById(newPeerId) : null;
    final peerCurrency = peerAcc?.effectiveCurrency ?? 'BRL';

    final String newCat;
    final List<TransactionSplit>? resolvedNewSplits;
    if (willBeXfer) {
      newCat = 'Transferência: ${peerAcc?.name ?? ""}';
      resolvedNewSplits = null;
    } else if (clearSplits) {
      newCat = newCatSelection;
      resolvedNewSplits = null;
    } else if (newSplits != null) {
      final res = _resolveSplits(
        fallbackCat: newCatSelection,
        totalAmt: newSignedAmt,
        rawSplits: newSplits,
      );
      newCat = res.catLabel;
      resolvedNewSplits = res.splits;
    } else if (newCatSelection == kSplitCategoryLabel && t.isSplit) {
      newCat = kSplitCategoryLabel;
      resolvedNewSplits = t.splits!.map((s) => s.copyWith()).toList();
    } else {
      newCat = newCatSelection;
      resolvedNewSplits = null;
    }

    if (!willBeXfer) {
      _registerPayeeInCatalog(newPayee);
    }

    t.acc = targetAccId;
    t.date = newDate;
    t.memo = newMemo;
    t.amt = newSignedAmt;
    t.splits = willBeXfer
        ? null
        : resolvedNewSplits?.map((s) => s.copyWith()).toList();
    if (txRate != null && txRate > 0) {
      t.rate = txRate;
    }
    List<String>? resolvedTags;
    if (newTags != null) {
      final normalizedTags = MoneyStore.normalizeTagList(newTags);
      if (normalizedTags.isNotEmpty) {
        _registerTagsInCatalog(normalizedTags);
      }
      resolvedTags = normalizedTags.isEmpty ? null : normalizedTags;
      t.tags = resolvedTags;
    }

    if (cAcc != null && cAcc.type == kCardType && cAcc.card != null) {
      if (newIk != null && newIk.isNotEmpty) {
        t.ik = newIk;
      } else if (accChanged || (newDate != oldDate && t.ik == null)) {
        t.ik = invKeyFor(cAcc.card!, newDate);
      }
    } else {
      t.ik = null;
    }

    if (wasXfer && willBeXfer) {
      final xfer = oldXfer;
      t.peer = newPeerId;
      t.cat = newCat;
      t.payee = newPayee;

      final int computedPeerAmt;
      double? curTxRate = t.rate;
      double? peerTxRate;

      if (curCurrency == peerCurrency) {
        computedPeerAmt = -newSignedAmt;
        if (curCurrency == 'BRL') {
          curTxRate = null;
          peerTxRate = null;
        } else {
          final resolvedRate = (txRate != null && txRate > 0)
              ? txRate
              : ((t.rate != null && t.rate! > 0)
                  ? t.rate!
                  : rateToBrl(curCurrency));
          curTxRate = resolvedRate;
          peerTxRate = resolvedRate;
        }
      } else {
        computedPeerAmt = peerSignedAmt ??
            -convertCents(
              newSignedAmt,
              fromCurrency: curCurrency,
              toCurrency: peerCurrency,
              rates: db.rates,
            );
        if (curCurrency == 'BRL' &&
            peerCurrency != 'BRL' &&
            newSignedAmt != 0 &&
            computedPeerAmt != 0) {
          peerTxRate = newSignedAmt.abs() / computedPeerAmt.abs();
          curTxRate = null;
        } else if (curCurrency != 'BRL' &&
            peerCurrency == 'BRL' &&
            newSignedAmt != 0 &&
            computedPeerAmt != 0) {
          curTxRate = computedPeerAmt.abs() / newSignedAmt.abs();
          peerTxRate = null;
        } else {
          curTxRate = curCurrency == 'BRL'
              ? null
              : (txRate ?? t.rate ?? rateToBrl(curCurrency));
          peerTxRate = peerCurrency == 'BRL' ? null : rateToBrl(peerCurrency);
        }
      }
      t.rate = curTxRate;

      for (int i = 0; i < db.txs.length; i++) {
        if (db.txs[i].xfer == xfer && db.txs[i].id != t.id) {
          final oldPeerAccId = db.txs[i].acc;
          final peerAccChanged = oldPeerAccId != newPeerId;
          db.txs[i].acc = newPeerId!;
          db.txs[i].peer = targetAccId;
          db.txs[i].cat = 'Transferência: ${cAcc?.name ?? ""}';
          db.txs[i].date = newDate;
          db.txs[i].payee = newPayee;
          db.txs[i].memo = newMemo;
          db.txs[i].amt = computedPeerAmt;
          db.txs[i].rate = peerTxRate;
          if (newTags != null) {
            db.txs[i].tags =
                resolvedTags == null ? null : List<String>.from(resolvedTags);
          }

          if (peerAcc != null &&
              peerAcc.type == kCardType &&
              peerAcc.card != null) {
            if (peerAccChanged ||
                newDate != oldDate ||
                db.txs[i].ik == null) {
              db.txs[i].ik = invKeyFor(peerAcc.card!, newDate);
            }
          } else {
            db.txs[i].ik = null;
          }
        }
      }
    } else if (wasXfer && !willBeXfer) {
      db.txs.removeWhere((x) => x.xfer == oldXfer && x.id != t.id);
      t.xfer = null;
      t.peer = null;
      t.cat = newCat;
    } else if (!wasXfer && willBeXfer) {
      final xid = uid();
      t.xfer = xid;
      t.peer = newPeerId;
      t.cat = newCat;
      t.payee = newPayee;

      final int computedPeerAmt;
      double? curTxRate = t.rate;
      double? peerTxRate;

      if (curCurrency == peerCurrency) {
        computedPeerAmt = -newSignedAmt;
        if (curCurrency == 'BRL') {
          curTxRate = null;
          peerTxRate = null;
        } else {
          final resolvedRate = (txRate != null && txRate > 0)
              ? txRate
              : ((t.rate != null && t.rate! > 0)
                  ? t.rate!
                  : rateToBrl(curCurrency));
          curTxRate = resolvedRate;
          peerTxRate = resolvedRate;
        }
      } else {
        computedPeerAmt = peerSignedAmt ??
            -convertCents(
              newSignedAmt,
              fromCurrency: curCurrency,
              toCurrency: peerCurrency,
              rates: db.rates,
            );
        if (curCurrency == 'BRL' &&
            peerCurrency != 'BRL' &&
            newSignedAmt != 0 &&
            computedPeerAmt != 0) {
          peerTxRate = newSignedAmt.abs() / computedPeerAmt.abs();
          curTxRate = null;
        } else if (curCurrency != 'BRL' &&
            peerCurrency == 'BRL' &&
            newSignedAmt != 0 &&
            computedPeerAmt != 0) {
          curTxRate = computedPeerAmt.abs() / newSignedAmt.abs();
          peerTxRate = null;
        } else {
          curTxRate = curCurrency == 'BRL'
              ? null
              : (txRate ?? t.rate ?? rateToBrl(curCurrency));
          peerTxRate = peerCurrency == 'BRL' ? null : rateToBrl(peerCurrency);
        }
      }
      t.rate = curTxRate;

      final peerIsCard = peerAcc?.type == kCardType && peerAcc?.card != null;
      final peerIk =
          peerIsCard ? invKeyFor(peerAcc!.card!, newDate) : null;
      db.txs.add(
        Transaction(
          id: uid(),
          acc: newPeerId!,
          peer: targetAccId,
          date: newDate,
          payee: newPayee,
          cat: 'Transferência: ${cAcc?.name ?? ""}',
          memo: newMemo,
          amt: computedPeerAmt,
          rec: t.rec,
          xfer: xid,
          ik: peerIk,
          rate: peerTxRate,
          tags: t.tags == null ? null : List<String>.from(t.tags!),
        ),
      );
    }

    if (scope == ScopeChoice.forward && t.recId != null && t.recSeq != null) {
      final recId = t.recId!;
      final baseSeq = t.recSeq!;
      final dateChanged = newDate != oldDate;
      t.payee = cleanPayee;
      t.cat = newCat;

      final rIdx = db.recs.indexWhere((r) => r.id == recId);
      if (rIdx != -1) {
        final freq = db.recs[rIdx].freq;
        db.recs[rIdx].acc = targetAccId;
        db.recs[rIdx].peer = willBeXfer ? newPeerId : null;
        db.recs[rIdx].payee = cleanPayee;
        db.recs[rIdx].cat = newCat;
        db.recs[rIdx].memo = newMemo;
        db.recs[rIdx].amt = newSignedAmt;
        db.recs[rIdx].splits = willBeXfer
            ? null
            : resolvedNewSplits?.map((s) => s.copyWith()).toList();
        if (dateChanged) {
          db.recs[rIdx].start = addFreqDate(newDate, freq, -(baseSeq - 1));
        }
      }

      final freq = (rIdx != -1 ? db.recs[rIdx].freq : t.recFreq) ?? 'monthly';
      final targetAccName = cAcc?.name ?? '';
      if (wasXfer && !willBeXfer) {
        db.txs.removeWhere((item) {
          if (item.recId != recId ||
              item.id == t.id ||
              (item.recSeq ?? 0) <= baseSeq ||
              item.rec) {
            return false;
          }
          return item.id.endsWith(':peer') ||
              (item.peer != null &&
                  oldPeerId != null &&
                  item.acc == oldPeerId &&
                  item.peer == oldAccId);
        });
      }

      final int futurePeerAmt = !willBeXfer
          ? -newSignedAmt
          : (curCurrency == peerCurrency
              ? -newSignedAmt
              : (peerSignedAmt ??
                  -convertCents(
                    newSignedAmt,
                    fromCurrency: curCurrency,
                    toCurrency: peerCurrency,
                    rates: db.rates,
                  )));

      for (int i = 0; i < db.txs.length; i++) {
        if (db.txs[i].recId == recId &&
            db.txs[i].id != t.id &&
            (db.txs[i].recSeq ?? 0) > baseSeq &&
            !db.txs[i].rec) {
          final isPeer = db.txs[i].id.endsWith(':peer') ||
              (wasXfer &&
                  db.txs[i].peer != null &&
                  oldPeerId != null &&
                  db.txs[i].acc == oldPeerId &&
                  db.txs[i].peer == oldAccId);
          if (isPeer && willBeXfer) {
            db.txs[i].acc = newPeerId!;
            db.txs[i].peer = targetAccId;
            db.txs[i].cat = 'Transferência: $targetAccName';
            db.txs[i].payee = cleanPayee;
            db.txs[i].memo = newMemo;
            db.txs[i].amt = futurePeerAmt;
            if (newTags != null) {
              db.txs[i].tags = resolvedTags == null
                  ? null
                  : List<String>.from(resolvedTags);
            }
          } else {
            db.txs[i].acc = targetAccId;
            db.txs[i].peer = willBeXfer ? newPeerId : null;
            if (!willBeXfer) {
              db.txs[i].xfer = null;
            }
            db.txs[i].payee = cleanPayee;
            db.txs[i].cat = newCat;
            db.txs[i].memo = newMemo;
            db.txs[i].amt = newSignedAmt;
            db.txs[i].splits = willBeXfer
                ? null
                : resolvedNewSplits?.map((s) => s.copyWith()).toList();
            if (newTags != null) {
              db.txs[i].tags = resolvedTags == null
                  ? null
                  : List<String>.from(resolvedTags);
            }
          }
          if (dateChanged && db.txs[i].recSeq != null) {
            final step = db.txs[i].recSeq! - baseSeq;
            db.txs[i].date = addFreqDate(newDate, freq, step);
          }
          final itemAcc = accById(db.txs[i].acc);
          if (itemAcc != null &&
              itemAcc.type == kCardType &&
              itemAcc.card != null) {
            db.txs[i].ik = invKeyFor(itemAcc.card!, db.txs[i].date);
          } else {
            db.txs[i].ik = null;
          }
        }
      }
    } else if (scope == ScopeChoice.forward &&
        t.plan != null &&
        t.pn != null) {
      final plan = t.plan!;
      final basePn = t.pn!;
      final dateChanged = newDate != oldDate;
      t.payee = cleanPayee;
      t.cat = newCat;

      for (int i = 0; i < db.txs.length; i++) {
        if (db.txs[i].plan == plan &&
            db.txs[i].id != t.id &&
            (db.txs[i].pn ?? 0) > basePn &&
            !db.txs[i].rec) {
          if (accChanged) db.txs[i].acc = targetAccId;
          final opn = db.txs[i].pn ?? 1;
          db.txs[i].payee = cleanPayee;
          db.txs[i].cat = newCat;
          db.txs[i].memo = newMemo;
          db.txs[i].amt = newSignedAmt;
          db.txs[i].splits =
              resolvedNewSplits?.map((s) => s.copyWith()).toList();
          if (newTags != null) {
            db.txs[i].tags =
                resolvedTags == null ? null : List<String>.from(resolvedTags);
          }
          if (dateChanged) {
            final step = opn - basePn;
            db.txs[i].date = addMonthsDate(newDate, step);
          }
          if (cAcc != null && cAcc.type == kCardType && cAcc.card != null) {
            final step = opn - basePn;
            final base =
                newIk ?? t.ik ?? invKeyFor(cAcc.card!, newDate);
            db.txs[i].ik = addMonthsYM(base, step);
          } else {
            db.txs[i].ik = null;
          }
        }
      }
    } else if (!willBeXfer) {
      if (t.pn != null && t.pt != null && t.plan != null) {
        t.payee = cleanPayee;
      } else {
        t.payee = newPayee;
      }
      t.cat = newCat;
    }

    syncRecs();
    syncCards();
    markIndexesDirty();
    save();

    final acc = accById(newAccId ?? t.acc);
    final accName = acc?.name ?? t.acc;
    final accCur = acc?.effectiveCurrency ?? baseCurrency;
    final prefix = isFromAi ? '[Assistente IA] ' : '';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.transaction,
      id: txId,
      summary:
          '${prefix}Lançamento alterado: "$newPayee" em $accName, ${formatCurrency(newSignedAmt, accCur)} ($newCatSelection)',
      details: isFromAi ? {'source': 'ai_assistant'} : null,
    );
  }

  void deleteTransaction(
    String txId,
    ScopeChoice scope, {
    bool isFromAi = false,
  }) {
    final idx = db.txs.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final t = db.txs[idx];
    if (t.auto == true) return;
    final prevTxIds = db.txs.map((x) => x.id).toSet();

    if (t.recId != null) {
      final recId = t.recId!;
      if (scope == ScopeChoice.all) {
        db.recs.removeWhere((r) => r.id == recId);
        db.txs.removeWhere((x) =>
            x.recId == recId &&
            (!x.rec || x.id == t.id || (t.xfer != null && x.xfer == t.xfer)));
      } else if (scope == ScopeChoice.forward && t.recSeq != null) {
        final seq = t.recSeq!;
        final rIdx = db.recs.indexWhere((r) => r.id == recId);
        if (rIdx != -1) {
          db.recs[rIdx].end = addDaysDate(t.date, -1);
        }
        db.txs.removeWhere((x) =>
            x.recId == recId &&
            (x.recSeq ?? 0) >= seq &&
            (!x.rec || x.id == t.id || (t.xfer != null && x.xfer == t.xfer)));
      } else {
        if (t.xfer != null) {
          db.txs.removeWhere((x) => x.xfer == t.xfer);
        } else {
          db.txs.removeWhere((x) => x.id == t.id);
        }
      }
    } else if (t.plan != null) {
      final plan = t.plan!;
      if (scope == ScopeChoice.all) {
        db.txs.removeWhere((x) => x.plan == plan && (!x.rec || x.id == t.id));
      } else if (scope == ScopeChoice.forward && t.pn != null) {
        final pn = t.pn!;
        db.txs.removeWhere((x) =>
            x.plan == plan && (x.pn ?? 0) >= pn && (!x.rec || x.id == t.id));
      } else {
        db.txs.removeWhere((x) => x.id == t.id);
      }
    } else if (t.xfer != null) {
      db.txs.removeWhere((x) => x.xfer == t.xfer);
    } else {
      db.txs.removeWhere((x) => x.id == t.id);
    }

    final removedTxIds = prevTxIds.difference(db.txs.map((x) => x.id).toSet());
    if (removedTxIds.isNotEmpty) {
      _reconcileInvestOpsAfterTxRemoval(removedTxIds);
    }

    syncCards();
    markIndexesDirty();
    save();

    final acc = accById(t.acc);
    final accName = acc?.name ?? t.acc;
    final accCur = acc?.effectiveCurrency ?? baseCurrency;
    final scopeLabel = scope == ScopeChoice.all
        ? ' (todos do plano/recorrência)'
        : (scope == ScopeChoice.forward ? ' (este e futuros)' : '');
    final prefix = isFromAi ? '[Assistente IA] ' : '';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.transaction,
      id: txId,
      summary:
          '${prefix}Lançamento excluído: "${t.payee}" em $accName, ${formatCurrency(t.amt, accCur)}$scopeLabel',
      details: isFromAi ? {'source': 'ai_assistant'} : null,
    );
  }

  BatchDeletePreview previewBatchDelete({
    String? accountId,
    required bool isAllTime,
    required String startDate,
    required String endDate,
    bool deleteTransferCounterparts = true,
  }) {
    final matchingIds = <String>{};
    final transferKeys = <String>{};

    final cleanStart =
        startDate.compareTo(endDate) <= 0 ? startDate : endDate;
    final cleanEnd = startDate.compareTo(endDate) <= 0 ? endDate : startDate;

    for (final tx in db.txs) {
      if (tx.auto == true) continue;
      final accMatches =
          (accountId == null || accountId.isEmpty) || (tx.acc == accountId);
      final dateMatches = isAllTime ||
          (tx.date.compareTo(cleanStart) >= 0 &&
              tx.date.compareTo(cleanEnd) <= 0);
      if (accMatches && dateMatches) {
        matchingIds.add(tx.id);
        if (deleteTransferCounterparts && tx.xfer != null) {
          transferKeys.add(tx.xfer!);
        }
      }
    }

    if (deleteTransferCounterparts && transferKeys.isNotEmpty) {
      for (final tx in db.txs) {
        if (tx.auto == true) continue;
        if (tx.xfer != null && transferKeys.contains(tx.xfer!)) {
          matchingIds.add(tx.id);
        }
      }
    }

    int income = 0;
    int expense = 0;
    final accSet = <String>{};

    for (final tx in db.txs) {
      if (matchingIds.contains(tx.id)) {
        accSet.add(tx.acc);
        if (tx.amt > 0) {
          income += tx.amt;
        } else {
          expense += tx.amt;
        }
      }
    }

    return BatchDeletePreview(
      count: matchingIds.length,
      incomeCents: income,
      expenseCents: expense,
      netCents: income + expense,
      affectedAccountsCount: accSet.length,
    );
  }

  int executeBatchDelete({
    String? accountId,
    required bool isAllTime,
    required String startDate,
    required String endDate,
    bool deleteTransferCounterparts = true,
  }) {
    final matchingIds = <String>{};
    final transferKeys = <String>{};

    final cleanStart =
        startDate.compareTo(endDate) <= 0 ? startDate : endDate;
    final cleanEnd = startDate.compareTo(endDate) <= 0 ? endDate : startDate;

    for (final tx in db.txs) {
      if (tx.auto == true) continue;
      final accMatches =
          (accountId == null || accountId.isEmpty) || (tx.acc == accountId);
      final dateMatches = isAllTime ||
          (tx.date.compareTo(cleanStart) >= 0 &&
              tx.date.compareTo(cleanEnd) <= 0);
      if (accMatches && dateMatches) {
        matchingIds.add(tx.id);
        if (tx.xfer != null) {
          transferKeys.add(tx.xfer!);
        }
      }
    }

    if (deleteTransferCounterparts && transferKeys.isNotEmpty) {
      for (final tx in db.txs) {
        if (tx.auto == true) continue;
        if (tx.xfer != null && transferKeys.contains(tx.xfer!)) {
          matchingIds.add(tx.id);
        }
      }
    } else if (!deleteTransferCounterparts && transferKeys.isNotEmpty) {
      for (int i = 0; i < db.txs.length; i++) {
        if (!matchingIds.contains(db.txs[i].id) &&
            db.txs[i].xfer != null &&
            transferKeys.contains(db.txs[i].xfer!)) {
          db.txs[i].xfer = null;
          db.txs[i].peer = null;
        }
      }
    }

    if (matchingIds.isEmpty) return 0;

    final initialCount = db.txs.length;
    db.txs.removeWhere((t) => matchingIds.contains(t.id));
    final deletedCount = initialCount - db.txs.length;
    _reconcileInvestOpsAfterTxRemoval(matchingIds);

    syncCards();
    markIndexesDirty();
    rebuildIndexes();
    save(immediate: true);

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.batchDelete,
      entity: AuditEntity.transaction,
      summary: 'Limpeza em lote: $deletedCount lançamentos excluídos '
          '(Período: ${isAllTime ? "Todo o histórico" : "$cleanStart a $cleanEnd"})',
    );

    return deletedCount;
  }
}
