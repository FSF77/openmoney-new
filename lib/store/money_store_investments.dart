part of 'money_store.dart';

extension MoneyStoreInvestments on MoneyStore {
  // =========================================================================
  // CARTEIRA DE INVESTIMENTOS
  // =========================================================================

  void setInvestDividendCategory(String cat) {
    final trimmed = cat.trim();
    if (trimmed.isEmpty) return;
    investDividendCategory = trimmed;
    final cfg = _readConfig();
    cfg['investDividendCategory'] = trimmed;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  void setInvestIrCategory(String cat) {
    final trimmed = cat.trim();
    if (trimmed.isEmpty) return;
    investIrCategory = trimmed;
    final cfg = _readConfig();
    cfg['investIrCategory'] = trimmed;
    _writeConfig(cfg);
    _syncPreferencesOnWeb();
    _notify();
  }

  /// Garante que a categoria (e seu pai, se houver ` › `) exista em `db.cats`.
  void ensureCategoryPath(String path, {String type = 'Despesa'}) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return;
    final parts = trimmed.split(kCategorySep);
    final parentName = parts[0].trim();
    if (parentName.isEmpty) return;
    bool changed = false;

    final hasParent = db.cats.any(
      (c) =>
          c.parent == null &&
          c.type == type &&
          c.name.toLowerCase() == parentName.toLowerCase(),
    );
    if (!hasParent) {
      db.cats.add(CategoryItem(name: parentName, parent: null, type: type));
      changed = true;
    }

    if (parts.length > 1) {
      final subName = parts[1].trim();
      if (subName.isNotEmpty) {
        final hasSub = db.cats.any(
          (c) =>
              c.parent != null &&
              c.parent!.toLowerCase() == parentName.toLowerCase() &&
              c.type == type &&
              c.name.toLowerCase() == subName.toLowerCase(),
        );
        if (!hasSub) {
          db.cats.add(
            CategoryItem(name: subName, parent: parentName, type: type),
          );
          changed = true;
        }
      }
    }

    if (changed) {
      db.cats.sort(byCatSort);
      save();
    }
  }

  PortfolioSummary portfolioSummary({String? accountId, String? targetCurrency}) {
    return InvestmentEngine.computePortfolio(
      db,
      accountId: accountId,
      targetCurrency: targetCurrency,
    );
  }

  /// Valor atualizado bruto da carteira na moeda base (ou da conta especificada).
  int portfolioMarketValue({String? accountId, String? targetCurrency}) {
    return portfolioSummary(
      accountId: accountId,
      targetCurrency: targetCurrency,
    ).totalMarketValueGrossCents;
  }

  /// Caixa livre somado nas contas de Investimento (ou em uma conta específica).
  int investmentCashBalance({String? accountId, bool predicted = false}) {
    int sum = 0;
    for (final a in db.accounts) {
      if (accountId != null) {
        if (a.id == accountId) sum += balance(a, predicted: predicted);
      } else if (a.type == 'Investimento' && a.isActive) {
        sum += convertToBase(balance(a, predicted: predicted), a.effectiveCurrency);
      }
    }
    return sum;
  }

  /// Saldo total atualizado da conta: para contas 'Investimento' com ativos,
  /// retorna Caixa Livre + Valor Atualizado dos Ativos (convertido para moeda da conta).
  int accountTotalBalance(Account a, {bool predicted = false}) {
    final cash = balance(a, predicted: predicted);
    if (a.type != 'Investimento') return cash;
    final hasAssets = db.investAssets.any((ast) => ast.accountId == a.id) ||
        db.investOps.any((op) => op.accountId == a.id);
    if (!hasAssets) return cash;
    final market = portfolioMarketValue(
      accountId: a.id,
      targetCurrency: a.effectiveCurrency,
    );
    return cash + market;
  }

  InvestAsset? investAssetById(String? id) {
    if (id == null) return null;
    for (final a in db.investAssets) {
      if (a.id == id) return a;
    }
    return null;
  }

  void addOrUpdateInvestAsset(InvestAsset asset) {
    final idx = db.investAssets.indexWhere((a) => a.id == asset.id);
    if (idx >= 0) {
      final oldAsset = db.investAssets[idx];
      db.investAssets[idx] = asset;
      if (oldAsset.accountId != asset.accountId) {
        for (int i = 0; i < db.investOps.length; i++) {
          final op = db.investOps[i];
          if (op.assetId == asset.id && op.accountId == oldAsset.accountId) {
            db.investOps[i] = op.copyWith(accountId: asset.accountId);
            if (op.linkedTxId != null) {
              final txIdx = db.txs.indexWhere((t) => t.id == op.linkedTxId);
              if (txIdx >= 0) {
                db.txs[txIdx] = db.txs[txIdx].copyWith(acc: asset.accountId);
              }
            }
            if (op.linkedTaxTxId != null) {
              final taxIdx = db.txs.indexWhere((t) => t.id == op.linkedTaxTxId);
              if (taxIdx >= 0) {
                db.txs[taxIdx] = db.txs[taxIdx].copyWith(acc: asset.accountId);
              }
            }
          }
        }
        _indexesDirty = true;
      }
    } else {
      db.investAssets.add(asset);
    }
    save();
  }

  void deleteInvestAsset(String assetId, {bool deleteLinkedTxs = true}) {
    final ops = db.investOps.where((o) => o.assetId == assetId).toList();
    for (final op in ops) {
      if (deleteLinkedTxs && op.linkedTxId != null) {
        db.txs.removeWhere((t) => t.id == op.linkedTxId);
      }
      if (deleteLinkedTxs && op.linkedTaxTxId != null) {
        db.txs.removeWhere((t) => t.id == op.linkedTaxTxId);
      }
    }
    db.investOps.removeWhere((o) => o.assetId == assetId);
    db.investAssets.removeWhere((a) => a.id == assetId);
    _indexesDirty = true;
    save();
  }

  static String? _extractMergeTag(InvestAsset asset) {
    final name = asset.name.trim();
    final slashIdx = name.lastIndexOf('/');
    if (slashIdx >= 0 && slashIdx + 1 < name.length) {
      final after = name.substring(slashIdx + 1).trim();
      if (after.isNotEmpty) return after;
    }
    if (asset.ratePct != null && asset.ratePct! > 0) {
      final rateStr = asset.ratePct!.toStringAsFixed(2).replaceAll('.', ',');
      return '${asset.indexer?.label ?? 'Taxa'} $rateStr%';
    }
    return asset.displayCode.isNotEmpty ? asset.displayCode : null;
  }

  static String? _appendMergeTagToMemo(String? memo, String? tag) {
    if (tag == null || tag.trim().isEmpty) return memo;
    final cleanTag = tag.trim();
    final existing = (memo ?? '').trim();
    if (existing.toLowerCase().contains(cleanTag.toLowerCase())) {
      return memo;
    }
    return existing.isEmpty ? cleanTag : '$existing · $cleanTag';
  }

