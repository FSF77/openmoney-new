import 'dart:math';
import '../models/openmoney_models.dart';
import 'cash_flow_engine.dart';
import 'investment_engine.dart';

class SimplesNacionalEngine {
  static const int sublimitCents = 360000000; // R$ 3.600.000,00
  static const int simplesLimitCents = 480000000; // R$ 4.800.000,00
  static const int inssCeilingCents = 847555; // Teto INSS 2026: R$ 8.475,55
  static const int profitMonthlyExemptLimitCents =
      5000000; // Lei 15.270/2025: R$ 50.000,00/mês por sócio

  /// Calcula INSS (11% até o teto) e IRRF (isento <= R$ 5.000,00, tabela progressiva + redução Lei 15.270/2025)
  /// sobre o Pró-labore bruto em centavos.
  static ({int inssCents, int irrfCents, int netCents}) computeProLaboreTaxes(
    int grossCents,
  ) {
    if (grossCents <= 0) {
      return (inssCents: 0, irrfCents: 0, netCents: 0);
    }
    final inss = (min(grossCents, inssCeilingCents) * 0.11).round();
    int irrf = 0;
    if (grossCents > 500000) {
      // Desconto legal (INSS) ou simplificado mensal (R$ 607,20), o maior
      final deduction = max(inss, 60720);
      final base = max(0, grossCents - deduction);
      int rawIrrf = 0;
      if (base > 466468) {
        rawIrrf = max(0, (base * 0.275).round() - 90873);
      } else if (base > 375105) {
        rawIrrf = max(0, (base * 0.225).round() - 67549);
      } else if (base > 282665) {
        rawIrrf = max(0, (base * 0.15).round() - 39416);
      } else if (base > 242880) {
        rawIrrf = max(0, (base * 0.075).round() - 18216);
      }
      if (grossCents <= 735000) {
        final reduction = max(0, (97862 - (0.133145 * grossCents)).round());
        irrf = max(0, rawIrrf - reduction);
      } else {
        irrf = rawIrrf;
      }
    }
    final net = max(0, grossCents - inss - irrf);
    return (inssCents: inss, irrfCents: irrf, netCents: net);
  }

  /// Estima o Pró-labore bruto, INSS e IRRF correspondentes a um valor líquido
  /// informado no caixa, garantindo que `grossCents - inssCents - irrfCents == targetNetCents`.
  static ({int grossCents, int inssCents, int irrfCents, int netCents})
      computeProLaboreFromNet(int targetNetCents) {
    if (targetNetCents <= 0) {
      return (grossCents: 0, inssCents: 0, irrfCents: 0, netCents: 0);
    }
    int lo = targetNetCents;
    int hi = targetNetCents * 2 + 200000;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      final t = computeProLaboreTaxes(mid);
      if (t.netCents < targetNetCents) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    int bestGross = lo;
    var best = computeProLaboreTaxes(bestGross);
    if (best.netCents != targetNetCents && bestGross > targetNetCents) {
      final prev = computeProLaboreTaxes(bestGross - 1);
      if ((prev.netCents - targetNetCents).abs() <=
          (best.netCents - targetNetCents).abs()) {
        bestGross = bestGross - 1;
        best = prev;
      }
    }
    // Se houver diferença de 1 centavo por arredondamento da alíquota, ajusta
    // o INSS para preservar exatamente o líquido pago no caixa.
    final adjustedInss = max(0, bestGross - best.irrfCents - targetNetCents);
    return (
      grossCents: bestGross,
      inssCents: adjustedInss,
      irrfCents: best.irrfCents,
      netCents: targetNetCents,
    );
  }

  static const List<SimplesBracketInfo> anexo3Brackets = [
    SimplesBracketInfo(
      bracket: 1,
      minRbt12Cents: 0,
      maxRbt12Cents: 18000000,
      nominalRatePct: 6.00,
      deductionCents: 0,
    ),
    SimplesBracketInfo(
      bracket: 2,
      minRbt12Cents: 18000001,
      maxRbt12Cents: 36000000,
      nominalRatePct: 11.20,
      deductionCents: 936000,
    ),
    SimplesBracketInfo(
      bracket: 3,
      minRbt12Cents: 36000001,
      maxRbt12Cents: 72000000,
      nominalRatePct: 13.50,
      deductionCents: 1764000,
    ),
    SimplesBracketInfo(
      bracket: 4,
      minRbt12Cents: 72000001,
      maxRbt12Cents: 180000000,
      nominalRatePct: 16.00,
      deductionCents: 3564000,
    ),
    SimplesBracketInfo(
      bracket: 5,
      minRbt12Cents: 180000001,
      maxRbt12Cents: 360000000,
      nominalRatePct: 21.00,
      deductionCents: 12564000,
    ),
    SimplesBracketInfo(
      bracket: 6,
      minRbt12Cents: 360000001,
      maxRbt12Cents: 480000000,
      nominalRatePct: 33.00,
      deductionCents: 64800000,
    ),
  ];

