part of 'transaction_modal.dart';

class _TransactionCopyDialog extends StatefulWidget {
  final MoneyStore store;
  final Transaction sourceTx;

  const _TransactionCopyDialog({
    required this.store,
    required this.sourceTx,
  });

  @override
  State<_TransactionCopyDialog> createState() => _TransactionCopyDialogState();
}

class _TransactionCopyDialogState extends State<_TransactionCopyDialog> {
  late String _accId;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _payeeCtrl;
  String? _payeeError;
  late final TextEditingController _memoCtrl;
  late final TextEditingController _amtCtrl;
  final FocusNode _amtFocus = FocusNode();
  late final TextEditingController _peerAmtCtrl;
  late final TextEditingController _rateCtrl;
  late final TextEditingController _endDateCtrl;
  late bool _isExpense;
  late String _catSelection;
  late String? _customIk;
  List<String> _tags = [];
  bool _isUpdatingCross = false;
  bool _isSplitMode = false;
  bool _syncTotalFromSplits = false;
  List<TransactionSplit> _splits = [];

  String? _dateError;
  String? _dateWarning;

  String _mode = 'single'; // 'single', 'installment', 'recurring'
  String _freq = 'monthly';
  int _installments = 2;
  bool _hasEndDate = false;

  void _checkDateWarning() {
    final res = validateTransactionDate(_dateCtrl.text);
    setState(() {
      _dateError = res.isValid ? null : res.error;
      _dateWarning = res.isWarning ? res.warningMessage : null;
    });
  }

  @override
  void initState() {
    super.initState();
    final rawTx = widget.sourceTx;
    Transaction effectiveTx = rawTx;
    if (rawTx.xfer != null && rawTx.amt > 0) {
      for (final candidate in widget.store.db.txs) {
        if (candidate.xfer == rawTx.xfer &&
            candidate.id != rawTx.id &&
            candidate.amt < 0) {
          effectiveTx = candidate;
          break;
        }
      }
    }
    final t = effectiveTx;
    final available = _availableAccounts();
    final preferredAccId =
        (rawTx.xfer != null && rawTx.amt > 0 && effectiveTx.id == rawTx.id && rawTx.peer != null)
            ? rawTx.peer!
            : t.acc;
    _accId = available.any((a) => a.id == preferredAccId)
        ? preferredAccId
        : (available.isNotEmpty ? available.first.id : preferredAccId);

    final todayStr = todayISO();
    _dateCtrl = TextEditingController(text: fmtDate(todayStr));

    // Regra: Limpar sufixos de parcelas anteriores como (1/12) ou 1/3
    final cleanPayee = stripInstallmentFromPayee(t.payee);
    _payeeCtrl = TextEditingController(text: cleanPayee);
    _memoCtrl = TextEditingController(text: t.memo);
    _amtCtrl = TextEditingController(text: formatInputCents(t.amt.abs()));
    _isExpense = t.amt < 0;
    _tags = List<String>.from(t.tags ?? const []);

    final peerIdForCopy =
        (rawTx.xfer != null && rawTx.amt > 0 && effectiveTx.id == rawTx.id)
            ? rawTx.acc
            : t.peer;
    if (peerIdForCopy != null && peerIdForCopy.isNotEmpty) {
      _catSelection = 'xfer:$peerIdForCopy';
      _isExpense = true;
    } else {
      _catSelection = t.cat;
      if (t.isSplit) {
        _isSplitMode = true;
        _splits = t.splits!.map((s) => s.copyWith()).toList();
      }
    }

    if (t.recId != null) {
      _mode = 'recurring';
      _freq = t.recFreq ?? 'monthly';
    } else if (t.plan != null && t.pt != null) {
      _mode = 'installment';
      _installments = t.pt!.clamp(2, 120);
    } else {
      _mode = 'single';
    }

    final oneYearAhead = DateTime.now().add(const Duration(days: 365));
    _endDateCtrl = TextEditingController(text: fmtDate(isoFromDate(oneYearAhead)));

    final curAcc = widget.store.accById(_accId);
    if (curAcc?.type == kCardType && curAcc?.card != null) {
      _customIk = invKeyFor(curAcc!.card!, todayStr);
    } else {
      _customIk = null;
    }

    _peerAmtCtrl = TextEditingController();
    final curCur = curAcc?.effectiveCurrency ?? 'BRL';
    final destCur = (t.peer != null && t.peer!.isNotEmpty)
        ? (widget.store.accById(t.peer!)?.effectiveCurrency ?? curCur)
        : curCur;
    final r = curCur != destCur
        ? exchangeRateBetween(
            fromCurrency: curCur,
            toCurrency: destCur,
            rates: widget.store.db.rates,
          )
        : (() {
            final baseCur = widget.store.baseCurrency;
            final baseBrl =
                baseCur == 'BRL' ? 1.0 : widget.store.rateToBrl(baseCur);
            final rawBrl =
                widget.store.resolveDefaultRateToBrl(_accId, todayStr);
            return baseBrl > 0 ? (rawBrl / baseBrl) : rawBrl;
          })();
    _rateCtrl = TextEditingController(
      text: r.toStringAsFixed(4).replaceAll('.', ','),
    );
    if (curCur != destCur && t.amt.abs() > 0) {
      _peerAmtCtrl.text = formatInputCents((t.amt.abs() * r).round());
    }
    _amtFocus.addListener(() {
      if (!_amtFocus.hasFocus) {
        _evaluateAmount();
      }
    });
    _checkDateWarning();
  }

