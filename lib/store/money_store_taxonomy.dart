part of 'money_store.dart';

extension MoneyStoreTaxonomy on MoneyStore {
  // MARK: - Payee Suggestions

  String? get payeeSuggestionCutoffDate {
    if (payeeSuggestionLookbackDays <= 0) return null;
    final now = DateTime.now();
    final cutoff = now.subtract(Duration(days: payeeSuggestionLookbackDays));
    return isoFromDate(cutoff);
  }

  List<PayeeSuggestion> payeeSuggestions(String query, {int limit = 6, bool? isExpense}) {
    final cleanQ = query.trim();
    if (cleanQ.isEmpty || isPredictionPayee(cleanQ)) return [];
    rebuildIndexesIfNeeded();
    final qFolded = removeDiacritics(cleanQ).toLowerCase();
    final cutoff = payeeSuggestionCutoffDate;

    final prefixMatches = <PayeeSuggestion>[];
    final containsMatches = <PayeeSuggestion>[];

    for (final v in _cachedPayeeSuggestions.values) {
      if (isPredictionPayee(v.name)) continue;
      if (isExpense != null && v.isExpense != isExpense) continue;
      if (cutoff != null && v.lastDate.compareTo(cutoff) < 0) continue;

      final nameFolded = removeDiacritics(v.name).toLowerCase();
      if (nameFolded == qFolded) continue;
      if (nameFolded.startsWith(qFolded)) {
        prefixMatches.add(
          PayeeSuggestion(
            name: v.name,
            category: v.cat,
            isExpense: v.isExpense,
            count: v.count,
            lastDate: v.lastDate,
            accountId: v.accId,
          ),
        );
      } else if (nameFolded.contains(qFolded)) {
        containsMatches.add(
          PayeeSuggestion(
            name: v.name,
            category: v.cat,
            isExpense: v.isExpense,
            count: v.count,
            lastDate: v.lastDate,
            accountId: v.accId,
          ),
        );
      }
    }

    int sortFn(PayeeSuggestion a, PayeeSuggestion b) {
      if (a.count != b.count) return b.count.compareTo(a.count);
      return b.lastDate.compareTo(a.lastDate);
    }

    prefixMatches.sort(sortFn);
    containsMatches.sort(sortFn);

    final combined = [...prefixMatches, ...containsMatches];
    return combined.length > limit ? combined.sublist(0, limit) : combined;
  }

  /// Busca exata O(1) da última categoria/tipo/conta de um favorecido, sem fuzzy match.
  ({String category, bool isExpense, String accountId})? exactPayeeLastCategory(
    String payee, {
    bool? isExpense,
  }) {
    final cleanQ = stripInstallmentFromPayee(payee).trim().toLowerCase();
    if (cleanQ.isEmpty || isPredictionPayee(cleanQ)) return null;
    rebuildIndexesIfNeeded();

    if (isExpense != null) {
      final v = _cachedPayeeSuggestions['${isExpense ? "exp" : "inc"}:$cleanQ'];
      if (v != null && !isPredictionPayee(v.name)) {
        return (category: v.cat, isExpense: v.isExpense, accountId: v.accId);
      }
      return null;
    }

    final vExp = _cachedPayeeSuggestions['exp:$cleanQ'];
    final vInc = _cachedPayeeSuggestions['inc:$cleanQ'];
    final best = (vExp != null && vInc != null)
        ? (vExp.lastDate.compareTo(vInc.lastDate) >= 0 ? vExp : vInc)
        : (vExp ?? vInc);
    if (best != null && !isPredictionPayee(best.name)) {
      return (category: best.cat, isExpense: best.isExpense, accountId: best.accId);
    }
    return null;
  }

  ({String category, bool isExpense, String accountId})? lastCategoryAndType(
    String payee, {
    bool? isExpense,
  }) {
    final cleanQ = stripInstallmentFromPayee(payee).toLowerCase();
    if (cleanQ.isEmpty || isPredictionPayee(cleanQ)) return null;
    rebuildIndexesIfNeeded();
    final cutoff = payeeSuggestionCutoffDate;

    // 1. Busca exata (com e sem filtro de tipo)
    if (isExpense != null) {
      final key = '${isExpense ? "exp" : "inc"}:$cleanQ';
      final v = _cachedPayeeSuggestions[key];
      if (v != null) {
        if (!isPredictionPayee(v.name) && (cutoff == null || v.lastDate.compareTo(cutoff) >= 0)) {
          return (category: v.cat, isExpense: v.isExpense, accountId: v.accId);
        }
      }
    } else {
      final vExp = _cachedPayeeSuggestions['exp:$cleanQ'];
      final vInc = _cachedPayeeSuggestions['inc:$cleanQ'];
      final best = (vExp != null && vInc != null)
          ? (vExp.lastDate.compareTo(vInc.lastDate) >= 0 ? vExp : vInc)
          : (vExp ?? vInc);
      if (best != null && !isPredictionPayee(best.name)) {
        if (cutoff == null || best.lastDate.compareTo(cutoff) >= 0) {
          return (category: best.cat, isExpense: best.isExpense, accountId: best.accId);
        }
      }
    }

    // 2. Fuzzy match por substring ou palavras com 4+ letras
    final searchWords = cleanQ.split(' ').where((w) => w.length >= 4).toList();
    for (final entry in _cachedPayeeSuggestions.entries) {
      final v = entry.value;
      if (isPredictionPayee(v.name)) continue;
      if (isExpense != null && v.isExpense != isExpense) continue;
      if (cutoff != null && v.lastDate.compareTo(cutoff) < 0) continue;

      final nameClean = v.name.toLowerCase();
      if (cleanQ.contains(nameClean) || nameClean.contains(cleanQ)) {
        return (category: v.cat, isExpense: v.isExpense, accountId: v.accId);
      }
      final keyWords = nameClean.split(' ').where((w) => w.length >= 4).toList();
      if (searchWords.any((w) => keyWords.contains(w))) {
        return (category: v.cat, isExpense: v.isExpense, accountId: v.accId);
      }
    }
    return null;
  }