  /// Consolida múltiplos ativos (`sourceAssetIds`) dentro de `targetAssetId`:
  /// reaponta operações e alocações de planos de aporte sem alterar lançamentos
  /// de caixa (`linkedTxId` / `db.txs`), preservando opcionalmente a taxa/nome
  /// original no `memo` de cada operação.
  int mergeInvestAssets({
    required String targetAssetId,
    required List<String> sourceAssetIds,
    bool preserveSourceRateInMemo = true,
    bool preserveTargetRateInMemo = false,
  }) {
    final targetIdx = db.investAssets.indexWhere((a) => a.id == targetAssetId);
    if (targetIdx < 0) return 0;
    final target = db.investAssets[targetIdx];

    final sourceMap = <String, InvestAsset>{};
    for (final id in sourceAssetIds) {
      if (id == targetAssetId) continue;
      final found = db.investAssets.where((a) => a.id == id);
      if (found.isNotEmpty) {
        sourceMap[id] = found.first;
      }
    }
    if (sourceMap.isEmpty) return 0;

    final targetTag =
        preserveTargetRateInMemo ? _extractMergeTag(target) : null;

    int movedOps = 0;
    for (int i = 0; i < db.investOps.length; i++) {
      final op = db.investOps[i];
      if (op.assetId == targetAssetId && targetTag != null) {
        final nextMemo = _appendMergeTagToMemo(op.memo, targetTag);
        if (nextMemo != op.memo) {
          db.investOps[i] = op.copyWith(memo: nextMemo);
        }
        continue;
      }
      final src = sourceMap[op.assetId];
      if (src == null) continue;
      final srcTag = preserveSourceRateInMemo ? _extractMergeTag(src) : null;
      db.investOps[i] = op.copyWith(
        assetId: targetAssetId,
        memo: _appendMergeTagToMemo(op.memo, srcTag),
      );
      movedOps++;
    }

    // Consolida alocações de planos de aporte que apontavam para os ativos mesclados
    for (int p = 0; p < db.investPlans.length; p++) {
      final plan = db.investPlans[p];
      final hasMerged =
          plan.allocations.any((al) => sourceMap.containsKey(al.assetId));
      if (!hasMerged) continue;
      final consolidated = <String, InvestPlanAllocation>{};
      for (final al in plan.allocations) {
        final destId =
            sourceMap.containsKey(al.assetId) ? targetAssetId : al.assetId;
        final prev = consolidated[destId];
        if (prev == null) {
          consolidated[destId] = al.copyWith(assetId: destId);
        } else {
          consolidated[destId] = prev.copyWith(
            percent: prev.percent + al.percent,
            fixedAmountCents: prev.fixedAmountCents + al.fixedAmountCents,
          );
        }
      }
      plan.allocations = consolidated.values.toList();
    }

    db.investAssets.removeWhere((a) => sourceMap.containsKey(a.id));
    _indexesDirty = true;
    save();
    return movedOps;
  }

  void updateAssetManualPrice(
    String assetId,
    int priceCents, {
    bool manual = true,
  }) {
    final idx = db.investAssets.indexWhere((a) => a.id == assetId);
    if (idx < 0) return;
    db.investAssets[idx] = db.investAssets[idx].copyWith(
      currentPriceCents: priceCents,
      manualPrice: manual,
      priceUpdatedAt: DateTime.now().toIso8601String(),
      priceSource: manual ? 'Manual' : db.investAssets[idx].priceSource,
    );
    save();
  }

  bool _isCustodyOpType(InvestOpType t) =>
      t == InvestOpType.buy ||
      t == InvestOpType.sell ||
      t == InvestOpType.initialPosition ||
      t == InvestOpType.split ||
      t == InvestOpType.inplit ||
      t == InvestOpType.bonus ||
      t == InvestOpType.comeCotas;

  bool _isLinkedTxReconciled(InvestOperation op) {
    final txId = op.linkedTxId;
    if (txId == null || txId.isEmpty) return false;
    for (final t in db.txs) {
      if (t.id == txId) return t.rec;
    }
    return false;
  }

  String _clampedDateIso(int year, int month, int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    final clamped = day.clamp(1, lastDay);
    return '$year-${month.toString().padLeft(2, '0')}-${clamped.toString().padLeft(2, '0')}';
  }

  String _resolveForecastEndIso(String? rawIso, DateTime now) {
    if (rawIso != null) {
      final trimmed = rawIso.trim();
      final parts = trimmed.split('-');
      if (parts.length == 3) {
        final y = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        final d = int.tryParse(parts[2]);
        if (y != null && m != null && d != null && m >= 1 && m <= 12 && d >= 1) {
          final dt = DateTime(y, m, d);
          if (dt.year == y && dt.month == m && dt.day == d) {
            return '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
          }
        }
      }
    }
    return '${now.year}-12-31';
  }

  int get pendingEstimatedDividendsCount => db.investOps
      .where((o) => o.isEstimated && !_isLinkedTxReconciled(o))
      .length;

  /// Recalcula quantidades e valores das previsões futuras (`isEstimated == true`
  /// e não conciliadas) de um ativo após compras, vendas, splits ou exclusões.
  /// Se a posição em uma corretora zerar (`qty <= 0`), remove as previsões futuras dela.
  void recalculateEstimatedDividendsForAsset(
    String assetId, {
    bool saveAfter = true,
  }) {
    final estimatedOps = db.investOps
        .where((o) =>
            o.assetId == assetId &&
            o.isEstimated &&
            !_isLinkedTxReconciled(o))
        .toList();
    if (estimatedOps.isEmpty) return;

    final asset = investAssetById(assetId);
    final cls = asset?.assetClass ?? InvestAssetClass.fii;
    final cur = asset?.currency ?? baseCurrency;
    var changed = false;

    for (final op in estimatedOps) {
      final qtyByAcc = InvestmentEngine.openQtyByAccountOnDate(
        assetId: assetId,
        ops: db.investOps,
        asOfDateIso: op.date,
      );
      final newQty = qtyByAcc[op.accountId] ?? 0.0;
      if (newQty <= 1e-8) {
        if (op.linkedTxId != null) {
          db.txs.removeWhere((t) => t.id == op.linkedTxId);
        }
        if (op.linkedTaxTxId != null) {
          db.txs.removeWhere((t) => t.id == op.linkedTaxTxId);
        }
        db.investOps.removeWhere((o) => o.id == op.id);
        changed = true;
        continue;
      }

      if ((newQty - op.quantity).abs() > 1e-8) {
        final rate = op.estimatedRatePerQuota ??
            (op.quantity > 0
                ? (op.totalCents / 100.0) / op.quantity
                : op.unitPriceCents / 100.0);
        final grossCents = (newQty * rate * 100.0).round();
        final irCents =
            op.type == InvestOpType.jcp ? (grossCents * 0.15).round() : 0;
        final netCents = grossCents > irCents ? grossCents - irCents : 0;
        if (netCents <= 0) {
          if (op.linkedTxId != null) {
            db.txs.removeWhere((t) => t.id == op.linkedTxId);
          }
          if (op.linkedTaxTxId != null) {
            db.txs.removeWhere((t) => t.id == op.linkedTaxTxId);
          }
          db.investOps.removeWhere((o) => o.id == op.id);
          changed = true;
          continue;
        }

        final rateCents = (rate * 100.0).round();
        final basePrefix = op.memo.contains('·')
            ? op.memo.split('·').first.trim()
            : 'Previsão ${op.type.label}';
        final irNote = irCents > 0
            ? ' · Bruto ${formatCurrency(grossCents, cur)} - IR 15% ${formatCurrency(irCents, cur)}'
            : '';
        final newMemo =
            '$basePrefix · ${formatInvestQty(newQty, cls)} × ${formatCurrency(rateCents, cur)}$irNote';

        final opIdx = db.investOps.indexWhere((o) => o.id == op.id);
        if (opIdx >= 0) {
          db.investOps[opIdx] = op.copyWith(
            quantity: newQty,
            taxCents: irCents,
            totalCents: netCents,
            memo: newMemo,
            isEstimated: true,
            estimatedRatePerQuota: rate,
          );
          if (op.linkedTxId != null) {
            final txIdx = db.txs.indexWhere((t) => t.id == op.linkedTxId);
            if (txIdx >= 0) {
              db.txs[txIdx] = db.txs[txIdx].copyWith(
                amt: netCents,
                memo: newMemo,
                rec: false,
              );
            }
          }
          changed = true;
        }
      }
    }

    if (changed) {
      _indexesDirty = true;
      if (saveAfter) save();
    }
  }

