part of 'transaction_modal.dart';

class _TransactionEditDialog extends StatefulWidget {
  final MoneyStore store;
  final Transaction tx;

  const _TransactionEditDialog({
    required this.store,
    required this.tx,
  });

  @override
  State<_TransactionEditDialog> createState() => _TransactionEditDialogState();
}

class _TransactionEditDialogState extends State<_TransactionEditDialog> {
  late Transaction _effectiveTx;
  Transaction? _peerTx;
  bool _isOrphanCreditTransfer = false;
  late String _accId;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _payeeCtrl;
  String? _payeeError;
  late final TextEditingController _memoCtrl;
  late final TextEditingController _amtCtrl;
  final FocusNode _amtFocus = FocusNode();
  late final TextEditingController _peerAmtCtrl;
  late final TextEditingController _rateCtrl;
  late String _txType; // 'expense', 'income', 'transfer'
  late bool _isExpense;
  late String _catSelection;
  late String? _customIk;
  List<String> _tags = [];
  String? _linkedPjInvoiceId;
  ScopeChoice _scope = ScopeChoice.only;
  bool _isUpdatingCross = false;
  bool _isSplitMode = false;
  bool _syncTotalFromSplits = false;
  List<TransactionSplit> _splits = [];
  String? _dateError;
  String? _dateWarning;

