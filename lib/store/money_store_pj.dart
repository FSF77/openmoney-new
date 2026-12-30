part of 'money_store.dart';

extension MoneyStorePjExt on MoneyStore {
  bool get isPjSimplesEnabled => db.pjProfile?.enabled == true;

  PjSimplesProfile get pjProfile => db.pjProfile ?? PjSimplesProfile();

  List<PjInvoiceRecord> get pjInvoices => db.pjInvoices;

  List<PjPayrollRecord> get pjPayrolls => db.pjPayrolls;

  List<PjDasRecord> get pjDasRecords => db.pjDasRecords;

  List<PjProfitDistributionRecord> get pjProfitDistributions =>
      db.pjProfitDistributions;

  PjProfitDistributionSummary computePjProfitDistributionSummary(
    int year, {
    required String selectedMonthYM,
  }) {
    return SimplesNacionalEngine.computeProfitDistributionSummary(
      db,
      year,
      selectedMonthYM: selectedMonthYM,
    );
  }

  String _resolvePjAccountId(String? preferred) {
    if (preferred != null &&
        preferred.trim().isNotEmpty &&
        accById(preferred.trim()) != null) {
      return preferred.trim();
    }
    final def = pjProfile.defaultDasAccountId;
    if (def != null && def.isNotEmpty && accById(def) != null) {
      return def;
    }
    return activeAccounts
            .where((a) => a.type != kCardType)
            .firstOrNull
            ?.id ??
        activeAccounts.firstOrNull?.id ??
        db.accounts.firstOrNull?.id ??
        'a1';
  }

  String _resolveIncomeCategory(String? preferred) {
    if (preferred != null &&
        preferred.trim().isNotEmpty &&
        db.cats.any((c) => c.path == preferred.trim())) {
      return preferred.trim();
    }
    final def = pjProfile.defaultBillingCategory;
    if (db.cats.any((c) => c.path == def)) return def;
    return db.cats
            .where((c) => c.type == 'Receita')
            .firstOrNull
            ?.path ??
        def;
  }

  String _resolveExpenseCategory(String? preferred) {
    if (preferred != null &&
        preferred.trim().isNotEmpty &&
        db.cats.any((c) => c.path == preferred.trim())) {
      return preferred.trim();
    }
    if (db.cats.any((c) => c.path == 'Impostos e Taxas')) {
      return 'Impostos e Taxas';
    }
    return db.cats
            .where((c) => c.type != 'Receita')
            .firstOrNull
            ?.path ??
        (preferred?.trim().isNotEmpty == true
            ? preferred!.trim()
            : 'Impostos e Taxas');
  }

  void setPjSimplesEnabled(bool enabled) {
    final current = db.pjProfile ?? PjSimplesProfile();
    if (current.enabled == enabled) return;
    db.pjProfile = current.copyWith(enabled: enabled);
    if (enabled && activeModule == NavModule.taxIrpf) {
      activeModule = NavModule.pjSimples;
      navNotifier.value = NavModule.pjSimples;
    } else if (!enabled && activeModule == NavModule.pjSimples) {
      activeModule = NavModule.dashboard;
      navNotifier.value = NavModule.dashboard;
    }
    save();
    _notify();
  }

  void updatePjProfile(PjSimplesProfile profile) {
    db.pjProfile = profile;
    if (profile.enabled && activeModule == NavModule.taxIrpf) {
      activeModule = NavModule.pjSimples;
      navNotifier.value = NavModule.pjSimples;
    } else if (!profile.enabled && activeModule == NavModule.pjSimples) {
      activeModule = NavModule.dashboard;
      navNotifier.value = NavModule.dashboard;
    }
    save();
    _notify();
  }

  PjSimplesMonthSummary computePjMonthSummary(
    String monthYM, {
    String? todayIso,
  }) {
    return SimplesNacionalEngine.computeMonth(
      db,
      monthYM,
      todayIso: todayIso,
    );
  }

  PjSimplesYearSummary computePjYearSummary(
    int year, {
    String? todayIso,
  }) {
    return SimplesNacionalEngine.computeYear(
      db,
      year,
      todayIso: todayIso,
    );
  }

  /// Sincroniza (cria ou atualiza in-place) o lançamento previsto do DAS no dia 20
  /// do mês seguinte à competência da NF, sem duplicar e sem alterar guias já pagas.
  bool syncScheduledDasForMonth(String monthYM, {bool persist = true}) {
    if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(monthYM)) return false;
    final existingIdx = db.pjDasRecords.indexWhere((d) => d.monthYM == monthYM);
    final existing = existingIdx >= 0 ? db.pjDasRecords[existingIdx] : null;
    if (existing != null && existing.isPaid) {
      return false;
    }

    final summary = computePjMonthSummary(monthYM);
    final nextYM = SimplesNacionalEngine.addMonthsYM(monthYM, 1);
    final scheduledDate = '$nextYM-20';
    final dasCat = _resolveExpenseCategory(pjProfile.defaultDasCategory);
    final accId = _resolvePjAccountId(pjProfile.defaultDasAccountId);

    bool txChanged = false;

    if (summary.totalDasCents <= 0) {
      if (existing != null) {
        if (existing.linkedTxId != null) {
          final txIdx =
              db.txs.indexWhere((t) => t.id == existing.linkedTxId && !t.rec);
          if (txIdx >= 0) {
            db.txs.removeAt(txIdx);
            txChanged = true;
          }
        }
        db.pjDasRecords.removeAt(existingIdx);
        if (txChanged) rebuildIndexes();
        if (persist) {
          save();
          _notify();
        }
        return true;
      }
      return false;
    }

    String? linkedTxId = existing?.linkedTxId;
    if (linkedTxId != null) {
      final txIdx = db.txs.indexWhere((t) => t.id == linkedTxId);
      if (txIdx >= 0) {
        if (!db.txs[txIdx].rec) {
          db.txs[txIdx] = db.txs[txIdx].copyWith(
            acc: accId,
            date: scheduledDate,
            cat: dasCat,
            amt: -summary.totalDasCents.abs(),
          );
          txChanged = true;
        }
      } else {
        linkedTxId = null;
      }
    }