  /// Retorna `true` se a operação possui `linkedTxId` preenchido mas a
  /// transação correspondente não existe mais em `db.txs` (operação órfã sem extrato).
  bool isInvestOpLinkedTxMissing(InvestOperation op) {
    final txId = op.linkedTxId;
    if (txId == null || txId.isEmpty) return false;
    return !db.txs.any((t) => t.id == txId);
  }

  /// Retorna `true` se a operação é um provento oficial já anunciado
  /// cujo lançamento vinculado na conta ainda está pendente (não conciliado).
  bool isInvestOpConfirmedPending(InvestOperation op) {
    if (!op.type.isIncome || op.isEstimated) return false;
    final txId = op.linkedTxId;
    if (txId == null || txId.isEmpty) return false;
    for (final t in db.txs) {
      if (t.id == txId) return !t.rec;
    }
    return false;
  }

  /// Retorna `true` se a operação é um provento oficial futuro ainda pendente.
  bool isInvestOpPendingFutureIncome(InvestOperation op) {
    return op.type.isIncome &&
        !op.isEstimated &&
        op.date.compareTo(todayISO()) > 0 &&
        !_isLinkedTxReconciled(op);
  }

  int get orphanedIncomeOpsCount => db.investOps
      .where((o) => o.type.isIncome && isInvestOpLinkedTxMissing(o))
      .length;

  int get pendingFutureOfficialDividendsCount =>
      db.investOps.where(isInvestOpPendingFutureIncome).length;

  /// Reconcilia `db.investOps` após remoção de transações de `db.txs`:
  /// - Proventos ou previsões vinculados a uma transação removida são excluídos
  ///   (junto de eventual transação de IR vinculada).
  /// - Operações de custódia (compra, venda, posição inicial, amortização, etc.)
  ///   são mantidas na carteira com `linkedTxId`/`linkedTaxTxId` limpos.
  void _reconcileInvestOpsAfterTxRemoval(Set<String> removedTxIds) {
    if (removedTxIds.isEmpty || db.investOps.isEmpty) return;
    final opIdsToRemove = <String>{};
    final extraTaxTxIds = <String>{};

    for (int i = 0; i < db.investOps.length; i++) {
      final op = db.investOps[i];
      final linkedRemoved =
          op.linkedTxId != null && removedTxIds.contains(op.linkedTxId);
      final taxRemoved =
          op.linkedTaxTxId != null && removedTxIds.contains(op.linkedTaxTxId);

      if (linkedRemoved) {
        if (op.type.isIncome || op.isEstimated) {
          opIdsToRemove.add(op.id);
          if (op.linkedTaxTxId != null && op.linkedTaxTxId!.isNotEmpty) {
            extraTaxTxIds.add(op.linkedTaxTxId!);
          }
        } else {
          db.investOps[i] = op.copyWith(
            clearLinkedTx: true,
            clearLinkedTaxTx: taxRemoved,
          );
        }
      } else if (taxRemoved) {
        db.investOps[i] = op.copyWith(clearLinkedTaxTx: true);
      }
    }

    if (extraTaxTxIds.isNotEmpty) {
      db.txs.removeWhere((t) => extraTaxTxIds.contains(t.id));
    }
    if (opIdsToRemove.isNotEmpty) {
      db.investOps.removeWhere((o) => opIdsToRemove.contains(o.id));
    }
  }

  /// Remove todas as previsões futuras de proventos (`isEstimated == true`) ainda pendentes.
  int clearEstimatedDividends() {
    final toRemove = db.investOps
        .where((o) => o.isEstimated && !_isLinkedTxReconciled(o))
        .toList();
    if (toRemove.isEmpty) return 0;

    final txIds = <String>{};
    final opIds = <String>{};
    for (final op in toRemove) {
      opIds.add(op.id);
      if (op.linkedTxId != null && op.linkedTxId!.isNotEmpty) {
        txIds.add(op.linkedTxId!);
      }
      if (op.linkedTaxTxId != null && op.linkedTaxTxId!.isNotEmpty) {
        txIds.add(op.linkedTaxTxId!);
      }
    }
    if (txIds.isNotEmpty) {
      db.txs.removeWhere((t) => txIds.contains(t.id));
    }
    db.investOps.removeWhere((o) => opIds.contains(o.id));
    _indexesDirty = true;
    save();
    return toRemove.length;
  }

  /// Remove proventos órfãos da aba Operações cujo lançamento vinculado não
  /// existe mais em `db.txs`.
  int clearOrphanedIncomeOps() {
    final toRemove = db.investOps
        .where((o) => o.type.isIncome && isInvestOpLinkedTxMissing(o))
        .toList();
    if (toRemove.isEmpty) return 0;

    final taxTxIds = <String>{};
    final opIds = <String>{};
    for (final op in toRemove) {
      opIds.add(op.id);
      if (op.linkedTaxTxId != null && op.linkedTaxTxId!.isNotEmpty) {
        taxTxIds.add(op.linkedTaxTxId!);
      }
    }
    if (taxTxIds.isNotEmpty) {
      db.txs.removeWhere((t) => taxTxIds.contains(t.id));
    }
    db.investOps.removeWhere((o) => opIds.contains(o.id));
    _indexesDirty = true;
    save();
    return toRemove.length;
  }

  /// Remove proventos futuros pendentes (previsões + opcionalmente proventos
  /// oficiais com data > hoje e não conciliados) da carteira e da conta.
  int clearPendingFutureDividends({bool includeOfficial = true}) {
    final toRemove = db.investOps
        .where((o) =>
            (o.isEstimated && !_isLinkedTxReconciled(o)) ||
            (includeOfficial && isInvestOpPendingFutureIncome(o)))
        .toList();
    if (toRemove.isEmpty) return 0;

    final txIds = <String>{};
    final opIds = <String>{};
    for (final op in toRemove) {
      opIds.add(op.id);
      if (op.linkedTxId != null && op.linkedTxId!.isNotEmpty) {
        txIds.add(op.linkedTxId!);
      }
      if (op.linkedTaxTxId != null && op.linkedTaxTxId!.isNotEmpty) {
        txIds.add(op.linkedTaxTxId!);
      }
    }
    if (txIds.isNotEmpty) {
      db.txs.removeWhere((t) => txIds.contains(t.id));
    }
    db.investOps.removeWhere((o) => opIds.contains(o.id));
    _indexesDirty = true;
    save();
    return toRemove.length;
  }