  void _checkDateWarning() {
    final clean = _dateCtrl.text.trim();
    if (clean.length == 10 || RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(clean)) {
      final res = validateTransactionDate(clean);
      final dateChanged = res.isoDate != _effectiveTx.date;
      setState(() {
        _dateError = res.isValid ? null : res.error;
        _dateWarning = (res.isWarning && dateChanged) ? res.warningMessage : null;
      });
    } else {
      if (_dateError != null || _dateWarning != null) {
        setState(() {
          _dateError = null;
          _dateWarning = null;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    final t = widget.tx;
    final isTransfer = t.xfer != null ||
        t.peer != null ||
        t.cat.startsWith('Transferência:');
    Transaction? foundPeer;
    if (isTransfer && t.xfer != null) {
      for (final candidate in widget.store.db.txs) {
        if (candidate.xfer == t.xfer && candidate.id != t.id) {
          foundPeer = candidate;
          break;
        }
      }
    }

    if (isTransfer && t.amt > 0) {
      if (foundPeer != null) {
        _effectiveTx = foundPeer;
        _peerTx = t;
      } else {
        _effectiveTx = t;
        _peerTx = null;
        _isOrphanCreditTransfer = true;
      }
    } else {
      _effectiveTx = t;
      _peerTx = foundPeer;
    }

    final eff = _effectiveTx;
    _accId = eff.acc;
    _dateCtrl = TextEditingController(text: fmtDate(eff.date));
    _payeeCtrl = TextEditingController(text: eff.payee);
    _memoCtrl = TextEditingController(text: eff.memo);
    _amtCtrl = TextEditingController(text: formatInputCents(eff.amt.abs()));
    _isExpense = eff.amt < 0;

    if (isTransfer) {
      _txType = 'transfer';
      _isExpense = true;
      final candidatePeerId = _peerTx?.acc ?? eff.peer ?? '';
      if (candidatePeerId.isNotEmpty &&
          candidatePeerId != _accId &&
          widget.store.accById(candidatePeerId) != null) {
        _catSelection = 'xfer:$candidatePeerId';
      } else {
        final others = widget.store.transferDestinationAccounts(excludeId: _accId);
        _catSelection = others.isNotEmpty ? 'xfer:${others.first.id}' : '';
      }
    } else {
      _catSelection = eff.cat;
      _txType = _isExpense ? 'expense' : 'income';
    }
    _customIk = eff.ik;
    _tags = List<String>.from(eff.tags ?? const []);
    _linkedPjInvoiceId = widget.store.linkedInvoiceForTx(eff.id)?.id;
    if (!isTransfer && eff.isSplit) {
      _isSplitMode = true;
      _splits = eff.splits!.map((s) => s.copyWith()).toList();
    }

    // Inicializar campos cross-currency caso seja transferência entre moedas distintas
    final int peerAbs = _peerTx?.amt.abs() ?? 0;
    _peerAmtCtrl = TextEditingController(
      text: peerAbs > 0 ? formatInputCents(peerAbs) : '',
    );

    final curAcc = widget.store.accById(_accId);
    final curCur = curAcc?.effectiveCurrency ?? 'BRL';
    String destCur = curCur;
    if (_catSelection.startsWith('xfer:')) {
      final peerId = _catSelection.substring(5);
      destCur = widget.store.accById(peerId)?.effectiveCurrency ?? 'BRL';
    }
    final double initRate;
    if (curCur != destCur && eff.amt.abs() > 0 && peerAbs > 0) {
      initRate = peerAbs / eff.amt.abs();
    } else if (curCur != destCur) {
      initRate = exchangeRateBetween(
        fromCurrency: curCur,
        toCurrency: destCur,
        rates: widget.store.db.rates,
      );
    } else {
      final baseCur = widget.store.baseCurrency;
      final baseBrl =
          baseCur == 'BRL' ? 1.0 : widget.store.rateToBrl(baseCur);
      final rawBrlRate = (eff.rate != null && eff.rate! > 0)
          ? eff.rate!
          : widget.store.rateToBrl(curCur);
      initRate = baseBrl > 0 ? (rawBrlRate / baseBrl) : rawBrlRate;
    }
    _rateCtrl = TextEditingController(
      text: initRate.toStringAsFixed(4).replaceAll('.', ','),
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
    _memoCtrl.dispose();
    _amtCtrl.dispose();
    _peerAmtCtrl.dispose();
    _rateCtrl.dispose();
    super.dispose();
  }

  String _resolveIsoDate() {
    final raw = _dateCtrl.text.trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) return raw;
    final parts = raw.split('/');
    if (parts.length == 3) {
      return '${parts[2].padLeft(4, '0')}-${parts[1].padLeft(2, '0')}-${parts[0].padLeft(2, '0')}';
    }
    return _effectiveTx.date;
  }

  void _refreshTransferCrossRate() {
    if (_txType != 'transfer' || !_catSelection.startsWith('xfer:')) return;
    final srcCur = widget.store.accById(_accId)?.effectiveCurrency ?? 'BRL';
    final peerId = _catSelection.substring(5);
    final destCur = widget.store.accById(peerId)?.effectiveCurrency ?? 'BRL';
    if (srcCur != destCur) {
      final r = exchangeRateBetween(
        fromCurrency: srcCur,
        toCurrency: destCur,
        rates: widget.store.db.rates,
      );
      _rateCtrl.text = r.toStringAsFixed(4).replaceAll('.', ',');
      final srcCents = (parseCents(_amtCtrl.text) ?? 0).abs();
      if (srcCents > 0) {
        _peerAmtCtrl.text = formatInputCents((srcCents * r).round());
      }
    }
  }

  Future<void> _pickDate() async {
    final curIso = _resolveIsoDate();
    final initialDate = dateFromISO(curIso);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2099, 12, 31),
    );
    if (picked != null) {
      setState(() {
        _dateCtrl.text = fmtDate(isoFromDate(picked));
        final targetAcc = widget.store.accById(_accId);
        if (targetAcc?.type == kCardType && targetAcc?.card != null) {
          _customIk = invKeyFor(targetAcc!.card!, isoFromDate(picked));
        }
        _checkDateWarning();
      });
    }
  }

  Future<void> _handleSave() async {
    final isReconciledPast = (widget.tx.rec || _effectiveTx.rec) &&
        _effectiveTx.date.compareTo(todayISO()) < 0;
    if (isReconciledPast) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Lançamento Já Conciliado'),
          content: Text(
            'Este lançamento já está conciliado e possui data anterior a hoje (${fmtDate(_effectiveTx.date)}).\n\nDeseja realmente salvar as alterações?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Salvar Alterações'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    final dateVal = validateTransactionDate(_dateCtrl.text);
    if (!dateVal.isValid) {
      if (!mounted) return;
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
    final dateChanged = dateVal.isoDate != _effectiveTx.date;
    if (dateVal.isWarning && dateChanged) {
      if (!mounted) return;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final ok = await confirmDateWarningDialog(
        context,
        dateVal.warningMessage!,
        colors: OpenMoneyColors(isDark),
      );
      if (!ok) return;
    }

    if (_txType == 'transfer') {
      final peerId = _catSelection.startsWith('xfer:')
          ? _catSelection.substring(5)
          : '';
      if (peerId.isEmpty || peerId == _accId) {
        if (!mounted) return;
        await showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Origem e Destino Inválidos'),
            content: const Text(
              'A conta de origem e a conta de destino da transferência devem ser diferentes.',
            ),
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
    }

    final isoDate = dateVal.isoDate!;
    final absCents = (parseCents(_amtCtrl.text) ?? 0).abs();
    final signedAmt = _txType == 'transfer'
        ? (_isOrphanCreditTransfer ? absCents : -absCents)
        : (_isExpense ? -absCents : absCents);
    final rawPayee = _payeeCtrl.text.trim();
    final isXfer = _txType == 'transfer' || _catSelection.startsWith('xfer:');
    if (!isXfer && rawPayee.isEmpty) {
      setState(() => _payeeError = 'Selecione ou crie um favorecido.');
      return;
    }
    final finalPayee = rawPayee.isEmpty ? 'Transferência' : rawPayee;

    int? peerSignedAmt;
    double? txRate;
    final curAcc = widget.store.accById(_accId);
    final curCur = curAcc?.effectiveCurrency ?? 'BRL';
    if (_catSelection.startsWith('xfer:')) {
      final peerId = _catSelection.substring(5);
      final peerAcc = widget.store.accById(peerId);
      final peerCur = peerAcc?.effectiveCurrency ?? 'BRL';
      if (curCur != peerCur) {
        final peerAbs = (parseCents(_peerAmtCtrl.text) ?? 0).abs();
        if (peerAbs > 0) {
          peerSignedAmt = signedAmt < 0 ? peerAbs : -peerAbs;
          if (curCur == 'BRL' && absCents > 0) {
            txRate = null;
          } else if (peerCur == 'BRL' && absCents > 0) {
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
        isoDate,
      );
    }

    int effectiveSignedAmt = signedAmt;
    if (widget.store.isPjSimplesEnabled &&
        !_isExpense &&
        _txType == 'income' &&
        _linkedPjInvoiceId != null) {
      final inv = widget.store.pjInvoices
          .where((i) => i.id == _linkedPjInvoiceId)
          .firstOrNull;
      if (inv != null &&
          inv.amountCents > 0 &&
          inv.amountCents != effectiveSignedAmt.abs()) {
        if (!mounted) return;
        final decision = await showPjInvoiceAmountMismatchDialog(
          context,
          invoiceNumber: inv.number,
          invoiceAmountCents: inv.amountCents,
          txAmountCents: effectiveSignedAmt.abs(),
          txDateIso: isoDate,
          txPayee: finalPayee,
        );
        if (decision == null) return;
        if (decision) {
          effectiveSignedAmt = inv.amountCents.abs();
        }
      }
    }

    bool syncLinkedProLabore = false;
    bool syncLinkedProfit = false;
    if (widget.store.isPjSimplesEnabled &&
        _isExpense &&
        _txType == 'expense' &&
        effectiveSignedAmt.abs() > 0) {
      final linkedPayroll = widget.store.db.pjPayrolls
          .where((p) => p.proLaboreTxId == _effectiveTx.id)
          .firstOrNull;
      if (linkedPayroll != null &&
          linkedPayroll.netProLaboreCents != effectiveSignedAmt.abs()) {
        final suggested = SimplesNacionalEngine.computeProLaboreFromNet(
          effectiveSignedAmt.abs(),
        );
        if (!mounted) return;
        final decision = await showPjProLaboreFromTxMismatchDialog(
          context,
          monthYM: linkedPayroll.monthYM,
          currentGrossCents: linkedPayroll.proLaboreGrossCents,
          currentNetCents: linkedPayroll.netProLaboreCents,
          newNetCents: effectiveSignedAmt.abs(),
          suggestedGrossCents: suggested.grossCents,
          suggestedInssCents: suggested.inssCents,
          suggestedIrrfCents: suggested.irrfCents,
        );
        if (decision == null) return;
        syncLinkedProLabore = decision;
      }

      final linkedProfit = widget.store.db.pjProfitDistributions
          .where((l) => l.linkedTxId == _effectiveTx.id)
          .firstOrNull;
      if (linkedProfit != null &&
          linkedProfit.amountCents != effectiveSignedAmt.abs()) {
        if (!mounted) return;
        final decision = await showPjProfitFromTxMismatchDialog(
          context,
          partnerName: linkedProfit.partnerName,
          competenceYM: linkedProfit.competenceYM,
          currentProfitAmountCents: linkedProfit.amountCents,
          newTxAmountCents: effectiveSignedAmt.abs(),
        );
        if (decision == null) return;
        syncLinkedProfit = decision;
      }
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
      if (splitSum != effectiveSignedAmt) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'A soma do rateio (${formatCurrency(splitSum, curCur)}) deve igualar o valor do lançamento (${formatCurrency(effectiveSignedAmt, curCur)}).'),
          ),
        );
        return;
      }
      splitsToSave = valid;
    }

    widget.store.updateTransaction(
      txId: _effectiveTx.id,
      newAccId: _accId,
      newDate: isoDate,
      newPayee: finalPayee,
      newCatSelection: splitsToSave != null ? kSplitCategoryLabel : _catSelection,
      newMemo: _memoCtrl.text.trim(),
      newSignedAmt: effectiveSignedAmt,
      scope: _scope,
      newIk: _customIk,
      peerSignedAmt: peerSignedAmt,
      txRate: txRate,
      newTags: _tags,
      newSplits: splitsToSave,
      clearSplits: !isXfer && !_isSplitMode,
    );
    if (widget.store.isPjSimplesEnabled && !_isExpense && _txType == 'income') {
      widget.store.attachTxToPjInvoice(_effectiveTx.id, _linkedPjInvoiceId);
    }
    if (syncLinkedProLabore) {
      widget.store.syncPayrollFromProLaboreTx(
        _effectiveTx.id,
        newNetCents: effectiveSignedAmt.abs(),
        newPayee: finalPayee,
      );
    }
    if (syncLinkedProfit) {
      widget.store.syncProfitDistributionFromTx(
        _effectiveTx.id,
        newAmountCents: effectiveSignedAmt.abs(),
        newPartnerName: finalPayee,
      );
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final isInstallment = _effectiveTx.plan != null &&
        (_effectiveTx.pn != null || _effectiveTx.pt != null);
    final isRecurring = _effectiveTx.recId != null;
    final isSeries = isInstallment || isRecurring;
    final isXfer = _txType == 'transfer' || _catSelection.startsWith('xfer:');

    final matchingRule = isRecurring
        ? widget.store.db.recs.cast<RecurrenceRule?>().firstWhere(
              (r) => r?.id == _effectiveTx.recId,
              orElse: () => null,
            )
        : null;

    final targetAcc = widget.store.accById(_accId);
    final isCard = targetAcc?.type == kCardType && targetAcc?.card != null;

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
      // Banner Informativo de Série (Parcelamento ou Recorrência)
      if (isSeries) ...[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colors.accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: colors.accent.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isInstallment
                    ? Icons.credit_card_outlined
                    : Icons.repeat_rounded,
                color: colors.accent,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isInstallment
                          ? 'Lançamento Parcelado • Parcela ${_effectiveTx.pn ?? 1} de ${_effectiveTx.pt ?? 1}'
                          : '${isXfer ? "Transferência Recorrente" : "Lançamento Recorrente"} • ${kRecurrenceFrequencyOptions.firstWhere((o) => o.id == (_effectiveTx.recFreq ?? "monthly"), orElse: () => kRecurrenceFrequencyOptions[3]).label} (Ocorrência #${_effectiveTx.recSeq ?? 1})',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.accent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isInstallment
                          ? 'Este lançamento faz parte de um plano em ${_effectiveTx.pt ?? 1} parcelas.'
                          : (matchingRule?.end != null
                              ? 'Regra programada com término em ${fmtDate(matchingRule!.end!)}.'
                              : 'Regra programada por tempo indeterminado.'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],

      // Tipo de Lançamento (Despesa / Receita / Transferência)
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<String>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            selectedBackgroundColor: colors.accent.withValues(alpha: 0.18),
            selectedForegroundColor: colors.accent,
            foregroundColor: colors.textSecondary,
            textStyle:
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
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
                _isExpense = true;
                final others =
                    widget.store.transferDestinationAccounts(excludeId: _accId);
                final currentDest = _catSelection.startsWith('xfer:')
                    ? _catSelection.substring(5)
                    : '';
                if (!others.any((a) => a.id == currentDest)) {
                  if (others.isNotEmpty) {
                    _catSelection = 'xfer:${others.first.id}';
                  }
                }
              } else {
                _isExpense = _txType == 'expense';
                final paths = widget.store
                    .allCategoryPaths(_isExpense ? 'Despesa' : 'Receita');
                if (!paths.contains(_catSelection) ||
                    _catSelection.startsWith('xfer:')) {
                  _catSelection = paths.isNotEmpty ? paths.first : '';
                }
              }
            });
          },
        ),
      ),
      const SizedBox(height: 12),

