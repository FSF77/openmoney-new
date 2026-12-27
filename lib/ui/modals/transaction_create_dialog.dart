part of 'transaction_modal.dart';

class _TransactionCreateDialog extends StatefulWidget {
  final MoneyStore store;
  final String? initialAccountId;
  final String? initialDateIso;
  final String? initialPayee;
  final int? initialAmountCents;
  final String? initialCategory;
  final String? initialMemo;
  final bool? initialIsExpense;
  final String? initialTxType;
  final String? shortcutRawAccountName;
  final bool fromShortcut;

  const _TransactionCreateDialog({
    required this.store,
    this.initialAccountId,
    this.initialDateIso,
    this.initialPayee,
    this.initialAmountCents,
    this.initialCategory,
    this.initialMemo,
    this.initialIsExpense,
    this.initialTxType,
    this.shortcutRawAccountName,
    this.fromShortcut = false,
  });

  @override
  State<_TransactionCreateDialog> createState() =>
      _TransactionCreateDialogState();
}

class _TransactionCreateDialogState extends State<_TransactionCreateDialog> {
  late String _accId;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _payeeCtrl;
  String? _payeeError;
  late final FocusNode _payeeFocus;
  late final TextEditingController _memoCtrl;
  late final TextEditingController _amtCtrl;
  final FocusNode _amtFocus = FocusNode();
  late final TextEditingController _peerAmtCtrl;
  late final TextEditingController _rateCtrl;
  late final TextEditingController _endDateCtrl;
  late String _txType; // 'expense', 'income', 'transfer'
  late bool _isExpense;
  late String _catSelection;
  late String? _customIk;
  List<String> _tags = [];
  String? _linkedPjInvoiceId;
  bool _isUpdatingCross = false;
  bool _isSplitMode = false;
  bool _syncTotalFromSplits = false;
  List<TransactionSplit> _splits = [];

  String? _dateError;
  String? _dateWarning;

  String _mode = 'single';
  String _freq = 'monthly';
  int _installments = 2;
  bool _hasEndDate = false;

  List<PayeeSuggestion> _suggestions = [];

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
    final available = _availableAccounts();
    final candidateId = widget.initialAccountId;
    if (candidateId != null &&
        candidateId.isNotEmpty &&
        available.any((a) => a.id == candidateId)) {
      _accId = candidateId;
    } else {
      _accId = available.isNotEmpty ? available.first.id : 'a1';
    }

    final effectiveDateIso =
        (widget.initialDateIso != null && widget.initialDateIso!.isNotEmpty)
            ? widget.initialDateIso!
            : todayISO();
    final initialPayeeText = (widget.initialPayee ?? '').trim();
    final initialMemoText = (widget.initialMemo ?? '').trim();
    final initialCents = widget.initialAmountCents ?? 0;

    _dateCtrl = TextEditingController(text: fmtDate(effectiveDateIso));
    _payeeCtrl = TextEditingController(text: initialPayeeText);
    _payeeFocus = FocusNode();
    _memoCtrl = TextEditingController(text: initialMemoText);
    _amtCtrl = TextEditingController(
      text: initialCents > 0 ? formatInputCents(initialCents) : '',
    );

    final initialCat = widget.initialCategory?.trim() ?? '';
    if (widget.initialTxType == 'transfer' || initialCat.startsWith('xfer:')) {
      _txType = 'transfer';
      _isExpense = true;
      if (initialCat.startsWith('xfer:')) {
        _catSelection = initialCat;
      } else {
        final others = widget.store.transferDestinationAccounts(excludeId: _accId);
        _catSelection = others.isNotEmpty ? 'xfer:${others.first.id}' : '';
      }
    } else if (widget.initialTxType == 'income') {
      _isExpense = false;
      _txType = 'income';
      final catPaths = widget.store.allCategoryPaths('Receita');
      if (initialCat.isNotEmpty) {
        _catSelection = initialCat;
      } else {
        _catSelection = catPaths.isNotEmpty ? catPaths.first : '';
      }
    } else if (widget.initialTxType == 'expense') {
      _isExpense = true;
      _txType = 'expense';
      final catPaths = widget.store.allCategoryPaths('Despesa');
      if (initialCat.isNotEmpty) {
        _catSelection = initialCat;
      } else {
        _catSelection = catPaths.isNotEmpty ? catPaths.first : '';
      }
    } else {
      _isExpense = widget.initialIsExpense ?? true;
      _txType = _isExpense ? 'expense' : 'income';
      final catPaths =
          widget.store.allCategoryPaths(_isExpense ? 'Despesa' : 'Receita');
      if (initialCat.isNotEmpty) {
        _catSelection = initialCat;
      } else {
        _catSelection = catPaths.isNotEmpty ? catPaths.first : '';
      }
    }