  void addInvestOperation(
    InvestOperation op, {
    bool affectAccountCash = true,
    String? dividendCategory,
    String? irCategory,
    bool? forceReconciled,
    bool triggerForecastRecalc = true,
  }) {
    InvestOperation finalOp = op;
    if (affectAccountCash &&
        (op.type.isCashOut ||
            op.type.isCashIn ||
            op.type == InvestOpType.initialPosition) &&
        op.totalCents > 0) {
      final asset = investAssetById(op.assetId);
      final ticker = asset?.displayCode ?? 'Ativo';
      final isOut =
          op.type == InvestOpType.buy || op.type == InvestOpType.initialPosition;
      final isIncome = op.type.isIncome;
      final effDivCat =
          (dividendCategory != null && dividendCategory.trim().isNotEmpty)
              ? dividendCategory.trim()
              : investDividendCategory;
      if (isIncome) {
        ensureCategoryPath(effDivCat, type: 'Receita');
      }
      final cat = isIncome
          ? effDivCat
          : (isOut ? 'Transferência (-)' : 'Transferência (+)');
      final signedAmt = isOut ? -op.totalCents.abs() : op.totalCents.abs();
      final txId = uid();
      final tx = Transaction(
        id: txId,
        acc: op.accountId,
        date: op.date,
        payee: '${op.type.label} $ticker',
        cat: cat,
        memo: op.memo.isNotEmpty
            ? op.memo
            : 'Carteira: ${op.type.label} de $ticker',
        amt: signedAmt,
        rec: forceReconciled ??
            (op.isEstimated ? false : op.date.compareTo(todayISO()) <= 0),
        investOpId: op.id,
      );
      db.txs.add(tx);
      finalOp = op.copyWith(linkedTxId: txId);

      if (op.type == InvestOpType.sell && op.taxCents > 0) {
        final effIrCat =
            (irCategory != null && irCategory.trim().isNotEmpty)
                ? irCategory.trim()
                : investIrCategory;
        ensureCategoryPath(effIrCat, type: 'Despesa');
        final taxTxId = uid();
        db.txs.add(Transaction(
          id: taxTxId,
          acc: op.accountId,
          date: op.date,
          payee: 'IR Resgate $ticker',
          cat: effIrCat,
          memo: 'IR retido na fonte · Venda $ticker',
          amt: -op.taxCents.abs(),
          rec: op.date.compareTo(todayISO()) <= 0,
          investOpId: op.id,
        ));
        finalOp = finalOp.copyWith(linkedTaxTxId: taxTxId);
      }
    }

    db.investOps.add(finalOp);
    final pensionIdx = db.investAssets.indexWhere((a) => a.id == finalOp.assetId);
    if (pensionIdx >= 0) {
      final pAsset = db.investAssets[pensionIdx];
      if (pAsset.isPension && pAsset.currentPriceCents != null) {
        if (finalOp.type == InvestOpType.buy ||
            finalOp.type == InvestOpType.initialPosition) {
          db.investAssets[pensionIdx] = pAsset.copyWith(
            currentPriceCents: pAsset.currentPriceCents! + finalOp.totalCents,
            priceUpdatedAt: DateTime.now().toIso8601String(),
          );
        } else if (finalOp.type == InvestOpType.sell) {
          final grossOut = finalOp.totalCents + finalOp.taxCents;
          final nextGross = pAsset.currentPriceCents! - grossOut;
          db.investAssets[pensionIdx] = pAsset.copyWith(
            currentPriceCents: nextGross > 0 ? nextGross : 0,
            priceUpdatedAt: DateTime.now().toIso8601String(),
          );
        }
      }
    }
    if (triggerForecastRecalc && _isCustodyOpType(finalOp.type)) {
      recalculateEstimatedDividendsForAsset(finalOp.assetId, saveAfter: false);
    }
    _indexesDirty = true;
    save();
  }

  /// Soma o total aportado (Compras e Posição Inicial) em planos PGBL ativos
  /// no ano informado, em centavos (útil para acompanhar o limite fiscal de 12% no IRPF).
  int pgblContributionsInYearCents(int year) {
    final prefix = '$year-';
    final pgblIds = db.investAssets
        .where((a) =>
            !a.inactive &&
            a.isPension &&
            (a.pensionType ?? '').trim().toUpperCase() == 'PGBL')
        .map((a) => a.id)
        .toSet();
    if (pgblIds.isEmpty) return 0;
    int sum = 0;
    for (final op in db.investOps) {
      if (!pgblIds.contains(op.assetId)) continue;
      if (op.type != InvestOpType.buy &&
          op.type != InvestOpType.initialPosition) {
        continue;
      }
      if (!op.date.startsWith(prefix)) continue;
      sum += op.totalCents;
    }
    return sum;
  }

  void updateInvestOperation(
    InvestOperation updatedOp, {
    bool affectAccountCash = true,
    String? dividendCategory,
    String? irCategory,
    bool? forceReconciled,
    bool preserveEstimated = false,
    bool triggerForecastRecalc = true,
  }) {
    final idx = db.investOps.indexWhere((o) => o.id == updatedOp.id);
    if (idx < 0) return;
    final oldOp = db.investOps[idx];
    final existingTxId = oldOp.linkedTxId ?? updatedOp.linkedTxId;
    final existingTaxTxId = oldOp.linkedTaxTxId ?? updatedOp.linkedTaxTxId;

    final shouldHaveCashTx = affectAccountCash &&
        (updatedOp.type.isCashOut ||
            updatedOp.type.isCashIn ||
            updatedOp.type == InvestOpType.initialPosition) &&
        updatedOp.totalCents > 0;

    // Edição manual pelo usuário promove previsão para lançamento firme,
    // protegendo contra sobrescritas futuras.
    InvestOperation finalOp = (!preserveEstimated &&
            oldOp.isEstimated &&
            updatedOp.isEstimated)
        ? updatedOp.copyWith(isEstimated: false, clearEstimatedRate: true)
        : updatedOp;

    if (shouldHaveCashTx) {
      final asset = investAssetById(updatedOp.assetId);
      final ticker = asset?.displayCode ?? 'Ativo';
      final isOut = updatedOp.type == InvestOpType.buy ||
          updatedOp.type == InvestOpType.initialPosition;
      final isIncome = updatedOp.type.isIncome;
      final effDivCat =
          (dividendCategory != null && dividendCategory.trim().isNotEmpty)
              ? dividendCategory.trim()
              : investDividendCategory;
      if (isIncome) {
        ensureCategoryPath(effDivCat, type: 'Receita');
      }
      final cat = isIncome
          ? effDivCat
          : (isOut ? 'Transferência (-)' : 'Transferência (+)');
      final signedAmt =
          isOut ? -updatedOp.totalCents.abs() : updatedOp.totalCents.abs();
      final memoText = updatedOp.memo.isNotEmpty
          ? updatedOp.memo
          : 'Carteira: ${updatedOp.type.label} de $ticker';

      if (existingTxId != null) {
        final txIdx = db.txs.indexWhere((t) => t.id == existingTxId);
        if (txIdx >= 0) {
          db.txs[txIdx] = db.txs[txIdx].copyWith(
            acc: updatedOp.accountId,
            date: updatedOp.date,
            payee: '${updatedOp.type.label} $ticker',
            cat: cat,
            memo: memoText,
            amt: signedAmt,
            rec: forceReconciled ??
                (finalOp.isEstimated
                    ? false
                    : finalOp.date.compareTo(todayISO()) <= 0),
            investOpId: finalOp.id,
          );
          finalOp = finalOp.copyWith(linkedTxId: existingTxId);
        } else {
          final newTxId = uid();
          db.txs.add(Transaction(
            id: newTxId,
            acc: updatedOp.accountId,
            date: updatedOp.date,
            payee: '${updatedOp.type.label} $ticker',
            cat: cat,
            memo: memoText,
            amt: signedAmt,
            rec: forceReconciled ??
                (finalOp.isEstimated
                    ? false
                    : finalOp.date.compareTo(todayISO()) <= 0),
            investOpId: finalOp.id,
          ));
          finalOp = finalOp.copyWith(linkedTxId: newTxId);
        }
      } else {
        final newTxId = uid();
        db.txs.add(Transaction(
          id: newTxId,
          acc: updatedOp.accountId,
          date: updatedOp.date,
          payee: '${updatedOp.type.label} $ticker',
          cat: cat,
          memo: memoText,
          amt: signedAmt,
          rec: forceReconciled ??
              (finalOp.isEstimated
                  ? false
                  : finalOp.date.compareTo(todayISO()) <= 0),
          investOpId: finalOp.id,
        ));
        finalOp = finalOp.copyWith(linkedTxId: newTxId);
      }

      if (updatedOp.type == InvestOpType.sell && updatedOp.taxCents > 0) {
        final effIrCat =
            (irCategory != null && irCategory.trim().isNotEmpty)
                ? irCategory.trim()
                : investIrCategory;
        ensureCategoryPath(effIrCat, type: 'Despesa');
        final taxAmt = -updatedOp.taxCents.abs();
        if (existingTaxTxId != null) {
          final taxIdx = db.txs.indexWhere((t) => t.id == existingTaxTxId);
          if (taxIdx >= 0) {
            db.txs[taxIdx] = db.txs[taxIdx].copyWith(
              acc: updatedOp.accountId,
              date: updatedOp.date,
              payee: 'IR Resgate $ticker',
              cat: effIrCat,
              memo: 'IR retido na fonte · Venda $ticker',
              amt: taxAmt,
              rec: updatedOp.date.compareTo(todayISO()) <= 0,
              investOpId: updatedOp.id,
            );
            finalOp = finalOp.copyWith(linkedTaxTxId: existingTaxTxId);
          } else {
            final newTaxTxId = uid();
            db.txs.add(Transaction(
              id: newTaxTxId,
              acc: updatedOp.accountId,
              date: updatedOp.date,
              payee: 'IR Resgate $ticker',
              cat: effIrCat,
              memo: 'IR retido na fonte · Venda $ticker',
              amt: taxAmt,
              rec: updatedOp.date.compareTo(todayISO()) <= 0,
              investOpId: updatedOp.id,
            ));
            finalOp = finalOp.copyWith(linkedTaxTxId: newTaxTxId);
          }
        } else {
          final newTaxTxId = uid();
          db.txs.add(Transaction(
            id: newTaxTxId,
            acc: updatedOp.accountId,
            date: updatedOp.date,
            payee: 'IR Resgate $ticker',
            cat: effIrCat,
            memo: 'IR retido na fonte · Venda $ticker',
            amt: taxAmt,
            rec: updatedOp.date.compareTo(todayISO()) <= 0,
            investOpId: updatedOp.id,
          ));
          finalOp = finalOp.copyWith(linkedTaxTxId: newTaxTxId);
        }
      } else {
        if (existingTaxTxId != null) {
          db.txs.removeWhere((t) => t.id == existingTaxTxId);
        }
        finalOp = finalOp.copyWith(clearLinkedTaxTx: true);
      }
    } else {
      if (existingTxId != null) {
        db.txs.removeWhere((t) => t.id == existingTxId);
      }
      if (existingTaxTxId != null) {
        db.txs.removeWhere((t) => t.id == existingTaxTxId);
      }
      finalOp = updatedOp.copyWith(clearLinkedTx: true, clearLinkedTaxTx: true);
    }

    db.investOps[idx] = finalOp;
    if (triggerForecastRecalc &&
        (_isCustodyOpType(oldOp.type) || _isCustodyOpType(finalOp.type))) {
      recalculateEstimatedDividendsForAsset(finalOp.assetId, saveAfter: false);
      if (oldOp.assetId != finalOp.assetId) {
        recalculateEstimatedDividendsForAsset(oldOp.assetId, saveAfter: false);
      }
    }
    _indexesDirty = true;
    save();
  }