    if (linkedTxId == null) {
      final newTxId = uid();
      db.txs.add(
        Transaction(
          id: newTxId,
          acc: accId,
          date: scheduledDate,
          payee: 'Receita Federal — DAS Simples Nacional',
          cat: dasCat,
          memo: 'DAS Simples Nacional competência $monthYM (calculado s/ faturamento bruto)',
          amt: -summary.totalDasCents.abs(),
          rec: false,
        ),
      );
      linkedTxId = newTxId;
      txChanged = true;
    }

    final updatedRec = PjDasRecord(
      id: existing?.id ?? 'das_$monthYM',
      monthYM: monthYM,
      calculatedAmountCents: summary.totalDasCents,
      paidAmountCents: 0,
      dueDate: scheduledDate,
      linkedTxId: linkedTxId,
      memo: existing?.memo ?? '',
    );

    if (existingIdx >= 0) {
      db.pjDasRecords[existingIdx] = updatedRec;
    } else {
      db.pjDasRecords.add(updatedRec);
    }

    if (txChanged) rebuildIndexes();
    if (persist) {
      save();
      _notify();
    }
    return true;
  }

  /// Recalcula in-place o DAS agendado (ainda não pago) de todas as competências
  /// impactadas por alterações em [baseMonths] (janela de 12 meses até +13 meses
  /// futuros para cobrir tanto [PA-12..PA-1] quanto a regra 2027 [PA-13..PA-2]).
  bool _resyncAffectedScheduledDasMonths(
    Iterable<String> baseMonths, {
    bool includeBaseMonth = false,
  }) {
    if (!isPjSimplesEnabled || !pjProfile.autoScheduleDasInCash) return false;
    final activeMonths = <String>{
      for (final inv in db.pjInvoices)
        if (!inv.canceled && inv.amountCents > 0) inv.competenceYM,
      for (final d in db.pjDasRecords)
        if (!d.isPaid) d.monthYM,
    };
    if (activeMonths.isEmpty) return false;

    final targets = <String>{};
    for (final raw in baseMonths) {
      final ym = raw.trim();
      if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(ym)) continue;
      final start = includeBaseMonth ? 0 : 1;
      for (int offset = start; offset <= 13; offset++) {
        final targetYM = offset == 0
            ? ym
            : SimplesNacionalEngine.addMonthsYM(ym, offset);
        if (activeMonths.contains(targetYM)) {
          targets.add(targetYM);
        }
      }
    }
    if (targets.isEmpty) return false;

    bool changed = false;
    final sorted = targets.toList()..sort();
    for (final targetYM in sorted) {
      if (syncScheduledDasForMonth(targetYM, persist: false)) {
        changed = true;
      }
    }
    return changed;
  }

  void upsertPjInvoice(
    PjInvoiceRecord invoice, {
    bool createReceivableTx = false,
    String? receivableAccountId,
    String? receivableCategory,
    bool syncLinkedTxAmount = false,
  }) {
    var effective = invoice;
    bool txModified = false;

    if (createReceivableTx && !effective.canceled && effective.amountCents > 0) {
      final accId = _resolvePjAccountId(receivableAccountId);
      final catName = _resolveIncomeCategory(receivableCategory);
      final txDate = (effective.expectedReceiptDate != null &&
              effective.expectedReceiptDate!.isNotEmpty)
          ? effective.expectedReceiptDate!
          : effective.issueDate;
      final newTxId = uid();
      final nfLabel =
          effective.number.isNotEmpty ? 'NF: ${effective.number}' : 'NF';
      final memoText = effective.description.isNotEmpty
          ? '$nfLabel // ${effective.description}'
          : nfLabel;
      db.txs.add(
        Transaction(
          id: newTxId,
          acc: accId,
          date: txDate,
          payee: effective.clientName.isNotEmpty
              ? effective.clientName
              : 'Cliente',
          cat: catName,
          memo: memoText,
          amt: effective.amountCents.abs(),
          rec: false,
        ),
      );
      effective = effective.copyWith(
        linkedTxIds: [...effective.linkedTxIds, newTxId],
      );
      txModified = true;
    }

    final idx = db.pjInvoices.indexWhere((i) => i.id == effective.id);
    final isNew = idx < 0;
    final String? previousComp = isNew ? null : db.pjInvoices[idx].competenceYM;
    if (isNew) {
      db.pjInvoices.add(effective);
    } else {
      db.pjInvoices[idx] = effective;
    }

    for (final linkedId in effective.linkedTxIds) {
      if (_appendNfNumberToTxMemo(linkedId, effective.number)) {
        txModified = true;
      }
    }
    if (syncLinkedTxAmount &&
        effective.linkedTxIds.length == 1 &&
        effective.amountCents > 0) {
      if (_updateLinkedTxAmount(
          effective.linkedTxIds.single, effective.amountCents)) {
        txModified = true;
      }
    }

    if (effective.clientName.trim().isNotEmpty) {
      final cleanClient = effective.clientName.trim();
      if (!db.payees.any((p) => p.toLowerCase() == cleanClient.toLowerCase())) {
        db.payees.add(cleanClient);
        db.payees.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      }
    }

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: isNew ? AuditAction.create : AuditAction.update,
      entity: AuditEntity.transaction,
      id: effective.id,
      summary:
          '${isNew ? "Registrou" : "Atualizou"} NF ${effective.number} (${effective.competenceYM}) — ${brl(effective.amountCents)}',
    );

    if (isPjSimplesEnabled && pjProfile.autoScheduleDasInCash) {
      final affectedBases = <String>[
        effective.competenceYM,
        if (previousComp != null && previousComp != effective.competenceYM)
          previousComp,
      ];
      if (_resyncAffectedScheduledDasMonths(
        affectedBases,
        includeBaseMonth: true,
      )) {
        txModified = true;
      }
    }

    if (txModified) {
      rebuildIndexes();
    }
    save();
    _notify();
  }

  void deletePjInvoice(
    String id, {
    bool deleteLinkedTransactions = false,
  }) {
    final idx = db.pjInvoices.indexWhere((i) => i.id == id);
    if (idx < 0) return;
    final removed = db.pjInvoices.removeAt(idx);
    bool txModified = false;

    if (deleteLinkedTransactions && removed.linkedTxIds.isNotEmpty) {
      final targetIds = removed.linkedTxIds.toSet();
      final prevLen = db.txs.length;
      db.txs.removeWhere(
        (t) => t.auto != true && targetIds.contains(t.id),
      );
      if (db.txs.length != prevLen) {
        txModified = true;
      }
    }

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.transaction,
      id: removed.id,
      summary:
          'Excluiu NF ${removed.number} (${removed.competenceYM}) — ${brl(removed.amountCents)}${deleteLinkedTransactions ? " + lançamento(s) vinculado(s)" : ""}',
    );
    if (isPjSimplesEnabled && pjProfile.autoScheduleDasInCash) {
      if (_resyncAffectedScheduledDasMonths(
        [removed.competenceYM],
        includeBaseMonth: true,
      )) {
        txModified = true;
      }
    }
    if (txModified) {
      rebuildIndexes();
    }
    save();
    _notify();
  }

  /// Copia uma NF existente para um ou mais meses consecutivos usando numeração
  /// sequencial a partir da última NF cadastrada (ou `startingNumber`).
  List<PjInvoiceRecord> copyPjInvoiceToMonths({
    required PjInvoiceRecord source,
    required String startMonthYM,
    required int monthCount,
    int? startingNumber,
    int? issueDay,
    bool createReceivableTx = false,
    String? receivableAccountId,
  }) {
    final count = monthCount.clamp(1, 24);
    final baseNum = startingNumber ??
        (int.tryParse(SimplesNacionalEngine.nextInvoiceNumber(
              db.pjInvoices,
              referenceMonthYM: startMonthYM,
            )) ??
            1);
    final resolvedIssueDay =
        (issueDay ?? (DateTime.tryParse(source.issueDate)?.day ?? 1))
            .clamp(1, 31);

    int? sourceReceiptMonthDelta;
    if (source.expectedReceiptDate != null &&
        source.expectedReceiptDate!.length >= 7 &&
        source.issueDate.length >= 7) {
      final iss = DateTime.tryParse('${source.issueDate.substring(0, 7)}-01');
      final exp = DateTime.tryParse(
          '${source.expectedReceiptDate!.substring(0, 7)}-01');
      if (iss != null && exp != null) {
        sourceReceiptMonthDelta =
            (exp.year - iss.year) * 12 + (exp.month - iss.month);
      }
    }

    final accId = _resolvePjAccountId(receivableAccountId);
    final catName = _resolveIncomeCategory(null);
    final created = <PjInvoiceRecord>[];
    final touchedMonths = <String>{};
    bool txModified = false;

    for (int i = 0; i < count; i++) {
      final targetYM = SimplesNacionalEngine.addMonthsYM(startMonthYM, i);
      final targetIssueIso = SimplesNacionalEngine.shiftDateToMonthYM(
        '${targetYM}-${resolvedIssueDay.toString().padLeft(2, '0')}',
        targetYM,
      );

      String? targetExpectedIso;
      if (pjProfile.defaultReceiptDay != null) {
        targetExpectedIso = SimplesNacionalEngine.computeDefaultReceiptDateIso(
          issueDateIso: targetIssueIso,
          defaultReceiptDay: pjProfile.defaultReceiptDay,
          defaultReceiptMonthOffset: pjProfile.defaultReceiptMonthOffset,
        );
      } else if (source.expectedReceiptDate != null &&
          source.expectedReceiptDate!.isNotEmpty) {
        final expYM = SimplesNacionalEngine.addMonthsYM(
          targetYM,
          sourceReceiptMonthDelta ?? 0,
        );
        targetExpectedIso = SimplesNacionalEngine.shiftDateToMonthYM(
          source.expectedReceiptDate!,
          expYM,
        );
      }

      final newNumber = '${baseNum + i}';
      final linkedIds = <String>[];
      if (createReceivableTx && source.amountCents > 0) {
        final newTxId = uid();
        final txDate = (targetExpectedIso != null && targetExpectedIso.isNotEmpty)
            ? targetExpectedIso
            : targetIssueIso;
        final nfLabel = 'NF: $newNumber';
        final memoText = source.description.isNotEmpty
            ? '$nfLabel // ${source.description}'
            : nfLabel;
        db.txs.add(
          Transaction(
            id: newTxId,
            acc: accId,
            date: txDate,
            payee: source.clientName.isNotEmpty ? source.clientName : 'Cliente',
            cat: catName,
            memo: memoText,
            amt: source.amountCents.abs(),
            rec: false,
          ),
        );
        linkedIds.add(newTxId);
        txModified = true;
      }

      final rec = PjInvoiceRecord(
        number: newNumber,
        issueDate: targetIssueIso,
        competenceYM: targetYM,
        clientName: source.clientName,
        description: source.description,
        amountCents: source.amountCents,
        annexMode: source.annexMode,
        expectedReceiptDate: targetExpectedIso,
        canceled: false,
        linkedTxIds: linkedIds,
      );
      db.pjInvoices.add(rec);
      created.add(rec);
      touchedMonths.add(targetYM);
    }

    if (isPjSimplesEnabled && pjProfile.autoScheduleDasInCash) {
      for (final ym in touchedMonths) {
        if (syncScheduledDasForMonth(ym, persist: false)) {
          txModified = true;
        }
      }
    }

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.create,
      entity: AuditEntity.transaction,
      summary:
          'Copiou NF ${source.number} para $count mês(es) a partir de $startMonthYM (NFs ${created.first.number}..${created.last.number})',
    );

    if (txModified) {
      rebuildIndexes();
    }
    save();
    _notify();
    return created;
  }

  bool _appendNfNumberToTxMemo(String txId, String nfNumber) {
    final cleanNum = nfNumber.trim();
    if (cleanNum.isEmpty) return false;
    final txIdx = db.txs.indexWhere((t) => t.id == txId);
    if (txIdx < 0) return false;
    final tx = db.txs[txIdx];
    if (tx.auto == true) return false;

    final existingNums = PjInvoiceImportService.extractNfNumbersFromText(tx.memo);
    final normNum = cleanNum.toLowerCase().replaceFirst(RegExp(r'^0+'), '');
    final normTarget = normNum.isEmpty ? cleanNum.toLowerCase() : normNum;
    if (existingNums.contains(normTarget)) return false;

    final currentMemo = tx.memo.trim();
    final updatedMemo =
        currentMemo.isEmpty ? 'NF: $cleanNum' : 'NF: $cleanNum // $currentMemo';
    db.txs[txIdx] = tx.copyWith(memo: updatedMemo);
    return true;
  }

  bool _updateLinkedTxAmount(String txId, int invoiceAmountCents) {
    if (invoiceAmountCents <= 0) return false;
    final txIdx = db.txs.indexWhere((t) => t.id == txId);
    if (txIdx < 0) return false;
    final tx = db.txs[txIdx];
    if (tx.auto == true) return false;
    final targetAmt = invoiceAmountCents.abs();
    if (tx.amt == targetAmt) return false;
    db.txs[txIdx] = tx.copyWith(amt: targetAmt);
    return true;
  }

  void linkPjInvoiceTransactions(
    String invoiceId,
    List<String> txIds, {
    bool syncLinkedTxAmount = false,
  }) {
    final idx = db.pjInvoices.indexWhere((i) => i.id == invoiceId);
    if (idx < 0) return;
    final cleaned = txIds
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    final inv = db.pjInvoices[idx];
    db.pjInvoices[idx] = inv.copyWith(linkedTxIds: cleaned);
    bool txModified = false;
    for (final txId in cleaned) {
      if (_appendNfNumberToTxMemo(txId, inv.number)) {
        txModified = true;
      }
    }
    if (syncLinkedTxAmount && cleaned.length == 1 && inv.amountCents > 0) {
      if (_updateLinkedTxAmount(cleaned.single, inv.amountCents)) {
        txModified = true;
      }
    }
    if (txModified) {
      rebuildIndexes();
    }
    save();
    _notify();
  }

  PjInvoiceRecord? linkedInvoiceForTx(String txId) {
    for (final inv in db.pjInvoices) {
      if (inv.linkedTxIds.contains(txId)) return inv;
    }
    return null;
  }

  ({String type, String monthYM, String title, String subtitle, bool isPaid})?
      linkedPjObligationForTx(String txId) {
    for (final d in db.pjDasRecords) {
      if (d.linkedTxId == txId) {
        return (
          type: 'das',
          monthYM: d.monthYM,
          title: 'DAS Simples Nacional · Competência ${fmtMonth(d.monthYM)}',
          subtitle: d.isPaid
              ? 'Status: Pago (${brl(d.paidAmountCents)}) · Vencimento ${fmtDate(d.dueDate)}'
              : 'Status: Agendado (${brl(d.calculatedAmountCents)}) · Vencimento ${fmtDate(d.dueDate)}',
          isPaid: d.isPaid,
        );
      }
    }
    for (final p in db.pjPayrolls) {
      if (p.proLaboreTxId == txId) {
        return (
          type: 'prolabore',
          monthYM: p.monthYM,
          title: 'Pró-labore Líquido · Competência ${fmtMonth(p.monthYM)}',
          subtitle:
              'Bruto ${brl(p.proLaboreGrossCents)} · INSS ${brl(p.inssCents)}${p.irrfCents > 0 ? " · IRRF ${brl(p.irrfCents)}" : ""}',
          isPaid: false,
        );
      }
      if (p.inssTxId == txId) {
        return (
          type: 'inss',
          monthYM: p.monthYM,
          title:
              'INSS sobre Pró-labore (11%) · Competência ${fmtMonth(p.monthYM)}',
          subtitle:
              'Base Pró-labore ${brl(p.proLaboreGrossCents)} · Gerado pela folha PJ',
          isPaid: false,
        );
      }
      if (p.irrfTxId == txId) {
        return (
          type: 'irrf',
          monthYM: p.monthYM,
          title: 'IRRF sobre Pró-labore · Competência ${fmtMonth(p.monthYM)}',
          subtitle:
              'Base Pró-labore ${brl(p.proLaboreGrossCents)} · Gerado pela folha PJ',
          isPaid: false,
        );
      }
    }
    for (final l in db.pjProfitDistributions) {
      if (l.linkedTxId == txId) {
        return (
          type: 'profit',
          monthYM: l.competenceYM,
          title:
              '${l.isAnticipation ? "Antecipação de Lucros" : "Distribuição de Lucros"} · ${l.partnerName}',
          subtitle:
              'Competência ${fmtMonth(l.competenceYM)} · ${brl(l.amountCents)} · Não compõe Fator R',
          isPaid: false,
        );
      }
    }
    return null;
  }

  void upsertPjProfitDistribution(
    PjProfitDistributionRecord record, {
    bool createCashTx = false,
    String? accountId,
    bool updateLinkedTxAmount = false,
  }) {
    var effective = record;
    bool txModified = false;

    if (createCashTx &&
        (effective.linkedTxId == null || effective.linkedTxId!.isEmpty) &&
        effective.amountCents > 0) {
      final accId = _resolvePjAccountId(accountId);
      final catName =
          _resolveExpenseCategory(pjProfile.defaultProfitDistributionCategory);
      final kindLabel = effective.isAnticipation
          ? 'Antecipação de Lucros'
          : 'Distribuição de Lucros';
      final memoText = effective.memo.trim().isNotEmpty
          ? '$kindLabel (${effective.competenceYM}) — ${effective.memo.trim()}'
          : '$kindLabel (${effective.competenceYM})';
      final newTxId = uid();
      db.txs.add(
        Transaction(
          id: newTxId,
          acc: accId,
          date: effective.paymentDate,
          payee: effective.partnerName.trim().isNotEmpty
              ? effective.partnerName.trim()
              : 'Sócio',
          cat: catName,
          memo: memoText,
          amt: -effective.amountCents.abs(),
          rec: false,
        ),
      );
      effective = effective.copyWith(linkedTxId: newTxId);
      txModified = true;
    } else if (updateLinkedTxAmount &&
        effective.linkedTxId != null &&
        effective.linkedTxId!.isNotEmpty &&
        effective.amountCents > 0) {
      final txIdx = db.txs.indexWhere((t) => t.id == effective.linkedTxId);
      if (txIdx >= 0 &&
          db.txs[txIdx].auto != true &&
          db.txs[txIdx].amt != -effective.amountCents.abs()) {
        db.txs[txIdx] = db.txs[txIdx].copyWith(
          amt: -effective.amountCents.abs(),
        );
        txModified = true;
      }
    }

    final idx =
        db.pjProfitDistributions.indexWhere((r) => r.id == effective.id);
    final isNew = idx < 0;
    if (isNew) {
      db.pjProfitDistributions.add(effective);
    } else {
      db.pjProfitDistributions[idx] = effective;
    }

    final cleanPartner = effective.partnerName.trim();
    if (cleanPartner.isNotEmpty &&
        !db.payees
            .any((p) => p.toLowerCase() == cleanPartner.toLowerCase())) {
      db.payees.add(cleanPartner);
      db.payees.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    }

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: isNew ? AuditAction.create : AuditAction.update,
      entity: AuditEntity.transaction,
      id: effective.id,
      summary:
          '${isNew ? "Registrou" : "Atualizou"} ${effective.isAnticipation ? "antecipação" : "distribuição"} de lucros (${effective.partnerName} · ${effective.competenceYM}) — ${brl(effective.amountCents)}',
    );

    if (txModified) {
      rebuildIndexes();
    }
    save();
    _notify();
  }

  /// Atualiza o valor (e opcionalmente o sócio) da distribuição de lucros
  /// vinculada a [txId] quando o lançamento é editado diretamente no caixa.
  void syncProfitDistributionFromTx(
    String txId, {
    required int newAmountCents,
    String? newPartnerName,
  }) {
    if (newAmountCents <= 0) return;
    final idx =
        db.pjProfitDistributions.indexWhere((r) => r.linkedTxId == txId);
    if (idx < 0) return;
    final prev = db.pjProfitDistributions[idx];
    final updated = prev.copyWith(
      amountCents: newAmountCents,
      partnerName: (newPartnerName != null && newPartnerName.trim().isNotEmpty)
          ? newPartnerName.trim()
          : prev.partnerName,
    );
    db.pjProfitDistributions[idx] = updated;

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.transaction,
      id: updated.id,
      summary:
          'Atualizou ${updated.isAnticipation ? "antecipação" : "distribuição"} de lucros pelo extrato (${updated.partnerName} · ${updated.competenceYM}) — ${brl(updated.amountCents)}',
    );

    save();
    _notify();
  }

  void deletePjProfitDistribution(
    String id, {
    bool deleteLinkedTransaction = false,
  }) {
    final idx = db.pjProfitDistributions.indexWhere((r) => r.id == id);
    if (idx < 0) return;
    final removed = db.pjProfitDistributions.removeAt(idx);
    bool txModified = false;

    if (deleteLinkedTransaction &&
        removed.linkedTxId != null &&
        removed.linkedTxId!.isNotEmpty) {
      final prevLen = db.txs.length;
      db.txs.removeWhere(
        (t) => t.auto != true && t.id == removed.linkedTxId,
      );
      if (db.txs.length != prevLen) {
        txModified = true;
      }
    }

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.transaction,
      id: removed.id,
      summary:
          'Excluiu distribuição de lucros (${removed.partnerName} · ${removed.competenceYM}) — ${brl(removed.amountCents)}',
    );

    if (txModified) {
      rebuildIndexes();
    }
    save();
    _notify();
  }

  void attachTxToPjInvoice(String txId, String? invoiceId) {
    bool changed = false;
    bool txModified = false;
    for (int i = 0; i < db.pjInvoices.length; i++) {
      final inv = db.pjInvoices[i];
      if (inv.id == invoiceId) {
        if (!inv.linkedTxIds.contains(txId)) {
          db.pjInvoices[i] =
              inv.copyWith(linkedTxIds: [...inv.linkedTxIds, txId]);
          changed = true;
        }
        if (_appendNfNumberToTxMemo(txId, inv.number)) {
          txModified = true;
          changed = true;
        }
      } else if (inv.linkedTxIds.contains(txId)) {
        db.pjInvoices[i] = inv.copyWith(
          linkedTxIds: inv.linkedTxIds.where((id) => id != txId).toList(),
        );
        changed = true;
      }
    }
    if (txModified) {
      rebuildIndexes();
    }
    if (changed) {
      save();
      _notify();
    }
  }

  String? _upsertScheduledPayrollTx({
    required String? existingTxId,
    required String accId,
    required String dateIso,
    required String payee,
    required String cat,
    required String memo,
    required int absAmountCents,
    bool updateAmount = true,
    bool forceUpdateReconciledAmount = false,
  }) {
    if (absAmountCents <= 0) {
      if (existingTxId != null) {
        final idx = db.txs.indexWhere((t) => t.id == existingTxId && !t.rec);
        if (idx >= 0) db.txs.removeAt(idx);
      }
      return null;
    }
    if (existingTxId != null) {
      final idx = db.txs.indexWhere((t) => t.id == existingTxId);
      if (idx >= 0) {
        if (!db.txs[idx].rec) {
          db.txs[idx] = db.txs[idx].copyWith(
            acc: accId,
            date: dateIso,
            payee: payee,
            cat: cat,
            memo: memo,
            amt: updateAmount ? -absAmountCents.abs() : db.txs[idx].amt,
          );
        } else if (updateAmount && forceUpdateReconciledAmount) {
          db.txs[idx] = db.txs[idx].copyWith(
            amt: -absAmountCents.abs(),
          );
        }
        return existingTxId;
      }
    }
    final newId = uid();
    db.txs.add(
      Transaction(
        id: newId,
        acc: accId,
        date: dateIso,
        payee: payee,
        cat: cat,
        memo: memo,
        amt: -absAmountCents.abs(),
        rec: false,
      ),
    );
    return newId;
  }

  void upsertPjPayroll(
    PjPayrollRecord payroll, {
    bool syncCashTransactions = false,
    String? accountId,
    String? payeeName,
    bool updateProLaboreTxAmount = true,
    bool forceUpdateReconciledProLabore = false,
  }) {
    var effective = payroll;
    bool txModified = false;

    final existingIdx = db.pjPayrolls.indexWhere(
        (p) => p.id == effective.id || p.monthYM == effective.monthYM);
    final prev = existingIdx >= 0 ? db.pjPayrolls[existingIdx] : null;

    if (syncCashTransactions && effective.proLaboreGrossCents > 0) {
      final nextYM = SimplesNacionalEngine.addMonthsYM(effective.monthYM, 1);
      final accId = _resolvePjAccountId(accountId);
      final proLaboreCat =
          _resolveExpenseCategory(pjProfile.defaultProLaboreCategory);
      final inssCat = _resolveExpenseCategory(pjProfile.defaultInssCategory);
      final irrfCat = _resolveExpenseCategory(pjProfile.defaultIrrfCategory);
      final partnerPayee = (payeeName != null && payeeName.trim().isNotEmpty)
          ? payeeName.trim()
          : (effective.proLaborePayee ??
              pjProfile.defaultProLaborePayee ??
              'Sócio (Pró-labore)');

      final netTxId = _upsertScheduledPayrollTx(
        existingTxId: effective.proLaboreTxId ?? prev?.proLaboreTxId,
        accId: accId,
        dateIso: '$nextYM-01',
        payee: partnerPayee,
        cat: proLaboreCat,
        memo: 'Pró-labore líquido competência ${effective.monthYM}',
        absAmountCents: effective.netProLaboreCents,
        updateAmount: updateProLaboreTxAmount,
        forceUpdateReconciledAmount: forceUpdateReconciledProLabore,
      );
      final inssTxId = _upsertScheduledPayrollTx(
        existingTxId: effective.inssTxId ?? prev?.inssTxId,
        accId: accId,
        dateIso: '$nextYM-20',
        payee: 'Receita Federal — INSS Pró-labore',
        cat: inssCat,
        memo: 'INSS 11% s/ Pró-labore competência ${effective.monthYM}',
        absAmountCents: effective.inssCents,
      );
      final irrfTxId = _upsertScheduledPayrollTx(
        existingTxId: effective.irrfTxId ?? prev?.irrfTxId,
        accId: accId,
        dateIso: '$nextYM-20',
        payee: 'Receita Federal — IRRF Pró-labore',
        cat: irrfCat,
        memo: 'IRRF s/ Pró-labore competência ${effective.monthYM}',
        absAmountCents: effective.irrfCents,
      );

      final linked = <String>{
        ...effective.linkedTxIds,
        if (netTxId != null) netTxId,
        if (inssTxId != null) inssTxId,
        if (irrfTxId != null) irrfTxId,
      }.toList();

      effective = effective.copyWith(
        proLaborePayee: partnerPayee,
        proLaboreTxId: netTxId,
        clearProLaboreTxId: netTxId == null,
        inssTxId: inssTxId,
        clearInssTxId: inssTxId == null,
        irrfTxId: irrfTxId,
        clearIrrfTxId: irrfTxId == null,
        linkedTxIds: linked,
      );
      txModified = true;
    } else if (effective.proLaboreTxId != null &&
        effective.proLaboreTxId!.isNotEmpty &&
        effective.netProLaboreCents > 0 &&
        updateProLaboreTxAmount &&
        forceUpdateReconciledProLabore) {
      final txIdx =
          db.txs.indexWhere((t) => t.id == effective.proLaboreTxId);
      if (txIdx >= 0 &&
          db.txs[txIdx].auto != true &&
          db.txs[txIdx].amt != -effective.netProLaboreCents.abs()) {
        db.txs[txIdx] = db.txs[txIdx].copyWith(
          amt: -effective.netProLaboreCents.abs(),
        );
        txModified = true;
      }
    }

    if (existingIdx < 0) {
      db.pjPayrolls.add(effective);
    } else {
      db.pjPayrolls[existingIdx] = effective;
    }

    if (_resyncAffectedScheduledDasMonths([
      effective.monthYM,
      if (prev != null) prev.monthYM,
    ])) {
      txModified = true;
    }

    if (txModified) {
      rebuildIndexes();
    }
    save();
    _notify();
  }

  /// Atualiza o registro de Pró-labore vinculado a [txId] a partir do valor
  /// líquido editado no caixa, recalculando bruto, INSS e IRRF e atualizando
  /// guias não conciliadas de INSS/IRRF quando já vinculadas.
  void syncPayrollFromProLaboreTx(
    String txId, {
    required int newNetCents,
    String? newPayee,
  }) {
    if (newNetCents <= 0) return;
    final idx = db.pjPayrolls.indexWhere((p) => p.proLaboreTxId == txId);
    if (idx < 0) return;
    final prev = db.pjPayrolls[idx];
    final calc = SimplesNacionalEngine.computeProLaboreFromNet(newNetCents);
    final nextYM = SimplesNacionalEngine.addMonthsYM(prev.monthYM, 1);
    final inssCat = _resolveExpenseCategory(pjProfile.defaultInssCategory);
    final irrfCat = _resolveExpenseCategory(pjProfile.defaultIrrfCategory);
    final accId = db.txs.where((t) => t.id == txId).firstOrNull?.acc ??
        _resolvePjAccountId(null);

    String? nextInssTxId = prev.inssTxId;
    String? nextIrrfTxId = prev.irrfTxId;
    bool txModified = false;

    if (prev.inssTxId != null && prev.inssTxId!.isNotEmpty) {
      nextInssTxId = _upsertScheduledPayrollTx(
        existingTxId: prev.inssTxId,
        accId: accId,
        dateIso: '$nextYM-20',
        payee: 'Receita Federal — INSS Pró-labore',
        cat: inssCat,
        memo: 'INSS 11% s/ Pró-labore competência ${prev.monthYM}',
        absAmountCents: calc.inssCents,
      );
      txModified = true;
    }
    if (prev.irrfTxId != null && prev.irrfTxId!.isNotEmpty) {
      nextIrrfTxId = _upsertScheduledPayrollTx(
        existingTxId: prev.irrfTxId,
        accId: accId,
        dateIso: '$nextYM-20',
        payee: 'Receita Federal — IRRF Pró-labore',
        cat: irrfCat,
        memo: 'IRRF s/ Pró-labore competência ${prev.monthYM}',
        absAmountCents: calc.irrfCents,
      );
      txModified = true;
    } else if (calc.irrfCents > 0 && prev.inssTxId != null) {
      nextIrrfTxId = _upsertScheduledPayrollTx(
        existingTxId: null,
        accId: accId,
        dateIso: '$nextYM-20',
        payee: 'Receita Federal — IRRF Pró-labore',
        cat: irrfCat,
        memo: 'IRRF s/ Pró-labore competência ${prev.monthYM}',
        absAmountCents: calc.irrfCents,
      );
      txModified = true;
    }

    final linked = <String>{
      ...prev.linkedTxIds.where((id) =>
          id != prev.inssTxId && id != prev.irrfTxId),
      txId,
      if (nextInssTxId != null) nextInssTxId,
      if (nextIrrfTxId != null) nextIrrfTxId,
    }.toList();

    db.pjPayrolls[idx] = prev.copyWith(
      proLaboreGrossCents: calc.grossCents,
      inssCents: calc.inssCents,
      irrfCents: calc.irrfCents,
      proLaborePayee: (newPayee != null && newPayee.trim().isNotEmpty)
          ? newPayee.trim()
          : prev.proLaborePayee,
      inssTxId: nextInssTxId,
      clearInssTxId: nextInssTxId == null,
      irrfTxId: nextIrrfTxId,
      clearIrrfTxId: nextIrrfTxId == null,
      linkedTxIds: linked,
    );

    if (_resyncAffectedScheduledDasMonths([prev.monthYM])) {
      txModified = true;
    }

    if (txModified) {
      rebuildIndexes();
    }
    save();
    _notify();
  }

  void deletePjPayroll(String id) {
    final removedMonths = db.pjPayrolls
        .where((p) => p.id == id)
        .map((p) => p.monthYM)
        .toList();
    db.pjPayrolls.removeWhere((p) => p.id == id);
    if (_resyncAffectedScheduledDasMonths(removedMonths)) {
      rebuildIndexes();
    }
    save();
    _notify();
  }

  void repeatProLaboreForMonth(
    String monthYM, {
    int? amountCents,
    bool syncCashTransactions = true,
  }) {
    final amt = amountCents ?? pjProfile.defaultProLaboreGrossCents;
    if (amt <= 0) return;
    final taxes = SimplesNacionalEngine.computeProLaboreTaxes(amt);
    upsertPjPayroll(
      PjPayrollRecord(
        id: 'pay_$monthYM',
        monthYM: monthYM,
        proLaboreGrossCents: amt,
        inssCents: taxes.inssCents,
        irrfCents: taxes.irrfCents,
        proLaborePayee: pjProfile.defaultProLaborePayee,
        memo: 'Pró-labore mensal',
      ),
      syncCashTransactions: syncCashTransactions,
    );
  }

  void savePjMonthlyHistoryBatch(
    Map<String, ({int grossRevenueCents, int payrollGrossCents})> entries,
  ) {
    final current = db.pjProfile ?? PjSimplesProfile(enabled: true);
    final updatedHist =
        Map<String, PjMonthlyHistoryEntry>.from(current.monthlyHistory);
    entries.forEach((ym, val) {
      final cleanYm = ym.trim();
      if (cleanYm.isEmpty) return;
      if (val.grossRevenueCents <= 0 && val.payrollGrossCents <= 0) {
        updatedHist.remove(cleanYm);
      } else {
        updatedHist[cleanYm] = PjMonthlyHistoryEntry(
          monthYM: cleanYm,
          grossRevenueCents: val.grossRevenueCents,
          payrollGrossCents: val.payrollGrossCents,
        );
      }
    });
    db.pjProfile = current.copyWith(monthlyHistory: updatedHist);
    if (_resyncAffectedScheduledDasMonths(entries.keys)) {
      rebuildIndexes();
    }
    save();
    _notify();
  }

  void markPjDasAsPaid({
    required String monthYM,
    required int paidAmountCents,
    required String paidDate,
    int? calculatedAmountCents,
    String? payFromAccountId,
    String memo = '',
  }) {
    final existingIdx = db.pjDasRecords.indexWhere((d) => d.monthYM == monthYM);
    final existing = existingIdx >= 0 ? db.pjDasRecords[existingIdx] : null;
    String? linkedTxId = existing?.linkedTxId;
    bool txModified = false;

    final catName = _resolveExpenseCategory(pjProfile.defaultDasCategory);

    if (linkedTxId != null) {
      final txIdx = db.txs.indexWhere((t) => t.id == linkedTxId);
      if (txIdx >= 0) {
        final targetAcc = (payFromAccountId != null &&
                payFromAccountId.trim().isNotEmpty &&
                accById(payFromAccountId.trim()) != null)
            ? payFromAccountId.trim()
            : db.txs[txIdx].acc;
        final prevPayee = db.txs[txIdx].payee;
        final normalizedPayee =
            prevPayee.startsWith('Receita Federal — DAS Simples Nacional')
                ? 'Receita Federal — DAS Simples Nacional'
                : prevPayee;
        final resolvedMemo = memo.isNotEmpty
            ? (memo.contains(monthYM) ? memo : '$memo (competência $monthYM)')
            : 'Pagamento DAS Simples Nacional competência $monthYM';
        db.txs[txIdx] = db.txs[txIdx].copyWith(
          acc: targetAcc,
          date: paidDate,
          payee: normalizedPayee,
          cat: catName,
          amt: -paidAmountCents.abs(),
          rec: true,
          memo: resolvedMemo,
        );
        txModified = true;
      } else {
        linkedTxId = null;
      }
    }

    if (linkedTxId == null &&
        payFromAccountId != null &&
        payFromAccountId.trim().isNotEmpty) {
      final acc = accById(payFromAccountId.trim());
      if (acc != null) {
        final txId = uid();
        final resolvedMemo = memo.isNotEmpty
            ? (memo.contains(monthYM) ? memo : '$memo (competência $monthYM)')
            : 'Pagamento DAS Simples Nacional competência $monthYM';
        db.txs.add(
          Transaction(
            id: txId,
            acc: acc.id,
            date: paidDate,
            payee: 'Receita Federal — DAS Simples Nacional',
            cat: catName,
            memo: resolvedMemo,
            amt: -paidAmountCents.abs(),
            rec: true,
          ),
        );
        linkedTxId = txId;
        txModified = true;
      }
    }

    final dueDate = SimplesNacionalEngine.dasDueDateForMonth(monthYM);
    db.pjDasRecords.removeWhere((d) => d.monthYM == monthYM);
    db.pjDasRecords.add(
      PjDasRecord(
        id: 'das_$monthYM',
        monthYM: monthYM,
        calculatedAmountCents:
            (calculatedAmountCents ?? existing?.calculatedAmountCents ?? paidAmountCents)
                .abs(),
        paidAmountCents: paidAmountCents.abs(),
        dueDate: dueDate,
        paidDate: paidDate,
        linkedTxId: linkedTxId,
        memo: memo,
      ),
    );
    if (txModified) {
      rebuildIndexes();
    }
    save();
    _notify();
  }

  void deletePjDasRecord(String id) {
    db.pjDasRecords.removeWhere((d) => d.id == id);
    save();
    _notify();
  }

  ({int importedCount, int linkedCount, int createdTxCount})
      importPjInvoicesBatch({
    required List<PjInvoiceImportDraft> drafts,
    required String targetAccountId,
    required String targetCategory,
    bool markCreatedTxAsReconciled = false,
    bool syncDasForCurrentAndFutureMonths = true,
  }) {
    final selected = drafts.where((d) => d.selected).toList();
    if (selected.isEmpty) {
      return (importedCount: 0, linkedCount: 0, createdTxCount: 0);
    }

    final accId = _resolvePjAccountId(targetAccountId);
    final catName = _resolveIncomeCategory(targetCategory);

    int importedCount = 0;
    int linkedCount = 0;
    int createdTxCount = 0;
    bool txModified = false;
    bool payeesModified = false;
    final touchedMonths = <String>{};

    for (final d in selected) {
      final linkedIds = <String>[];

      if (d.cashAction == PjImportCashAction.linkExisting &&
          d.matchedTxId != null &&
          d.matchedTxId!.isNotEmpty) {
        linkedIds.add(d.matchedTxId!);
        if (_appendNfNumberToTxMemo(d.matchedTxId!, d.number)) {
          txModified = true;
        }
        linkedCount++;
      } else if (d.cashAction == PjImportCashAction.createReceivable &&
          !d.canceled &&
          d.amountCents > 0) {
        final newTxId = uid();
        final txDate = (d.expectedReceiptDate != null &&
                d.expectedReceiptDate!.isNotEmpty)
            ? d.expectedReceiptDate!
            : d.issueDate;
        final nfLabel = d.number.isNotEmpty ? 'NF: ${d.number}' : 'NF';
        final memoText = d.description.isNotEmpty
            ? '$nfLabel // ${d.description}'
            : nfLabel;
        db.txs.add(
          Transaction(
            id: newTxId,
            acc: accId,
            date: txDate,
            payee: d.clientName.isNotEmpty ? d.clientName : 'Cliente',
            cat: catName,
            memo: memoText,
            amt: d.amountCents.abs(),
            rec: markCreatedTxAsReconciled,
          ),
        );
        linkedIds.add(newTxId);
        createdTxCount++;
        txModified = true;
      }

      db.pjInvoices.add(
        PjInvoiceRecord(
          number: d.number,
          issueDate: d.issueDate,
          competenceYM: d.competenceYM,
          clientName: d.clientName,
          description: d.description,
          amountCents: d.amountCents,
          annexMode: d.annexMode,
          expectedReceiptDate: d.expectedReceiptDate,
          canceled: d.canceled,
          linkedTxIds: linkedIds,
        ),
      );
      if (d.competenceYM.isNotEmpty) touchedMonths.add(d.competenceYM);
      importedCount++;

      final cleanClient = d.clientName.trim();
      if (cleanClient.isNotEmpty &&
          !db.payees.any((p) => p.toLowerCase() == cleanClient.toLowerCase())) {
        db.payees.add(cleanClient);
        payeesModified = true;
      }
    }

    if (payeesModified) {
      db.payees.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    }

    if (syncDasForCurrentAndFutureMonths &&
        isPjSimplesEnabled &&
        pjProfile.autoScheduleDasInCash) {
      final currentYM = todayISO().substring(0, 7);
      for (final ym in touchedMonths) {
        if (ym.compareTo(currentYM) >= 0) {
          if (syncScheduledDasForMonth(ym, persist: false)) {
            txModified = true;
          }
        }
      }
    }

    if (txModified) {
      rebuildIndexes();
    }

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.importBatch,
      entity: AuditEntity.transaction,
      summary:
          'Importou $importedCount NF(s) PJ ($linkedCount vinculada(s), $createdTxCount lançamento(s) gerado(s))',
    );

    save();
    _notify();
    return (
      importedCount: importedCount,
      linkedCount: linkedCount,
      createdTxCount: createdTxCount,
    );
  }
}