  void _evaluateAmount() {
    final evaluated = MathExpressionEvaluator.evaluateToFormatted(_amtCtrl.text);
    if (evaluated != null && evaluated != _amtCtrl.text) {
      setState(() {
        _amtCtrl.text = evaluated;
      });
      final srcCents = (parseCents(_amtCtrl.text) ?? 0).abs();
      final r = _parseRateInput(_rateCtrl.text) ?? 1.0;
      _peerAmtCtrl.text = formatInputCents((srcCents * r).round());
    }
  }

  @override
  void dispose() {
    _amtFocus.dispose();
    _dateCtrl.dispose();
    _payeeCtrl.dispose();
    _memoCtrl.dispose();
    _amtCtrl.dispose();
    _peerAmtCtrl.dispose();
    _rateCtrl.dispose();
    _endDateCtrl.dispose();
    super.dispose();
  }

  List<Account> _availableAccounts() {
    final favs = widget.store.favoriteAccounts;
    final others = widget.store.regularActiveAccounts;
    final list = <Account>[...favs, ...others];
    final current = widget.store.accById(widget.sourceTx.acc);
    if (current != null && !list.any((a) => a.id == current.id)) {
      list.insert(0, current);
    }
    if (list.isEmpty) {
      list.addAll(widget.store.db.accounts);
    }
    return list;
  }