  static const List<SimplesBracketInfo> anexo5Brackets = [
    SimplesBracketInfo(
      bracket: 1,
      minRbt12Cents: 0,
      maxRbt12Cents: 18000000,
      nominalRatePct: 15.50,
      deductionCents: 0,
    ),
    SimplesBracketInfo(
      bracket: 2,
      minRbt12Cents: 18000001,
      maxRbt12Cents: 36000000,
      nominalRatePct: 18.00,
      deductionCents: 450000,
    ),
    SimplesBracketInfo(
      bracket: 3,
      minRbt12Cents: 36000001,
      maxRbt12Cents: 72000000,
      nominalRatePct: 19.50,
      deductionCents: 990000,
    ),
    SimplesBracketInfo(
      bracket: 4,
      minRbt12Cents: 72000001,
      maxRbt12Cents: 180000000,
      nominalRatePct: 20.50,
      deductionCents: 1710000,
    ),
    SimplesBracketInfo(
      bracket: 5,
      minRbt12Cents: 180000001,
      maxRbt12Cents: 360000000,
      nominalRatePct: 23.00,
      deductionCents: 6210000,
    ),
    SimplesBracketInfo(
      bracket: 6,
      minRbt12Cents: 360000001,
      maxRbt12Cents: 480000000,
      nominalRatePct: 30.50,
      deductionCents: 54000000,
    ),
  ];

