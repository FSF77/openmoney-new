part of 'account_ledger_view.dart';

extension _AccountLedgerQuickEntryExt on _AccountLedgerViewState {
  void _applyQuickRateDisplay(double rateToBrl, String sourceLabel) {
    final baseCur = widget.store.baseCurrency;
    final baseBrl = baseCur == 'BRL' ? 1.0 : widget.store.rateToBrl(baseCur);
    final displayRate = baseBrl > 0 ? (rateToBrl / baseBrl) : rateToBrl;
    _quickRateCtrl.text = displayRate.toStringAsFixed(4).replaceAll('.', ',');
    _quickRateSourceLabel = sourceLabel;
  }

  void _syncQuickRateForDate() {
    final accCur = widget.account.effectiveCurrency;
    final baseCur = widget.store.baseCurrency;
    if (accCur == 'BRL' || accCur == baseCur) {
      _quickRateCtrl.clear();
      _quickRateSourceLabel = '';
      return;
    }
    final iso = _resolveIsoDate();
    if (iso.compareTo(todayISO()) < 0) {
      final xfer = widget.store.lastTransferRateForAccount(
        widget.account.id,
        onOrBeforeDate: iso,
      );
      if (xfer != null && xfer.rateToBrl > 0) {
        _applyQuickRateDisplay(xfer.rateToBrl, 'Transf. ${fmtDate(xfer.date)}');
        return;
      }
      final cached = CurrencyRateService.cachedHistoricalRate(accCur, iso);
      if (cached != null && cached.rateToBrl > 0) {
        _applyQuickRateDisplay(
          cached.rateToBrl,
          '${cached.source} ${fmtDate(cached.quoteDateIso)}',
        );
        return;
      }
      _applyQuickRateDisplay(widget.store.rateToBrl(accCur), 'Cotação atual');
      CurrencyRateService.fetchHistoricalRateToBrl(accCur, iso).then((res) {
        if (!mounted || res == null || res.rateToBrl <= 0) return;
        if (_quickRateEditedManually) return;
        if (_resolveIsoDate() != iso || widget.account.effectiveCurrency != accCur) {
          return;
        }
        _updateState(() {
          _applyQuickRateDisplay(
            res.rateToBrl,
            '${res.source} ${fmtDate(res.quoteDateIso)}',
          );
        });
      });
    } else {
      _applyQuickRateDisplay(widget.store.rateToBrl(accCur), 'Cotação atual');
    }
  }