  void deleteInvestOperation(String opId, {bool deleteLinkedTx = true}) {
    final idx = db.investOps.indexWhere((o) => o.id == opId);
    if (idx < 0) return;
    final op = db.investOps[idx];
    if (deleteLinkedTx && op.linkedTxId != null) {
      db.txs.removeWhere((t) => t.id == op.linkedTxId);
    }
    if (deleteLinkedTx && op.linkedTaxTxId != null) {
      db.txs.removeWhere((t) => t.id == op.linkedTaxTxId);
    }
    db.investOps.removeAt(idx);
    if (_isCustodyOpType(op.type)) {
      recalculateEstimatedDividendsForAsset(op.assetId, saveAfter: false);
    }
    _indexesDirty = true;
    save();
  }

  /// Importa itens parseados da B3 (Posição Inicial ou Operações).
  /// Se `convertCashBalance` for true no modo Posição Inicial, gera uma única
  /// `Transferência (-)` no valor total aplicado para converter o saldo da conta.
  int importB3Items(
    List<B3ImportItem> items, {
    required String accountId,
    bool convertCashBalance = false,
  }) {
    final selected = items.where((i) => i.selected).toList();
    if (selected.isEmpty) return 0;

    int importedCount = 0;
    int totalAppliedCents = 0;

    for (final item in selected) {
      InvestAsset? asset;
      for (final existing in db.investAssets) {
        if (existing.accountId == accountId &&
            existing.displayCode == item.ticker.toUpperCase()) {
          asset = existing;
          break;
        }
      }
      if (asset == null) {
        asset = InvestAsset(
          ticker: item.ticker.toUpperCase(),
          name: item.name,
          assetClass: item.assetClass,
          subType: item.subType,
          accountId: accountId,
          currentPriceCents: item.currentPriceCents,
          priceUpdatedAt: item.currentPriceCents != null
              ? DateTime.now().toIso8601String()
              : null,
          priceSource: item.currentPriceCents != null ? 'B3 Import' : null,
        );
        db.investAssets.add(asset);
      } else if (item.currentPriceCents != null && !asset.manualPrice) {
        final aIdx = db.investAssets.indexWhere((a) => a.id == asset!.id);
        if (aIdx >= 0) {
          db.investAssets[aIdx] = asset.copyWith(
            currentPriceCents: item.currentPriceCents,
            priceUpdatedAt: DateTime.now().toIso8601String(),
            priceSource: 'B3 Import',
          );
        }
      }

      final op = InvestOperation(
        assetId: asset.id,
        accountId: accountId,
        type: item.opType,
        date: item.dateIso,
        quantity: item.quantity,
        unitPriceCents: item.unitPriceCents,
        totalCents: item.totalCents,
        memo: 'Importado B3${item.institution.isNotEmpty ? " (${item.institution})" : ""}',
      );
      db.investOps.add(op);
      totalAppliedCents += item.totalCents;
      importedCount++;
    }

    if (convertCashBalance && totalAppliedCents > 0) {
      db.txs.add(Transaction(
        acc: accountId,
        date: todayISO(),
        payee: 'Posição Inicial Carteira (B3)',
        cat: 'Transferência (-)',
        memo: 'Conversão de saldo da conta para $importedCount ativo(s) importado(s) da B3',
        amt: -totalAppliedCents.abs(),
        rec: true,
      ));
    }

    _indexesDirty = true;
    save();
    return importedCount;
  }

