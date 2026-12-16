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

  void addInvestOperation(
    InvestOperation op, {
    bool affectAccountCash = true,
    String? dividendCategory,
    String? irCategory,
    bool? forceReconciled,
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
        rec: forceReconciled ?? (op.date.compareTo(todayISO()) <= 0),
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
    _indexesDirty = true;
    save();
  }

  void updateInvestOperation(
    InvestOperation updatedOp, {
    bool affectAccountCash = true,
    String? dividendCategory,
    String? irCategory,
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

    InvestOperation finalOp = updatedOp;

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
            rec: updatedOp.date.compareTo(todayISO()) <= 0,
            investOpId: updatedOp.id,
          );
          finalOp = updatedOp.copyWith(linkedTxId: existingTxId);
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
            rec: updatedOp.date.compareTo(todayISO()) <= 0,
            investOpId: updatedOp.id,
          ));
          finalOp = updatedOp.copyWith(linkedTxId: newTxId);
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
          rec: updatedOp.date.compareTo(todayISO()) <= 0,
          investOpId: updatedOp.id,
        ));
        finalOp = updatedOp.copyWith(linkedTxId: newTxId);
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
  /// calcula `cotas na Data-Com × valor/cota` (aplicando 15% IR na fonte para JCP)
  /// e agenda os proventos ainda não registrados na categoria configurada.
  Future<({
    int scheduledCount,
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

    final minPayDate = DateTime.now().subtract(Duration(days: lookbackDays));
    final minPayIso =
        '${minPayDate.year}-${minPayDate.month.toString().padLeft(2, '0')}-${minPayDate.day.toString().padLeft(2, '0')}';

    int scheduled = 0;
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

          final alreadyExists = db.investOps.any((o) =>
              o.assetId == asset.id &&
              o.accountId == accId &&
              o.date == ev.paymentDateIso &&
              o.type == opType);
          if (alreadyExists) {
            skipped++;
            continue;
          }

          final rateCents = (ev.ratePerQuota * 100.0).round();
          final irNote = irCents > 0
              ? ' · Bruto ${formatCurrency(grossCents, asset.currency)} - IR 15% ${formatCurrency(irCents, asset.currency)}'
              : '';
          final memo =
              '${ev.source} ${opType.label} ${ev.relatedTo.isNotEmpty ? "(${ev.relatedTo}) " : ""}· Data-Com ${fmtDate(ev.lastDatePriorIso)} · ${formatInvestQty(qty, asset.assetClass)} × ${formatCurrency(rateCents, asset.currency)}$irNote';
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
          );
          scheduled++;
          details.add(
            '${asset.displayCode} (${opType.label}) · ${fmtDate(ev.paymentDateIso)} · ${formatCurrency(netCents, asset.currency)}',
          );
        }
      }
    }

    return (
      scheduledCount: scheduled,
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