  static String addMonthsYM(String ym, int deltaMonths) {
    final parts = ym.split('-');
    final y = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 1) : 1;
    final totalMonths = y * 12 + (m - 1) + deltaMonths;
    final newY = totalMonths ~/ 12;
    final newM = (totalMonths % 12) + 1;
    return '${newY.toString().padLeft(4, '0')}-${newM.toString().padLeft(2, '0')}';
  }

  static int _monthsBetweenYM(String fromYM, String toYM) {
    final p1 = fromYM.split('-');
    final p2 = toYM.split('-');
    if (p1.length < 2 || p2.length < 2) return 999;
    final y1 = int.tryParse(p1[0]) ?? 2000;
    final m1 = int.tryParse(p1[1]) ?? 1;
    final y2 = int.tryParse(p2[0]) ?? 2000;
    final m2 = int.tryParse(p2[1]) ?? 1;
    return (y2 - y1) * 12 + (m2 - m1);
  }

  /// Vencimento oficial do DAS: dia 20 do mês seguinte à competência,
  /// postergado para o próximo dia útil bancário (ANBIMA) se cair em fim de semana/feriado.
  static String dasDueDateForMonth(String monthYM) {
    final nextYM = addMonthsYM(monthYM, 1);
    final parts = nextYM.split('-');
    final y = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 1) : 1;
    DateTime dt = DateTime(y, m, 20);
    while (!InvestmentEngine.isAnbimaBusinessDay(dt)) {
      dt = dt.add(const Duration(days: 1));
    }
    return isoFromDate(dt);
  }

  static SimplesBracketInfo findBracket(
    List<SimplesBracketInfo> table,
    int rbt12Cents,
  ) {
    final rbt = max(0, rbt12Cents);
    for (final b in table) {
      if (rbt <= b.maxRbt12Cents) return b;
    }
    return table.last;
  }

  /// Fórmula oficial: ((A * B) - C) / A
  static double computeEffectiveRate(
    List<SimplesBracketInfo> table,
    int rbt12Cents,
  ) {
    final b = findBracket(table, rbt12Cents);
    if (rbt12Cents <= 0 || b.deductionCents == 0) {
      return b.nominalRatePct / 100.0;
    }
    final rate =
        ((rbt12Cents * (b.nominalRatePct / 100.0)) - b.deductionCents) /
            rbt12Cents;
    return max(0.0, rate);
  }

  static PjInvoiceWithStatus resolveInvoiceStatus(
    PjInvoiceRecord inv, {
    required Map<String, Transaction> txById,
    required String todayIso,
  }) {
    if (inv.canceled) {
      return PjInvoiceWithStatus(
        invoice: inv,
        status: PjInvoiceReceiptStatus.canceled,
        receivedCents: 0,
        reconciledCents: 0,
        remainingCents: 0,
      );
    }
    int received = 0;
    int reconciled = 0;
    for (final tid in inv.linkedTxIds) {
      final tx = txById[tid];
      if (tx != null && tx.amt > 0) {
        received += tx.amt;
        if (tx.rec) {
          reconciled += tx.amt;
        }
      }
    }
    final remaining = max(0, inv.amountCents - reconciled);
    final PjInvoiceReceiptStatus status;
    if (inv.amountCents > 0 && reconciled >= inv.amountCents) {
      status = PjInvoiceReceiptStatus.received;
    } else if (reconciled > 0 || received > 0) {
      status = PjInvoiceReceiptStatus.partial;
    } else if (inv.expectedReceiptDate != null &&
        inv.expectedReceiptDate!.isNotEmpty &&
        inv.expectedReceiptDate!.compareTo(todayIso) < 0) {
      status = PjInvoiceReceiptStatus.overdue;
    } else {
      status = PjInvoiceReceiptStatus.pending;
    }
    return PjInvoiceWithStatus(
      invoice: inv,
      status: status,
      receivedCents: received,
      reconciledCents: reconciled,
      remainingCents: remaining,
    );
  }

  static ({int revenueCents, bool fromInvoices}) _monthRevenueFor(
    Database db,
    String ym,
  ) {
    final activeInvs = db.pjInvoices
        .where((i) => !i.canceled && i.competenceYM == ym)
        .toList();
    if (activeInvs.isNotEmpty) {
      final sum = activeInvs.fold<int>(0, (s, i) => s + i.amountCents);
      return (revenueCents: sum, fromInvoices: true);
    }
    final hist = db.pjProfile?.monthlyHistory[ym]?.grossRevenueCents ?? 0;
    return (revenueCents: hist, fromInvoices: false);
  }

  static ({int payrollCents, bool fromRecord}) _monthPayrollFor(
    Database db,
    String ym,
  ) {
    for (final p in db.pjPayrolls) {
      if (p.monthYM == ym) {
        return (payrollCents: p.totalFatorRPayrollCents, fromRecord: true);
      }
    }
    final hist = db.pjProfile?.monthlyHistory[ym]?.payrollGrossCents ?? 0;
    return (payrollCents: hist, fromRecord: false);
  }

  /// Retorna `true` a partir da competência `2027-01`, quando entram em vigor
  /// a LC nº 214/2025 e a Resolução CGSN nº 190/2026 (janela `[PA - 13 .. PA - 2]`).
  static bool isLag2027Window(String monthYM) =>
      monthYM.trim().compareTo('2027-01') >= 0;

  /// Retorna os offsets da janela móvel de 12 meses (`RBT12` e `FS12`):
  /// - Até `2026-12`: `[PA - 12 .. PA - 1]` (12 meses imediatamente anteriores);
  /// - A partir de `2027-01`: `[PA - 13 .. PA - 2]` (12 meses antecedentes ao mês anterior).
  static ({int startOffset, int endOffset}) windowOffsetsForMonth(
    String monthYM,
  ) {
    if (isLag2027Window(monthYM)) {
      return (startOffset: -13, endOffset: -2);
    }
    return (startOffset: -12, endOffset: -1);
  }

  static PjSimplesMonthSummary computeMonth(
    Database db,
    String monthYM, {
    String? todayIso,
  }) {
    final today = (todayIso != null && todayIso.isNotEmpty)
        ? todayIso
        : todayISO();
    final profile = db.pjProfile ?? PjSimplesProfile();
    final txById = {for (final t in db.txs) t.id: t};

    // 1. Janela oficial de 12 meses (RBT12 e FS12):
    //    - até 2026-12: [PA - 12 .. PA - 1]
    //    - a partir de 2027-01 (LC 214/2025 + CGSN 190/2026): [PA - 13 .. PA - 2]
    final use2027 = isLag2027Window(monthYM);
    final offsets = windowOffsetsForMonth(monthYM);
    final window = <PjMonthWindowEntry>[];
    int rawRbt12 = 0;
    int fs12 = 0;
    for (int offset = offsets.startOffset; offset <= offsets.endOffset; offset++) {
      final ym = addMonthsYM(monthYM, offset);
      final rev = _monthRevenueFor(db, ym);
      final pay = _monthPayrollFor(db, ym);
      rawRbt12 += rev.revenueCents;
      fs12 += pay.payrollCents;
      window.add(
        PjMonthWindowEntry(
          monthYM: ym,
          revenueCents: rev.revenueCents,
          payrollCents: pay.payrollCents,
          revenueFromInvoices: rev.fromInvoices,
          payrollFromRecords: pay.fromRecord,
        ),
      );
    }

    // 2. Receitas da competência atual (PA) por anexo
    final monthInvoicesRaw = db.pjInvoices
        .where((i) => i.competenceYM == monthYM)
        .toList()
      ..sort((a, b) {
        final dc = a.issueDate.compareTo(b.issueDate);
        if (dc != 0) return dc;
        return a.createdAt.compareTo(b.createdAt);
      });

    final monthInvoices = monthInvoicesRaw
        .map((inv) =>
            resolveInvoiceStatus(inv, txById: txById, todayIso: today))
        .toList();

    int revAnexo3 = 0;
    int revAnexo5FatorR = 0;
    int revAnexo5Pure = 0;
    int cashReceivedForInvoices = 0;
    int pendingReceivables = 0;

    final activeMonthInvoices =
        monthInvoices.where((w) => !w.invoice.canceled).toList();
    if (activeMonthInvoices.isNotEmpty) {
      for (final item in activeMonthInvoices) {
        final inv = item.invoice;
        switch (inv.annexMode) {
          case SimplesAnnexMode.anexo3:
            revAnexo3 += inv.amountCents;
            break;
          case SimplesAnnexMode.anexo5FatorR:
            revAnexo5FatorR += inv.amountCents;
            break;
          case SimplesAnnexMode.anexo5Pure:
            revAnexo5Pure += inv.amountCents;
            break;
        }
        cashReceivedForInvoices += item.reconciledCents;
        pendingReceivables += item.remainingCents;
      }
    } else {
      final histRev = profile.monthlyHistory[monthYM]?.grossRevenueCents ?? 0;
      if (histRev > 0) {
        switch (profile.defaultAnnexMode) {
          case SimplesAnnexMode.anexo3:
            revAnexo3 = histRev;
            break;
          case SimplesAnnexMode.anexo5FatorR:
            revAnexo5FatorR = histRev;
            break;
          case SimplesAnnexMode.anexo5Pure:
            revAnexo5Pure = histRev;
            break;
        }
      }
    }

    final totalMonthRev = revAnexo3 + revAnexo5FatorR + revAnexo5Pure;
    final currentMonthPay = _monthPayrollFor(db, monthYM).payrollCents;

    // 3. Proporcionalização opcional de RBT12 para empresas com < 12 meses de abertura
    //    e regra 2027 (CGSN 190/2026) de Fator R fixo em 28% nos 2 primeiros meses.
    int effectiveRbt12 = rawRbt12;
    bool isProportionalized = false;
    bool isStartupFixedFatorR = false;
    final opening = profile.openingDate;
    if (opening != null && opening.length >= 7) {
      final openingYM = opening.substring(0, 7);
      final activeMonthsPrior = _monthsBetweenYM(openingYM, monthYM);
      if (use2027) {
        if (activeMonthsPrior == 0 || activeMonthsPrior == 1) {
          isStartupFixedFatorR = true;
          if (activeMonthsPrior == 0) {
            effectiveRbt12 = totalMonthRev * 12;
          } else {
            final openingMonthRev = _monthRevenueFor(db, openingYM).revenueCents;
            effectiveRbt12 =
                (openingMonthRev > 0 ? openingMonthRev : totalMonthRev) * 12;
          }
          isProportionalized = true;
        } else if (activeMonthsPrior >= 2 && activeMonthsPrior <= 12) {
          final activeMonthsInWindow = activeMonthsPrior - 1;
          final openingEntrySum = window
              .where((w) => w.monthYM.compareTo(openingYM) >= 0)
              .fold<int>(0, (s, w) => s + w.revenueCents);
          effectiveRbt12 =
              ((openingEntrySum / activeMonthsInWindow) * 12).round();
          isProportionalized = true;
        }
      } else {
        if (activeMonthsPrior == 0) {
          effectiveRbt12 = totalMonthRev * 12;
          isProportionalized = true;
        } else if (activeMonthsPrior > 0 && activeMonthsPrior < 12) {
          final openingEntrySum = window
              .where((w) => w.monthYM.compareTo(openingYM) >= 0)
              .fold<int>(0, (s, w) => s + w.revenueCents);
          effectiveRbt12 = ((openingEntrySum / activeMonthsPrior) * 12).round();
          isProportionalized = true;
        }
      }
    }

    // 4. Fator R = FS12 / RBT12 (>= 28,00% migra Anexo V Fator R -> Anexo III)
    final double fatorR = isStartupFixedFatorR
        ? 0.28
        : (effectiveRbt12 > 0
            ? fs12 / effectiveRbt12
            : (fs12 > 0 ? 1.0 : 0.0));
    final bool qualifiesFatorR = isStartupFixedFatorR
        ? true
        : (effectiveRbt12 > 0
            ? (fs12 * 100 >= effectiveRbt12 * 28)
            : (fs12 > 0));

    // 5. Faixas, alíquotas efetivas e apuração do DAS
    final b3 = findBracket(anexo3Brackets, effectiveRbt12);
    final b5 = findBracket(anexo5Brackets, effectiveRbt12);
    final rate3 = computeEffectiveRate(anexo3Brackets, effectiveRbt12);
    final rate5 = computeEffectiveRate(anexo5Brackets, effectiveRbt12);

    final das3 = (revAnexo3 * rate3).round();
    final das5FatorR =
        (revAnexo5FatorR * (qualifiesFatorR ? rate3 : rate5)).round();
    final das5Pure = (revAnexo5Pure * rate5).round();
    final totalDas = das3 + das5FatorR + das5Pure;

    final dasIfAll3 = (totalMonthRev * rate3).round();
    final dasIfAll5 = (totalMonthRev * rate5).round();
    final fatorRSavings = revAnexo5FatorR > 0
        ? max(
            0,
            (revAnexo5FatorR * rate5).round() -
                (revAnexo5FatorR * rate3).round(),
          )
        : 0;

    // 6. Status da guia DAS
    final dueDate = dasDueDateForMonth(monthYM);
    PjDasRecord? dasRec;
    for (final d in db.pjDasRecords) {
      if (d.monthYM == monthYM) {
        dasRec = d;
        break;
      }
    }
    final PjDasStatus dasStatus;
    if (dasRec != null && dasRec.isPaid) {
      dasStatus = PjDasStatus.paid;
    } else if (totalMonthRev <= 0 && totalDas <= 0) {
      dasStatus = PjDasStatus.noRevenue;
    } else if (dueDate.compareTo(today) < 0) {
      dasStatus = PjDasStatus.overdue;
    } else {
      dasStatus = PjDasStatus.pending;
    }

    // 7. Simulador preventivo do Fator R para a primeira competência futura
    //    cuja janela inclui `monthYM`:
    //    - até 2026-11: PA + 1
    //    - em 2026-12 (pois 2027-01 exclui 2026-12) e a partir de 2027-01: PA + 2
    final nextYM = addMonthsYM(monthYM, 1);
    final simTargetYM = isLag2027Window(nextYM) ? addMonthsYM(monthYM, 2) : nextYM;
    int prior11Rev = 0;
    int prior11Pay = 0;
    for (int offset = -11; offset <= -1; offset++) {
      final ym = addMonthsYM(monthYM, offset);
      prior11Rev += _monthRevenueFor(db, ym).revenueCents;
      prior11Pay += _monthPayrollFor(db, ym).payrollCents;
    }
    final nextRbt12 = prior11Rev + totalMonthRev;
    final requiredTotalFs12 =
        nextRbt12 > 0 ? ((nextRbt12 * 28) + 99) ~/ 100 : 0;
    final recommendedPay = max(0, requiredTotalFs12 - prior11Pay);
    final additionalNeeded = max(0, recommendedPay - currentMonthPay);
    final projectedNextFs12 = prior11Pay + currentMonthPay;
    final projectedNextFatorR =
        nextRbt12 > 0 ? projectedNextFs12 / nextRbt12 : 0.0;
    final willQualifyNext = nextRbt12 > 0
        ? (projectedNextFs12 * 100 >= nextRbt12 * 28)
        : (projectedNextFs12 > 0);

    return PjSimplesMonthSummary(
      monthYM: monthYM,
      window12Months: window,
      rawRbt12Cents: rawRbt12,
      effectiveRbt12Cents: effectiveRbt12,
      isProportionalized: isProportionalized,
      fs12Cents: fs12,
      fatorR: fatorR,
      qualifiesFatorR: qualifiesFatorR,
      anexo3Bracket: b3,
      anexo5Bracket: b5,
      anexo3EffectiveRate: rate3,
      anexo5EffectiveRate: rate5,
      revenueAnexo3Cents: revAnexo3,
      revenueAnexo5FatorRCents: revAnexo5FatorR,
      revenueAnexo5PureCents: revAnexo5Pure,
      totalMonthRevenueCents: totalMonthRev,
      currentMonthPayrollCents: currentMonthPay,
      dasAnexo3Cents: das3,
      dasAnexo5FatorRCents: das5FatorR,
      dasAnexo5PureCents: das5Pure,
      totalDasCents: totalDas,
      dasIfAllAnexo3Cents: dasIfAll3,
      dasIfAllAnexo5Cents: dasIfAll5,
      fatorRSavingsCents: fatorRSavings,
      dueDate: dueDate,
      dasRecord: dasRec,
      dasStatus: dasStatus,
      invoices: monthInvoices,
      cashReceivedForInvoicesCents: cashReceivedForInvoices,
      pendingReceivablesCents: pendingReceivables,
      exceededSublimit: effectiveRbt12 > sublimitCents,
      exceededSimplesLimit: effectiveRbt12 > simplesLimitCents,
      nextMonthSimulation: PjFatorRSimulation(
        nextMonthYM: simTargetYM,
        nextRbt12Cents: nextRbt12,
        prior11PayrollCents: prior11Pay,
        currentMonthPayrollCents: currentMonthPay,
        requiredTotalFs12Cents: requiredTotalFs12,
        recommendedPayrollInCurrentMonthCents: recommendedPay,
        additionalPayrollNeededCents: additionalNeeded,
        projectedNextFatorR: projectedNextFatorR,
        willQualifyWithCurrentPayroll: willQualifyNext,
      ),
    );
  }

  static PjSimplesYearSummary computeYear(
    Database db,
    int year, {
    String? todayIso,
  }) {
    final months = <PjSimplesMonthSummary>[];
    int totalRev = 0;
    int totalCash = 0;
    int totalPay = 0;
    int totalDasCalc = 0;
    int totalDasPaid = 0;

    for (int m = 1; m <= 12; m++) {
      final ym = '$year-${m.toString().padLeft(2, '0')}';
      final s = computeMonth(db, ym, todayIso: todayIso);
      months.add(s);
      totalRev += s.totalMonthRevenueCents;
      totalCash += s.cashReceivedForInvoicesCents;
      totalPay += s.currentMonthPayrollCents;
      totalDasCalc += s.totalDasCents;
      if (s.dasRecord != null && s.dasRecord!.isPaid) {
        totalDasPaid += s.dasRecord!.paidAmountCents;
      }
    }

    return PjSimplesYearSummary(
      year: year,
      months: months,
      annualGrossRevenueCents: totalRev,
      annualCashReceivedFromInvoicesCents: totalCash,
      annualPayrollCents: totalPay,
      annualDasCalculatedCents: totalDasCalc,
      annualDasPaidCents: totalDasPaid,
    );
  }

  /// Retorna o próximo número sequencial de NF com base na maior numeração
  /// da competência mais recente até [referenceMonthYM] (suportando reinício de
  /// série/numeração entre meses).
  static String nextInvoiceNumber(
    List<PjInvoiceRecord> invoices, {
    String? referenceMonthYM,
  }) {
    final refYM =
        (referenceMonthYM != null && referenceMonthYM.trim().length >= 7)
            ? referenceMonthYM.trim().substring(0, 7)
            : null;

    final entries = <({String ym, int num})>[];
    for (final inv in invoices) {
      final raw = inv.number.trim();
      if (raw.isEmpty) continue;
      final match = RegExp(r'(\d+)$').firstMatch(raw);
      if (match == null) continue;
      final parsed = int.tryParse(match.group(1)!);
      if (parsed == null) continue;

      final ym = inv.competenceYM.trim().length >= 7
          ? inv.competenceYM.trim().substring(0, 7)
          : (inv.issueDate.trim().length >= 7
              ? inv.issueDate.trim().substring(0, 7)
              : '');
      if (refYM != null && ym.isNotEmpty && ym.compareTo(refYM) > 0) {
        continue;
      }
      entries.add((ym: ym, num: parsed));
    }

    if (entries.isEmpty) return '1';

    String latestYM = '';
    for (final e in entries) {
      if (e.ym.compareTo(latestYM) > 0) {
        latestYM = e.ym;
      }
    }

    int maxNum = 0;
    for (final e in entries) {
      if (e.ym == latestYM && e.num > maxNum) {
        maxNum = e.num;
      }
    }
    return '${maxNum + 1}';
  }

  /// Calcula a data padrão prevista de recebimento (`YYYY-MM-DD`) a partir da data
  /// de emissão, do dia configurado (`1..31`) e do deslocamento de meses (`0` = mesmo mês).
  static String? computeDefaultReceiptDateIso({
    required String issueDateIso,
    required int? defaultReceiptDay,
    int defaultReceiptMonthOffset = 0,
  }) {
    if (defaultReceiptDay == null ||
        defaultReceiptDay < 1 ||
        defaultReceiptDay > 31) {
      return null;
    }
    final parsed = DateTime.tryParse(issueDateIso.trim());
    if (parsed == null) return null;
    final targetMonth =
        DateTime(parsed.year, parsed.month + defaultReceiptMonthOffset, 1);
    final lastDay = DateTime(targetMonth.year, targetMonth.month + 1, 0).day;
    final day = defaultReceiptDay.clamp(1, lastDay);
    return '${targetMonth.year.toString().padLeft(4, '0')}-'
        '${targetMonth.month.toString().padLeft(2, '0')}-'
        '${day.toString().padLeft(2, '0')}';
  }

  /// Projeta uma data (`YYYY-MM-DD`) para a competência alvo (`YYYY-MM`),
  /// preservando o dia com ajuste seguro ao último dia do mês.
  static String shiftDateToMonthYM(String sourceDateIso, String targetYM) {
    final parts = targetYM.split('-');
    final y = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 1) : 1;
    final parsed = DateTime.tryParse(sourceDateIso.trim());
    final srcDay = parsed?.day ?? 1;
    final lastDay = DateTime(y, m + 1, 0).day;
    final day = srcDay.clamp(1, lastDay);
    return '${y.toString().padLeft(4, '0')}-'
        '${m.toString().padLeft(2, '0')}-'
        '${day.toString().padLeft(2, '0')}';
  }

  /// Consolida distribuições/antecipações de lucros no ano, radar mensal de R$ 50.000/sócio
  /// (Lei 15.270/2025) e lucro operacional estimado disponível.
  static PjProfitDistributionSummary computeProfitDistributionSummary(
    Database db,
    int year, {
    required String selectedMonthYM,
  }) {
    final yearPrefix = '$year-';
    final yearSummary = computeYear(db, year);
    final profile = db.pjProfile ?? PjSimplesProfile();
    final profitCat = profile.defaultProfitDistributionCategory.trim();
    final billingCat = profile.defaultBillingCategory.trim();
    final proLaboreCat = profile.defaultProLaboreCategory.trim();
    final dasCat = profile.defaultDasCategory.trim();
    final inssCat = profile.defaultInssCategory.trim();
    final irrfCat = profile.defaultIrrfCategory.trim();

    int monthTotal = 0;
    int yearTotal = 0;
    int yearAnticipations = 0;
    int yearClosed = 0;
    final monthByPartner = <String, int>{};
    final yearByPartner = <String, int>{};
    final monthlyDistributed = <String, int>{};

    final invoiceLinkedTxIds = <String>{
      for (final inv in db.pjInvoices) ...inv.linkedTxIds,
    };

    final excludedTxIds = <String>{
      for (final d in db.pjDasRecords)
        if (d.linkedTxId != null && d.linkedTxId!.isNotEmpty) d.linkedTxId!,
      for (final p in db.pjPayrolls) ...[
        if (p.proLaboreTxId != null && p.proLaboreTxId!.isNotEmpty)
          p.proLaboreTxId!,
        if (p.inssTxId != null && p.inssTxId!.isNotEmpty) p.inssTxId!,
        if (p.irrfTxId != null && p.irrfTxId!.isNotEmpty) p.irrfTxId!,
        ...p.linkedTxIds,
      ],
      for (final l in db.pjProfitDistributions)
        if (l.linkedTxId != null && l.linkedTxId!.isNotEmpty) l.linkedTxId!,
    };

    for (final rec in db.pjProfitDistributions) {
      final pDate = rec.paymentDate.trim();
      final pYM = pDate.length >= 7 ? pDate.substring(0, 7) : rec.competenceYM;
      final partner = rec.partnerName.trim().isNotEmpty
          ? rec.partnerName.trim()
          : 'Sócio';
      if (pYM.startsWith(yearPrefix)) {
        yearTotal += rec.amountCents;
        if (rec.isAnticipation) {
          yearAnticipations += rec.amountCents;
        } else {
          yearClosed += rec.amountCents;
        }
        yearByPartner[partner] =
            (yearByPartner[partner] ?? 0) + rec.amountCents;
        monthlyDistributed[pYM] =
            (monthlyDistributed[pYM] ?? 0) + rec.amountCents;
      }
      if (pYM == selectedMonthYM) {
        monthTotal += rec.amountCents;
        monthByPartner[partner] =
            (monthByPartner[partner] ?? 0) + rec.amountCents;
      }
    }

    final exceeded50k = monthByPartner.entries
        .where((e) => e.value > profitMonthlyExemptLimitCents)
        .map((e) => e.key)
        .toList()
      ..sort();

    int operatingExpenses = 0;
    int otherFinancialIncome = 0;
    for (final t in db.txs) {
      if (isTransferTransaction(t)) continue;
      if (!t.date.startsWith(yearPrefix)) continue;

      final lowerText = '${t.payee} ${t.memo}'.toLowerCase();
      for (final s in t.effectiveSplits) {
        if (s.amt > 0) {
          if (!invoiceLinkedTxIds.contains(t.id) &&
              (billingCat.isEmpty || s.cat != billingCat)) {
            otherFinancialIncome += s.amt;
          }
          continue;
        }

        if (s.amt >= 0) continue;
        if (excludedTxIds.contains(t.id)) continue;
        if (profitCat.isNotEmpty && s.cat == profitCat) continue;
        if (proLaboreCat.isNotEmpty && s.cat == proLaboreCat) continue;
        if (dasCat.isNotEmpty && s.cat == dasCat) {
          if (dasCat != 'Impostos e Taxas' ||
              lowerText.contains('das') ||
              lowerText.contains('simples') ||
              lowerText.contains('pgdas')) {
            continue;
          }
        }
        if (inssCat.isNotEmpty && s.cat == inssCat) {
          if (inssCat != 'Impostos e Taxas' ||
              lowerText.contains('inss') ||
              lowerText.contains('gps') ||
              lowerText.contains('irrf') ||
              lowerText.contains('pro-labore') ||
              lowerText.contains('pró-labore') ||
              lowerText.contains('darf')) {
            continue;
          }
        }
        if (irrfCat.isNotEmpty && s.cat == irrfCat) {
          if (irrfCat != 'Impostos e Taxas' ||
              lowerText.contains('irrf') ||
              lowerText.contains('darf') ||
              lowerText.contains('pro-labore') ||
              lowerText.contains('pró-labore')) {
            continue;
          }
        }
        operatingExpenses += s.amt.abs();
      }
    }

    final annualDasEffective = yearSummary.annualDasEffectiveCents;
    final estimatedNetProfit = yearSummary.annualGrossRevenueCents +
        otherFinancialIncome -
        annualDasEffective -
        yearSummary.annualPayrollCents -
        operatingExpenses;
    final estimatedAvailableMargin = estimatedNetProfit - yearTotal;
    final presumed32 = max(
      0,
      (yearSummary.annualGrossRevenueCents * 0.32).round() - annualDasEffective,
    );

    return PjProfitDistributionSummary(
      year: year,
      selectedMonthYM: selectedMonthYM,
      monthTotalDistributedCents: monthTotal,
      yearTotalDistributedCents: yearTotal,
      yearAnticipationsCents: yearAnticipations,
      yearClosedProfitsCents: yearClosed,
      monthByPartnerCents: monthByPartner,
      yearByPartnerCents: yearByPartner,
      exceededMonthly50kPartners: exceeded50k,
      estimatedOperatingExpensesCents: operatingExpenses,
      estimatedNetProfitCents: estimatedNetProfit,
      estimatedAvailableMarginCents: estimatedAvailableMargin,
      presumed32ProfitLimitCents: presumed32,
      monthlyDistributedCents: monthlyDistributed,
    );
  }
}