  Future<int> refreshInvestmentQuotes({bool force = false}) async {
    if (db.investAssets.isEmpty) return 0;
    final quotes = await InvestmentQuoteService.fetchQuotes(db.investAssets);
    int updated = 0;
    for (int i = 0; i < db.investAssets.length; i++) {
      final a = db.investAssets[i];
      if (a.manualPrice && !force) continue;
      final q = quotes[a.id];
      if (q != null) {
        db.investAssets[i] = a.copyWith(
          currentPriceCents: q.priceCents,
          priceUpdatedAt: q.updatedAt,
          priceSource: q.source,
          manualPrice: false,
          quotaValue: q.exactQuotaValue ?? a.quotaValue,
          quotaDate: q.quotaDate ?? a.quotaDate,
        );
        updated++;
      }
    }
    String? oldestFixedIncomeIso;
    final fixedAssetIds = db.investAssets
        .where((a) => a.isFixedIncome)
        .map((a) => a.id)
        .toSet();
    if (fixedAssetIds.isNotEmpty) {
      for (final op in db.investOps) {
        if (!fixedAssetIds.contains(op.assetId) || op.date.length < 10) {
          continue;
        }
        if (oldestFixedIncomeIso == null ||
            op.date.compareTo(oldestFixedIncomeIso) < 0) {
          oldestFixedIncomeIso = op.date;
        }
      }
    }
    final indicators = await InvestmentQuoteService.fetchIndicators(
      cdiFromIso: oldestFixedIncomeIso,
    );
    if (indicators != null && !(db.investIndicators?.manual ?? false)) {
      final mergedSeries = <String, double>{
        ...?db.investIndicators?.cdiDailySeries,
        ...indicators.cdiDailySeries,
      };
      db.investIndicators = indicators.copyWith(cdiDailySeries: mergedSeries);
    }
    if (updated > 0 || indicators != null) {
      save();
    }
    return updated;
  }