  // MARK: - Category & Budget Actions

  String? saveCategory({
    String? editingPath,
    required String name,
    String? parent,
    required String type,
    bool includeInReports = true,
    bool? includeInCashFlow,
    bool? blocked,
    String? icon,
    String? color,
    bool updateIcon = false,
    bool updateColor = false,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Informe o nome da categoria.';
    if (trimmed.contains(kCategorySep)) {
      return 'O nome não pode conter "$kCategorySep".';
    }

    final cleanParent = (parent != null && parent.isEmpty) ? null : parent;
    final existing = editingPath != null
        ? db.cats.where((c) => c.path == editingPath).firstOrNull
        : null;
    bool? resolvedBlocked = blocked;
    if (resolvedBlocked == null && editingPath != null) {
      resolvedBlocked = existing?.blocked;
    }
    final bool? resolvedIncludeInCashFlow = includeInCashFlow ??
        (editingPath != null ? existing?.includeInCashFlow : true);
    final String? cleanIcon =
        (icon != null && icon.trim().isNotEmpty) ? icon.trim() : null;
    final String? cleanColor =
        (color != null && color.trim().isNotEmpty) ? color.trim() : null;
    final String? resolvedIcon = (editingPath == null || updateIcon)
        ? cleanIcon
        : existing?.icon;
    final String? resolvedColor = (editingPath == null || updateColor)
        ? cleanColor
        : existing?.color;
    final newItem = CategoryItem(
      name: trimmed,
      parent: cleanParent,
      type: type,
      includeInReports: includeInReports,
      includeInCashFlow: resolvedIncludeInCashFlow,
      blocked: (resolvedBlocked == true) ? true : null,
      icon: resolvedIcon,
      color: resolvedColor,
    );
    final newPath = newItem.path;

    if (db.cats.any((c) =>
        c.path.toLowerCase() == newPath.toLowerCase() &&
        c.path != editingPath)) {
      return 'Essa categoria já existe.';
    }

    if (editingPath != null) {
      final idx = db.cats.indexWhere((c) => c.path == editingPath);
      if (idx != -1) {
        final oldCat = db.cats[idx];
        if (oldCat.parent == null &&
            cleanParent != null &&
            db.cats.any((c) => c.parent == oldCat.name)) {
          return 'Esta categoria possui subcategorias e não pode virar subcategoria.';
        }

        db.cats[idx] = newItem;

        if (resolvedBlocked == true) {
          db.budgets.remove(editingPath);
          db.budgets.remove(newPath);
        }

        if (oldCat.parent == null) {
          final blockChanged = oldCat.isBlocked != (resolvedBlocked == true);
          for (int i = 0; i < db.cats.length; i++) {
            if (db.cats[i].parent == oldCat.name) {
              db.cats[i].parent = cleanParent ?? trimmed;
              db.cats[i].type = type;
              if (blockChanged) {
                db.cats[i].blocked = (resolvedBlocked == true) ? true : null;
              }
              if (resolvedBlocked == true) {
                db.budgets.remove(db.cats[i].path);
              }
            }
          }
        }

        if (editingPath != newPath) {
          String migrateCat(String c) {
            if (c == editingPath) return newPath;
            if (oldCat.parent == null &&
                c.startsWith('${oldCat.name}$kCategorySep')) {
              final suffix = c.substring('${oldCat.name}$kCategorySep'.length);
              return '$trimmed$kCategorySep$suffix';
            }
            return c;
          }

          for (int i = 0; i < db.txs.length; i++) {
            db.txs[i].cat = migrateCat(db.txs[i].cat);
            final txSplits = db.txs[i].splits;
            if (txSplits != null) {
              for (int j = 0; j < txSplits.length; j++) {
                txSplits[j].cat = migrateCat(txSplits[j].cat);
              }
            }
          }
          for (int i = 0; i < db.recs.length; i++) {
            db.recs[i].cat = migrateCat(db.recs[i].cat);
            final recSplits = db.recs[i].splits;
            if (recSplits != null) {
              for (int j = 0; j < recSplits.length; j++) {
                recSplits[j].cat = migrateCat(recSplits[j].cat);
              }
            }
          }
          final bVal = db.budgets.remove(editingPath);
          if (bVal != null) {
            db.budgets[newPath] = bVal;
          }
          if (oldCat.parent == null) {
            final oldPrefix = '${oldCat.name}$kCategorySep';
            final newPrefix = '$trimmed$kCategorySep';
            final subBudgetsToMigrate = <String, int>{};
            db.budgets.removeWhere((k, v) {
              if (k.startsWith(oldPrefix)) {
                final suffix = k.substring(oldPrefix.length);
                subBudgetsToMigrate['$newPrefix$suffix'] = v;
                return true;
              }
              return false;
            });
            db.budgets.addAll(subBudgetsToMigrate);
          }
        }
      }
    } else {
      db.cats.add(newItem);
    }

    db.cats.sort(byCatSort);
    rebuildIndexes();
    save();

    final actionType = editingPath != null ? AuditAction.update : AuditAction.create;
    final summaryStr = editingPath != null
        ? 'Categoria alterada: "$newPath" (anterior: "$editingPath", tipo: $type)'
        : 'Nova categoria criada: "$newPath" (tipo: $type)';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: actionType,
      entity: AuditEntity.category,
      summary: summaryStr,
    );

    return null;
  }

