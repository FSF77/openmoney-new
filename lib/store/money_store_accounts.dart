part of 'money_store.dart';

extension MoneyStoreAccounts on MoneyStore {
  // MARK: - Queries & Balances

  Account? accById(String? id) {
    if (id == null) return null;
    for (final a in db.accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  int balance(Account a, {bool predicted = false}) {
    rebuildIndexesIfNeeded();
    final pair = _cachedBalances[a.id];
    if (pair != null) {
      return predicted ? pair.pred : pair.real;
    }
    return a.opening;
  }

  int totalBalance({bool predicted = false}) {
    rebuildIndexesIfNeeded();
    return predicted ? _cachedTotalPred : _cachedTotalReal;
  }

  /// Saldo consolidado previsto até o final do ano da competência atual (ex: até 31/12).
  int totalBalancePredictedYear() {
    rebuildIndexesIfNeeded();
    final currentYear = _month.length >= 4 ? _month.substring(0, 4) : todayISO().substring(0, 4);
    final endOfYear = '$currentYear-12-31';
    final endYearMonth = '$currentYear-12';

    final cardAccounts = <String, Account>{};
    final predByAcc = <String, int>{};
    for (final acc in db.accounts) {
      predByAcc[acc.id] = acc.opening;
      if (acc.type == kCardType && acc.card != null) {
        cardAccounts[acc.id] = acc;
      }
    }

    final today = todayISO();
    for (final tx in db.txs) {
      final cardAcc = cardAccounts[tx.acc];
      if (cardAcc != null) {
        final ik = tx.ik ?? tx.inv ?? invKeyFor(cardAcc.card!, tx.date);
        if (ik.compareTo(endYearMonth) <= 0) {
          if (tx.auto != true) {
            predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
          } else {
            if (tx.rec) {
              predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
            } else if (ik.compareTo(endYearMonth) <= 0) {
              final dueDate = cardAcc.invoices?[ik]?.due ??
                  invDates(cardAcc.card!, ik).due;
              if (today.compareTo(dueDate) <= 0 && dueDate.compareTo(endOfYear) <= 0) {
                predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
              }
            }
          }
        }
      } else {
        if (tx.rec || tx.date.compareTo(endOfYear) <= 0) {
          predByAcc[tx.acc] = (predByAcc[tx.acc] ?? 0) + tx.amt;
        }
      }
    }

    int total = 0;
    for (final acc in db.accounts) {
      final p = predByAcc[acc.id] ?? acc.opening;
      total += convertToBase(p, acc.effectiveCurrency);
    }
    return total;
  }

  List<Account> get activeAccounts =>
      db.accounts.where((a) => a.isActive).toList();
  List<Account> get inactiveAccounts =>
      db.accounts.where((a) => a.isInactive).toList();
  List<Account> get favoriteAccounts =>
      db.accounts.where((a) => a.isFavorite).toList();
  List<Account> get regularActiveAccounts =>
      db.accounts.where((a) => a.isActive && !a.isFavorite).toList();
  List<Account> get regularInactiveAccounts =>
      db.accounts.where((a) => a.isInactive && !a.isFavorite).toList();

  /// Contas ativas para destino de transferência:
  /// Contas normais (não-cartão) vêm primeiro (Favoritas › Ativas),
  /// e contas do tipo Cartão de Crédito ficam sempre no fim da lista (mesmo as favoritas).
  List<Account> transferDestinationAccounts({String? excludeId}) {
    final nonCardFavs = db.accounts.where((a) =>
        a.isActive &&
        a.type != kCardType &&
        a.isFavorite &&
        (excludeId == null || a.id != excludeId));
    final nonCardOthers = db.accounts.where((a) =>
        a.isActive &&
        a.type != kCardType &&
        !a.isFavorite &&
        (excludeId == null || a.id != excludeId));

    final cardFavs = db.accounts.where((a) =>
        a.isActive &&
        a.type == kCardType &&
        a.isFavorite &&
        (excludeId == null || a.id != excludeId));
    final cardOthers = db.accounts.where((a) =>
        a.isActive &&
        a.type == kCardType &&
        !a.isFavorite &&
        (excludeId == null || a.id != excludeId));

    final list = <Account>[
      ...nonCardFavs,
      ...nonCardOthers,
      ...cardFavs,
      ...cardOthers,
    ];
    if (list.isEmpty) {
      list.addAll(db.accounts.where(
          (a) => a.isActive && (excludeId == null || a.id != excludeId)));
    }
    return list;
  }

  /// Lista ordenada de todos os negócios cadastrados nas contas (sem duplicatas).
  List<String> get allBusinesses {
    final set = <String>{};
    for (final acc in db.accounts) {
      final b = acc.business?.trim();
      if (b != null && b.isNotEmpty) {
        set.add(b);
      }
    }
    final list = set.toList();
    list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Retorna as contas ativas que pertencem a um negócio específico.
  List<Account> accountsForBusiness(String business) {
    final bNorm = business.trim().toLowerCase();
    return activeAccounts
        .where((a) => (a.business?.trim().toLowerCase() ?? '') == bNorm)
        .toList();
  }

  /// Retorna o nome do negócio de uma conta.
  String? businessForAccountId(String accId) => accById(accId)?.business;

  AccountMonthData accountMonthData(String accountId, String targetMonth) {
    rebuildIndexesIfNeeded();
    final accTxs = _cachedTxsByAccount[accountId] ?? [];
    final monthStart = '$targetMonth-01';
    final monthEnd = '$targetMonth-31';

    int low = 0;
    int high = accTxs.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (accTxs[mid].date.compareTo(monthStart) < 0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    final startIdx = low;

    low = startIdx;
    high = accTxs.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (accTxs[mid].date.compareTo(monthEnd) <= 0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    final endIdx = low;

    final opening = accById(accountId)?.opening ?? 0;
    int runningReal = opening;
    int runningPred = opening;
    for (int i = 0; i < startIdx; i++) {
      final t = accTxs[i];
      if (t.rec) runningReal += t.amt;
      runningPred += t.amt;
    }

    final monthTxs = accTxs.sublist(startIdx, endIdx);
    return AccountMonthData(
      openingReal: runningReal,
      openingPred: runningPred,
      transactions: monthTxs,
    );
  }

  List<Transaction> monthTransactions(String targetMonth) {
    rebuildIndexesIfNeeded();
    return _cachedTxsByMonth[targetMonth] ?? [];
  }

  List<Transaction> accountTransactions(String accountId) {
    rebuildIndexesIfNeeded();
    return _cachedTxsByAccount[accountId] ?? [];
  }

  InvoiceSummary? invoiceSummary(String cardId, String key) {
    final cardAcc = accById(cardId);
    if (cardAcc == null ||
        cardAcc.type != kCardType ||
        cardAcc.card == null) {
      return null;
    }
    final cardCfg = cardAcc.card!;
    final invInfo = cardAcc.invoices?[key] ??
        (() {
          final d = invDates(cardCfg, key);
          return InvoiceInfo(close: d.close, due: d.due, pay: cardCfg.pay);
        })();
    final payAccName = accById(invInfo.pay)?.name ?? '—';

    rebuildIndexesIfNeeded();
    final cardTxs = _cachedTxsByAccount[cardId] ?? [];

    int charges = 0;
    int payments = 0;
    int chargesRec = 0;
    int paymentsRec = 0;
    for (final t in cardTxs) {
      if (t.auto == true && !t.rec) continue;
      final ik = t.ik ?? t.inv ?? invKeyFor(cardCfg, t.date);
      if (ik == key) {
        if (t.amt < 0) {
          charges += t.amt.abs();
          if (t.rec) chargesRec += t.amt.abs();
        } else if (t.amt > 0) {
          payments += t.amt;
          if (t.rec) paymentsRec += t.amt;
        }
      }
    }

    final remaining = (charges - payments) > 0 ? (charges - payments) : 0;
    final cleared = (chargesRec - paymentsRec) > 0 ? (chargesRec - paymentsRec) : 0;
    final isFullyPaid = charges > 0 && remaining == 0;

    return InvoiceSummary(
      key: key,
      closeDate: invInfo.close,
      dueDate: invInfo.due,
      payAccountId: invInfo.pay,
      payAccountName: payAccName,
      chargesCents: charges,
      paymentsCents: payments,
      remainingCents: remaining,
      clearedCents: cleared,
      isFullyPaid: isFullyPaid,
    );
  }

  /// Retorna a fatura padrão/ativa de um cartão de crédito para navegação e visualização.
  /// Se existir uma fatura anterior que fechou recentemente e cujo vencimento ainda não ocorreu
  /// (ou seja, está em aberto aguardando quitação entre a data de fechamento e o vencimento)
  /// e possuir saldo a pagar, essa fatura fechada é retornada.
  /// Caso contrário (já quitada ou sem pendências), retorna a fatura aberta do ciclo atual.
  String defaultInvoiceForAccount(Account acc, {String? today}) {
    final refToday = today ?? todayISO();
    final cardCfg = acc.card;
    if (cardCfg == null) {
      return refToday.length >= 7 ? refToday.substring(0, 7) : refToday;
    }
    final openIk = invKeyFor(cardCfg, refToday);
    final prevIk = addMonthsYM(openIk, -1);
    final prevDates = invDates(cardCfg, prevIk);
    final invInfo = acc.invoices?[prevIk];
    final closeDate = (invInfo != null && invInfo.close.isNotEmpty)
        ? invInfo.close
        : prevDates.close;
    final dueDate = (invInfo != null && invInfo.due.isNotEmpty)
        ? invInfo.due
        : prevDates.due;

    // Fatura anterior fechada recentemente aguardando quitação até o vencimento
    if (closeDate.compareTo(refToday) <= 0 && dueDate.compareTo(refToday) >= 0) {
      final summary = invoiceSummary(acc.id, prevIk);
      if (summary != null && summary.chargesCents > 0 && !summary.isFullyPaid) {
        return prevIk;
      }
    }

    return openIk;
  }

  /// Retorna os dados de sobreposição quando o cartão possui uma fatura fechada
  /// ainda não paga dentro do prazo até o vencimento (`closeDate <= today <= dueDate`)
  /// coexistindo com o próximo ciclo aberto (`openIk`).
  ({
    String closedIk,
    InvoiceSummary closedSummary,
    String nextIk,
    InvoiceSummary nextSummary,
  })? cardOverlapInvoices(Account acc, {String? today}) {
    final cardCfg = acc.card;
    if (acc.type != kCardType || cardCfg == null) return null;
    final refToday = today ?? todayISO();
    final openIk = invKeyFor(cardCfg, refToday);
    final prevIk = addMonthsYM(openIk, -1);
    final prevDates = invDates(cardCfg, prevIk);
    final invInfo = acc.invoices?[prevIk];
    final closeDate = (invInfo != null && invInfo.close.isNotEmpty)
        ? invInfo.close
        : prevDates.close;
    final dueDate = (invInfo != null && invInfo.due.isNotEmpty)
        ? invInfo.due
        : prevDates.due;

    if (closeDate.compareTo(refToday) <= 0 &&
        dueDate.compareTo(refToday) >= 0) {
      final closedSummary = invoiceSummary(acc.id, prevIk);
      if (closedSummary != null &&
          closedSummary.chargesCents > 0 &&
          !closedSummary.isFullyPaid) {
        final nextSummary = invoiceSummary(acc.id, openIk);
        if (nextSummary != null) {
          return (
            closedIk: prevIk,
            closedSummary: closedSummary,
            nextIk: openIk,
            nextSummary: nextSummary,
          );
        }
      }
    }
    return null;
  }

  /// Retorna os lançamentos e saldo anterior acumulado da fatura `key` de um cartão de crédito.
  AccountMonthData cardInvoiceMonthData(String cardId, String key) {
    final cardAcc = accById(cardId);
    if (cardAcc == null ||
        cardAcc.type != kCardType ||
        cardAcc.card == null) {
      return accountMonthData(cardId, key);
    }
    final cardCfg = cardAcc.card!;
    rebuildIndexesIfNeeded();
    final cardTxs = _cachedTxsByAccount[cardId] ?? [];

    int priorReal = cardAcc.opening;
    int priorPred = cardAcc.opening;
    final priorRealByIk = <String, int>{};
    final priorPredByIk = <String, int>{};
    final hasPendingAutoByIk = <String>{};
    final invTxs = <Transaction>[];
    final today = todayISO();

    for (final t in cardTxs) {
      final ik = t.ik ?? t.inv ?? invKeyFor(cardCfg, t.date);
      if (ik.compareTo(key) < 0) {
        if (t.auto == true && !t.rec) {
          hasPendingAutoByIk.add(ik);
        } else {
          if (t.rec) {
            priorRealByIk[ik] = (priorRealByIk[ik] ?? 0) + t.amt;
          }
          priorPredByIk[ik] = (priorPredByIk[ik] ?? 0) + t.amt;
        }
      } else if (ik == key) {
        if (t.auto != true || t.rec) {
          invTxs.add(t);
        }
      }
    }

    final priorKeys = {...priorRealByIk.keys, ...priorPredByIk.keys};
    for (final ik in priorKeys) {
      final dueDate =
          cardAcc.invoices?[ik]?.due ?? invDates(cardCfg, ik).due;
      if (hasPendingAutoByIk.contains(ik) && today.compareTo(dueDate) <= 0) {
        // Fatura anterior dentro do prazo normal de pagamento não rola saldo para a próxima
        continue;
      }
      priorReal += priorRealByIk[ik] ?? 0;
      priorPred += priorPredByIk[ik] ?? 0;
    }

    invTxs.sort((a, b) {
      final dc = a.date.compareTo(b.date);
      if (dc != 0) return dc;
      final tA = a.createdAt ?? 0.0;
      final tB = b.createdAt ?? 0.0;
      if (tA != tB) return tA.compareTo(tB);
      return a.id.compareTo(b.id);
    });

    return AccountMonthData(
      openingReal: priorReal,
      openingPred: priorPred,
      transactions: invTxs,
    );
  }

  /// Retorna o saldo conciliado (`predicted: false`) ou previsto (`predicted: true`)
  /// isolado para a fatura `key` de um cartão de crédito.
  int cardInvoiceBalance(String cardId, String key, {bool predicted = false}) {
    final data = cardInvoiceMonthData(cardId, key);
    if (predicted) {
      return data.openingPred +
          data.transactions.fold(0, (s, t) => s + t.amt);
    }
    return data.openingReal +
        data.transactions
            .where((t) => t.rec)
            .fold(0, (s, t) => s + t.amt);
  }

  /// Retorna todos os lançamentos pertencentes à fatura `key` de um cartão de crédito,
  /// independentemente da data de compra (`t.date`).
  List<Transaction> invoiceTransactions(String cardId, String key) {
    final cardAcc = accById(cardId);
    if (cardAcc == null ||
        cardAcc.type != kCardType ||
        cardAcc.card == null) {
      return [];
    }
    final cardCfg = cardAcc.card!;
    rebuildIndexesIfNeeded();
    final cardTxs = _cachedTxsByAccount[cardId] ?? [];
    final list = cardTxs.where((t) {
      if (t.auto == true) return false;
      final ik = t.ik ?? t.inv ?? invKeyFor(cardCfg, t.date);
      return ik == key;
    }).toList();
    list.sort((a, b) {
      final dc = a.date.compareTo(b.date);
      if (dc != 0) return dc;
      final tA = a.createdAt ?? 0.0;
      final tB = b.createdAt ?? 0.0;
      if (tA != tB) return tA.compareTo(tB);
      return a.id.compareTo(b.id);
    });
    return list;
  }

  CategoryItem? categoryByPath(String path) {
    final clean = path.trim();
    if (clean.isEmpty) return null;
    rebuildIndexesIfNeeded();
    return _cachedCatsByPath[clean.toLowerCase()];
  }

  List<CategoryItem> topCategories({String? type}) {
    final list = db.cats
        .where((c) =>
            (c.parent == null || c.parent!.isEmpty) &&
            (type == null || c.type == type))
        .toList();
    list.sort((a, b) => cmpPt(a.name, b.name));
    return list;
  }

  List<CategoryItem> subCategories(String parent, {String? type}) {
    final list = db.cats
        .where((c) => c.parent == parent && (type == null || c.type == type))
        .toList();
    list.sort((a, b) => cmpPt(a.name, b.name));
    return list;
  }

  List<String> allCategoryPaths(String type, {bool includeBlocked = false}) {
    final result = <String>[];
    for (final top in topCategories(type: type)) {
      if (!includeBlocked && top.isBlocked) continue;
      final subs = subCategories(top.name, type: type);
      if (subs.isEmpty) {
        result.add(top.path);
      } else {
        if (includeBlocked || !top.isBlocked) {
          result.add(top.path);
        }
        for (final sub in subs) {
          if (!includeBlocked && (sub.isBlocked || top.isBlocked)) continue;
          result.add(sub.path);
        }
      }
    }
    return result;
  }

  List<({String label, String value})> allCategoryOptions(String type, {bool includeBlocked = false}) {
    final result = <({String label, String value})>[];
    for (final top in topCategories(type: type)) {
      if (!includeBlocked && top.isBlocked) continue;
      final subs = subCategories(top.name, type: type);
      if (subs.isEmpty) {
        result.add((label: top.name, value: top.path));
      } else {
        if (includeBlocked || !top.isBlocked) {
          result.add((label: top.name, value: top.path));
        }
        for (final sub in subs) {
          if (!includeBlocked && (sub.isBlocked || top.isBlocked)) continue;
          result.add((label: '   ↳ ${sub.name}', value: sub.path));
        }
      }
    }
    return result;
  }

  /// Retorna 'Despesa' ou 'Receita' para um caminho de categoria cadastrado,
  /// ou null caso não esteja no catálogo.
  String? categoryTypeForPath(String catPath) {
    final clean = catPath.trim();
    if (clean.isEmpty) return null;
    final lower = clean.toLowerCase();
    final rootLower = clean.split(':').first.trim().toLowerCase();

    for (final c in db.cats) {
      if (c.path.trim().toLowerCase() == lower) {
        return c.type;
      }
    }
    for (final c in db.cats) {
      if (c.parent == null && c.name.trim().toLowerCase() == rootLower) {
        return c.type;
      }
    }
    return null;
  }

  // MARK: - Account Actions

  String? saveAccount({
    String? editingId,
    required String name,
    required String type,
    required int openingCents,
    required int closeDay,
    required int dueDay,
    required String payAccId,
    bool inactive = false,
    bool favorite = false,
    String? business,
    String? bankCode,
    String? agency,
    String? accountNumber,
    String? comments,
    int? minBalance,
    String? logo,
    List<String>? walletAliases,
    String? currency,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Informe o nome da conta.';

    final cleanCurrency =
        (currency != null && currency.trim().isNotEmpty)
            ? currency.trim().toUpperCase()
            : 'BRL';
    final effectiveCurrencyField = cleanCurrency == 'BRL' ? null : cleanCurrency;

    final trimmedBiz = business?.trim();
    final cleanBiz =
        (trimmedBiz != null && trimmedBiz.isNotEmpty) ? trimmedBiz : null;

    final cleanLogo = (logo != null && logo.trim().isNotEmpty) ? logo.trim() : null;
    final cleanAliases = walletAliases
        ?.map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final effectiveAliases =
        (cleanAliases != null && cleanAliases.isNotEmpty) ? cleanAliases : null;

    CardConfig? cardCfg;
    if (type == kCardType) {
      final cd = closeDay.clamp(1, 31);
      final dd = dueDay.clamp(1, 31);
      if (payAccId.isEmpty) {
        return 'Selecione a conta que pagará a fatura.';
      }
      cardCfg = CardConfig(closeDay: cd, dueDay: dd, pay: payAccId);
    }

    if (editingId != null) {
      final idx = db.accounts.indexWhere((a) => a.id == editingId);
      if (idx != -1) {
        final oldName = db.accounts[idx].name;
        db.accounts[idx].name = trimmed;
        db.accounts[idx].type = type;
        db.accounts[idx].opening = type == kCardType ? 0 : openingCents;
        db.accounts[idx].card = cardCfg;
        db.accounts[idx].inactive = inactive ? true : null;
        db.accounts[idx].favorite = favorite ? true : null;
        db.accounts[idx].business = cleanBiz;
        db.accounts[idx].bankCode = bankCode?.trim().isEmpty == true ? null : bankCode?.trim();
        db.accounts[idx].agency = agency?.trim().isEmpty == true ? null : agency?.trim();
        db.accounts[idx].accountNumber = accountNumber?.trim().isEmpty == true ? null : accountNumber?.trim();
        db.accounts[idx].comments = comments?.trim().isEmpty == true ? null : comments?.trim();
        db.accounts[idx].minBalance = minBalance;
        db.accounts[idx].logo = cleanLogo;
        db.accounts[idx].currency = effectiveCurrencyField;
        if (walletAliases != null) {
          db.accounts[idx].walletAliases = effectiveAliases;
        }
        if (type == kCardType && db.accounts[idx].invoices == null) {
          db.accounts[idx].invoices = {};
        }
        AuditLogManager.instance.logAsync(
          dbPath: dbPath,
          action: AuditAction.update,
          entity: AuditEntity.account,
          id: editingId,
          summary: 'Conta atualizada: "$trimmed" (tipo: $type, anterior: "$oldName")',
        );
      }
    } else {
      final newId = uid();
      final acc = Account(
        id: newId,
        name: trimmed,
        type: type,
        opening: type == kCardType ? 0 : openingCents,
        card: cardCfg,
        invoices: type == kCardType ? {} : null,
        inactive: inactive ? true : null,
        favorite: favorite ? true : null,
        business: cleanBiz,
        bankCode: bankCode?.trim().isEmpty == true ? null : bankCode?.trim(),
        agency: agency?.trim().isEmpty == true ? null : agency?.trim(),
        accountNumber: accountNumber?.trim().isEmpty == true ? null : accountNumber?.trim(),
        comments: comments?.trim().isEmpty == true ? null : comments?.trim(),
        minBalance: minBalance,
        logo: cleanLogo,
        walletAliases: effectiveAliases,
        currency: effectiveCurrencyField,
      );
      db.accounts.add(acc);
      selectedAccountId = newId;
      activeModule = NavModule.account;
      AuditLogManager.instance.logAsync(
        dbPath: dbPath,
        action: AuditAction.create,
        entity: AuditEntity.account,
        id: newId,
        summary: 'Nova conta cadastrada: "$trimmed" (tipo: $type, moeda: $cleanCurrency, saldo inicial: ${formatCurrency(openingCents, cleanCurrency)})',
      );
    }

    syncCards();
    markIndexesDirty();
    save();
    if (cleanCurrency != baseCurrency) {
      checkAndRefreshRatesDaily();
    }
    return null;
  }

  void addWalletAlias(String alias, String accountId) {
    final trimmed = alias.trim();
    if (trimmed.isEmpty) return;
    final norm = removeDiacritics(trimmed).toLowerCase();

    bool changed = false;
    for (int i = 0; i < db.accounts.length; i++) {
      final acc = db.accounts[i];
      if (acc.id == accountId) {
        if (removeDiacritics(acc.name.trim()).toLowerCase() == norm) {
          continue;
        }
        final aliases = List<String>.from(acc.walletAliases ?? []);
        final exists = aliases.any(
          (a) => removeDiacritics(a.trim()).toLowerCase() == norm,
        );
        if (!exists) {
          aliases.add(trimmed);
          acc.walletAliases = aliases;
          changed = true;
        }
      } else {
        if (acc.walletAliases != null && acc.walletAliases!.isNotEmpty) {
          final before = acc.walletAliases!.length;
          acc.walletAliases!.removeWhere(
            (a) => removeDiacritics(a.trim()).toLowerCase() == norm,
          );
          if (acc.walletAliases!.length != before) {
            if (acc.walletAliases!.isEmpty) {
              acc.walletAliases = null;
            }
            changed = true;
          }
        }
      }
    }
    if (changed) {
      save();
    }
  }

  void toggleAccountInactive(String id) {
    final idx = db.accounts.indexWhere((a) => a.id == id);
    if (idx == -1) return;
    db.accounts[idx].inactive = !db.accounts[idx].isInactive ? true : null;
    syncCards();
    markIndexesDirty();
    save();
  }

  void toggleAccountFavorite(String id) {
    final idx = db.accounts.indexWhere((a) => a.id == id);
    if (idx == -1) return;
    db.accounts[idx].favorite = !db.accounts[idx].isFavorite ? true : null;
    markIndexesDirty();
    save();
  }

  void moveAccountWithinGroup(List<Account> group, int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= group.length) return;
    if (newIndex < 0 || newIndex >= group.length) return;
    if (oldIndex == newIndex) return;

    final movedAcc = group[oldIndex];
    final targetAcc = group[newIndex];

    final fromGlobalIdx = db.accounts.indexWhere((a) => a.id == movedAcc.id);
    if (fromGlobalIdx == -1) return;

    final item = db.accounts.removeAt(fromGlobalIdx);
    final toGlobalIdx = db.accounts.indexWhere((a) => a.id == targetAcc.id);
    if (toGlobalIdx == -1) {
      db.accounts.insert(fromGlobalIdx, item);
      return;
    }

    final insertIdx = oldIndex < newIndex ? toGlobalIdx + 1 : toGlobalIdx;
    db.accounts.insert(insertIdx, item);
    markIndexesDirty();
    save();
  }

  void moveAccountStepWithinGroup(List<Account> group, String id, int delta) {
    final idx = group.indexWhere((a) => a.id == id);
    if (idx == -1) return;
    final newIdx = idx + delta;
    if (newIdx < 0 || newIdx >= group.length) return;
    moveAccountWithinGroup(group, idx, newIdx);
  }

  void moveAccount(String draggedId, String targetId) {
    if (draggedId == targetId) return;
    final fromIdx = db.accounts.indexWhere((a) => a.id == draggedId);
    final toIdx = db.accounts.indexWhere((a) => a.id == targetId);
    if (fromIdx == -1 || toIdx == -1) return;

    final item = db.accounts.removeAt(fromIdx);
    final newToIdx = db.accounts.indexWhere((a) => a.id == targetId);
    final insertIdx = fromIdx < toIdx ? newToIdx + 1 : newToIdx;
    db.accounts.insert(insertIdx, item);
    markIndexesDirty();
    save();
  }

  int transactionCount(String accountId) {
    rebuildIndexesIfNeeded();
    return (_cachedTxsByAccount[accountId] ?? []).length;
  }

  bool deleteAccount(String id) {
    if (db.accounts.length <= 1) return false;
    if (transactionCount(id) > 0) return false;
    final acc = accById(id);
    final accName = acc?.name ?? id;
    db.accounts.removeWhere((a) => a.id == id);
    db.recs.removeWhere((r) => r.acc == id || r.peer == id);
    syncCards();
    if (db.accounts.isNotEmpty) {
      selectedAccountId = db.accounts.first.id;
      if (startupView == 'dashboard') {
        activeModule = NavModule.dashboard;
      }
    }
    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.account,
      id: id,
      summary: 'Conta excluída: "$accName"',
    );
    return true;
  }
}