  /// Consulta proventos anunciados na B3 para FIIs e Ações ativos (Dividendos, JCP e Rendimentos),
  /// calcula `cotas na Data-Com × valor/cota` (aplicando 15% IR na fonte para JCP),
  /// promove eventuais previsões mensais do mesmo mês para oficiais e, quando
  /// `provisionForecasts == true`, projeta previsões mensais até `forecastEndDateIso`
  /// (por padrão `31/12` do ano corrente).
  Future<({
    int scheduledCount,
    int promotedCount,
    int forecastedCount,
    int skippedCount,
    int queriedAssetsCount,
    int assetsWithB3DataCount,
    int fallbackAssetsCount,
    int noQtyOnComDateCount,
    List<String> details,
  })>
      syncAndScheduleFiiDividends({
    String? dividendCategory,
    int lookbackDays = 15,
    bool provisionForecasts = true,
    bool includeStocksInForecast = false,
    String? forecastEndDateIso,
    DateTime? nowOverride,
    Map<String, List<FiiDividendEvent>>? preloadedEvents,
  }) async {
    if (dividendCategory != null && dividendCategory.trim().isNotEmpty) {
      setInvestDividendCategory(dividendCategory.trim());
    }
    ensureCategoryPath(investDividendCategory, type: 'Receita');

    final eligibleAssets = db.investAssets
        .where((a) =>
            !a.inactive &&
            (a.assetClass == InvestAssetClass.fii ||
                (a.assetClass == InvestAssetClass.stock &&
                    a.currency.toUpperCase() == 'BRL')))
        .toList();
    if (eligibleAssets.isEmpty) {
      return (
        scheduledCount: 0,
        promotedCount: 0,
        forecastedCount: 0,
        skippedCount: 0,
        queriedAssetsCount: 0,
        assetsWithB3DataCount: 0,
        fallbackAssetsCount: 0,
        noQtyOnComDateCount: 0,
        details: const <String>[],
      );
    }

    final eventsByAsset = preloadedEvents ??
        await InvestmentQuoteService.fetchFiiDividends(eligibleAssets);

    final now = nowOverride ?? DateTime.now();
    final minPayDate = now.subtract(Duration(days: lookbackDays));
    final minPayIso =
        '${minPayDate.year}-${minPayDate.month.toString().padLeft(2, '0')}-${minPayDate.day.toString().padLeft(2, '0')}';
    final todayStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final curYm = todayStr.substring(0, 7);
    final effectiveEndIso = _resolveForecastEndIso(forecastEndDateIso, now);
    final endParts = effectiveEndIso.split('-');
    final endYear = int.parse(endParts[0]);
    final endMonth = int.parse(endParts[1]);

    int scheduled = 0;
    int promoted = 0;
    int forecasted = 0;
    int skipped = 0;
    int assetsWithB3Data = 0;
    int fallbackAssets = 0;
    int noQtyOnComDate = 0;
    final details = <String>[];

    for (final asset in eligibleAssets) {
      final events = eventsByAsset[asset.id] ?? const <FiiDividendEvent>[];
      if (events.isNotEmpty) {
        assetsWithB3Data++;
        if (events.first.source != 'B3') {
          fallbackAssets++;
        }
      }
      for (final ev in events) {
        if (ev.paymentDateIso.compareTo(minPayIso) < 0) continue;

        final qtyByAcc = InvestmentEngine.openQtyByAccountOnDate(
          assetId: asset.id,
          ops: db.investOps,
          asOfDateIso: ev.lastDatePriorIso,
        );
        if (qtyByAcc.isEmpty) {
          noQtyOnComDate++;
          continue;
        }

        final InvestOpType opType;
        if (ev.isAmortization) {
          opType = InvestOpType.amortization;
        } else if (ev.isJcp) {
          opType = InvestOpType.jcp;
        } else if (asset.assetClass == InvestAssetClass.stock || ev.isDividend) {
          opType = InvestOpType.dividend;
        } else {
          opType = InvestOpType.fiiYield;
        }

        final payYm =
            ev.paymentDateIso.length >= 7 ? ev.paymentDateIso.substring(0, 7) : '';

        for (final entry in qtyByAcc.entries) {
          final accId = entry.key;
          final qty = entry.value;
          final grossCents = (qty * ev.ratePerQuota * 100.0).round();
          if (grossCents <= 0) continue;

          final irCents = opType == InvestOpType.jcp
              ? (grossCents * 0.15).round()
              : 0;
          final netCents = grossCents > irCents ? grossCents - irCents : 0;
          if (netCents <= 0) continue;

          final alreadyOfficial = db.investOps.any((o) =>
              !o.isEstimated &&
              o.assetId == asset.id &&
              o.accountId == accId &&
              o.date == ev.paymentDateIso &&
              o.type == opType);
          if (alreadyOfficial) {
            skipped++;
            continue;
          }

          final rateCents = (ev.ratePerQuota * 100.0).round();
          final irNote = irCents > 0
              ? ' · Bruto ${formatCurrency(grossCents, asset.currency)} - IR 15% ${formatCurrency(irCents, asset.currency)}'
              : '';
          final memo =
              '${ev.source} ${opType.label} ${ev.relatedTo.isNotEmpty ? "(${ev.relatedTo}) " : ""}· Data-Com ${fmtDate(ev.lastDatePriorIso)} · ${formatInvestQty(qty, asset.assetClass)} × ${formatCurrency(rateCents, asset.currency)}$irNote';

          final estIdx = payYm.isEmpty
              ? -1
              : db.investOps.indexWhere((o) =>
                  o.isEstimated &&
                  !_isLinkedTxReconciled(o) &&
                  o.assetId == asset.id &&
                  o.accountId == accId &&
                  o.type == opType &&
                  o.date.length >= 7 &&
                  o.date.substring(0, 7) == payYm);

          if (estIdx >= 0) {
            final existingEst = db.investOps[estIdx];
            updateInvestOperation(
              existingEst.copyWith(
                date: ev.paymentDateIso,
                quantity: qty,
                unitPriceCents: rateCents,
                taxCents: irCents,
                totalCents: netCents,
                memo: memo,
                isEstimated: false,
                clearEstimatedRate: true,
              ),
              affectAccountCash: true,
              dividendCategory: investDividendCategory,
              forceReconciled: false,
              preserveEstimated: false,
              triggerForecastRecalc: false,
            );
            promoted++;
            details.add(
              '${asset.displayCode} (${opType.label} · Oficial) · ${fmtDate(ev.paymentDateIso)} · ${formatCurrency(netCents, asset.currency)}',
            );
          } else {
            addInvestOperation(
              InvestOperation(
                assetId: asset.id,
                accountId: accId,
                type: opType,
                date: ev.paymentDateIso,
                quantity: qty,
                unitPriceCents: rateCents,
                taxCents: irCents,
                totalCents: netCents,
                memo: memo,
              ),
              affectAccountCash: true,
              dividendCategory: investDividendCategory,
              forceReconciled: false,
              triggerForecastRecalc: false,
            );
            scheduled++;
            details.add(
              '${asset.displayCode} (${opType.label}) · ${fmtDate(ev.paymentDateIso)} · ${formatCurrency(netCents, asset.currency)}',
            );
          }
        }
      }

      // Provisionamento de previsões mensais até `effectiveEndIso` (padrão 31/12 do ano corrente)
      final canForecastAsset = provisionForecasts &&
          (asset.assetClass == InvestAssetClass.fii ||
              (includeStocksInForecast &&
                  asset.assetClass == InvestAssetClass.stock));
      if (!canForecastAsset) continue;

      String? refPayDateIso;
      double? refRate;
      InvestOpType? refOpType;

      for (final ev in events) {
        if (ev.isAmortization || ev.ratePerQuota <= 0) continue;
        refPayDateIso = ev.paymentDateIso;
        refRate = ev.ratePerQuota;
        if (ev.isJcp) {
          refOpType = InvestOpType.jcp;
        } else if (asset.assetClass == InvestAssetClass.stock ||
            ev.isDividend) {
          refOpType = InvestOpType.dividend;
        } else {
          refOpType = InvestOpType.fiiYield;
        }
        break;
      }

      if (refPayDateIso == null || refRate == null || refOpType == null) {
        final officialOps = db.investOps
            .where((o) =>
                o.assetId == asset.id &&
                !o.isEstimated &&
                o.type.isIncome &&
                o.quantity > 0 &&
                o.date.length >= 10)
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        if (officialOps.isNotEmpty) {
          final lastOp = officialOps.first;
          refPayDateIso = lastOp.date;
          refOpType = lastOp.type;
          final gross = lastOp.totalCents + lastOp.taxCents;
          refRate = gross > 0
              ? (gross / 100.0) / lastOp.quantity
              : lastOp.unitPriceCents / 100.0;
        }
      }

      if (refPayDateIso == null ||
          refRate == null ||
          refRate <= 0 ||
          refOpType == null ||
          refPayDateIso.length < 10) {
        continue;
      }

      final refParts = refPayDateIso.split('-');
      if (refParts.length != 3) continue;
      final refY = int.tryParse(refParts[0]);
      final refM = int.tryParse(refParts[1]);
      final refD = int.tryParse(refParts[2]);
      if (refY == null || refM == null || refD == null) continue;

      final refYm = refPayDateIso.substring(0, 7);
      int curY;
      int curM;
      if (refYm.compareTo(curYm) >= 0) {
        curY = refM == 12 ? refY + 1 : refY;
        curM = refM == 12 ? 1 : refM + 1;
      } else {
        final candidateThisMonth = _clampedDateIso(now.year, now.month, refD);
        if (candidateThisMonth.compareTo(todayStr) >= 0) {
          curY = now.year;
          curM = now.month;
        } else {
          curY = now.month == 12 ? now.year + 1 : now.year;
          curM = now.month == 12 ? 1 : now.month + 1;
        }
      }

      while (curY < endYear || (curY == endYear && curM <= endMonth)) {
        final estDateIso = _clampedDateIso(curY, curM, refD);
        if (estDateIso.compareTo(effectiveEndIso) > 0) break;
        final estYm = estDateIso.substring(0, 7);
        final qtyByAcc = InvestmentEngine.openQtyByAccountOnDate(
          assetId: asset.id,
          ops: db.investOps,
          asOfDateIso: estDateIso,
        );

        for (final entry in qtyByAcc.entries) {
          final accId = entry.key;
          final qty = entry.value;
          if (qty <= 1e-8) continue;

          final hasOfficialInMonth = db.investOps.any((o) =>
              !o.isEstimated &&
              o.assetId == asset.id &&
              o.accountId == accId &&
              o.type == refOpType &&
              o.date.length >= 7 &&
              o.date.substring(0, 7) == estYm);
          if (hasOfficialInMonth) continue;

          final grossCents = (qty * refRate * 100.0).round();
          if (grossCents <= 0) continue;
          final irCents = refOpType == InvestOpType.jcp
              ? (grossCents * 0.15).round()
              : 0;
          final netCents = grossCents > irCents ? grossCents - irCents : 0;
          if (netCents <= 0) continue;

          final rateCents = (refRate * 100.0).round();
          final irNote = irCents > 0
              ? ' · Bruto ${formatCurrency(grossCents, asset.currency)} - IR 15% ${formatCurrency(irCents, asset.currency)}'
              : '';
          final estMemo =
              'Previsão ${refOpType.label} (base ${fmtDate(refPayDateIso)}) · ${formatInvestQty(qty, asset.assetClass)} × ${formatCurrency(rateCents, asset.currency)}$irNote';

          final existingEstIdx = db.investOps.indexWhere((o) =>
              o.isEstimated &&
              !_isLinkedTxReconciled(o) &&
              o.assetId == asset.id &&
              o.accountId == accId &&
              o.type == refOpType &&
              o.date.length >= 7 &&
              o.date.substring(0, 7) == estYm);

          if (existingEstIdx >= 0) {
            final existingEst = db.investOps[existingEstIdx];
            updateInvestOperation(
              existingEst.copyWith(
                date: estDateIso,
                quantity: qty,
                unitPriceCents: rateCents,
                taxCents: irCents,
                totalCents: netCents,
                memo: estMemo,
                isEstimated: true,
                estimatedRatePerQuota: refRate,
              ),
              affectAccountCash: true,
              dividendCategory: investDividendCategory,
              forceReconciled: false,
              preserveEstimated: true,
              triggerForecastRecalc: false,
            );
          } else {
            addInvestOperation(
              InvestOperation(
                assetId: asset.id,
                accountId: accId,
                type: refOpType,
                date: estDateIso,
                quantity: qty,
                unitPriceCents: rateCents,
                taxCents: irCents,
                totalCents: netCents,
                memo: estMemo,
                isEstimated: true,
                estimatedRatePerQuota: refRate,
              ),
              affectAccountCash: true,
              dividendCategory: investDividendCategory,
              forceReconciled: false,
              triggerForecastRecalc: false,
            );
          }
          forecasted++;
        }

        if (curM == 12) {
          curY++;
          curM = 1;
        } else {
          curM++;
        }
      }
    }

    return (
      scheduledCount: scheduled,
      promotedCount: promoted,
      forecastedCount: forecasted,
      skippedCount: skipped,
      queriedAssetsCount: eligibleAssets.length,
      assetsWithB3DataCount: assetsWithB3Data,
      fallbackAssetsCount: fallbackAssets,
      noQtyOnComDateCount: noQtyOnComDate,
      details: details,
    );
  }

  // MARK: - Planos de Aporte Mensal (Investimentos & Reservas)

  Transaction? findPendingProvisionedTransferForPlan(
    InvestContributionPlan plan,
    String ym,
  ) {
    final ruleId = plan.recurrenceRuleId;
    if (ruleId == null || ruleId.isEmpty) return null;
    for (final t in db.txs) {
      if (t.recId == ruleId &&
          !t.rec &&
          t.acc == plan.sourceAccountId &&
          t.date.startsWith(ym)) {
        return t;
      }
    }
    return null;
  }