  Set<String> affectedCategoryPaths(String path) {
    final target = db.cats.where((c) => c.path == path).firstOrNull;
    if (target == null) return {path};
    final isTop = target.parent == null || target.parent!.isEmpty;
    return db.cats
        .where((c) => c.path == path || (isTop && c.parent == target.name))
        .map((c) => c.path)
        .toSet();
  }

  int categoryUsageCount(String path) {
    final affected = affectedCategoryPaths(path);
    return db.txs
        .where((t) => t.effectiveSplits.any((s) => affected.contains(s.cat)))
        .length;
  }

  void deleteCategory(String path, {String replacement = 'Outros'}) {
    final target = db.cats.where((c) => c.path == path).firstOrNull;
    if (target == null) return;
    final affected = affectedCategoryPaths(path);

    final usedInTxs = db.txs
            .any((t) => t.effectiveSplits.any((s) => affected.contains(s.cat))) ||
        db.recs.any((r) =>
            affected.contains(r.cat) ||
            (r.splits?.any((s) => affected.contains(s.cat)) ?? false));
    if (usedInTxs &&
        replacement.isNotEmpty &&
        !db.cats
            .any((c) => c.path == replacement && !affected.contains(c.path))) {
      final parts = replacement.split(kCategorySep);
      if (parts.length > 1) {
        db.cats.add(
          CategoryItem(
              name: parts[1], parent: parts[0], type: target.type),
        );
      } else {
        db.cats.add(
          CategoryItem(name: replacement, parent: null, type: target.type),
        );
      }
    }

    for (int i = 0; i < db.txs.length; i++) {
      if (affected.contains(db.txs[i].cat)) {
        db.txs[i].cat = replacement;
      }
      final txSplits = db.txs[i].splits;
      if (txSplits != null) {
        for (int j = 0; j < txSplits.length; j++) {
          if (affected.contains(txSplits[j].cat)) {
            txSplits[j].cat = replacement;
          }
        }
      }
    }
    for (int i = 0; i < db.recs.length; i++) {
      if (affected.contains(db.recs[i].cat)) {
        db.recs[i].cat = replacement;
      }
      final recSplits = db.recs[i].splits;
      if (recSplits != null) {
        for (int j = 0; j < recSplits.length; j++) {
          if (affected.contains(recSplits[j].cat)) {
            recSplits[j].cat = replacement;
          }
        }
      }
    }
    for (final ap in affected) {
      db.budgets.remove(ap);
    }
    db.cats.removeWhere((c) => affected.contains(c.path));
    db.cats.sort(byCatSort);
    rebuildIndexes();
    save();

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.category,
      summary: 'Categoria excluída: "$path" (lançamentos movidos para "$replacement")',
    );
  }

  void setBudget(String categoryPath, int cents) {
    if (cents > 0) {
      db.budgets[categoryPath] = cents;
    } else {
      db.budgets.remove(categoryPath);
    }
    save();
  }

  /// Sanitiza e reconcilia limites de gastos (budgets) órfãos após renomeações
  /// de categorias principais ou exclusões legadas.
  int sanitizeAndReconcileBudgets() {
    int modified = 0;

    // Remove qualquer limite de categoria que esteja bloqueada
    for (final cat in db.cats) {
      if (cat.isBlocked) {
        if (db.budgets.remove(cat.path) != null) {
          modified++;
        }
      }
    }

    final validPaths = db.cats.map((c) => c.path).toSet();
    final topCatNames =
        db.cats.where((c) => c.parent == null).map((c) => c.name).toSet();
    final orphanKeys =
        db.budgets.keys.where((k) => !validPaths.contains(k)).toList();

    for (final orphan in orphanKeys) {
      final val = db.budgets[orphan];
      if (val == null) continue;

      if (orphan.contains(kCategorySep)) {
        final parts = orphan.split(kCategorySep);
        final oldParent = parts[0].trim();
        final subName = parts.sublist(1).join(kCategorySep).trim();

        // Se a categoria principal antiga não existe mais:
        if (!topCatNames.contains(oldParent)) {
          // Busca subcategoria correspondente pelo nome
          final candidates = db.cats
              .where((c) =>
                  c.parent != null &&
                  c.name.toLowerCase() == subName.toLowerCase())
              .toList();

          CategoryItem? target;
          if (candidates.length == 1) {
            target = candidates.first;
          } else if (candidates.length > 1) {
            // Se houver mais de uma, prioriza a que tem transações cadastradas
            final withTxs = candidates
                .where((c) => db.txs.any((t) => t.cat == c.path))
                .toList();
            if (withTxs.length == 1) {
              target = withTxs.first;
            } else {
              // Ou a única candidata que ainda não tem limite definido
              final withoutBudget = candidates
                  .where((c) => (db.budgets[c.path] ?? 0) == 0)
                  .toList();
              if (withoutBudget.length == 1) {
                target = withoutBudget.first;
              }
            }
          }

          if (target != null) {
            // Migra o limite para a nova categoria se ainda estiver zerado/indefinido
            if ((db.budgets[target.path] ?? 0) == 0) {
              db.budgets[target.path] = val;
            }
            db.budgets.remove(orphan);
            modified++;
            continue;
          }
        }
      }

      // Se não há categoria correspondente ativa no sistema, remove chave órfã
      db.budgets.remove(orphan);
      modified++;
    }

    return modified;
  }

  String? commentForPeriod(String periodKey) => db.comments[periodKey];

  void setCommentForPeriod(String periodKey, String? comment) {
    final text = comment?.trim() ?? '';
    if (text.isEmpty) {
      if (db.comments.containsKey(periodKey)) {
        db.comments.remove(periodKey);
        save();
      }
    } else {
      if (db.comments[periodKey] != text) {
        db.comments[periodKey] = text;
        save();
      }
    }
  }

  bool isCategoryIncludedInReports(String catPath) {
    rebuildIndexesIfNeeded();
    final exact = _cachedCatsByPath[catPath.toLowerCase()];
    if (exact != null) return exact.effectiveIncludeInReports;
    final parts = catPath.split(kCategorySep);
    if (parts.length > 1) {
      final parent = _cachedCatsByPath[parts[0].trim().toLowerCase()];
      if (parent != null &&
          parent.parent == null &&
          !parent.effectiveIncludeInReports) {
        return false;
      }
    }
    final norm = removeDiacritics(catPath).toLowerCase();
    if (norm.contains('transferencia') || norm.contains('transferencias')) {
      return false;
    }
    return true;
  }

  bool isCategoryIncludedInCashFlow(String catPath) {
    rebuildIndexesIfNeeded();
    final exact = _cachedCatsByPath[catPath.toLowerCase()];
    if (exact != null) return exact.effectiveIncludeInCashFlow;
    final parts = catPath.split(kCategorySep);
    if (parts.length > 1) {
      final parent = _cachedCatsByPath[parts[0].trim().toLowerCase()];
      if (parent != null &&
          parent.parent == null &&
          !parent.effectiveIncludeInCashFlow) {
        return false;
      }
    }
    return true;
  }

  bool isCategoryBlocked(String catPath) {
    for (final cat in db.cats) {
      if (cat.path.toLowerCase() == catPath.toLowerCase()) {
        return cat.isBlocked;
      }
    }
    final parts = catPath.split(kCategorySep);
    if (parts.length > 1) {
      final parentName = parts[0].trim();
      for (final cat in db.cats) {
        if (cat.name.toLowerCase() == parentName.toLowerCase() &&
            cat.parent == null) {
          if (cat.isBlocked) return true;
        }
      }
    }
    return false;
  }

  void toggleCategoryBlocked(String catPath) {
    final idx = db.cats.indexWhere((c) => c.path == catPath);
    if (idx == -1) return;
    final cat = db.cats[idx];
    final newBlocked = !cat.isBlocked;
    cat.blocked = newBlocked ? true : null;

    if (newBlocked) {
      db.budgets.remove(cat.path);
    }

    // Se bloquear uma categoria pai, bloqueia recursivamente suas subcategorias
    if (cat.parent == null) {
      for (int i = 0; i < db.cats.length; i++) {
        if (db.cats[i].parent == cat.name) {
          db.cats[i].blocked = newBlocked ? true : null;
          if (newBlocked) {
            db.budgets.remove(db.cats[i].path);
          }
        }
      }
    }

    save();
    _notify();

    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.category,
      summary: 'Categoria "${cat.path}" ${newBlocked ? "bloqueada" : "desbloqueada"} para novos lançamentos',
    );
  }

  // MARK: - Tags & Edição em Massa

  void _registerTagsInCatalog(Iterable<String> raw) {
    final existingKeys = db.tags.map((e) => e.toLowerCase()).toSet();
    bool changed = false;
    for (final tag in raw) {
      final clean = tag.trim();
      if (clean.isEmpty) continue;
      final key = clean.toLowerCase();
      if (existingKeys.add(key)) {
        db.tags.add(clean);
        changed = true;
      }
    }
    if (changed) {
      db.tags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    }
  }

  List<String> allCatNames() {
    final list = db.cats.map((c) => c.path).toSet().toList();
    list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  List<String> get allTags {
    final map = <String, String>{};
    for (final t in db.tags) {
      final clean = t.trim();
      if (clean.isEmpty) continue;
      map.putIfAbsent(clean.toLowerCase(), () => clean);
    }
    for (final tx in db.txs) {
      for (final t in tx.tags ?? const <String>[]) {
        final clean = t.trim();
        if (clean.isEmpty) continue;
        map.putIfAbsent(clean.toLowerCase(), () => clean);
      }
    }
    final list = map.values.toList();
    list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Retorna todas as tags ordenadas por uso mais recente (até a data de hoje),
  /// desempatando por `createdAt` descrescente, frequência de uso e ordem alfabética.
  List<String> get recentTags {
    final names = <String, String>{};
    for (final t in db.tags) {
      final clean = t.trim();
      if (clean.isEmpty) continue;
      names.putIfAbsent(clean.toLowerCase(), () => clean);
    }

    final today = todayISO();
    final stats = <String, ({
      String lastDate,
      double lastCreatedAt,
      int usageCount,
      bool hasFutureUse,
    })>{};

    for (final tx in db.txs) {
      if (tx.auto == true) continue;
      final tags = tx.tags;
      if (tags == null || tags.isEmpty) continue;
      final isUpToToday = tx.date.compareTo(today) <= 0;
      final createdAt = tx.createdAt ?? 0.0;

      for (final raw in tags) {
        final clean = raw.trim();
        if (clean.isEmpty) continue;
        final key = clean.toLowerCase();
        names.putIfAbsent(key, () => clean);

        final prev = stats[key];
        if (prev == null) {
          stats[key] = (
            lastDate: isUpToToday ? tx.date : '',
            lastCreatedAt: createdAt,
            usageCount: 1,
            hasFutureUse: !isUpToToday,
          );
        } else {
          var nextDate = prev.lastDate;
          var nextCreated = prev.lastCreatedAt;
          if (isUpToToday) {
            final cmp = tx.date.compareTo(prev.lastDate);
            if (prev.lastDate.isEmpty || cmp > 0) {
              nextDate = tx.date;
              nextCreated = createdAt;
            } else if (cmp == 0 && createdAt > prev.lastCreatedAt) {
              nextCreated = createdAt;
            }
          } else if (prev.lastDate.isEmpty && createdAt > prev.lastCreatedAt) {
            nextCreated = createdAt;
          }
          stats[key] = (
            lastDate: nextDate,
            lastCreatedAt: nextCreated,
            usageCount: prev.usageCount + 1,
            hasFutureUse: prev.hasFutureUse || !isUpToToday,
          );
        }
      }
    }

    final keys = names.keys.toList();
    keys.sort((a, b) {
      final sa = stats[a];
      final sb = stats[b];
      final aHasRecent = sa != null && sa.lastDate.isNotEmpty;
      final bHasRecent = sb != null && sb.lastDate.isNotEmpty;
      if (aHasRecent != bHasRecent) return aHasRecent ? -1 : 1;

      if (aHasRecent && bHasRecent) {
        final dateCmp = sb.lastDate.compareTo(sa.lastDate);
        if (dateCmp != 0) return dateCmp;
        final createdCmp = sb.lastCreatedAt.compareTo(sa.lastCreatedAt);
        if (createdCmp != 0) return createdCmp;
        final countCmp = sb.usageCount.compareTo(sa.usageCount);
        if (countCmp != 0) return countCmp;
      } else {
        final aFuture = sa?.hasFutureUse ?? false;
        final bFuture = sb?.hasFutureUse ?? false;
        if (aFuture != bFuture) return aFuture ? -1 : 1;
        if (aFuture && bFuture) {
          final createdCmp = sb!.lastCreatedAt.compareTo(sa!.lastCreatedAt);
          if (createdCmp != 0) return createdCmp;
          final countCmp = sb.usageCount.compareTo(sa.usageCount);
          if (countCmp != 0) return countCmp;
        }
      }

      return names[a]!.toLowerCase().compareTo(names[b]!.toLowerCase());
    });

    return keys.map((k) => names[k]!).toList();
  }

  int transactionCountForTag(String tag) {
    final key = tag.trim().toLowerCase();
    if (key.isEmpty) return 0;
    int count = 0;
    for (final tx in db.txs) {
      final tags = tx.tags;
      if (tags != null && tags.any((t) => t.trim().toLowerCase() == key)) {
        count++;
      }
    }
    return count;
  }

  bool addTag(String rawName) {
    final clean = rawName.trim();
    if (clean.isEmpty) return false;
    final key = clean.toLowerCase();
    if (db.tags.any((t) => t.trim().toLowerCase() == key)) {
      return false;
    }
    db.tags.add(clean);
    db.tags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.create,
      entity: AuditEntity.tag,
      id: clean,
      summary: 'Tag criada: "#$clean"',
    );
    return true;
  }

  bool renameTag(String oldName, String newRawName) {
    final oldKey = oldName.trim().toLowerCase();
    final newClean = newRawName.trim();
    if (oldKey.isEmpty || newClean.isEmpty) return false;
    final newKey = newClean.toLowerCase();

    if (oldKey != newKey &&
        allTags.any((t) => t.trim().toLowerCase() == newKey)) {
      return false;
    }

    db.tags.removeWhere((t) => t.trim().toLowerCase() == oldKey);
    if (!db.tags.any((t) => t.trim().toLowerCase() == newKey)) {
      db.tags.add(newClean);
    }
    db.tags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    int affected = 0;
    for (int i = 0; i < db.txs.length; i++) {
      final current = db.txs[i].tags;
      if (current == null || current.isEmpty) continue;
      bool hadOld = false;
      final updated = <String>[];
      final seen = <String>{};
      for (final item in current) {
        final k = item.trim().toLowerCase();
        if (k == oldKey) {
          hadOld = true;
          if (seen.add(newKey)) updated.add(newClean);
        } else if (seen.add(k)) {
          updated.add(item.trim());
        }
      }
      if (hadOld) {
        db.txs[i].tags = updated.isEmpty ? null : updated;
        affected++;
      }
    }

    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.tag,
      id: newClean,
      summary: 'Tag renomeada: "#$oldName" → "#$newClean" ($affected lançamento(s))',
    );
    return true;
  }

  void deleteTag(String tagName) {
    final key = tagName.trim().toLowerCase();
    if (key.isEmpty) return;

    db.tags.removeWhere((t) => t.trim().toLowerCase() == key);
    int affected = 0;
    for (int i = 0; i < db.txs.length; i++) {
      final current = db.txs[i].tags;
      if (current == null || current.isEmpty) continue;
      final filtered =
          current.where((t) => t.trim().toLowerCase() != key).toList();
      if (filtered.length != current.length) {
        db.txs[i].tags = filtered.isEmpty ? null : filtered;
        affected++;
      }
    }

    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.tag,
      id: tagName,
      summary: 'Tag excluída: "#$tagName" ($affected lançamento(s) atualizado(s))',
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Catálogo e Gestão de Favorecidos
  // ═══════════════════════════════════════════════════════════════════════════

  void _registerPayeeInCatalog(String rawName) {
    final clean = stripInstallmentFromPayee(rawName).trim();
    if (clean.isEmpty || isPredictionPayee(clean)) return;
    final key = clean.toLowerCase();
    if (db.payees.any((p) => p.trim().toLowerCase() == key)) return;
    db.payees.add(clean);
    db.payees.sort(
      (a, b) => removeDiacritics(a)
          .toLowerCase()
          .compareTo(removeDiacritics(b).toLowerCase()),
    );
  }

  List<String> get allPayees {
    rebuildIndexesIfNeeded();
    return _cachedAllPayees;
  }

  Map<String, int> payeeTransactionCounts({bool? isExpense}) {
    rebuildIndexesIfNeeded();
    if (isExpense == true) return _cachedExpensePayeeTxCounts;
    if (isExpense == false) return _cachedIncomePayeeTxCounts;
    return _cachedPayeeTxCounts;
  }

  List<String> payeesForType({bool? isExpense}) {
    rebuildIndexesIfNeeded();
    if (isExpense == null) return _cachedAllPayees;
    final typeCounts =
        isExpense ? _cachedExpensePayeeTxCounts : _cachedIncomePayeeTxCounts;
    return _cachedAllPayees.where((p) {
      final key = p.trim().toLowerCase();
      return (typeCounts[key] ?? 0) > 0 || (_cachedPayeeTxCounts[key] ?? 0) == 0;
    }).toList();
  }

  String normalizedPayeeName(String payee) {
    rebuildIndexesIfNeeded();
    return _cachedPayeeNorm[payee] ?? removeDiacritics(payee).toLowerCase();
  }

  int transactionCountForPayee(String payee) {
    final key = stripInstallmentFromPayee(payee).trim().toLowerCase();
    if (key.isEmpty) return 0;
    rebuildIndexesIfNeeded();
    return _cachedPayeeTxCounts[key] ?? 0;
  }

  int recurrenceCountForPayee(String payee) {
    final key = stripInstallmentFromPayee(payee).trim().toLowerCase();
    if (key.isEmpty) return 0;
    int count = 0;
    for (final rec in db.recs) {
      if (isPredictionPayee(rec.payee)) continue;
      if (stripInstallmentFromPayee(rec.payee).trim().toLowerCase() == key) {
        count++;
      }
    }
    return count;
  }

  String? addPayee(String rawName) {
    final clean = stripInstallmentFromPayee(rawName).trim();
    if (clean.isEmpty) return 'Informe um nome válido.';
    if (isPredictionPayee(clean)) {
      return 'Nomes iniciados por "Previsão" são reservados.';
    }
    final key = clean.toLowerCase();
    if (allPayees.any((p) => p.trim().toLowerCase() == key)) {
      return 'Já existe um favorecido com esse nome.';
    }
    db.payees.add(clean);
    db.payees.sort(
      (a, b) => removeDiacritics(a)
          .toLowerCase()
          .compareTo(removeDiacritics(b).toLowerCase()),
    );
    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.create,
      entity: AuditEntity.payee,
      id: clean,
      summary: 'Favorecido criado: "$clean"',
    );
    return null;
  }

  String? renamePayee(String oldName, String newRawName) {
    final oldKey = stripInstallmentFromPayee(oldName).trim().toLowerCase();
    final newClean = stripInstallmentFromPayee(newRawName).trim();
    if (oldKey.isEmpty || newClean.isEmpty) {
      return 'Informe um nome válido.';
    }
    if (isPredictionPayee(newClean)) {
      return 'Nomes iniciados por "Previsão" são reservados.';
    }
    final newKey = newClean.toLowerCase();
    if (oldKey != newKey &&
        allPayees.any((p) => p.trim().toLowerCase() == newKey)) {
      return 'Já existe outro favorecido com esse nome.';
    }

    db.payees.removeWhere((p) => p.trim().toLowerCase() == oldKey);
    if (!db.payees.any((p) => p.trim().toLowerCase() == newKey)) {
      db.payees.add(newClean);
    }
    db.payees.sort(
      (a, b) => removeDiacritics(a)
          .toLowerCase()
          .compareTo(removeDiacritics(b).toLowerCase()),
    );

    int affected = 0;
    for (int i = 0; i < db.txs.length; i++) {
      final tx = db.txs[i];
      if (tx.auto == true || tx.xfer != null || isPredictionPayee(tx.payee)) {
        continue;
      }
      if (stripInstallmentFromPayee(tx.payee).trim().toLowerCase() == oldKey) {
        tx.payee = newClean;
        affected++;
      }
    }
    for (int i = 0; i < db.recs.length; i++) {
      final rec = db.recs[i];
      if (isPredictionPayee(rec.payee)) continue;
      if (stripInstallmentFromPayee(rec.payee).trim().toLowerCase() == oldKey) {
        rec.payee = newClean;
      }
    }

    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.update,
      entity: AuditEntity.payee,
      id: newClean,
      summary:
          'Favorecido renomeado: "$oldName" → "$newClean" ($affected lançamento(s))',
    );
    return null;
  }

  String? deletePayee(String payeeName, {String? replacement}) {
    final oldKey = stripInstallmentFromPayee(payeeName).trim().toLowerCase();
    if (oldKey.isEmpty) return 'Favorecido inválido.';

    final txCount = transactionCountForPayee(payeeName);
    final recCount = recurrenceCountForPayee(payeeName);
    final cleanRep = replacement != null
        ? stripInstallmentFromPayee(replacement).trim()
        : '';

    if (txCount > 0 || recCount > 0) {
      if (cleanRep.isEmpty) {
        return 'Selecione um favorecido substituto para mover os lançamentos.';
      }
      if (isPredictionPayee(cleanRep)) {
        return 'Nomes iniciados por "Previsão" são reservados.';
      }
      if (cleanRep.toLowerCase() == oldKey) {
        return 'O favorecido substituto deve ser diferente do excluído.';
      }
      for (int i = 0; i < db.txs.length; i++) {
        final tx = db.txs[i];
        if (tx.auto == true || tx.xfer != null || isPredictionPayee(tx.payee)) {
          continue;
        }
        if (stripInstallmentFromPayee(tx.payee).trim().toLowerCase() == oldKey) {
          tx.payee = cleanRep;
        }
      }
      for (int i = 0; i < db.recs.length; i++) {
        final rec = db.recs[i];
        if (isPredictionPayee(rec.payee)) continue;
        if (stripInstallmentFromPayee(rec.payee).trim().toLowerCase() == oldKey) {
          rec.payee = cleanRep;
        }
      }
      _registerPayeeInCatalog(cleanRep);
    }

    db.payees.removeWhere((p) => p.trim().toLowerCase() == oldKey);
    markIndexesDirty();
    save();
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.delete,
      entity: AuditEntity.payee,
      id: payeeName,
      summary: (txCount > 0 || recCount > 0)
          ? 'Favorecido excluído: "$payeeName" ($txCount lançamento(s) movido(s) para "$cleanRep")'
          : 'Favorecido excluído: "$payeeName"',
    );
    return null;
  }

  int batchUpdateTransactions({
    required Set<String> ids,
    required BatchTransactionEditPayload payload,
    bool isFromAi = false,
  }) {
    if (ids.isEmpty || !payload.hasAnyChange) return 0;

    final normalizedPayloadTags =
        payload.applyTags ? MoneyStore.normalizeTagList(payload.tags) : const <String>[];
    if (payload.applyTags &&
        payload.tagMode != BatchTagMode.remove &&
        normalizedPayloadTags.isNotEmpty) {
      _registerTagsInCatalog(normalizedPayloadTags);
    }

    int updatedCount = 0;
    final targetAcc = payload.applyAccount ? accById(payload.accountId) : null;
    final targetCatType =
        payload.applyCategory ? categoryTypeForPath(payload.category) : null;

    for (int i = 0; i < db.txs.length; i++) {
      final tx = db.txs[i];
      if (!ids.contains(tx.id) || tx.auto == true) continue;
      final isXfer = (tx.xfer != null && tx.xfer!.isNotEmpty) ||
          (tx.peer != null && tx.peer!.isNotEmpty);
      bool txModified = false;

      if (payload.applyPayee) {
        tx.payee = payload.payee.trim();
        txModified = true;
      }
      if (payload.applyCategory && !isXfer) {
        if (tx.isSplit && payload.preserveSplitCategories) {
          // Mantém rateios existentes intactos quando preserveSplitCategories = true
        } else {
          final isExpenseTx = tx.amt < 0;
          final isIncompatible = (isExpenseTx && targetCatType == 'Receita') ||
              (!isExpenseTx && targetCatType == 'Despesa');
          if (!isIncompatible) {
            tx.cat = payload.category;
            tx.splits = null;
            txModified = true;
          }
        }
      }
      if (payload.applyMemo) {
        tx.memo = payload.memo;
        txModified = true;
      }
      if (payload.applyDate) {
        tx.date = payload.date;
        txModified = true;
      }
      if (payload.applyAccount &&
          !isXfer &&
          targetAcc != null) {
        tx.acc = targetAcc.id;
        txModified = true;
      }
      if (payload.applyReconciled) {
        tx.rec = payload.reconciled;
        txModified = true;
      }
      if (payload.applyAmount && !isXfer) {
        final absVal = payload.absAmountCents.abs();
        final oldAmt = tx.amt;
        int newAmt = oldAmt;
        bool changed = false;
        switch (payload.amountSignMode) {
          case BatchAmountSignMode.keepOriginal:
            newAmt = oldAmt < 0 ? -absVal : absVal;
            changed = true;
            break;
          case BatchAmountSignMode.expense:
            if (oldAmt < 0) {
              newAmt = -absVal;
              changed = true;
            }
            break;
          case BatchAmountSignMode.income:
            if (oldAmt >= 0) {
              newAmt = absVal;
              changed = true;
            }
            break;
        }
        if (changed) {
          tx.amt = newAmt;
          if (tx.isSplit && oldAmt != 0) {
            final ratio = newAmt / oldAmt;
            int sum = 0;
            for (int j = 0; j < tx.splits!.length - 1; j++) {
              tx.splits![j].amt = (tx.splits![j].amt * ratio).round();
              sum += tx.splits![j].amt;
            }
            tx.splits!.last.amt = newAmt - sum;
          }
          txModified = true;
        }
      }
      if (payload.applyTags) {
        final current = tx.tags ?? const <String>[];
        switch (payload.tagMode) {
          case BatchTagMode.add:
            final merged = MoneyStore.normalizeTagList([...current, ...normalizedPayloadTags]);
            tx.tags = merged.isEmpty ? null : merged;
            break;
          case BatchTagMode.replace:
            tx.tags = normalizedPayloadTags.isEmpty
                ? null
                : List<String>.from(normalizedPayloadTags);
            break;
          case BatchTagMode.remove:
            final removeKeys =
                normalizedPayloadTags.map((e) => e.toLowerCase()).toSet();
            final remaining = current
                .where((t) => !removeKeys.contains(t.trim().toLowerCase()))
                .toList();
            tx.tags = remaining.isEmpty ? null : remaining;
            break;
        }
        txModified = true;
      }

      if (!txModified) continue;

      // Atualiza invoice key para cartão quando conta/data mudar
      final effectiveAcc = accById(tx.acc);
      if (effectiveAcc != null &&
          effectiveAcc.type == kCardType &&
          effectiveAcc.card != null) {
        if (payload.applyAccount || payload.applyDate) {
          tx.ik = invKeyFor(effectiveAcc.card!, tx.date);
        }
      } else {
        tx.ik = null;
      }

      updatedCount++;
    }

    if (updatedCount > 0) {
      syncCards();
      markIndexesDirty();
      rebuildIndexes();
      save(immediate: true);

      final fields = <String>[
        if (payload.applyPayee) 'Favorecido',
        if (payload.applyCategory) 'Categoria',
        if (payload.applyTags) 'Tags',
        if (payload.applyMemo) 'Nota',
        if (payload.applyAmount) 'Valor',
        if (payload.applyDate) 'Data',
        if (payload.applyAccount) 'Conta',
        if (payload.applyReconciled) 'Conciliação',
      ];
      final prefix = isFromAi ? '[Assistente IA] ' : '';
      AuditLogManager.instance.logAsync(
        dbPath: dbPath,
        action: AuditAction.batchEdit,
        entity: AuditEntity.transaction,
        summary:
            '${prefix}Edição em lote: $updatedCount lançamento(s) atualizado(s) (${fields.join(", ")})',
        details: isFromAi ? {'source': 'ai_assistant'} : null,
      );
    }

    return updatedCount;
  }

  int batchDeleteTransactionsByIds(
    Set<String> ids, {
    bool isFromAi = false,
  }) {
    if (ids.isEmpty) return 0;

    final toDelete = <String>{};
    final transferKeys = <String>{};

    for (final tx in db.txs) {
      if (tx.auto == true) continue;
      if (ids.contains(tx.id)) {
        toDelete.add(tx.id);
        if (tx.xfer != null && tx.xfer!.isNotEmpty) {
          transferKeys.add(tx.xfer!);
        }
      }
    }

    if (transferKeys.isNotEmpty) {
      for (final tx in db.txs) {
        if (tx.auto == true) continue;
        if (tx.xfer != null && transferKeys.contains(tx.xfer!)) {
          toDelete.add(tx.id);
        }
      }
    }

    if (toDelete.isEmpty) return 0;

    if (!kIsWeb && dbPath.isNotEmpty) {
      BackupManager.instance.createSafetyBackup(
        appSupportDirPath: _appSupportDirPath,
        reason: 'pre-batch-delete-selection',
        databasePath: dbPath,
      );
    }

    final before = db.txs.length;
    db.txs.removeWhere((t) => toDelete.contains(t.id));
    final deletedCount = before - db.txs.length;

    syncCards();
    markIndexesDirty();
    rebuildIndexes();
    save(immediate: true);

    final prefix = isFromAi ? '[Assistente IA] ' : '';
    AuditLogManager.instance.logAsync(
      dbPath: dbPath,
      action: AuditAction.batchDelete,
      entity: AuditEntity.transaction,
      summary:
          '${prefix}Exclusão em lote: $deletedCount lançamento(s) excluído(s) via seleção múltipla',
      details: isFromAi ? {'source': 'ai_assistant'} : null,
    );

    return deletedCount;
  }

  List<Transaction> searchTransactions({
    required String query,
    String? accountId,
    int signFilter = 0, // 0: all, 1: positive, -1: negative
  }) {
    final trimmed = query.trim();
    var candidates = List<Transaction>.from(db.txs);
    if (accountId != null && accountId.isNotEmpty && accountId != 'all') {
      candidates = candidates.where((t) => t.acc == accountId).toList();
    }
    if (signFilter > 0) {
      candidates = candidates.where((t) => t.amt > 0).toList();
    } else if (signFilter < 0) {
      candidates = candidates.where((t) => t.amt < 0).toList();
    }

    if (trimmed.isEmpty) {
      candidates.sort((a, b) => b.date.compareTo(a.date));
      return candidates.length > 100
          ? candidates.sublist(0, 100)
          : candidates;
    }

    final tokens = removeDiacritics(trimmed)
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();

    final accNames = {
      for (final a in db.accounts) a.id: removeDiacritics(a.name).toLowerCase()
    };

    final filtered = candidates.where((tx) {
      final payee = removeDiacritics(tx.payee).toLowerCase();
      final cat = removeDiacritics(tx.cat).toLowerCase();
      final splitCats = tx.isSplit
          ? tx.splits!.map((s) => removeDiacritics(s.cat).toLowerCase()).join(' ')
          : '';
      final splitMemos = tx.isSplit
          ? tx.splits!
              .map((s) => removeDiacritics(s.memo ?? '').toLowerCase())
              .join(' ')
          : '';
      final memo = removeDiacritics(tx.memo).toLowerCase();
      final accName = accNames[tx.acc] ?? '';
      final dateStr = tx.date;
      final formattedDate = fmtDate(tx.date).toLowerCase();

      final absCents = tx.amt.abs();
      final accCur = accById(tx.acc)?.effectiveCurrency ?? baseCurrency;
      final formattedCur = formatCurrency(tx.amt, accCur).toLowerCase();
      final formattedAbsCur = formatCurrency(absCents, accCur).toLowerCase();
      final inputCents = formatInputCents(absCents).toLowerCase();
      final intPart = (absCents ~/ 100).toString();
      final centsStr = absCents.toString();

      for (final token in tokens) {
        final match = payee.contains(token) ||
            cat.contains(token) ||
            splitCats.contains(token) ||
            splitMemos.contains(token) ||
            memo.contains(token) ||
            accName.contains(token) ||
            dateStr.contains(token) ||
            formattedDate.contains(token) ||
            formattedCur.contains(token) ||
            formattedAbsCur.contains(token) ||
            inputCents.contains(token) ||
            intPart == token ||
            (token.length >= 3 && centsStr.contains(token));
        if (!match) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) => b.date.compareTo(a.date));
    return filtered;
  }
}