  String _resolveIsoDate() {
    final raw = _dateCtrl.text.trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) return raw;
    final parts = raw.split('/');
    if (parts.length == 3) {
      return '${parts[2].padLeft(4, '0')}-${parts[1].padLeft(2, '0')}-${parts[0].padLeft(2, '0')}';
    }
    return todayISO();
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
      _updateState(() {
        final newIso = isoFromDate(picked);
        _dateCtrl.text = fmtDate(newIso);
        final acc = widget.account;
        if (acc.type == kCardType && acc.card != null) {
          _customIk = invKeyFor(acc.card!, newIso);
        }
        if (!_quickRateEditedManually) {
          _syncQuickRateForDate();
        }
      });
    }
  }

  void _onPayeeChanged(String val) {
    final clean = val.trim();
    final list = widget.store.payeeSuggestions(val, isExpense: _isExpense);
    final match = widget.store.exactPayeeLastCategory(clean, isExpense: _isExpense);
    _updateState(() {
      _suggestions = list;
      if (match != null) {
        _isExpense = match.isExpense;
        if (match.category.isNotEmpty) {
          _catSelection = match.category;
        }
      }
    });
  }

  void _applySuggestion(PayeeSuggestion s) {
    _updateState(() {
      _payeeCtrl.text = s.name;
      _isExpense = s.isExpense;
      if (s.category.isNotEmpty) {
        _catSelection = s.category;
      } else {
        _syncDefaultCategory();
      }
      _suggestions = [];
    });
  }

  Future<void> _submitQuickEntry() async {
    if (widget.account.isInactive) return;
    final payee = _payeeCtrl.text.trim();
    final absCents = (parseCents(_amtCtrl.text) ?? 0).abs();
    if (payee.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecione ou crie um favorecido antes de salvar.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    if (absCents == 0) return;

    final dateVal = validateTransactionDate(_dateCtrl.text);
    if (!dateVal.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(dateVal.error ?? 'A data informada é inválida.'),
          backgroundColor: Colors.redAccent,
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

    final signedAmt = _isExpense ? -absCents : absCents;
    final isoDate = dateVal.isoDate!;

    double? txRate;
    final accCur = widget.account.effectiveCurrency;
    final baseCur = widget.store.baseCurrency;
    if (accCur != 'BRL' && accCur != baseCur) {
      final parsedRate = _parseQuickRate(_quickRateCtrl.text);
      if (parsedRate != null && parsedRate > 0) {
        final baseBrl = baseCur == 'BRL' ? 1.0 : widget.store.rateToBrl(baseCur);
        txRate = baseCur == 'BRL' ? parsedRate : (parsedRate * baseBrl);
      }
    }

    final warning = widget.store.checkBudgetExceeded(
      accId: widget.account.id,
      date: isoDate,
      catSelection: _catSelection,
      signedAmt: signedAmt,
      payee: payee,
      mode: _mode,
      installments: _installments,
      txRate: txRate,
    );

    if (warning != null && mounted) {
      final proceed = await showBudgetExceededDialog(context, warning);
      if (!proceed) return;
    }

    widget.store.addTransaction(
      accId: widget.account.id,
      date: isoDate,
      payee: payee,
      catSelection: _catSelection,
      memo: _memoCtrl.text.trim(),
      signedAmt: signedAmt,
      mode: _mode,
      freq: _freq,
      installments: _installments,
      customIk: _customIk,
      txRate: txRate,
    );

    if (!mounted) return;
    _updateState(() {
      _payeeCtrl.clear();
      _memoCtrl.clear();
      _amtCtrl.clear();
      _customIk = null;
      _quickRateEditedManually = false;
      _syncQuickRateForDate();
      _mode = 'single';
      _suggestions = [];
      _mobileShowQuickEntry = false;
    });
  }

  ({String text, Color color, IconData icon})? _invoiceStatusInfo(
    InvoiceSummary summary,
    OpenMoneyColors colors,
  ) {
    final today = todayISO();
    if (summary.isFullyPaid) {
      return (text: 'LIQUIDADA', color: colors.income, icon: Icons.verified);
    }
    if (summary.remainingCents > 0 && today.compareTo(summary.dueDate) > 0) {
      return (
        text: 'VENCIDA',
        color: colors.expense,
        icon: Icons.warning_amber_rounded,
      );
    }
    if (summary.remainingCents > 0 &&
        today.compareTo(summary.closeDate) >= 0 &&
        today.compareTo(summary.dueDate) <= 0) {
      return (
        text: 'FECHADA',
        color: colors.warning,
        icon: Icons.lock_clock_outlined,
      );
    }
    if (summary.chargesCents > 0 || today.compareTo(summary.closeDate) < 0) {
      return (
        text: 'ABERTA',
        color: colors.accent,
        icon: Icons.credit_card_outlined,
      );
    }
    return null;
  }

  Widget? _buildOverlapSwitchChip(
    Account acc,
    ({
      String closedIk,
      InvoiceSummary closedSummary,
      String nextIk,
      InvoiceSummary nextSummary,
    })? overlap,
    OpenMoneyColors colors,
  ) {
    if (overlap == null) return null;
    final currentMonth = widget.store.month;
    final String label;
    final String targetIk;
    if (currentMonth == overlap.closedIk) {
      label =
          'Próxima (${fmtMonth(overlap.nextIk)}): ${formatCurrency(overlap.nextSummary.remainingCents, acc.effectiveCurrency)} →';
      targetIk = overlap.nextIk;
    } else if (currentMonth == overlap.nextIk) {
      label =
          '← Fatura fechada (${fmtMonth(overlap.closedIk)}): ${formatCurrency(overlap.closedSummary.remainingCents, acc.effectiveCurrency)} · vence ${fmtDate(overlap.closedSummary.dueDate)}';
      targetIk = overlap.closedIk;
    } else {
      return null;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => widget.store.month = targetIk,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: colors.accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.accent.withValues(alpha: 0.35)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: colors.accent,
          ),
        ),
      ),
    );
  }

}