    if (_txType == 'transfer' && initialPayeeText.isEmpty) {
      _payeeCtrl.text = 'Transferência';
    }

    if (_txType != 'transfer' && initialPayeeText.isNotEmpty) {
      _suggestions = widget.store.payeeSuggestions(
        initialPayeeText,
        isExpense: _isExpense,
      );
    }

    final oneYearAhead = DateTime.now().add(const Duration(days: 365));
    _endDateCtrl =
        TextEditingController(text: fmtDate(isoFromDate(oneYearAhead)));

    final curAcc = widget.store.accById(_accId);
    if (curAcc?.type == kCardType && curAcc?.card != null) {
      _customIk = invKeyFor(curAcc!.card!, effectiveDateIso);
    } else {
      _customIk = null;
    }

    _peerAmtCtrl = TextEditingController();
    final baseCur = widget.store.baseCurrency;
    final baseBrl = baseCur == 'BRL' ? 1.0 : widget.store.rateToBrl(baseCur);
    final initBrlRate =
        widget.store.resolveDefaultRateToBrl(_accId, effectiveDateIso);
    final initDisplayRate = baseBrl > 0 ? (initBrlRate / baseBrl) : initBrlRate;
    _rateCtrl = TextEditingController(
      text: initDisplayRate.toStringAsFixed(4).replaceAll('.', ','),
    );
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
    _payeeFocus.dispose();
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
    if (list.isEmpty) {
      list.addAll(widget.store.db.accounts);
    }
    return list;
  }

  void _updateTransferDestination(String peerId) {
    _catSelection = 'xfer:$peerId';
    final targetAcc = widget.store.accById(_accId);
    final srcCur = targetAcc?.effectiveCurrency ?? 'BRL';
    final destCur =
        widget.store.accById(peerId)?.effectiveCurrency ?? 'BRL';
    if (srcCur != destCur) {
      final r = exchangeRateBetween(
        fromCurrency: srcCur,
        toCurrency: destCur,
        rates: widget.store.db.rates,
      );
      _rateCtrl.text = r.toStringAsFixed(4).replaceAll('.', ',');
      final srcCents = (parseCents(_amtCtrl.text) ?? 0).abs();
      if (srcCents > 0) {
        _peerAmtCtrl.text =
            formatInputCents((srcCents * r).round());
      }
    }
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

  Future<void> _pickDate(TextEditingController ctrl,
      {DateTime? firstDate}) async {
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

  void _onPayeeChanged(String val) {
    if (_txType == 'transfer') {
      setState(() {
        _suggestions = [];
      });
      return;
    }
    final clean = val.trim();
    final bool isExp = _isExpense;
    final list = widget.store.payeeSuggestions(val, isExpense: isExp);
    final match = widget.store.exactPayeeLastCategory(clean, isExpense: isExp);

    setState(() {
      _suggestions = list;
      if (match != null) {
        if (match.category.startsWith('xfer:')) {
          _txType = 'transfer';
          _isExpense = true;
          _catSelection = match.category;
        } else {
          _isExpense = match.isExpense;
          _txType = match.isExpense ? 'expense' : 'income';
          if (match.category.isNotEmpty) {
            _catSelection = match.category;
          }
        }
        if (widget.store.payeeSuggestionIncludeAccount && match.accountId.isNotEmpty) {
          final matchedAcc = widget.store.accById(match.accountId);
          if (matchedAcc != null && !matchedAcc.isInactive) {
            _accId = match.accountId;
            if (matchedAcc.type == kCardType && matchedAcc.card != null) {
              _customIk = invKeyFor(
                  matchedAcc.card!, _resolveIsoDate(_dateCtrl.text));
            } else {
              _customIk = null;
            }
          }
        }
      }
    });
  }

  void _applySuggestion(PayeeSuggestion s) {
    setState(() {
      _payeeCtrl.text = s.name;
      if (s.category.startsWith('xfer:')) {
        _txType = 'transfer';
        _isExpense = true;
        _catSelection = s.category;
      } else {
        _isExpense = s.isExpense;
        _txType = s.isExpense ? 'expense' : 'income';
        if (s.category.isNotEmpty) {
          _catSelection = s.category;
        }
      }
      if (widget.store.payeeSuggestionIncludeAccount && s.accountId.isNotEmpty) {
        final matchedAcc = widget.store.accById(s.accountId);
        if (matchedAcc != null && !matchedAcc.isInactive) {
          _accId = s.accountId;
          if (matchedAcc.type == kCardType && matchedAcc.card != null) {
            _customIk = invKeyFor(
                matchedAcc.card!, _resolveIsoDate(_dateCtrl.text));
          } else {
            _customIk = null;
          }
        }
      }
      _suggestions = [];
    });
  }

  Future<void> _commitCreate({bool andCreateAnother = false}) async {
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

    final isXfer = _txType == 'transfer' || _catSelection.startsWith('xfer:');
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

    if (widget.fromShortcut &&
        widget.shortcutRawAccountName != null &&
        widget.shortcutRawAccountName!.trim().isNotEmpty) {
      widget.store.addWalletAlias(widget.shortcutRawAccountName!.trim(), _accId);
    }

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
      mode: isXfer && _mode == 'installment' ? 'single' : _mode,
      installments: _installments,
      txRate: txRate,
      splits: splitsToSave,
    );

    if (warning != null && mounted) {
      final proceed = await showBudgetExceededDialog(context, warning);
      if (!proceed) return;
    }

    final prevTxLen = widget.store.db.txs.length;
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
    if (_linkedPjInvoiceId != null &&
        _txType == 'income' &&
        !_isExpense &&
        widget.store.db.txs.length > prevTxLen) {
      final createdTx = widget.store.db.txs.last;
      widget.store.attachTxToPjInvoice(createdTx.id, _linkedPjInvoiceId);
    }

    if (!mounted) return;

    if (andCreateAnother) {
      setState(() {
        _amtCtrl.clear();
        _payeeCtrl.clear();
        _memoCtrl.clear();
        _peerAmtCtrl.clear();
        _tags = [];
        _linkedPjInvoiceId = null;
        _suggestions = [];
        _isSplitMode = false;
        _syncTotalFromSplits = false;
        _splits = [];
      });
      _payeeFocus.requestFocus();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lançamento salvo! Pronto para o próximo.'),
          duration: Duration(seconds: 2),
        ),
      );
    } else {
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
    final isXfer = _txType == 'transfer' || _catSelection.startsWith('xfer:');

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
              if (widget.fromShortcut) ...[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.accent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.phone_iphone_rounded,
                        size: 16,
                        color: colors.accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Dados preenchidos via parâmetro de URL / Atalho. Confira abaixo e clique em Salvar.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Tipo de Lançamento (Despesa / Receita / Transferência)
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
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
                      value: 'expense',
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('− Despesa', maxLines: 1),
                      ),
                    ),
                    ButtonSegment(
                      value: 'income',
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('+ Receita', maxLines: 1),
                      ),
                    ),
                    ButtonSegment(
                      value: 'transfer',
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('⇄ Transferência', maxLines: 1),
                      ),
                    ),
                  ],
                  selected: {_txType},
                  onSelectionChanged: (s) {
                    setState(() {
                      _txType = s.first;
                      if (_txType == 'transfer') {
                        _payeeCtrl.text = 'Transferência';
                        _suggestions = [];
                        if (_mode == 'installment') _mode = 'single';
                        final others = widget.store
                            .transferDestinationAccounts(excludeId: _accId);
                        final currentDest = _catSelection.startsWith('xfer:')
                            ? _catSelection.substring(5)
                            : '';
                        if (!others.any((a) => a.id == currentDest)) {
                          if (others.isNotEmpty) {
                            _updateTransferDestination(others.first.id);
                          }
                        }
                      } else {
                        if (_payeeCtrl.text == 'Transferência') {
                          _payeeCtrl.clear();
                        }
                        _isExpense = _txType == 'expense';
                        final paths = widget.store.allCategoryPaths(
                          _isExpense ? 'Despesa' : 'Receita',
                        );
                        if (!paths.contains(_catSelection) ||
                            _catSelection.startsWith('xfer:')) {
                          _catSelection = paths.isNotEmpty ? paths.first : '';
                        }
                        if (_payeeCtrl.text.trim().isNotEmpty) {
                          _suggestions = widget.store.payeeSuggestions(
                            _payeeCtrl.text,
                            isExpense: _isExpense,
                          );
                        }
                      }
                    });
                  },
                ),
              ),
              const SizedBox(height: 12),

              // Conta e Data lado a lado
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('create_acc_$_accId'),
                      initialValue: _accId,
                      isExpanded: true,
                      isDense: true,
                      style: TextStyle(fontSize: 13, color: colors.textPrimary),
                      decoration: const InputDecoration(
                        labelText: 'Conta',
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
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setState(() {
                            _accId = v;
                            final newAcc = widget.store.accById(v);
                            if (newAcc?.type == kCardType && newAcc?.card != null) {
                              _customIk = invKeyFor(
                                  newAcc!.card!, _resolveIsoDate(_dateCtrl.text));
                            } else {
                              _customIk = null;
                            }
                            if (_catSelection.startsWith('xfer:')) {
                              final others = widget.store
                                  .transferDestinationAccounts(excludeId: v);
                              final currentDest = _catSelection.substring(5);
                              if (!others.any((a) => a.id == currentDest)) {
                                if (others.isNotEmpty) {
                                  _updateTransferDestination(others.first.id);
                                } else {
                                  _catSelection = '';
                                }
                              }
                            }
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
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
                        if (isCard &&
                            targetAcc != null &&
                            targetAcc.card != null) {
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
                      key: ValueKey('create_ik_${targetAcc.id}_$effectiveIk'),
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

              // Favorecido / Descrição com busca e criação rápida
              PayeeSelectFormField(
                store: widget.store,
                currentValue: _payeeCtrl.text,
                labelText: _txType == 'transfer'
                    ? 'Favorecido / Descrição (Opcional)'
                    : 'Favorecido / Descrição',
                isOptional: _txType == 'transfer',
                isExpenseFilter: _txType == 'transfer' ? null : _isExpense,
                errorText: _payeeError,
                onChanged: (val) {
                  _payeeCtrl.text = val;
                  _payeeError = null;
                  _onPayeeChanged(val);
                  if (mounted) {
                    setState(() => _suggestions = []);
                  }
                },
              ),
              if (_suggestions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _suggestions.map((s) {
                    final accName = widget.store.payeeSuggestionIncludeAccount
                        ? widget.store.accById(s.accountId)?.name
                        : null;
                    return ActionChip(
                      avatar: Icon(
                        s.isExpense
                            ? Icons.trending_down
                            : Icons.trending_up,
                        size: 14,
                        color: s.isExpense ? colors.expense : colors.income,
                      ),
                      label: Text(
                        '${s.name} • ${s.category}${accName != null ? ' • $accName' : ''}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () => _applySuggestion(s),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 12),

              // Categoria ou Conta de Destino da Transferência
              if (isXfer) ...[
                DropdownButtonFormField<String>(
                  initialValue: _catSelection.startsWith('xfer:')
                      ? _catSelection.substring(5)
                      : (otherAccounts.isNotEmpty ? otherAccounts.first.id : null),
                  isExpanded: true,
                  isDense: true,
                  style: TextStyle(fontSize: 13, color: colors.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Conta de Destino',
                    labelStyle: TextStyle(fontSize: 13),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.swap_horiz_rounded, size: 20),
                  ),
                  items: otherAccounts
                      .map((a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              (a.isFavorite ? '★ ' : '') +
                                  a.name +
                                  (a.type == kCardType
                                      ? ' (Cartão)'
                                      : ' (${a.type})'),
                              style: const TextStyle(fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (destId) {
                    if (destId != null) {
                      setState(() => _updateTransferDestination(destId));
                    }
                  },
                ),
              ] else if (_isSplitMode) ...[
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
                          _txType = _isExpense ? 'expense' : 'income';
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
                      _txType = _isExpense ? 'expense' : 'income';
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
                        labelText: 'Categoria',
                        onChanged: (v) {
                          setState(() {
                            if (v.startsWith('xfer:')) {
                              _txType = 'transfer';
                              _isSplitMode = false;
                              _updateTransferDestination(v.substring(5));
                            } else {
                              _catSelection = v;
                            }
                          });
                        },
                      ),
                    ),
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
                                cat: effectiveCat,
                                amt: signed,
                              ),
                              TransactionSplit(
                                cat: effectiveCat,
                                amt: 0,
                              ),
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
                    if (widget.store.isPjSimplesEnabled &&
                        !_isExpense &&
                        _txType == 'income' &&
                        widget.store.pjInvoices.any((i) => !i.canceled)) ...[
                      const SizedBox(height: 12),
                      () {
                        final activeInvs = widget.store.pjInvoices
                            .where((i) => !i.canceled)
                            .toList()
                          ..sort((a, b) => b.issueDate.compareTo(a.issueDate));
                        final pjOptions = <PjInvoiceRecord>[];
                        final seenIds = <String>{};
                        if (_linkedPjInvoiceId != null) {
                          for (final inv in activeInvs) {
                            if (inv.id == _linkedPjInvoiceId &&
                                seenIds.add(inv.id)) {
                              pjOptions.add(inv);
                              break;
                            }
                          }
                        }
                        for (final inv in activeInvs) {
                          if (pjOptions.length >= 60) break;
                          if (seenIds.add(inv.id)) {
                            pjOptions.add(inv);
                          }
                        }
                        final selectedValue =
                            pjOptions.any((i) => i.id == _linkedPjInvoiceId)
                                ? _linkedPjInvoiceId
                                : null;
                        return DropdownButtonFormField<String?>(
                          key: ValueKey('create_nf_link_${selectedValue ?? "none"}'),
                          initialValue: selectedValue,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText:
                                'Vincular a Nota Fiscal (Simples Nacional)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Nenhuma NF vinculada'),
                            ),
                            ...pjOptions.map(
                              (inv) => DropdownMenuItem<String?>(
                                value: inv.id,
                                child: Text(
                                  'NF ${inv.number} · ${inv.clientName} · ${fmtDate(inv.issueDate)} · ${brl(inv.amountCents)}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: (v) =>
                              setState(() => _linkedPjInvoiceId = v),
                        );
                      }(),
                    ],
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
                          final baseD = dateFromISO(
                              _resolveIsoDate(_dateCtrl.text));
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
                Icon(
                  widget.fromShortcut ? Icons.bolt_rounded : Icons.add_circle,
                  color: colors.accent,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    widget.fromShortcut
                        ? 'Confirmar Lançamento'
                        : 'Novo Lançamento',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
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
                        flex: 5,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 12),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => Navigator.pop(context),
                          child: const Text(
                            'Cancelar',
                            style: TextStyle(fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 7,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 12),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => _commitCreate(andCreateAnother: true),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.add, size: 15),
                              SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  'Salvar e Outro',
                                  style: TextStyle(fontSize: 12),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 5,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 12),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => _commitCreate(andCreateAnother: false),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check, size: 15),
                              SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  'Salvar',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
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
          Icon(
            widget.fromShortcut ? Icons.bolt_rounded : Icons.add_circle,
            color: colors.accent,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(
            widget.fromShortcut
                ? 'Confirmar Lançamento (Atalho)'
                : 'Novo Lançamento',
          ),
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
        OutlinedButton.icon(
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Salvar e Criar Outro'),
          onPressed: () => _commitCreate(andCreateAnother: true),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.check, size: 18),
          label: const Text('Salvar'),
          onPressed: () => _commitCreate(andCreateAnother: false),
        ),
      ],
    );
  }
}