  String _resolveIsoDate(String raw, {String? fallback}) {
    final trimmed = raw.trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) return trimmed;
    final parts = trimmed.split('/');
    if (parts.length == 3) {
      return '${parts[2].padLeft(4, '0')}-${parts[1].padLeft(2, '0')}-${parts[0].padLeft(2, '0')}';
    }
    return fallback ?? todayISO();
  }

  Future<void> _pickDate(TextEditingController ctrl, {DateTime? firstDate}) async {
    final curIso = _resolveIsoDate(ctrl.text);
    final initialDate = dateFromISO(curIso);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate ?? DateTime(2000),
      lastDate: DateTime(2099, 12, 31),
    );
    if (picked != null) {
      setState(() {
        ctrl.text = fmtDate(isoFromDate(picked));
        final targetAcc = widget.store.accById(_accId);
        if (targetAcc?.type == kCardType && targetAcc?.card != null) {
          _customIk = invKeyFor(targetAcc!.card!, isoFromDate(picked));
        }
        _checkDateWarning();
      });
    }
  }

  Future<void> _commitCopy() async {
    final absCents = (parseCents(_amtCtrl.text) ?? 0).abs();
    if (absCents <= 0) return;

    final dateVal = validateTransactionDate(_dateCtrl.text);
    if (!dateVal.isValid) {
      setState(() => _dateError = dateVal.error);
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Data Inválida'),
          content: Text(dateVal.error ?? 'A data informada é inválida.'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    if (dateVal.isWarning) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final ok = await confirmDateWarningDialog(
        context,
        dateVal.warningMessage!,
        colors: OpenMoneyColors(isDark),
      );
      if (!ok) return;
    }

    final isXfer = _catSelection.startsWith('xfer:');
    final signedAmt = isXfer ? -absCents : (_isExpense ? -absCents : absCents);

    final rawPayee = _payeeCtrl.text.trim();
    if (!isXfer && rawPayee.isEmpty) {
      setState(() => _payeeError = 'Selecione ou crie um favorecido.');
      return;
    }
    final finalPayee = rawPayee.isEmpty ? 'Transferência' : rawPayee;

    final trimmedMemo = _memoCtrl.text.trim();
    final dateStr = dateVal.isoDate!;
    String? endStr;
    if (_mode == 'recurring' && _hasEndDate) {
      final endDateVal = validateTransactionDate(_endDateCtrl.text);
      if (!endDateVal.isValid) {
        if (!mounted) return;
        await showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Data de Término Inválida'),
            content: Text(endDateVal.error ?? 'A data de término da recorrência é inválida.'),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        return;
      }
      endStr = endDateVal.isoDate;
    }

    final targetAcc = widget.store.accById(_accId);
    final isCard = targetAcc?.type == kCardType && targetAcc?.card != null;
    final ik = (isCard && _customIk != null && _customIk!.isNotEmpty)
        ? _customIk
        : null;

    int? peerSignedAmt;
    double? txRate;
    final curCur = targetAcc?.effectiveCurrency ?? 'BRL';
    if (isXfer) {
      final peerId = _catSelection.substring(5);
      final peerAcc = widget.store.accById(peerId);
      final peerCur = peerAcc?.effectiveCurrency ?? 'BRL';
      if (curCur != peerCur) {
        final peerAbs = (parseCents(_peerAmtCtrl.text) ?? 0).abs();
        if (peerAbs > 0) {
          peerSignedAmt = peerAbs;
          if (curCur != 'BRL' && peerCur == 'BRL' && absCents > 0) {
            txRate = peerAbs / absCents;
          }
        }
      }
    } else if (curCur != 'BRL') {
      txRate = _resolveNonXferRateToBrl(
        widget.store,
        _rateCtrl,
        _accId,
        curCur,
        dateStr,
      );
    }

    List<TransactionSplit>? splitsToSave;
    if (!isXfer && _isSplitMode) {
      final valid = _splits
          .where((s) => s.cat.trim().isNotEmpty && s.amt != 0)
          .toList();
      if (valid.length < 2) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Informe ao menos 2 fatias com categoria e valor diferente de zero.'),
          ),
        );
        return;
      }
      final splitSum = valid.fold<int>(0, (acc, s) => acc + s.amt);
      if (splitSum != signedAmt) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'A soma do rateio (${formatCurrency(splitSum, curCur)}) deve igualar o valor do lançamento (${formatCurrency(signedAmt, curCur)}).'),
          ),
        );
        return;
      }
      splitsToSave = valid;
    }

    final warning = widget.store.checkBudgetExceeded(
      accId: _accId,
      date: dateStr,
      catSelection: splitsToSave != null ? kSplitCategoryLabel : _catSelection,
      signedAmt: signedAmt,
      payee: finalPayee,
      mode: isXfer && _mode == 'installment' ? 'single' : _mode,
      installments: _installments,
      txRate: txRate,
      splits: splitsToSave,
    );

    if (warning != null && mounted) {
      final proceed = await showBudgetExceededDialog(context, warning);
      if (!proceed) return;
    }

    widget.store.addTransaction(
      accId: _accId,
      date: dateStr,
      payee: finalPayee,
      catSelection: splitsToSave != null ? kSplitCategoryLabel : _catSelection,
      memo: trimmedMemo,
      signedAmt: signedAmt,
      mode: isXfer && _mode == 'installment' ? 'single' : _mode,
      freq: _freq,
      installments: _installments,
      endDate: endStr,
      customIk: ik,
      peerSignedAmt: peerSignedAmt,
      txRate: txRate,
      tags: _tags,
      splits: splitsToSave,
    );

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final availableAccs = _availableAccounts();
    final targetAcc = widget.store.accById(_accId);
    final isCard = targetAcc?.type == kCardType && targetAcc?.card != null;
    final isXfer = _catSelection.startsWith('xfer:');

    final catType = _isExpense ? 'Despesa' : 'Receita';
    final catOptions = widget.store.allCategoryOptions(catType);
    final otherAccounts =
        widget.store.transferDestinationAccounts(excludeId: _accId);

    final dropdownItems = <DropdownMenuItem<String>>[
      if (_catSelection.isNotEmpty &&
          !catOptions.any((c) => c.value == _catSelection) &&
          !_catSelection.startsWith('xfer:'))
        DropdownMenuItem(value: _catSelection, child: Text(_catSelection)),
      ...catOptions.map(
        (c) => DropdownMenuItem(value: c.value, child: Text(c.label)),
      ),
      ...otherAccounts.map(
        (a) => DropdownMenuItem(
          value: 'xfer:${a.id}',
          child: Text('⇄ Transferência: ${a.name}'),
        ),
      ),
    ];

    final effectiveCat = dropdownItems.any((i) => i.value == _catSelection)
        ? _catSelection
        : (dropdownItems.isNotEmpty ? dropdownItems.first.value! : '');

    final isSmallScreen = MediaQuery.of(context).size.width < 640;

    final formFields = <Widget>[
              // Conta destino
              DropdownButtonFormField<String>(
                initialValue: _accId,
                isExpanded: true,
                isDense: true,
                style: TextStyle(fontSize: 13, color: colors.textPrimary),
                decoration: const InputDecoration(
                  labelText: 'Conta Destino',
                  labelStyle: TextStyle(fontSize: 13),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(),
                ),
                items: availableAccs
                    .map((a) => DropdownMenuItem(
                          value: a.id,
                          child: Text(
                            (a.isFavorite ? '★ ' : '') +
                                a.name +
                                (a.type == kCardType
                                    ? ' (Cartão)'
                                    : ' (${a.type})'),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    setState(() {
                      final previousAccId = _accId;
                      _accId = v;
                      final newAcc = widget.store.accById(v);
                      if (newAcc?.type == kCardType && newAcc?.card != null) {
                        _customIk =
                            invKeyFor(newAcc!.card!, _resolveIsoDate(_dateCtrl.text));
                      } else {
                        _customIk = null;
                      }
                      if (_catSelection == 'xfer:$v') {
                        if (previousAccId != v &&
                            widget.store.accById(previousAccId) != null) {
                          _catSelection = 'xfer:$previousAccId';
                        } else {
                          _catSelection = '';
                        }
                      }
                    });
                  }
                },
              ),
              const SizedBox(height: 12),

              // Tipo & Data
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _dateCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [DateInputFormatter()],
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'Data (DD/MM/AAAA)',
                        labelStyle: const TextStyle(fontSize: 13),
                        errorText: _dateError,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        border: const OutlineInputBorder(),
                        suffixIconConstraints: const BoxConstraints(minWidth: 28, maxHeight: 24),
                        suffixIcon: IconButton(
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.calendar_month, size: 18),
                          tooltip: 'Escolher data no calendário',
                          onPressed: () => _pickDate(_dateCtrl),
                        ),
                      ),
                      onChanged: (v) {
                        _checkDateWarning();
                        if (isCard && targetAcc != null && targetAcc.card != null) {
                          setState(() {
                            _customIk = invKeyFor(
                              targetAcc.card!,
                              _resolveIsoDate(_dateCtrl.text),
                            );
                          });
                        } else if (_isCompleteDateInput(v)) {
                          setState(() {});
                        }
                      },
                    ),
                  ),
                  if (!isXfer) ...[
                    const SizedBox(width: 12),
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        selectedBackgroundColor:
                            colors.accent.withValues(alpha: 0.18),
                        selectedForegroundColor: colors.accent,
                        foregroundColor: colors.textSecondary,
                        textStyle: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700),
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: const [
                        ButtonSegment(
                          value: true,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('− Despesa', maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: false,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('+ Receita', maxLines: 1),
                          ),
                        ),
                      ],
                      selected: {_isExpense},
                      onSelectionChanged: (s) {
                        setState(() {
                          _isExpense = s.first;
                          final paths = widget.store.allCategoryPaths(
                            _isExpense ? 'Despesa' : 'Receita',
                          );
                          if (!paths.contains(_catSelection) &&
                              !_catSelection.startsWith('xfer:')) {
                            _catSelection = paths.isNotEmpty ? paths.first : '';
                          }
                        });
                      },
                    ),
                  ],
                ],
              ),
              if (_dateWarning != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 14, color: Colors.amber),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _dateWarning!,
                        style: const TextStyle(fontSize: 11, color: Colors.amber, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),

              // Competência da Fatura se cartão
              if (isCard && targetAcc != null && targetAcc.card != null) ...[
                Builder(
                  builder: (context) {
                    final d = _resolveIsoDate(_dateCtrl.text);
                    final opts = invoiceOptions(
                      card: targetAcc.card!,
                      aroundDate: d,
                      existingKeys:
                          _customIk != null ? [_customIk!] : const [],
                    );
                    final defaultIk = invKeyFor(targetAcc.card!, d);
                    final selIk = (_customIk == null || _customIk!.isEmpty)
                        ? defaultIk
                        : _customIk!;
                    final effectiveIk = opts.any((o) => o.key == selIk)
                        ? selIk
                        : opts.first.key;
                    return DropdownButtonFormField<String>(
                      key: ValueKey('copy_ik_${targetAcc.id}_$effectiveIk'),
                      initialValue: effectiveIk,
                      isExpanded: true,
                      isDense: true,
                      style: TextStyle(fontSize: 13, color: colors.textPrimary),
                      decoration: const InputDecoration(
                        labelText: 'Fatura do Cartão (Competência)',
                        labelStyle: TextStyle(fontSize: 13),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(),
                      ),
                      items: opts
                          .map((o) => DropdownMenuItem(
                                value: o.key,
                                child: Text(o.key == defaultIk
                                    ? '${o.label} [Padrão]'
                                    : o.label,
                                    style: const TextStyle(fontSize: 13)),
                              ))
                          .toList(),
                      onChanged: (v) => setState(() => _customIk = v),
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],

              // Favorecido / Descrição
              PayeeSelectFormField(
                store: widget.store,
                currentValue: _payeeCtrl.text,
                labelText: 'Favorecido / Descrição',
                isExpenseFilter: _isExpense,
                errorText: _payeeError,
                onChanged: (val) {
                  setState(() {
                    _payeeCtrl.text = val;
                    _payeeError = null;
                  });
                },
              ),
              const SizedBox(height: 12),

              // Categoria ou Transferência
              if (!isXfer && _isSplitMode) ...[
                TransactionSplitsEditor(
                  store: widget.store,
                  totalSignedCents: (() {
                    final abs = (parseCents(_amtCtrl.text) ?? 0).abs();
                    return _isExpense ? -abs : abs;
                  })(),
                  defaultIsExpense: _isExpense,
                  currencyCode: targetAcc?.effectiveCurrency ?? 'BRL',
                  initialSplits: _splits,
                  onChanged: (list) {
                    setState(() {
                      _splits = list;
                      if (_syncTotalFromSplits) {
                        final sum = list.fold<int>(0, (acc, s) => acc + s.amt);
                        if (sum != 0) {
                          _isExpense = sum < 0;
                          _amtCtrl.text = formatInputCents(sum.abs());
                        } else {
                          _amtCtrl.clear();
                        }
                      }
                    });
                  },
                  onAutoFillTotal: (sumCents) {
                    setState(() {
                      _syncTotalFromSplits = true;
                      _isExpense = sumCents < 0;
                      _amtCtrl.text = formatInputCents(sumCents.abs());
                    });
                  },
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () {
                      setState(() {
                        if (_splits.isNotEmpty &&
                            _splits.first.cat.isNotEmpty) {
                          _catSelection = _splits.first.cat;
                        }
                        _isSplitMode = false;
                        _syncTotalFromSplits = false;
                        _splits = [];
                      });
                    },
                    icon: const Icon(Icons.close_rounded, size: 15),
                    label: const Text('Usar categoria única',
                        style: TextStyle(fontSize: 12)),
                  ),
                ),
              ] else ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: CategorySelectFormField(
                        store: widget.store,
                        categoryType: catType,
                        currentSelection: effectiveCat,
                        excludeAccountId: _accId,
                        labelText: 'Categoria ou Transferência',
                        onChanged: (v) {
                          setState(() {
                            _catSelection = v;
                            if (v.startsWith('xfer:')) {
                              _isSplitMode = false;
                              final peerId = v.substring(5);
                              final srcCur =
                                  targetAcc?.effectiveCurrency ?? 'BRL';
                              final destCur = widget.store
                                      .accById(peerId)
                                      ?.effectiveCurrency ??
                                  'BRL';
                              if (srcCur != destCur) {
                                final r = exchangeRateBetween(
                                  fromCurrency: srcCur,
                                  toCurrency: destCur,
                                  rates: widget.store.db.rates,
                                );
                                _rateCtrl.text =
                                    r.toStringAsFixed(4).replaceAll('.', ',');
                                final srcCents =
                                    (parseCents(_amtCtrl.text) ?? 0).abs();
                                if (srcCents > 0) {
                                  _peerAmtCtrl.text =
                                      formatInputCents((srcCents * r).round());
                                }
                              }
                            }
                          });
                        },
                      ),
                    ),
                    if (!isXfer) ...[
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Ratear este lançamento em múltiplas categorias',
                        child: OutlinedButton.icon(
                          onPressed: () {
                            final abs = (parseCents(_amtCtrl.text) ?? 0).abs();
                            final signed = _isExpense ? -abs : abs;
                            setState(() {
                              _isSplitMode = true;
                              _syncTotalFromSplits = signed == 0;
                              _splits = [
                                TransactionSplit(
                                    cat: effectiveCat, amt: signed),
                                TransactionSplit(cat: effectiveCat, amt: 0),
                              ];
                            });
                          },
                          icon: const Icon(Icons.call_split_rounded, size: 16),
                          label: const Text('Ratear',
                              style: TextStyle(fontSize: 12)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 12),

              // Valor & Observação
              Builder(builder: (context) {
                final srcCur = targetAcc?.effectiveCurrency ?? 'BRL';
                final srcMeta = currencyMetaFor(srcCur);
                final peerId = isXfer ? _catSelection.substring(5) : null;
                final destCur = peerId != null
                    ? (widget.store.accById(peerId)?.effectiveCurrency ?? 'BRL')
                    : srcCur;
                final isCross = isXfer && srcCur != destCur;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _amtCtrl,
                            focusNode: _amtFocus,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: const TextStyle(fontSize: 13),
                            onSubmitted: (_) => _evaluateAmount(),
                            onChanged: (val) {
                              if (_isSplitMode) {
                                setState(() {
                                  _syncTotalFromSplits = val.trim().isEmpty;
                                });
                              }
                              if (!isCross || _isUpdatingCross) return;
                              _isUpdatingCross = true;
                              final srcCents =
                                  (parseCents(_amtCtrl.text) ?? 0).abs();
                              final r = _parseRateInput(_rateCtrl.text) ?? 1.0;
                              _peerAmtCtrl.text =
                                  formatInputCents((srcCents * r).round());
                              _isUpdatingCross = false;
                            },
                            decoration: InputDecoration(
                              labelText: 'Valor (${srcMeta.symbol})',
                              labelStyle: const TextStyle(fontSize: 13),
                              prefixText: '${srcMeta.symbol} ',
                              prefixStyle: const TextStyle(fontSize: 13),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 10),
                              border: const OutlineInputBorder(),
                              suffixIconConstraints:
                                  const BoxConstraints(minWidth: 28, maxHeight: 24),
                              suffixIcon: IconButton(
                                padding: EdgeInsets.zero,
                                icon: const Icon(Icons.calculate_outlined, size: 18),
                                tooltip: 'Calculadora',
                                onPressed: () async {
                                  final res = await showMiniCalculatorDialog(
                                    context: context,
                                    initialValue: _amtCtrl.text,
                                    colors: colors,
                                  );
                                  if (res != null) {
                                    setState(() {
                                      _amtCtrl.text = res;
                                    });
                                    final srcCents =
                                        (parseCents(_amtCtrl.text) ?? 0).abs();
                                    final r =
                                        _parseRateInput(_rateCtrl.text) ?? 1.0;
                                    _peerAmtCtrl.text =
                                        formatInputCents((srcCents * r).round());
                                  }
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _memoCtrl,
                            style: const TextStyle(fontSize: 13),
                            decoration: const InputDecoration(
                              labelText: 'Nota / Observação',
                              labelStyle: TextStyle(fontSize: 13),
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 10),
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TagInputField(
                      tags: _tags,
                      onChanged: (list) => setState(() => _tags = list),
                      availableTags: widget.store.recentTags,
                      colors: OpenMoneyColors(
                          Theme.of(context).brightness == Brightness.dark),
                    ),
                    if (isCross)
                      _CrossCurrencyTransferBox(
                        store: widget.store,
                        sourceCurrency: srcCur,
                        destCurrency: destCur,
                        dateIso: _resolveIsoDate(_dateCtrl.text),
                        rateCtrl: _rateCtrl,
                        destAmtCtrl: _peerAmtCtrl,
                        colors: colors,
                        onRateChanged: () {
                          if (_isUpdatingCross) return;
                          _isUpdatingCross = true;
                          final srcCents =
                              (parseCents(_amtCtrl.text) ?? 0).abs();
                          final r = _parseRateInput(_rateCtrl.text);
                          if (r != null && srcCents > 0) {
                            _peerAmtCtrl.text =
                                formatInputCents((srcCents * r).round());
                          }
                          _isUpdatingCross = false;
                        },
                        onDestAmtChanged: () {
                          if (_isUpdatingCross) return;
                          _isUpdatingCross = true;
                          final srcCents =
                              (parseCents(_amtCtrl.text) ?? 0).abs();
                          final destCents =
                              (parseCents(_peerAmtCtrl.text) ?? 0).abs();
                          if (srcCents > 0 && destCents > 0) {
                            final r = destCents / srcCents;
                            _rateCtrl.text =
                                r.toStringAsFixed(4).replaceAll('.', ',');
                          }
                          _isUpdatingCross = false;
                        },
                      )
                    else if (!isXfer &&
                        srcCur != 'BRL' &&
                        srcCur != widget.store.baseCurrency)
                      _ForeignTransactionRateBox(
                        store: widget.store,
                        accountId: _accId,
                        sourceCurrency: srcCur,
                        dateIso: _resolveIsoDate(_dateCtrl.text),
                        amtCtrl: _amtCtrl,
                        rateCtrl: _rateCtrl,
                        colors: colors,
                        preserveInitialValue: false,
                      ),
                  ],
                );
              }),
              const SizedBox(height: 12),

              // Modo Flexível: Único, Recorrente, Parcelado (se não for transferência)
              const Text(
                'Modo do Lançamento:',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  selectedBackgroundColor:
                      colors.accent.withValues(alpha: 0.18),
                  selectedForegroundColor: colors.accent,
                  foregroundColor: colors.textSecondary,
                  textStyle: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700),
                  visualDensity: VisualDensity.compact,
                ),
                segments: [
                  const ButtonSegment(
                    value: 'single',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Único', maxLines: 1),
                    ),
                  ),
                  const ButtonSegment(
                    value: 'recurring',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Recorrente', maxLines: 1),
                    ),
                  ),
                  if (!isXfer)
                    const ButtonSegment(
                      value: 'installment',
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Parcelado', maxLines: 1),
                      ),
                    ),
                ],
                selected: {_mode == 'installment' && isXfer ? 'single' : _mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
              const SizedBox(height: 12),

              if (_mode == 'recurring') ...[
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _freq,
                        isDense: true,
                        style: TextStyle(fontSize: 13, color: colors.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Frequência',
                          labelStyle: TextStyle(fontSize: 13),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(),
                        ),
                        items: kRecurrenceFrequencyOptions
                            .map((o) => DropdownMenuItem(
                                  value: o.id,
                                  child: Text(o.label, style: const TextStyle(fontSize: 13)),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _freq = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Definir Data de Término', style: TextStyle(fontSize: 13)),
                  value: _hasEndDate,
                  onChanged: (v) => setState(() => _hasEndDate = v ?? false),
                ),
                if (_hasEndDate) ...[
                  const SizedBox(height: 4),
                  TextField(
                    controller: _endDateCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [DateInputFormatter()],
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Data de Término (DD/MM/AAAA)',
                      labelStyle: const TextStyle(fontSize: 13),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      border: const OutlineInputBorder(),
                      suffixIconConstraints: const BoxConstraints(minWidth: 28, maxHeight: 24),
                      suffixIcon: IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.calendar_month, size: 18),
                        tooltip: 'Escolher data de término',
                        onPressed: () {
                          final baseD = dateFromISO(_resolveIsoDate(_dateCtrl.text));
                          _pickDate(_endDateCtrl, firstDate: baseD);
                        },
                      ),
                    ),
                  ),
                ],
              ] else if (_mode == 'installment' && !isXfer) ...[
                DropdownButtonFormField<int>(
                  initialValue: _installments,
                  isDense: true,
                  style: TextStyle(fontSize: 13, color: colors.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Número de Parcelas',
                    labelStyle: TextStyle(fontSize: 13),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(),
                  ),
                  items: List.generate(
                    119,
                    (i) => DropdownMenuItem(
                      value: i + 2,
                      child: Text('${i + 2}x', style: const TextStyle(fontSize: 13)),
                    ),
                  ),
                  onChanged: (v) {
                    if (v != null) setState(() => _installments = v);
                  },
                ),
              ],
            ];

    if (isSmallScreen) {
      return Dialog.fullscreen(
        backgroundColor: colors.bgSecondary,
        child: Scaffold(
          backgroundColor: colors.bgSecondary,
          resizeToAvoidBottomInset: true,
          appBar: AppBar(
            backgroundColor: colors.bgSecondary,
            leading: IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Cancelar',
              onPressed: () => Navigator.pop(context),
            ),
            title: Row(
              children: [
                Icon(Icons.copy_rounded, color: colors.accent, size: 18),
                const SizedBox(width: 8),
                const Text(
                  'Copiar Lançamento',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...formFields,
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancelar'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          icon: const Icon(Icons.check, size: 18),
                          label: const Text('Salvar'),
                          onPressed: _commitCopy,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return AlertDialog(
      backgroundColor: colors.bgSecondary,
      title: Row(
        children: [
          Icon(Icons.copy_rounded, color: colors.accent, size: 20),
          const SizedBox(width: 8),
          const Text('Copiar Lançamento'),
        ],
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: formFields,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.check, size: 18),
          label: const Text('Salvar'),
          onPressed: _commitCopy,
        ),
      ],
    );
  }
}