  void _removeFuturePendingForRule(String ruleId) {
    final xferIds = <String>{};
    for (final t in db.txs) {
      if (t.recId == ruleId && !t.rec && t.xfer != null) {
        xferIds.add(t.xfer!);
      }
    }
    db.txs.removeWhere((t) =>
        (t.recId == ruleId && !t.rec) ||
        (t.xfer != null && xferIds.contains(t.xfer) && !t.rec));
  }

  void saveInvestPlan(InvestContributionPlan plan) {
    var updated = plan.copyWith(
      name: plan.name.trim().isEmpty ? 'Aporte Mensal' : plan.name.trim(),
      dayOfMonth: plan.dayOfMonth.clamp(1, 28),
    );

    final shouldProvision = updated.active &&
        updated.provisionTransfer &&
        updated.amountCents > 0 &&
        updated.sourceAccountId.isNotEmpty &&
        updated.destAccountId.isNotEmpty &&
        updated.sourceAccountId != updated.destAccountId;

    if (shouldProvision) {
      final oldRuleId = updated.recurrenceRuleId;
      if (oldRuleId != null && oldRuleId.isNotEmpty) {
        _removeFuturePendingForRule(oldRuleId);
      }

      final today = todayISO();
      final dayStr = updated.dayOfMonth.toString().padLeft(2, '0');
      final baseYm = (updated.startMonth != null &&
              updated.startMonth!.length >= 7)
          ? updated.startMonth!.substring(0, 7)
          : today.substring(0, 7);
      var startIso = '$baseYm-$dayStr';

      if (oldRuleId != null && oldRuleId.isNotEmpty) {
        String? latestRecMonth;
        for (final t in db.txs) {
          if (t.recId == oldRuleId && t.rec && t.date.length >= 7) {
            final ym = t.date.substring(0, 7);
            if (latestRecMonth == null || ym.compareTo(latestRecMonth) > 0) {
              latestRecMonth = ym;
            }
          }
        }
        if (latestRecMonth != null &&
            latestRecMonth.compareTo(startIso.substring(0, 7)) >= 0) {
          final nextMonthIso = addMonthsDate('$latestRecMonth-$dayStr', 1);
          startIso = '${nextMonthIso.substring(0, 7)}-$dayStr';
        }
      }

      final ruleIdx = (oldRuleId != null && oldRuleId.isNotEmpty)
          ? db.recs.indexWhere((r) => r.id == oldRuleId)
          : -1;
      if (ruleIdx != -1) {
        db.recs[ruleIdx]
          ..acc = updated.sourceAccountId
          ..peer = updated.destAccountId
          ..start = startIso
          ..freq = 'monthly'
          ..payee = 'Aporte: ${updated.name}'
          ..cat = 'Transferência (-)'
          ..memo = updated.memo ?? ''
          ..amt = -updated.amountCents.abs()
          ..nextSeq = 1;
      } else {
        final newRule = RecurrenceRule(
          id: uid(),
          acc: updated.sourceAccountId,
          peer: updated.destAccountId,
          start: startIso,
          freq: 'monthly',
          payee: 'Aporte: ${updated.name}',
          cat: 'Transferência (-)',
          memo: updated.memo ?? '',
          amt: -updated.amountCents.abs(),
          nextSeq: 1,
        );
        db.recs.add(newRule);
        updated = updated.copyWith(recurrenceRuleId: newRule.id);
      }
      syncRecs();
      final curYm = today.substring(0, 7);
      if (oldRuleId == null && !updated.isExecutedForMonth(curYm)) {
        final rId = updated.recurrenceRuleId;
        if (rId != null) {
          for (final t in db.txs) {
            if (t.recId == rId && t.date.startsWith(curYm)) {
              t.rec = false;
            }
          }
        }
      }
    } else if (updated.recurrenceRuleId != null &&
        updated.recurrenceRuleId!.isNotEmpty) {
      final oldRuleId = updated.recurrenceRuleId!;
      _removeFuturePendingForRule(oldRuleId);
      db.recs.removeWhere((r) => r.id == oldRuleId);
      updated = updated.copyWith(clearRecurrenceRuleId: true);
    }

    final idx = db.investPlans.indexWhere((p) => p.id == updated.id);
    if (idx != -1) {
      db.investPlans[idx] = updated;
    } else {
      db.investPlans.add(updated);
    }
    markIndexesDirty();
    save();
  }

  void deleteInvestPlan(String planId) {
    final idx = db.investPlans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final ruleId = db.investPlans[idx].recurrenceRuleId;
    if (ruleId != null && ruleId.isNotEmpty) {
      _removeFuturePendingForRule(ruleId);
      db.recs.removeWhere((r) => r.id == ruleId);
    }
    db.investPlans.removeAt(idx);
    markIndexesDirty();
    save();
  }

  void executeInvestPlan({
    required InvestContributionPlan plan,
    required String dateIso,
    required bool includeTransfer,
    required int transferAmountCents,
    required List<({String assetId, double quantity, int unitPriceCents, int feesCents})> buys,
  }) {
    final ym = dateIso.length >= 7 ? dateIso.substring(0, 7) : todayISO().substring(0, 7);

    if (includeTransfer && transferAmountCents > 0) {
      final pendingOut = findPendingProvisionedTransferForPlan(plan, ym);
      if (pendingOut != null) {
        final srcAcc = accById(plan.sourceAccountId);
        final dstAcc = accById(plan.destAccountId);
        final srcCur = srcAcc?.effectiveCurrency ?? baseCurrency;
        final dstCur = dstAcc?.effectiveCurrency ?? baseCurrency;
        final destAmt = (srcCur == dstCur)
            ? transferAmountCents
            : convertCents(
                transferAmountCents,
                fromCurrency: srcCur,
                toCurrency: dstCur,
                rates: db.rates,
              );
        pendingOut
          ..date = dateIso
          ..amt = -transferAmountCents.abs()
          ..rec = true;
        if (pendingOut.xfer != null) {
          for (final t in db.txs) {
            if (t.id != pendingOut.id && t.xfer == pendingOut.xfer) {
              t
                ..date = dateIso
                ..amt = destAmt.abs()
                ..rec = true;
            }
          }
        }
      } else {
        addTransaction(
          accId: plan.sourceAccountId,
          date: dateIso,
          payee: 'Aporte: ${plan.name}',
          catSelection: 'xfer:${plan.destAccountId}',
          memo: plan.memo ?? '',
          signedAmt: -transferAmountCents.abs(),
        );
        final lastXfer = db.txs.lastOrNull?.xfer;
        if (lastXfer != null) {
          for (final t in db.txs) {
            if (t.xfer == lastXfer) t.rec = true;
          }
        }
      }
    }

    for (final b in buys) {
      if (b.quantity <= 0 || b.unitPriceCents <= 0) continue;
      addInvestOperation(
        InvestOperation(
          assetId: b.assetId,
          accountId: plan.destAccountId,
          type: InvestOpType.buy,
          date: dateIso,
          quantity: b.quantity,
          unitPriceCents: b.unitPriceCents,
          feesCents: b.feesCents,
          memo: 'Aporte: ${plan.name}',
        ),
        affectAccountCash: true,
        forceReconciled: true,
      );
    }

    final idx = db.investPlans.indexWhere((p) => p.id == plan.id);
    if (idx != -1) {
      final execs = List<String>.from(db.investPlans[idx].executedMonths);
      if (!execs.contains(ym)) {
        execs.add(ym);
        execs.sort();
      }
      db.investPlans[idx] = db.investPlans[idx].copyWith(executedMonths: execs);
    }

    markIndexesDirty();
    save();
  }
}