      // Conta e Data
      Row(
        children: [
          Expanded(
            flex: 3,
            child: DropdownButtonFormField<String>(
              key: ValueKey('edit_acc_$_accId'),
              initialValue: _accId,
              isExpanded: true,
              isDense: true,
              style: TextStyle(fontSize: 13, color: colors.textPrimary),
              decoration: InputDecoration(
                labelText: _txType == 'transfer' ? 'Conta de Origem' : 'Conta',
                labelStyle: const TextStyle(fontSize: 13),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: const OutlineInputBorder(),
              ),
              items: widget.store.db.accounts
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
                      )))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    final previousAccId = _accId;
                    _accId = v;
                    final newAcc = widget.store.accById(v);
                    if (newAcc?.type == kCardType && newAcc?.card != null) {
                      _customIk = invKeyFor(newAcc!.card!, _resolveIsoDate());
                    } else {
                      _customIk = null;
                    }
                    if (_txType == 'transfer' &&
                        _catSelection == 'xfer:$v') {
                      if (previousAccId != v &&
                          widget.store.accById(previousAccId) != null) {
                        _catSelection = 'xfer:$previousAccId';
                      } else {
                        final others = widget.store
                            .transferDestinationAccounts(excludeId: _accId);
                        if (others.isNotEmpty) {
                          _catSelection = 'xfer:${others.first.id}';
                        }
                      }
                    }
                    _refreshTransferCrossRate();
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
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                border: const OutlineInputBorder(),
                suffixIconConstraints:
                    const BoxConstraints(minWidth: 28, maxHeight: 24),
                suffixIcon: IconButton(
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.calendar_month, size: 18),
                  tooltip: 'Escolher data no calendário',
                  onPressed: _pickDate,
                ),
              ),
              onChanged: (v) {
                _checkDateWarning();
                if (isCard && targetAcc != null && targetAcc.card != null) {
                  setState(() {
                    _customIk = invKeyFor(
                      targetAcc.card!,
                      _resolveIsoDate(),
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
            final d = _resolveIsoDate();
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
            final effectiveIk =
                opts.any((o) => o.key == selIk) ? selIk : opts.first.key;
            return DropdownButtonFormField<String>(
              key: ValueKey('edit_ik_${targetAcc.id}_$effectiveIk'),
              initialValue: effectiveIk,
              isExpanded: true,
              isDense: true,
              style: TextStyle(fontSize: 13, color: colors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'Fatura do Cartão (Competência)',
                labelStyle: TextStyle(fontSize: 13),
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(),
              ),
              items: opts
                  .map((o) => DropdownMenuItem(
                        value: o.key,
                        child: Text(
                          o.key == defaultIk
                              ? '${o.label} [Padrão]'
                              : o.label,
                          style: const TextStyle(fontSize: 13),
                        ),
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
        labelText: _txType == 'transfer'
            ? 'Favorecido / Descrição (Opcional)'
            : 'Favorecido / Descrição',
        isOptional: _txType == 'transfer',
        isExpenseFilter: _txType == 'transfer' ? null : _isExpense,
        errorText: _payeeError,
        onChanged: (val) {
          setState(() {
            _payeeCtrl.text = val;
            _payeeError = null;
          });
        },
      ),
      const SizedBox(height: 12),

      // Categoria OU Conta de Destino
      if (_txType == 'transfer') ...[
        Builder(builder: (context) {
          final destAccounts = List<Account>.from(
            widget.store.transferDestinationAccounts(excludeId: _accId),
          );
          final curDest = _catSelection.startsWith('xfer:')
              ? _catSelection.substring(5)
              : '';
          if (curDest.isNotEmpty &&
              curDest != _accId &&
              !destAccounts.any((a) => a.id == curDest)) {
            final hiddenDest = widget.store.accById(curDest);
            if (hiddenDest != null) {
              destAccounts.add(hiddenDest);
            }
          }
          final String? selectedDest =
              destAccounts.any((a) => a.id == curDest)
                  ? curDest
                  : (destAccounts.isNotEmpty ? destAccounts.first.id : null);

          return Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('edit_dest_${_accId}_$selectedDest'),
                  initialValue: selectedDest,
                  isExpanded: true,
                  isDense: true,
                  style: TextStyle(fontSize: 13, color: colors.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Conta de Destino da Transferência',
                    labelStyle: TextStyle(fontSize: 13),
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(),
                  ),
                  items: destAccounts
                      .map((a) => DropdownMenuItem(
                            value: a.id,
                            child: Text('⇄ Transferência: ${a.name}',
                                style: const TextStyle(fontSize: 13)),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _catSelection = 'xfer:$v';
                        _refreshTransferCrossRate();
                      });
                    }
                  },
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                icon: const Icon(Icons.swap_vert_rounded, size: 20),
                tooltip: 'Inverter origem e destino',
                visualDensity: VisualDensity.compact,
                onPressed: (selectedDest == null ||
                        selectedDest.isEmpty ||
                        selectedDest == _accId)
                    ? null
                    : () {
                        setState(() {
                          final previousAccId = _accId;
                          _accId = selectedDest;
                          _catSelection = 'xfer:$previousAccId';
                          final newAcc = widget.store.accById(_accId);
                          if (newAcc?.type == kCardType &&
                              newAcc?.card != null) {
                            _customIk =
                                invKeyFor(newAcc!.card!, _resolveIsoDate());
                          } else {
                            _customIk = null;
                          }
                          _refreshTransferCrossRate();
                        });
                      },
              ),
            ],
          );
        }),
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
                if (_splits.isNotEmpty && _splits.first.cat.isNotEmpty) {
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
                  setState(() => _catSelection = v);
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
                      TransactionSplit(cat: effectiveCat, amt: signed),
                      TransactionSplit(cat: effectiveCat, amt: 0),
                    ];
                  });
                },
                icon: const Icon(Icons.call_split_rounded, size: 16),
                label: const Text('Ratear', style: TextStyle(fontSize: 12)),
                style: OutlinedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                ),
              ),
            ),
          ],
        ),
      ],
              const SizedBox(height: 12),
              Builder(builder: (context) {
                final srcCur = targetAcc?.effectiveCurrency ?? 'BRL';
                final srcMeta = currencyMetaFor(srcCur);
                final isXfer = _catSelection.startsWith('xfer:');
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
                    if (widget.store.isPjSimplesEnabled) ...[
                      () {
                        final pjObligation =
                            widget.store.linkedPjObligationForTx(widget.tx.id);
                        if (pjObligation == null) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.accent.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: colors.accent.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.domain_rounded,
                                  size: 18,
                                  color: colors.accent,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Vinculado ao módulo Empresa & Simples Nacional',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        pjObligation.title,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        pjObligation.subtitle,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }(),
                    ],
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
                          key: ValueKey('edit_nf_link_${selectedValue ?? "none"}'),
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
                        dateIso: _resolveIsoDate(),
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
                        dateIso: _resolveIsoDate(),
                        amtCtrl: _amtCtrl,
                        rateCtrl: _rateCtrl,
                        colors: colors,
                        preserveInitialValue: true,
                      ),
                  ],
                );
              }),

              if (isSeries) ...[
                const SizedBox(height: 14),
                const Text(
                  'Escopo de Alteração na Série:',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 6),
                SegmentedButton<ScopeChoice>(
                  style: const ButtonStyle(
                    textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: const [
                    ButtonSegment(
                      value: ScopeChoice.only,
                      label: Text('Apenas este'),
                    ),
                    ButtonSegment(
                      value: ScopeChoice.forward,
                      label: Text('Este e futuros não conciliados'),
                    ),
                  ],
                  selected: {_scope},
                  onSelectionChanged: (s) => setState(() => _scope = s.first),
                ),
              ],
            ];

    final copyBtn = widget.tx.auto != true
        ? TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: colors.accent,
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: const Text('Copiar'),
            onPressed: () {
              Navigator.pop(context);
              showTransactionCopyModal(context, widget.store, widget.tx);
            },
          )
        : const SizedBox.shrink();

    final deleteBtn = TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: colors.expense,
        visualDensity: VisualDensity.compact,
      ),
      icon: const Icon(Icons.delete_outline, size: 17),
      label: const Text('Excluir'),
      onPressed: () {
        Navigator.pop(context);
        showDeleteTransactionDialog(context, widget.store, widget.tx);
      },
    );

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
            title: const Text(
              'Editar Lançamento',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            actions: [
              if (widget.tx.auto != true)
                IconButton(
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  tooltip: 'Copiar',
                  color: colors.accent,
                  onPressed: () {
                    Navigator.pop(context);
                    showTransactionCopyModal(context, widget.store, widget.tx);
                  },
                ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                tooltip: 'Excluir',
                color: colors.expense,
                onPressed: () {
                  Navigator.pop(context);
                  showDeleteTransactionDialog(context, widget.store, widget.tx);
                },
              ),
            ],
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
                          onPressed: _handleSave,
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
      title: const Text('Editar Lançamento'),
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
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      actions: [
        Row(
          children: [
            if (widget.tx.auto != true) copyBtn,
            if (widget.tx.auto != true) const SizedBox(width: 6),
            deleteBtn,
            const Spacer(),
            TextButton(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.check, size: 18),
              label: const Text('Salvar'),
              onPressed: _handleSave,
            ),
          ],
        ),
      ],
    );
  }
}

