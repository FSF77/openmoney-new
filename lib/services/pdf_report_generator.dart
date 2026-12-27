import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../models/openmoney_models.dart';
import '../services/agenda_engine.dart';
import '../services/investment_engine.dart';
import '../services/native_file_picker.dart';
import '../store/money_store.dart';
import 'platform_io.dart';

/// Construtor nativo de documentos PDF 1.4 vetoriais em página A4 (595.28 x 841.89 pt ou horizontal)
class _SimpleA4PdfDocument {
  static const double pageWidth = 595.28;
  static const double pageHeight = 841.89;

  final bool isLandscape;
  double get effectiveWidth => isLandscape ? pageHeight : pageWidth;
  double get effectiveHeight => isLandscape ? pageWidth : pageHeight;

  final List<StringBuffer> _pages = [];
  late StringBuffer _current;

  _SimpleA4PdfDocument({this.isLandscape = false}) {
    newPage();
  }

  void newPage() {
    _current = StringBuffer();
    _pages.add(_current);
  }

  int get pageCount => _pages.length;

  static const Map<int, int> _unicodeToWinAnsi = {
    0x20AC: 0x80, // €
    0x201A: 0x82, // ‚
    0x0192: 0x83, // ƒ
    0x201E: 0x84, // „
    0x2026: 0x85, // …
    0x2020: 0x86, // †
    0x2021: 0x87, // ‡
    0x02C6: 0x88, // ˆ
    0x2030: 0x89, // ‰
    0x0160: 0x8A, // Š
    0x2039: 0x8B, // ‹
    0x0152: 0x8C, // Œ
    0x017D: 0x8E, // Ž
    0x2018: 0x91, // ‘
    0x2019: 0x92, // ’
    0x201C: 0x93, // “
    0x201D: 0x94, // ”
    0x2022: 0x95, // •
    0x2013: 0x96, // –
    0x2014: 0x97, // —
    0x02DC: 0x98, // ˜
    0x2122: 0x99, // ™
    0x0161: 0x9A, // š
    0x203A: 0x9B, // ›
    0x0153: 0x9C, // œ
    0x017E: 0x9E, // ž
    0x0178: 0x9F, // Ÿ
  };

  /// Converte string UTF-8 para literal PDF em WinAnsiEncoding (CP1252 / Latin-1)
  static String _pdfStr(String input) {
    final sanitized = input
        .replaceAll('↳', '›')
        .replaceAll('☑', '[x]')
        .replaceAll('☐', '[ ]')
        .replaceAll('✓', 'OK')
        .replaceAll('₲', 'Gs');

    final sb = StringBuffer('(');
    for (final rune in sanitized.runes) {
      final winAnsiByte = _unicodeToWinAnsi[rune];
      if (winAnsiByte != null) {
        final oct = winAnsiByte.toRadixString(8).padLeft(3, '0');
        sb.write('\\$oct');
      } else if (rune >= 0x20 && rune <= 0x7E) {
        if (rune == 0x28 || rune == 0x29 || rune == 0x5C) {
          sb.write('\\');
        }
        sb.writeCharCode(rune);
      } else if (rune >= 0xA0 && rune <= 0xFF) {
        final oct = rune.toRadixString(8).padLeft(3, '0');
        sb.write('\\$oct');
      } else {
        sb.write('?');
      }
    }
    sb.write(')');
    return sb.toString();
  }

  /// Coordenada Y de topo (0 no topo da página A4) para coordenada PDF (0 na base)
  double _y(double topY) => effectiveHeight - topY;

  void fillRect(
    double x,
    double topY,
    double w,
    double h, {
    required double r,
    required double g,
    required double b,
  }) {
    final pdfY = _y(topY + h);
    _current.writeln(
      '${r.toStringAsFixed(3)} ${g.toStringAsFixed(3)} ${b.toStringAsFixed(3)} rg',
    );
    _current.writeln(
      '${x.toStringAsFixed(2)} ${pdfY.toStringAsFixed(2)} ${w.toStringAsFixed(2)} ${h.toStringAsFixed(2)} re f',
    );
  }

  void strokeRect(
    double x,
    double topY,
    double w,
    double h, {
    required double r,
    required double g,
    required double b,
    double lineWidth = 0.6,
  }) {
    final pdfY = _y(topY + h);
    _current.writeln('${lineWidth.toStringAsFixed(2)} w');
    _current.writeln(
      '${r.toStringAsFixed(3)} ${g.toStringAsFixed(3)} ${b.toStringAsFixed(3)} RG',
    );
    _current.writeln(
      '${x.toStringAsFixed(2)} ${pdfY.toStringAsFixed(2)} ${w.toStringAsFixed(2)} ${h.toStringAsFixed(2)} re S',
    );
  }

  void drawLine(
    double x1,
    double topY1,
    double x2,
    double topY2, {
    required double r,
    required double g,
    required double b,
    double lineWidth = 0.6,
  }) {
    _current.writeln('${lineWidth.toStringAsFixed(2)} w');
    _current.writeln(
      '${r.toStringAsFixed(3)} ${g.toStringAsFixed(3)} ${b.toStringAsFixed(3)} RG',
    );
    _current.writeln(
      '${x1.toStringAsFixed(2)} ${_y(topY1).toStringAsFixed(2)} m ${x2.toStringAsFixed(2)} ${_y(topY2).toStringAsFixed(2)} l S',
    );
  }

  void drawText(
    String text,
    double x,
    double topY, {
    double fontSize = 9,
    bool bold = false,
    double r = 0.06,
    double g = 0.09,
    double b = 0.16,
    int? maxChars,
  }) {
    var t = text;
    if (maxChars != null && t.length > maxChars) {
      t = '${t.substring(0, maxChars - 1)}...';
    }
    final fontRef = bold ? '/F2' : '/F1';
    final pdfY = _y(topY);
    _current.writeln('BT');
    _current.writeln(
      '${r.toStringAsFixed(3)} ${g.toStringAsFixed(3)} ${b.toStringAsFixed(3)} rg',
    );
    _current.writeln('$fontRef ${fontSize.toStringAsFixed(2)} Tf');
    _current.writeln('${x.toStringAsFixed(2)} ${pdfY.toStringAsFixed(2)} Td');
    _current.writeln('${_pdfStr(t)} Tj');
    _current.writeln('ET');
  }

  void drawTextRight(
    String text,
    double rightX,
    double topY, {
    double fontSize = 9,
    bool bold = false,
    double r = 0.06,
    double g = 0.09,
    double b = 0.16,
  }) {
    final approxWidth = text.length * fontSize * (bold ? 0.54 : 0.50);
    drawText(
      text,
      rightX - approxWidth,
      topY,
      fontSize: fontSize,
      bold: bold,
      r: r,
      g: g,
      b: b,
    );
  }

  Uint8List buildBytes() {
    // Object 1: Catalog
    // Object 2: Pages
    // Object 3: Font Regular (/F1 = Helvetica)
    // Object 4: Font Bold (/F2 = Helvetica-Bold)
    // Objects 5..: Page + Contents pairs
    final objects = <int, String>{};
    final pageIds = <int>[];

    objects[3] =
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>';
    objects[4] =
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>';

    int nextId = 5;
    for (final pageBuf in _pages) {
      final pageObjId = nextId++;
      final contentObjId = nextId++;
      pageIds.add(pageObjId);

      final streamStr = pageBuf.toString();
      final streamLen = latin1.encode(streamStr).length;
      objects[contentObjId] =
          '<< /Length $streamLen >>\nstream\n$streamStr\nendstream';

      objects[pageObjId] = '<< /Type /Page /Parent 2 0 R '
          '/MediaBox [0 0 ${effectiveWidth.toStringAsFixed(2)} ${effectiveHeight.toStringAsFixed(2)}] '
          '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> '
          '/Contents $contentObjId 0 R >>';
    }

    final kidsRefs = pageIds.map((id) => '$id 0 R').join(' ');
    objects[2] =
        '<< /Type /Pages /Kids [$kidsRefs] /Count ${pageIds.length} >>';
    objects[1] = '<< /Type /Catalog /Pages 2 0 R >>';

    final totalObjs = nextId - 1;
    final out = StringBuffer();
    out.write('%PDF-1.4\n');

    final offsets = List<int>.filled(totalObjs + 1, 0);
    for (int id = 1; id <= totalObjs; id++) {
      offsets[id] = latin1.encode(out.toString()).length;
      out.write('$id 0 obj\n${objects[id]}\nendobj\n');
    }

    final xrefOffset = latin1.encode(out.toString()).length;
    out.write('xref\n0 ${totalObjs + 1}\n');
    out.write('0000000000 65535 f \n');
    for (int id = 1; id <= totalObjs; id++) {
      out.write('${offsets[id].toString().padLeft(10, "0")} 00000 n \n');
    }
    out.write(
      'trailer\n<< /Size ${totalObjs + 1} /Root 1 0 R >>\nstartxref\n$xrefOffset\n%%EOF\n',
    );

    return Uint8List.fromList(latin1.encode(out.toString()));
  }
}

class PdfReportGenerator {
  /// Gera bytes PDF nativos do Relatório Mensal em Página Única A4
  static Uint8List buildMonthlyReportPdfBytes({
    required MoneyStore store,
    required String monthYM,
    required MonthlyReportData data,
  }) {
    final doc = _SimpleA4PdfDocument();
    final now = DateTime.now();
    final emission =
        '${now.day.toString().padLeft(2, "0")}/${now.month.toString().padLeft(2, "0")}/${now.year} ${now.hour.toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}';

    const margin = 32.0;
    const contentWidth = _SimpleA4PdfDocument.pageWidth - margin * 2;

    // Header
    doc.drawText(
      'OpenMoney',
      margin,
      36,
      fontSize: 16,
      bold: true,
      r: 0.01,
      g: 0.52,
      b: 0.78,
    );
    final isAnnual = data.isAnnual || monthYM.length == 4;
    final reportTitle = isAnnual
        ? 'Relatório Analítico Anual — Ano $monthYM'
        : 'Relatório Analítico Mensal — ${fmtMonth(monthYM)}';
    doc.drawText(
      reportTitle,
      margin,
      52,
      fontSize: 11,
      bold: true,
      r: 0.20,
      g: 0.25,
      b: 0.33,
    );
    doc.drawTextRight(
      'Base: ${store.databaseDisplayName}',
      margin + contentWidth,
      38,
      fontSize: 8.5,
      r: 0.40,
      g: 0.45,
      b: 0.55,
    );
    doc.drawTextRight(
      'Emissão: $emission',
      margin + contentWidth,
      50,
      fontSize: 8.5,
      r: 0.40,
      g: 0.45,
      b: 0.55,
    );
    doc.drawLine(
      margin,
      60,
      margin + contentWidth,
      60,
      r: 0.01,
      g: 0.52,
      b: 0.78,
      lineWidth: 1.5,
    );

    // 4 KPI Cards
    const kpiTop = 70.0;
    const kpiGap = 8.0;
    const kpiWidth = (contentWidth - kpiGap * 3) / 4;
    const kpiHeight = 42.0;

    void drawKpi(
      int index,
      String title,
      String val,
      double vr,
      double vg,
      double vb,
    ) {
      final x = margin + index * (kpiWidth + kpiGap);
      doc.fillRect(x, kpiTop, kpiWidth, kpiHeight, r: 0.97, g: 0.98, b: 0.99);
      doc.strokeRect(x, kpiTop, kpiWidth, kpiHeight, r: 0.85, g: 0.88, b: 0.92);
      doc.drawText(
        title.toUpperCase(),
        x + 8,
        kpiTop + 14,
        fontSize: 7.5,
        bold: true,
        r: 0.40,
        g: 0.45,
        b: 0.55,
      );
      doc.drawText(
        val,
        x + 8,
        kpiTop + 31,
        fontSize: 11.5,
        bold: true,
        r: vr,
        g: vg,
        b: vb,
      );
    }

    drawKpi(0, isAnnual ? 'Receitas do Ano' : 'Receitas do Mês',
        formatCurrency(data.totalIncome, data.currency), 0.02, 0.59, 0.40);
    drawKpi(1, isAnnual ? 'Despesas do Ano' : 'Despesas do Mês',
        formatCurrency(data.totalExpense, data.currency), 0.88, 0.11, 0.28);
    drawKpi(
      2,
      'Resultado Líquido',
      formatCurrency(data.netTotal, data.currency),
      data.netTotal >= 0 ? 0.02 : 0.88,
      data.netTotal >= 0 ? 0.59 : 0.11,
      data.netTotal >= 0 ? 0.40 : 0.28,
    );
    drawKpi(3, 'Taxa de Poupança', '${data.savingsRate}%', 0.01, 0.52, 0.78);

    // Duas Colunas: Despesas (esquerda) e Receitas (direita)
    // Escalonamento dinâmico para garantir 100% em 1 única página A4
    int countLines(List<CategoryGroupStat> groups) {
      int n = 0;
      for (final g in groups) {
        n += 1 + g.subs.length;
      }
      return n == 0 ? 1 : n;
    }

    final maxLines = [
      countLines(data.expenseGroups),
      countLines(data.incomeGroups),
    ].reduce((a, b) => a > b ? a : b);

    const tableTop = 126.0;
    const footerY = _SimpleA4PdfDocument.pageHeight - 28.0;
    const availableHeight = footerY - tableTop - 28.0;
    final rowH = (availableHeight / maxLines).clamp(9.5, 15.5);
    final fontSize = (rowH * 0.62).clamp(6.8, 8.8);

    const colGap = 16.0;
    const colWidth = (contentWidth - colGap) / 2;

    void drawColumn({
      required double x,
      required String title,
      required int total,
      required List<CategoryGroupStat> groups,
      required double cr,
      required double cg,
      required double cb,
    }) {
      doc.drawText(
        '$title (${formatCurrency(total, data.currency)})',
        x,
        tableTop,
        fontSize: 9.5,
        bold: true,
        r: cr,
        g: cg,
        b: cb,
      );
      doc.drawLine(
        x,
        tableTop + 5,
        x + colWidth,
        tableTop + 5,
        r: cr,
        g: cg,
        b: cb,
        lineWidth: 1.0,
      );

      double y = tableTop + 18;
      if (groups.isEmpty) {
        doc.drawText(
          'Sem movimentações neste período.',
          x + 4,
          y,
          fontSize: 8.5,
          r: 0.45,
          g: 0.50,
          b: 0.58,
        );
        return;
      }

      for (final g in groups) {
        if (y + rowH > footerY - 6) break;
        doc.fillRect(
          x,
          y - rowH * 0.72,
          colWidth,
          rowH,
          r: 0.96,
          g: 0.97,
          b: 0.99,
        );
        doc.drawText(
          g.name,
          x + 4,
          y,
          fontSize: fontSize,
          bold: true,
          maxChars: 28,
        );
        doc.drawTextRight(
          '${formatCurrency(g.total, data.currency)} (${g.percentage}%)',
          x + colWidth - 4,
          y,
          fontSize: fontSize,
          bold: true,
          r: cr,
          g: cg,
          b: cb,
        );
        y += rowH;

        for (final sub in g.subs) {
          if (y + rowH > footerY - 6) break;
          doc.drawText(
            '  › ${sub.name}',
            x + 8,
            y,
            fontSize: fontSize * 0.92,
            r: 0.30,
            g: 0.35,
            b: 0.43,
            maxChars: 30,
          );
          doc.drawTextRight(
            '${formatCurrency(sub.amount, data.currency)} (${sub.percentage}%)',
            x + colWidth - 4,
            y,
            fontSize: fontSize * 0.92,
            r: 0.35,
            g: 0.40,
            b: 0.48,
          );
          y += rowH * 0.92;
        }
      }
    }

    drawColumn(
      x: margin,
      title: 'RECEITAS POR CATEGORIA',
      total: data.totalIncome,
      groups: data.incomeGroups,
      cr: 0.02,
      cg: 0.59,
      cb: 0.40,
    );

    drawColumn(
      x: margin + colWidth + colGap,
      title: 'DESPESAS POR CATEGORIA',
      total: data.totalExpense,
      groups: data.expenseGroups,
      cr: 0.88,
      cg: 0.11,
      cb: 0.28,
    );

    // Footer
    doc.drawLine(
      margin,
      footerY - 10,
      margin + contentWidth,
      footerY - 10,
      r: 0.85,
      g: 0.88,
      b: 0.92,
    );
    doc.drawText(
      'OpenMoney — Relatório Analítico Mensal (A4 Página Única)',
      margin,
      footerY,
      fontSize: 7.5,
      r: 0.50,
      g: 0.55,
      b: 0.62,
    );
    doc.drawTextRight(
      'Exclui rigorosamente transferências entre contas',
      margin + contentWidth,
      footerY,
      fontSize: 7.5,
      r: 0.50,
      g: 0.55,
      b: 0.62,
    );

    return doc.buildBytes();
  }

  /// Gera bytes PDF nativos da Fatura de Cartão ou Extrato Mensal de Conta em A4
  static Uint8List buildStatementOrInvoicePdfBytes({
    required MoneyStore store,
    required Account account,
    required String monthYM,
    required List<Transaction> transactions,
    InvoiceSummary? invoiceSummary,
  }) {
    final doc = _SimpleA4PdfDocument();
    final isCard = account.type == kCardType;
    final accCur = account.effectiveCurrency;
    final title = isCard
        ? 'Fatura de Cartão de Crédito — ${account.name} (${fmtMonth(monthYM)})'
        : 'Extrato Mensal de Conta — ${account.name} (${fmtMonth(monthYM)})';
    final now = DateTime.now();
    final emission =
        '${now.day.toString().padLeft(2, "0")}/${now.month.toString().padLeft(2, "0")}/${now.year} ${now.hour.toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}';

    const margin = 32.0;
    const contentWidth = _SimpleA4PdfDocument.pageWidth - margin * 2;
    const footerY = _SimpleA4PdfDocument.pageHeight - 28.0;

    void drawPageHeader(int pageNum) {
      doc.drawText(
        'OpenMoney',
        margin,
        36,
        fontSize: 16,
        bold: true,
        r: 0.01,
        g: 0.52,
        b: 0.78,
      );
      doc.drawText(
        title,
        margin,
        52,
        fontSize: 10.5,
        bold: true,
        r: 0.20,
        g: 0.25,
        b: 0.33,
      );
      doc.drawTextRight(
        'Conta: ${account.name} (${account.type}) • Pág. $pageNum',
        margin + contentWidth,
        38,
        fontSize: 8.5,
        r: 0.40,
        g: 0.45,
        b: 0.55,
      );
      doc.drawTextRight(
        'Emissão: $emission',
        margin + contentWidth,
        50,
        fontSize: 8.5,
        r: 0.40,
        g: 0.45,
        b: 0.55,
      );
      doc.drawLine(
        margin,
        60,
        margin + contentWidth,
        60,
        r: 0.01,
        g: 0.52,
        b: 0.78,
        lineWidth: 1.5,
      );
    }

    int pageNum = 1;
    drawPageHeader(pageNum);
    double y = 72;

    final monthData = !isCard ? store.accountMonthData(account.id, monthYM) : null;
    final openingReal = monthData?.openingReal ?? 0;
    final openingPred = monthData?.openingPred ?? 0;

    int totalCredits = 0;
    int totalDebits = 0;
    int finalReal = openingReal;
    int finalPred = openingPred;
    for (final t in transactions) {
      if (t.amt >= 0) {
        totalCredits += t.amt;
      } else {
        totalDebits += t.amt.abs();
      }
      if (t.rec) finalReal += t.amt;
      finalPred += t.amt;
    }

    if (isCard && invoiceSummary != null) {
      doc.fillRect(margin, y, contentWidth, 38, r: 0.96, g: 0.97, b: 0.99);
      doc.strokeRect(margin, y, contentWidth, 38, r: 0.85, g: 0.88, b: 0.92);
      doc.drawText(
        'Fechamento: ${fmtDate(invoiceSummary.closeDate)}   |   Vencimento: ${fmtDate(invoiceSummary.dueDate)}   |   Conta Débito: ${invoiceSummary.payAccountName}',
        margin + 8,
        y + 14,
        fontSize: 8.5,
        bold: true,
      );
      final statusTag = invoiceSummary.isFullyPaid ? ' [LIQUIDADA]' : '';
      doc.drawText(
        'Total Fatura: ${formatCurrency(invoiceSummary.chargesCents, accCur)}   |   Pago: ${formatCurrency(invoiceSummary.paymentsCents, accCur)}   |   Em Aberto: ${formatCurrency(invoiceSummary.remainingCents, accCur)}$statusTag',
        margin + 8,
        y + 29,
        fontSize: 8.5,
        bold: true,
        r: 0.01,
        g: 0.52,
        b: 0.78,
      );
      y += 48;
    } else if (!isCard) {
      // Cabeçalho de Saldos do Extrato de Conta (Saldo Inicial, Entradas, Saídas, Saldo Final Real e Previsto)
      doc.fillRect(margin, y, contentWidth, 38, r: 0.96, g: 0.97, b: 0.99);
      doc.strokeRect(margin, y, contentWidth, 38, r: 0.85, g: 0.88, b: 0.92);
      doc.drawText(
        'Saldo Inicial do Período: Real ${formatCurrency(openingReal, accCur)}${openingPred != openingReal ? " (Previsto: ${formatCurrency(openingPred, accCur)})" : ""}   |   Entradas (+): ${formatCurrency(totalCredits, accCur)}   |   Saídas (-): ${formatCurrency(totalDebits, accCur)}',
        margin + 8,
        y + 14,
        fontSize: 8.2,
        bold: true,
      );
      doc.drawText(
        'Saldo Final Real: ${formatCurrency(finalReal, accCur)}   |   Saldo Final Previsto: ${formatCurrency(finalPred, accCur)}',
        margin + 8,
        y + 29,
        fontSize: 8.5,
        bold: true,
        r: finalReal >= 0 ? 0.02 : 0.88,
        g: finalReal >= 0 ? 0.59 : 0.11,
        b: finalReal >= 0 ? 0.40 : 0.28,
      );
      y += 48;
    }

    void drawTableHeader(double topY) {
      doc.fillRect(margin, topY, contentWidth, 16, r: 0.94, g: 0.96, b: 0.98);
      doc.drawText('St', margin + 4, topY + 11, fontSize: 8, bold: true);
      doc.drawText('Data', margin + 28, topY + 11, fontSize: 8, bold: true);
      doc.drawText(
        'Favorecido / Notas',
        margin + 86,
        topY + 11,
        fontSize: 8,
        bold: true,
      );
      doc.drawText(
        'Categoria',
        margin + 305,
        topY + 11,
        fontSize: 8,
        bold: true,
      );
      doc.drawTextRight(
        'Valor ($accCur)',
        margin + contentWidth - 4,
        topY + 11,
        fontSize: 8,
        bold: true,
      );
      doc.drawLine(
        margin,
        topY + 16,
        margin + contentWidth,
        topY + 16,
        r: 0.75,
        g: 0.80,
        b: 0.86,
      );
    }

    drawTableHeader(y);
    y += 26;

    void drawTxRow(Transaction t) {
      final cleanMemo = t.memo.trim();
      final hasMemo = cleanMemo.isNotEmpty;
      final neededHeight = hasMemo ? 22.0 : 14.0;

      if (y + neededHeight > footerY - 36) {
        doc.newPage();
        pageNum++;
        drawPageHeader(pageNum);
        y = 72;
        drawTableHeader(y);
        y += 26;
      }

      final isIncome = t.amt >= 0;
      doc.drawText(
        t.rec ? '[x]' : '[ ]',
        margin + 4,
        y,
        fontSize: 7.5,
        r: t.rec ? 0.02 : 0.55,
        g: t.rec ? 0.59 : 0.60,
        b: t.rec ? 0.40 : 0.65,
      );
      doc.drawText(fmtDate(t.date), margin + 28, y, fontSize: 8);
      final instBadge = formatInstallmentBadge(t);
      final pdfPayee = instBadge.isNotEmpty ? '${t.payee} ($instBadge)' : t.payee;
      // 1ª linha: Favorecido / Descrição
      doc.drawText(
        pdfPayee,
        margin + 86,
        y,
        fontSize: 8,
        bold: true,
        maxChars: 42,
      );
      // 2ª linha: Campo Notas (se preenchido)
      if (hasMemo) {
        doc.drawText(
          cleanMemo,
          margin + 86,
          y + 8.5,
          fontSize: 7.0,
          r: 0.42,
          g: 0.47,
          b: 0.55,
          maxChars: 52,
        );
      }
      doc.drawText(
        t.isSplit
            ? '${t.displayCategorySummary}: ${t.splits!.map((s) => s.cat).join(", ")}'
            : t.cat,
        margin + 305,
        y,
        fontSize: 7.8,
        r: 0.30,
        g: 0.35,
        b: 0.43,
        maxChars: 30,
      );
      doc.drawTextRight(
        formatCurrency(t.amt, accCur),
        margin + contentWidth - 4,
        y,
        fontSize: 8.2,
        bold: true,
        r: isIncome ? 0.02 : 0.88,
        g: isIncome ? 0.59 : 0.11,
        b: isIncome ? 0.40 : 0.28,
      );
      final sepY = hasMemo ? (y + 12.5) : (y + 4.0);
      doc.drawLine(
        margin,
        sepY,
        margin + contentWidth,
        sepY,
        r: 0.93,
        g: 0.95,
        b: 0.97,
      );
      y += neededHeight;
    }

    if (isCard) {
      for (final t in transactions) {
        drawTxRow(t);
      }
      final totalPeriod = transactions.fold<int>(0, (s, t) => s + t.amt);
      y += 6;
      doc.drawLine(
        margin,
        y - 8,
        margin + contentWidth,
        y - 8,
        r: 0.10,
        g: 0.15,
        b: 0.25,
        lineWidth: 1.2,
      );
      doc.drawTextRight(
        'Total da Fatura (${transactions.length} lanç.): ${formatCurrency(totalPeriod, accCur)}',
        margin + contentWidth - 4,
        y + 4,
        fontSize: 10,
        bold: true,
        r: totalPeriod >= 0 ? 0.02 : 0.88,
        g: totalPeriod >= 0 ? 0.59 : 0.11,
        b: totalPeriod >= 0 ? 0.40 : 0.28,
      );
    } else {
      // Extrato de Conta: agrupar por dia e exibir o Saldo no fim de cada dia
      int runningReal = openingReal;
      int runningPred = openingPred;

      for (int i = 0; i < transactions.length; i++) {
        final t = transactions[i];
        if (t.rec) runningReal += t.amt;
        runningPred += t.amt;

        drawTxRow(t);

        final isLastOfDay = (i == transactions.length - 1) ||
            (transactions[i + 1].date != t.date);
        if (isLastOfDay) {
          if (y + 16 > footerY - 36) {
            doc.newPage();
            pageNum++;
            drawPageHeader(pageNum);
            y = 72;
            drawTableHeader(y);
            y += 26;
          }
          // Faixa de Saldo do Dia
          doc.fillRect(
            margin,
            y - 9,
            contentWidth,
            14,
            r: 0.94,
            g: 0.96,
            b: 0.98,
          );
          doc.drawText(
            '${fmtDate(t.date)} · ${weekdayShort(t.date).toUpperCase()} — Saldo no fim do dia',
            margin + 6,
            y + 1,
            fontSize: 7.5,
            bold: true,
            r: 0.25,
            g: 0.30,
            b: 0.40,
          );
          doc.drawTextRight(
            'Saldo Real: ${formatCurrency(runningReal, accCur)}   |   Previsto: ${formatCurrency(runningPred, accCur)}',
            margin + contentWidth - 6,
            y + 1,
            fontSize: 7.8,
            bold: true,
            r: runningReal >= 0 ? 0.02 : 0.88,
            g: runningReal >= 0 ? 0.59 : 0.11,
            b: runningReal >= 0 ? 0.40 : 0.28,
          );
          y += 16;
        }
      }

      // Bloco Final com Saldo Inicial, Entradas/Saídas e Saldo Final Real e Previsto
      if (y + 44 > footerY - 12) {
        doc.newPage();
        pageNum++;
        drawPageHeader(pageNum);
        y = 72;
      }
      y += 4;
      doc.fillRect(margin, y, contentWidth, 38, r: 0.95, g: 0.97, b: 0.99);
      doc.strokeRect(margin, y, contentWidth, 38, r: 0.78, g: 0.83, b: 0.90);
      doc.drawText(
        'Saldo Inicial: Real ${formatCurrency(openingReal, accCur)} (Previsto: ${formatCurrency(openingPred, accCur)})   |   Entradas: +${formatCurrency(totalCredits, accCur)}   |   Saídas: -${formatCurrency(totalDebits, accCur)}',
        margin + 8,
        y + 14,
        fontSize: 8.0,
        bold: true,
        r: 0.25,
        g: 0.30,
        b: 0.38,
      );
      doc.drawText(
        'SALDO FINAL REAL: ${formatCurrency(finalReal, accCur)}     |     SALDO FINAL PREVISTO: ${formatCurrency(finalPred, accCur)}',
        margin + 8,
        y + 29,
        fontSize: 9.2,
        bold: true,
        r: finalReal >= 0 ? 0.02 : 0.88,
        g: finalReal >= 0 ? 0.59 : 0.11,
        b: finalReal >= 0 ? 0.40 : 0.28,
      );
    }

    return doc.buildBytes();
  }

  /// Gera bytes PDF nativos do relatório consolidado de lançamentos (todas as contas)
  static Uint8List buildConsolidatedTransactionsPdfBytes({
    required MoneyStore store,
    required String periodTitle,
    required List<Transaction> transactions,
    required int incomeCents,
    required int expenseCents,
    required int netCents,
    String? summaryCurrency,
  }) {
    final doc = _SimpleA4PdfDocument();
    final sumCur = summaryCurrency ?? store.baseCurrency;
    final now = DateTime.now();
    final emission =
        '${now.day.toString().padLeft(2, "0")}/${now.month.toString().padLeft(2, "0")}/${now.year} ${now.hour.toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}';

    const margin = 32.0;
    const contentWidth = _SimpleA4PdfDocument.pageWidth - margin * 2;
    const footerY = _SimpleA4PdfDocument.pageHeight - 28.0;

    final accMap = {for (final a in store.db.accounts) a.id: a.name};
    final accCurMap = {
      for (final a in store.db.accounts) a.id: a.effectiveCurrency
    };

    void drawPageHeader(int pageNum) {
      doc.drawText(
        'OpenMoney',
        margin,
        36,
        fontSize: 16,
        bold: true,
        r: 0.01,
        g: 0.52,
        b: 0.78,
      );
      doc.drawText(
        'Lançamentos Consolidados — $periodTitle',
        margin,
        52,
        fontSize: 10.5,
        bold: true,
        r: 0.20,
        g: 0.25,
        b: 0.33,
      );
      doc.drawTextRight(
        'Base: ${store.databaseDisplayName} • Pág. $pageNum',
        margin + contentWidth,
        38,
        fontSize: 8.5,
        r: 0.40,
        g: 0.45,
        b: 0.55,
      );
      doc.drawTextRight(
        'Emissão: $emission',
        margin + contentWidth,
        50,
        fontSize: 8.5,
        r: 0.40,
        g: 0.45,
        b: 0.55,
      );
      doc.drawLine(
        margin,
        60,
        margin + contentWidth,
        60,
        r: 0.01,
        g: 0.52,
        b: 0.78,
        lineWidth: 1.5,
      );
    }

    int pageNum = 1;
    drawPageHeader(pageNum);
    double y = 70;

    // Bloco KPI de Resumo Executivo
    doc.fillRect(margin, y, contentWidth, 38, r: 0.96, g: 0.97, b: 0.99);
    doc.strokeRect(margin, y, contentWidth, 38, r: 0.85, g: 0.88, b: 0.92);

    doc.drawText(
      'Total de Lançamentos: ${transactions.length}',
      margin + 8,
      y + 14,
      fontSize: 8.2,
      bold: true,
      r: 0.30,
      g: 0.35,
      b: 0.43,
    );
    doc.drawText(
      'Receitas (+): ${formatCurrency(incomeCents, sumCur)}   |   Despesas (−): ${formatCurrency(expenseCents, sumCur)}   |   Resultado: ${formatCurrency(netCents, sumCur)}',
      margin + 8,
      y + 29,
      fontSize: 8.8,
      bold: true,
      r: netCents >= 0 ? 0.02 : 0.88,
      g: netCents >= 0 ? 0.59 : 0.11,
      b: netCents >= 0 ? 0.40 : 0.28,
    );
    y += 48;

    void drawTableHeader(double topY) {
      doc.fillRect(margin, topY, contentWidth, 16, r: 0.94, g: 0.96, b: 0.98);
      doc.drawText('St', margin + 4, topY + 11, fontSize: 8, bold: true);
      doc.drawText('Data', margin + 26, topY + 11, fontSize: 8, bold: true);
      doc.drawText('Conta', margin + 78, topY + 11, fontSize: 8, bold: true);
      doc.drawText(
        'Favorecido / Notas',
        margin + 175,
        topY + 11,
        fontSize: 8,
        bold: true,
      );
      doc.drawText(
        'Categoria',
        margin + 355,
        topY + 11,
        fontSize: 8,
        bold: true,
      );
      doc.drawTextRight(
        'Valor',
        margin + contentWidth - 4,
        topY + 11,
        fontSize: 8,
        bold: true,
      );
      doc.drawLine(
        margin,
        topY + 16,
        margin + contentWidth,
        topY + 16,
        r: 0.75,
        g: 0.80,
        b: 0.86,
      );
    }

    drawTableHeader(y);
    y += 24;

    void drawTxRow(Transaction t) {
      final cleanMemo = t.memo.trim();
      final hasMemo = cleanMemo.isNotEmpty;
      final neededHeight = hasMemo ? 22.0 : 14.0;

      if (y + neededHeight > footerY - 32) {
        doc.newPage();
        pageNum++;
        drawPageHeader(pageNum);
        y = 70;
        drawTableHeader(y);
        y += 24;
      }

      final isIncome = t.amt >= 0;
      final accName = accMap[t.acc] ?? 'Conta';

      doc.drawText(
        t.rec ? '[x]' : '[ ]',
        margin + 4,
        y,
        fontSize: 7.5,
        r: t.rec ? 0.02 : 0.55,
        g: t.rec ? 0.59 : 0.60,
        b: t.rec ? 0.40 : 0.65,
      );
      doc.drawText(fmtDate(t.date), margin + 26, y, fontSize: 7.8);
      doc.drawText(
        accName,
        margin + 78,
        y,
        fontSize: 7.8,
        bold: true,
        r: 0.15,
        g: 0.20,
        b: 0.30,
        maxChars: 18,
      );
      final instBadge = formatInstallmentBadge(t);
      final pdfPayee = instBadge.isNotEmpty ? '${t.payee} ($instBadge)' : t.payee;
      doc.drawText(
        pdfPayee,
        margin + 175,
        y,
        fontSize: 8,
        bold: true,
        maxChars: 34,
      );
      if (hasMemo) {
        doc.drawText(
          cleanMemo,
          margin + 175,
          y + 8.5,
          fontSize: 7.0,
          r: 0.42,
          g: 0.47,
          b: 0.55,
          maxChars: 42,
        );
      }
      doc.drawText(
        t.isSplit
            ? t.displayCategorySummary
            : (t.cat.isEmpty ? 'Sem categoria' : t.cat),
        margin + 355,
        y,
        fontSize: 7.8,
        r: 0.30,
        g: 0.35,
        b: 0.43,
        maxChars: 24,
      );
      doc.drawTextRight(
        formatCurrency(t.amt, accCurMap[t.acc] ?? sumCur),
        margin + contentWidth - 4,
        y,
        fontSize: 8.2,
        bold: true,
        r: isIncome ? 0.02 : 0.88,
        g: isIncome ? 0.59 : 0.11,
        b: isIncome ? 0.40 : 0.28,
      );

      final sepY = hasMemo ? (y + 12.5) : (y + 4.0);
      doc.drawLine(
        margin,
        sepY,
        margin + contentWidth,
        sepY,
        r: 0.93,
        g: 0.95,
        b: 0.97,
      );
      y += neededHeight;
    }

    for (final t in transactions) {
      drawTxRow(t);
    }

    return doc.buildBytes();
  }

  /// Gera PDF em página única A4 Paisagem (Horizontal) da Agenda / Calendário Financeiro
  static Uint8List buildAgendaReportPdfBytes(
    MoneyStore store,
    String month, {
    Set<String>? accountIds,
    bool includeDone = true,
  }) {
    final doc = _SimpleA4PdfDocument(isLandscape: true);
    final entries = AgendaEngine.generateMonthEntries(
      store: store,
      month: month,
      includeDone: includeDone,
      accountIds: accountIds,
    );
    final summary = AgendaEngine.calculateMonthSummary(
      store: store,
      month: month,
      accountIds: accountIds,
    );
    final days = AgendaEngine.buildGridDays(month: month, entries: entries);

    const marginLeft = 28.0;
    const contentWidth = 841.89 - 56.0; // 785.89 pt
    final cur = summary.currency;

    // 1. Cabeçalho Superior
    doc.drawText('OPENMONEY • AGENDA FINANCEIRA', marginLeft, 28, fontSize: 12, bold: true, r: 0.08, g: 0.12, b: 0.20);
    final monthLabel = fmtMonth(month).toUpperCase();
    doc.drawText(monthLabel, marginLeft + 230, 28, fontSize: 12, bold: true, r: 0.05, g: 0.45, b: 0.55);

    final now = DateTime.now();
    final nowStr = 'Emitido em ${now.day.toString().padLeft(2, "0")}/${now.month.toString().padLeft(2, "0")}/${now.year} às ${now.hour.toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}';
    doc.drawTextRight(nowStr, marginLeft + contentWidth, 28, fontSize: 8, r: 0.45, g: 0.48, b: 0.52);

    // Linha divisória topo
    doc.drawLine(marginLeft, 36, marginLeft + contentWidth, 36, r: 0.85, g: 0.88, b: 0.92, lineWidth: 0.8);

    // 2. Barra de Resumo (3 cartões horizontais)
    final cardW = (contentWidth - 24) / 3;
    const cardTopY = 42.0;
    const cardH = 38.0;

    // Card 1: A Pagar
    doc.fillRect(marginLeft, cardTopY, cardW, cardH, r: 0.98, g: 0.96, b: 0.95);
    doc.strokeRect(marginLeft, cardTopY, cardW, cardH, r: 0.92, g: 0.85, b: 0.80, lineWidth: 0.5);
    doc.drawText('A PAGAR NO MÊS', marginLeft + 8, cardTopY + 12, fontSize: 7, bold: true, r: 0.80, g: 0.35, b: 0.20);
    final payStr = formatCurrency(summary.pendingPayTotalCents, cur);
    doc.drawText(payStr, marginLeft + 8, cardTopY + 28, fontSize: 11, bold: true, r: 0.75, g: 0.20, b: 0.15);
    doc.drawText('${summary.pendingPayCount} contas e faturas', marginLeft + cardW - 85, cardTopY + 28, fontSize: 7, r: 0.50, g: 0.52, b: 0.55);

    // Card 2: A Receber
    final c2X = marginLeft + cardW + 12;
    doc.fillRect(c2X, cardTopY, cardW, cardH, r: 0.95, g: 0.98, b: 0.96);
    doc.strokeRect(c2X, cardTopY, cardW, cardH, r: 0.80, g: 0.90, b: 0.82, lineWidth: 0.5);
    doc.drawText('A RECEBER NO MÊS', c2X + 8, cardTopY + 12, fontSize: 7, bold: true, r: 0.15, g: 0.55, b: 0.30);
    final recStr = formatCurrency(summary.pendingReceiveTotalCents, cur);
    doc.drawText(recStr, c2X + 8, cardTopY + 28, fontSize: 11, bold: true, r: 0.10, g: 0.50, b: 0.25);
    doc.drawText('${summary.pendingReceiveCount} receitas previstas', c2X + cardW - 88, cardTopY + 28, fontSize: 7, r: 0.50, g: 0.52, b: 0.55);

    // Card 3: Saldo Previsto / Alerta de Atrasados
    final c3X = c2X + cardW + 12;
    final netCents = summary.pendingReceiveTotalCents - summary.pendingPayTotalCents;
    doc.fillRect(c3X, cardTopY, cardW, cardH, r: 0.96, g: 0.97, b: 0.99);
    doc.strokeRect(c3X, cardTopY, cardW, cardH, r: 0.85, g: 0.88, b: 0.92, lineWidth: 0.5);
    doc.drawText('RESULTADO PREVISTO', c3X + 8, cardTopY + 12, fontSize: 7, bold: true, r: 0.30, g: 0.40, b: 0.55);
    final netStr = formatCurrency(netCents, cur);
    doc.drawText(
      netStr,
      c3X + 8,
      cardTopY + 28,
      fontSize: 11,
      bold: true,
      r: netCents >= 0 ? 0.10 : 0.75,
      g: netCents >= 0 ? 0.50 : 0.20,
      b: netCents >= 0 ? 0.25 : 0.15,
    );
    if (summary.overdueCount > 0) {
      doc.drawText('(${summary.overdueCount} atrasados)', c3X + cardW - 85, cardTopY + 28, fontSize: 7, bold: true, r: 0.80, g: 0.20, b: 0.20);
    }

    // 3. Grade Mensal
    final gridTopY = cardTopY + cardH + 8;
    const weekdayHeaderH = 15.0;
    final numWeeks = (days.length / 7).ceil();
    final gridAvailH = (595.28 - 20.0) - (gridTopY + weekdayHeaderH);
    final rowH = gridAvailH / numWeeks;
    final colW = contentWidth / 7;

    // Cabeçalho dos dias da semana (DOM .. SÁB)
    const weekHeaders = ['DOMINGO', 'SEGUNDA', 'TERÇA', 'QUARTA', 'QUINTA', 'SEXTA', 'SÁBADO'];
    for (int i = 0; i < 7; i++) {
      final cellX = marginLeft + (i * colW);
      doc.fillRect(cellX, gridTopY, colW, weekdayHeaderH, r: 0.93, g: 0.95, b: 0.97);
      doc.strokeRect(cellX, gridTopY, colW, weekdayHeaderH, r: 0.82, g: 0.85, b: 0.88, lineWidth: 0.4);
      doc.drawText(
        weekHeaders[i],
        cellX + (colW / 2) - 16,
        gridTopY + 10.5,
        fontSize: 7.0,
        bold: true,
        r: 0.30,
        g: 0.35,
        b: 0.42,
      );
    }

    // Linhas de semanas
    for (int idx = 0; idx < days.length; idx++) {
      final d = days[idx];
      final col = idx % 7;
      final row = idx ~/ 7;
      final cellX = marginLeft + (col * colW);
      final cellY = gridTopY + weekdayHeaderH + (row * rowH);

      // Fundo da célula
      if (!d.isCurrentMonth) {
        doc.fillRect(cellX, cellY, colW, rowH, r: 0.97, g: 0.98, b: 0.99);
      } else if (d.isToday) {
        doc.fillRect(cellX, cellY, colW, rowH, r: 0.95, g: 0.98, b: 0.99);
      } else {
        doc.fillRect(cellX, cellY, colW, rowH, r: 1.0, g: 1.0, b: 1.0);
      }
      doc.strokeRect(cellX, cellY, colW, rowH, r: 0.85, g: 0.88, b: 0.92, lineWidth: 0.4);

      // Número do dia (baseline posicionado abaixo da linha de topo)
      doc.drawText(
        '${d.dayNumber}',
        cellX + 4,
        cellY + 11.5,
        fontSize: 8.0,
        bold: d.isToday,
        r: d.isToday ? 0.05 : (d.isCurrentMonth ? 0.20 : 0.60),
        g: d.isToday ? 0.50 : (d.isCurrentMonth ? 0.22 : 0.62),
        b: d.isToday ? 0.65 : (d.isCurrentMonth ? 0.25 : 0.65),
      );
      if (d.isToday) {
        doc.drawText('Hoje', cellX + 18, cellY + 11.5, fontSize: 6.5, bold: true, r: 0.05, g: 0.50, b: 0.65);
      }

      // Itens do dia (até 3 no espaço compacto)
      final maxVisible = rowH > 75 ? 3 : 2;
      final visibleEntries = d.entries.take(maxVisible).toList();
      double itemY = cellY + 22.0;

      for (final entry in visibleEntries) {
        final isIncome = entry.isIncome;
        final prefix = isIncome ? '+' : '';
        final valText = '$prefix${formatCurrency(entry.amountCents, cur)}';

        final txt = '$valText ${entry.title}';
        doc.drawText(
          txt,
          cellX + 3,
          itemY,
          fontSize: 6.5,
          bold: !entry.isDone,
          r: entry.isDone
              ? 0.60
              : (isIncome ? 0.10 : (entry.isOverdue ? 0.85 : 0.70)),
          g: entry.isDone
              ? 0.60
              : (isIncome ? 0.50 : (entry.isOverdue ? 0.15 : 0.35)),
          b: entry.isDone
              ? 0.60
              : (isIncome ? 0.25 : 0.20),
          maxChars: 22,
        );
        itemY += 10.0;
      }

      if (d.entries.length > maxVisible) {
        final remaining = d.entries.length - maxVisible;
        doc.drawText(
          '+$remaining mais',
          cellX + 3,
          itemY,
          fontSize: 6.0,
          bold: true,
          r: 0.40,
          g: 0.45,
          b: 0.50,
        );
      }
    }

    return doc.buildBytes();
  }

  /// Exporta bytes PDF para arquivo escolhido pelo usuário e abre no visualizador do sistema
  static Future<void> saveAndOpenPdfBytes(
    BuildContext context, {
    required Uint8List pdfBytes,
    required String defaultFileName,
  }) async {
    try {
      final cleanName = defaultFileName
          .replaceAll(RegExp(r'\.html$', caseSensitive: false), '.pdf');
      final finalDefault =
          cleanName.toLowerCase().endsWith('.pdf') ? cleanName : '$cleanName.pdf';

      final savePath = await NativeFilePicker.saveFile(
        title: 'Salvar Documento PDF A4',
        defaultName: finalDefault,
        allowedExtensions: ['pdf'],
      );

      if (savePath != null && savePath.isNotEmpty) {
        final f = File(savePath);
        f.parent.createSync(recursive: true);
        f.writeAsBytesSync(pdfBytes, flush: true);

        if (Platform.isMacOS) {
          await Process.run('open', [savePath]);
        } else if (Platform.isWindows) {
          await Process.run('cmd', ['/c', 'start', '', savePath]);
        }

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✓ PDF exportado com sucesso em:\n$savePath'),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao exportar PDF: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  /// Exporta o Relatório de Posição Atual da Carteira de Investimentos em PDF A4 Paisagem.
  static Future<void> exportInvestmentPositionPdf(
    BuildContext context,
    MoneyStore store,
    PortfolioSummary summary,
  ) async {
    final doc = _SimpleA4PdfDocument(isLandscape: true);
    const marginLeft = 24.0;
    const marginRight = 24.0;
    final contentWidth = doc.effectiveWidth - marginLeft - marginRight;
    final baseCur = store.baseCurrency;

    void drawHeader() {
      doc.fillRect(marginLeft, 22, contentWidth, 34, r: 0.10, g: 0.22, b: 0.38);
      doc.drawText(
        'OpenMoney · Relatório de Posição Atual de Investimentos',
        marginLeft + 12,
        43,
        fontSize: 12,
        bold: true,
        r: 1,
        g: 1,
        b: 1,
      );
      doc.drawText(
        'Gerado em ${fmtDate(todayISO())}',
        doc.effectiveWidth - marginRight - 130,
        43,
        fontSize: 8.5,
        r: 0.85,
        g: 0.90,
        b: 0.98,
      );
    }

    drawHeader();

    // Resumo consolidado
    doc.drawText(
      'Aplicado: ${formatCurrency(summary.totalCostBasisCents, baseCur)}   |   '
      'Atualizado Bruto: ${formatCurrency(summary.totalMarketValueGrossCents, baseCur)}   |   '
      '${summary.totalEstimatedTaxCents > 0 ? "IR Est.: ${formatCurrency(summary.totalEstimatedTaxCents, baseCur)}   |   " : ""}'
      'Rentabilidade: ${formatCurrency(summary.totalUnrealizedPnlCents, baseCur)} (${summary.totalUnrealizedPnlPct.toStringAsFixed(2)}%)   |   '
      'Realizado: ${formatCurrency(summary.totalRealizedPnlCents, baseCur)}   |   '
      'Proventos: ${formatCurrency(summary.totalDividendsCents, baseCur)}',
      marginLeft,
      72,
      fontSize: 8.5,
      bold: true,
      r: 0.15,
      g: 0.20,
      b: 0.28,
    );

    const cols = [
      ('Ativo', 135.0, 24),
      ('Classe', 58.0, 10),
      ('Qtde', 58.0, 11),
      ('Valor Compra', 76.0, 15),
      ('PM Compra', 68.0, 13),
      ('PM Venda', 66.0, 13),
      ('Preço Atual', 68.0, 13),
      ('Valor Atual', 76.0, 15),
      ('Rentab.', 112.0, 22),
      ('Proventos', 68.0, 13),
    ];

    double y = 88.0;
    void drawTableHeader() {
      doc.fillRect(marginLeft, y, contentWidth, 18, r: 0.92, g: 0.94, b: 0.97);
      double x = marginLeft + 4;
      for (final c in cols) {
        doc.drawText(c.$1, x, y + 12, fontSize: 7.5, bold: true, r: 0.2, g: 0.25, b: 0.35);
        x += c.$2;
      }
      y += 20;
    }

    drawTableHeader();

    for (final p in summary.positions) {
      if (y > doc.effectiveHeight - 36) {
        doc.newPage();
        drawHeader();
        y = 70.0;
        drawTableHeader();
      }
      final cur = p.asset.currency;
      final rowVals = [
        p.asset.displayCode,
        p.asset.assetClass.shortLabel,
        formatInvestQty(p.currentQty, p.asset.assetClass),
        formatCurrency(p.currentCostBasisCents, cur),
        formatCurrency(p.avgBuyPriceCents, cur),
        p.avgSellPriceCents > 0 ? formatCurrency(p.avgSellPriceCents, cur) : '-',
        formatCurrency(p.currentUnitPriceCents, cur),
        formatCurrency(p.currentGrossValueCents, cur),
        '${formatCurrency(p.unrealizedPnlCents, cur)} (${p.unrealizedPnlPct.toStringAsFixed(1)}%)',
        formatCurrency(p.totalDividendsCents, cur),
      ];
      double x = marginLeft + 4;
      for (int i = 0; i < cols.length; i++) {
        doc.drawText(
          rowVals[i],
          x,
          y + 11,
          fontSize: 7.2,
          r: 0.15,
          g: 0.15,
          b: 0.18,
          maxChars: cols[i].$3,
        );
        x += cols[i].$2;
      }
      doc.drawLine(marginLeft, y + 15, marginLeft + contentWidth, y + 15,
          r: 0.88, g: 0.90, b: 0.93, lineWidth: 0.4);
      y += 16;
    }

      final bytes = doc.buildBytes();
    await saveAndOpenPdfBytes(
      context,
      pdfBytes: bytes,
      defaultFileName: 'posicao_investimentos_${todayISO()}.pdf',
    );
  }

  /// Gera Dossiê Anual do IRPF em PDF A4 vetorial multi-página.
  static Future<void> exportIrpfAnnualDossierPdf(
    BuildContext context,
    MoneyStore store,
    IrpfAnnualReport report,
  ) async {
    final doc = _SimpleA4PdfDocument(isLandscape: false);
    const marginLeft = 36.0;
    const contentWidth = 523.28;
    final profile = store.taxProfile;
    final taxpayer = (profile.taxpayerName ?? '').trim();

    void drawPageHeader(String subtitle) {
      doc.fillRect(0, 0, doc.effectiveWidth, 60, r: 0.09, g: 0.14, b: 0.24);
      doc.drawText(
        'OpenMoney - Dossie IRPF ${report.year} (Ano-Base ${report.year})',
        marginLeft,
        24,
        fontSize: 13.5,
        bold: true,
        r: 1,
        g: 1,
        b: 1,
      );
      doc.drawText(
        subtitle,
        marginLeft,
        42,
        fontSize: 8.5,
        r: 0.80,
        g: 0.86,
        b: 0.96,
      );
    }

    drawPageHeader(
      '${taxpayer.isNotEmpty ? "Contribuinte: $taxpayer | " : ""}'
      'Gerado em ${fmtDate(todayISO())}',
    );

    double y = 76.0;

    List<String> wrapPdfText(String text, int maxChars) {
      final clean = text.trim();
      if (clean.isEmpty) return [''];
      final words = clean.split(RegExp(r'\s+'));
      final lines = <String>[];
      var current = StringBuffer();
      for (final w in words) {
        if (current.isEmpty) {
          if (w.length <= maxChars) {
            current.write(w);
          } else {
            for (int i = 0; i < w.length; i += maxChars) {
              final end = (i + maxChars < w.length) ? i + maxChars : w.length;
              lines.add(w.substring(i, end));
            }
          }
        } else if (current.length + 1 + w.length <= maxChars) {
          current.write(' $w');
        } else {
          lines.add(current.toString());
          current = StringBuffer();
          if (w.length <= maxChars) {
            current.write(w);
          } else {
            for (int i = 0; i < w.length; i += maxChars) {
              final end = (i + maxChars < w.length) ? i + maxChars : w.length;
              lines.add(w.substring(i, end));
            }
          }
        }
      }
      if (current.isNotEmpty) {
        lines.add(current.toString());
      }
      return lines;
    }

    void ensureSpace(double needed, String sectionTitle) {
      if (y + needed > doc.effectiveHeight - 40) {
        doc.newPage();
        drawPageHeader(sectionTitle);
        y = 76.0;
      }
    }

    void drawSectionTitle(String title) {
      ensureSpace(36, title);
      doc.fillRect(marginLeft, y, contentWidth, 20, r: 0.92, g: 0.94, b: 0.97);
      doc.drawText(title, marginLeft + 6, y + 14,
          fontSize: 9.5, bold: true, r: 0.12, g: 0.18, b: 0.30);
      y += 26;
    }

    // Aviso de conferência com quebra de linha
    final warningLines = wrapPdfText(
      'Aviso: Confira sempre os valores com os informes oficiais dos bancos/corretoras antes de transmitir a Receita Federal.',
      105,
    );
    for (final line in warningLines) {
      doc.drawText(line, marginLeft, y, fontSize: 7.5, r: 0.45, g: 0.45, b: 0.50);
      y += 10;
    }
    y += 8;

    // Resumo Executivo
    drawSectionTitle('Resumo Consolidado IRPF ${report.year}');
    final summaryRows = [
      ('Saldos Bancarios em 31/12/${report.year}', brl(report.totalAccountsYearCents)),
      ('Investimentos (Custo de Aquisicao) em 31/12/${report.year}', brl(report.totalAssetsCostYearCents)),
      ('Rendimentos Tributaveis (Salario / Pro-labore)', brl(report.totalTaxableIncomeCents)),
      ('Rendimentos Isentos e Nao Tributaveis', brl(report.totalExemptIncomeCents)),
      ('Rendimentos Sujeitos a Tributacao Exclusiva', brl(report.totalExclusiveIncomeCents)),
      ('Pagamentos Efetuados (Dedutiveis / PGBL)', brl(report.totalDeductiblePaymentsCents)),
      ('Doacoes Efetuadas (Cod. 80 - Nao dedutivel)', brl(report.totalDonationsCents)),
    ];
    for (final r in summaryRows) {
      ensureSpace(16, 'Resumo Consolidado');
      doc.drawText(r.$1, marginLeft + 4, y + 10, fontSize: 8.5, r: 0.2, g: 0.2, b: 0.25);
      doc.drawText(r.$2, marginLeft + 380, y + 10, fontSize: 8.5, bold: true, r: 0.1, g: 0.15, b: 0.25);
      doc.drawLine(marginLeft, y + 14, marginLeft + contentWidth, y + 14,
          r: 0.90, g: 0.92, b: 0.95, lineWidth: 0.4);
      y += 16;
    }
    y += 10;

    // Ficha 1: Bens e Direitos - Bancos
    if (report.accounts.isNotEmpty) {
      drawSectionTitle('1. Bens e Direitos - Saldos Bancarios (Grupo 06)');
      for (final a in report.accounts) {
        final titleLines = wrapPdfText('[${a.rfbGroup}/${a.rfbCode}] ${a.name} (${a.type})', 56);
        final discLines = wrapPdfText(a.discrimination, 102);
        final blockH = (titleLines.length * 11.0) + (discLines.length * 9.5) + 10.0;
        ensureSpace(blockH, '1. Bens e Direitos - Saldos Bancarios');

        doc.drawText(
          '31/12/${report.year - 1}: ${brl(a.balancePrevYearCents)}  |  31/12/${report.year}: ${brl(a.balanceYearCents)}',
          marginLeft + 290,
          y + 10,
          fontSize: 7.8,
          r: 0.15,
          g: 0.18,
          b: 0.25,
        );
        for (final tl in titleLines) {
          doc.drawText(tl, marginLeft + 4, y + 10,
              fontSize: 8.2, bold: true, r: 0.15, g: 0.18, b: 0.25);
          y += 11.0;
        }
        for (final dl in discLines) {
          doc.drawText(dl, marginLeft + 4, y + 10,
              fontSize: 7.2, r: 0.40, g: 0.42, b: 0.48);
          y += 9.5;
        }
        doc.drawLine(marginLeft, y + 4, marginLeft + contentWidth, y + 4,
            r: 0.90, g: 0.92, b: 0.95, lineWidth: 0.4);
        y += 8.0;
      }
      y += 8;
    }

    // Ficha 2: Bens e Direitos - Investimentos
    if (report.assets.isNotEmpty) {
      drawSectionTitle('2. Bens e Direitos - Investimentos (Custo de Aquisicao)');
      for (final a in report.assets) {
        final titleLines = wrapPdfText('[${a.rfbGroup}/${a.rfbCode}] ${a.ticker} - ${a.name}', 54);
        final discLines = wrapPdfText(a.discrimination, 102);
        final blockH = (titleLines.length * 11.0) + (discLines.length * 9.5) + 10.0;
        ensureSpace(blockH, '2. Bens e Direitos - Investimentos');

        doc.drawText(
          '${report.year - 1}: ${brl(a.costPrevYearCents)}  |  ${report.year}: ${brl(a.costYearCents)}',
          marginLeft + 300,
          y + 10,
          fontSize: 7.8,
          r: 0.15,
          g: 0.18,
          b: 0.25,
        );
        for (final tl in titleLines) {
          doc.drawText(tl, marginLeft + 4, y + 10,
              fontSize: 8.2, bold: true, r: 0.15, g: 0.18, b: 0.25);
          y += 11.0;
        }
        for (final dl in discLines) {
          doc.drawText(dl, marginLeft + 4, y + 10,
              fontSize: 7.0, r: 0.40, g: 0.42, b: 0.48);
          y += 9.5;
        }
        doc.drawLine(marginLeft, y + 4, marginLeft + contentWidth, y + 4,
            r: 0.90, g: 0.92, b: 0.95, lineWidth: 0.4);
        y += 8.0;
      }
      y += 8;
    }

    // Ficha 3: Rendimentos Isentos e Exclusivos
    if (report.exemptIncomes.isNotEmpty) {
      drawSectionTitle('3. Rendimentos Isentos e Nao Tributaveis');
      for (final e in report.exemptIncomes) {
        final lines = wrapPdfText('[Cod. ${e.rfbCode}] ${e.sourceName} - ${e.categoryLabel}', 78);
        ensureSpace(lines.length * 11.0 + 8.0, '3. Rendimentos Isentos');
        doc.drawText(brl(e.totalCents), marginLeft + 420, y + 11,
            fontSize: 8.0, bold: true, r: 0.10, g: 0.45, b: 0.25);
        for (final l in lines) {
          doc.drawText(l, marginLeft + 4, y + 11,
              fontSize: 7.8, r: 0.15, g: 0.18, b: 0.25);
          y += 11.0;
        }
        doc.drawLine(marginLeft, y + 4, marginLeft + contentWidth, y + 4,
            r: 0.90, g: 0.92, b: 0.95, lineWidth: 0.4);
        y += 6.0;
      }
      y += 8;
    }

    if (report.exclusiveIncomes.isNotEmpty) {
      drawSectionTitle('4. Rendimentos Sujeitos a Tributacao Exclusiva');
      for (final e in report.exclusiveIncomes) {
        final lines = wrapPdfText(
          '[Cod. ${e.rfbCode}] ${e.sourceName} (IR Fonte: ${brl(e.taxWithheldCents)})',
          78,
        );
        ensureSpace(lines.length * 11.0 + 8.0, '4. Tributacao Exclusiva');
        doc.drawText(brl(e.totalCents), marginLeft + 420, y + 11,
            fontSize: 8.0, bold: true, r: 0.15, g: 0.20, b: 0.30);
        for (final l in lines) {
          doc.drawText(l, marginLeft + 4, y + 11,
              fontSize: 7.8, r: 0.15, g: 0.18, b: 0.25);
          y += 11.0;
        }
        doc.drawLine(marginLeft, y + 4, marginLeft + contentWidth, y + 4,
            r: 0.90, g: 0.92, b: 0.95, lineWidth: 0.4);
        y += 6.0;
      }
      y += 8;
    }

    // Ficha 5: Pagamentos Efetuados
    if (report.deductiblePayments.isNotEmpty) {
      drawSectionTitle('5. Pagamentos Efetuados (Despesas Dedutiveis / PGBL)');
      for (final p in report.deductiblePayments) {
        final lines = wrapPdfText('[Cod. ${p.rfbCode}] ${p.payee} (${p.categoryPath})', 78);
        ensureSpace(lines.length * 11.0 + 8.0, '5. Pagamentos Efetuados');
        doc.drawText(brl(p.totalCents), marginLeft + 420, y + 11,
            fontSize: 8.0, bold: true, r: 0.15, g: 0.20, b: 0.30);
        for (final l in lines) {
          doc.drawText(l, marginLeft + 4, y + 11,
              fontSize: 7.8, r: 0.15, g: 0.18, b: 0.25);
          y += 11.0;
        }
        doc.drawLine(marginLeft, y + 4, marginLeft + contentWidth, y + 4,
            r: 0.90, g: 0.92, b: 0.95, lineWidth: 0.4);
        y += 6.0;
      }
      y += 8;
    }

    // Ficha 5b: Doacoes Efetuadas (Cod. 80)
    if (report.donations.isNotEmpty) {
      drawSectionTitle('Doacoes Efetuadas (Cod. 80 - Nao dedutivel)');
      for (final d in report.donations) {
        final lines = wrapPdfText('[Cod. 80] ${d.payee} (${d.categoryPath})', 78);
        ensureSpace(lines.length * 11.0 + 8.0, 'Doacoes Efetuadas');
        doc.drawText(brl(d.totalCents), marginLeft + 420, y + 11,
            fontSize: 8.0, bold: true, r: 0.15, g: 0.20, b: 0.30);
        for (final l in lines) {
          doc.drawText(l, marginLeft + 4, y + 11,
              fontSize: 7.8, r: 0.15, g: 0.18, b: 0.25);
          y += 11.0;
        }
        doc.drawLine(marginLeft, y + 4, marginLeft + contentWidth, y + 4,
            r: 0.90, g: 0.92, b: 0.95, lineWidth: 0.4);
        y += 6.0;
      }
      y += 8;
    }

    // Ficha 6: Renda Variavel Mensal
    drawSectionTitle('6. Renda Variavel Mensal (Jan-Dez/${report.year})');
    for (final m in report.monthlyVariableIncome) {
      ensureSpace(18, '6. Renda Variavel Mensal');
      final common = m.pools[TaxPoolKind.commonSwing];
      final dt = m.pools[TaxPoolKind.dayTrade];
      final fii = m.pools[TaxPoolKind.fii];
      doc.drawText(
        '${m.monthYM}  |  Comum: ${brl(common?.realizedPnlCents ?? 0)}  |  DT: ${brl(dt?.realizedPnlCents ?? 0)}  |  FII: ${brl(fii?.realizedPnlCents ?? 0)}',
        marginLeft + 4,
        y + 11,
        fontSize: 7.5,
        r: 0.15,
        g: 0.18,
        b: 0.25,
        maxChars: 80,
      );
      doc.drawText(
        'DARF: ${brl(m.totalDarfPayableCents)} (${m.status.label})',
        marginLeft + 385,
        y + 11,
        fontSize: 7.5,
        bold: m.totalDarfPayableCents > 0,
        r: 0.15,
        g: 0.18,
        b: 0.25,
      );
      doc.drawLine(marginLeft, y + 15, marginLeft + contentWidth, y + 15,
          r: 0.90, g: 0.92, b: 0.95, lineWidth: 0.4);
      y += 17;
    }

    final bytes = doc.buildBytes();
    await saveAndOpenPdfBytes(
      context,
      pdfBytes: bytes,
      defaultFileName: 'dossie_irpf_${report.year}.pdf',
    );
  }

  /// Exporta o Espelho IRPF em CSV compatível com Excel (BOM UTF-8 + ';').
  static Future<void> exportIrpfAnnualCsv(
    BuildContext context,
    IrpfAnnualReport report,
  ) async {
    final sb = StringBuffer('\uFEFF');
    sb.writeln('Ficha;Grupo/Codigo;Identificacao;CNPJ;Saldo_Ano_Anterior;Saldo_Ano_Base;Discriminacao');
    for (final a in report.accounts) {
      sb.writeln(
        'Bens e Direitos (Bancos);${a.rfbGroup}/${a.rfbCode};"${a.name.replaceAll('"', '""')}";;'
        '${brl(a.balancePrevYearCents, showSymbol: false)};'
        '${brl(a.balanceYearCents, showSymbol: false)};'
        '"${a.discrimination.replaceAll('"', '""')}"',
      );
    }
    for (final a in report.assets) {
      sb.writeln(
        'Bens e Direitos (Investimentos);${a.rfbGroup}/${a.rfbCode};"${a.ticker} - ${a.name.replaceAll('"', '""')}";${a.cnpj};'
        '${brl(a.costPrevYearCents, showSymbol: false)};'
        '${brl(a.costYearCents, showSymbol: false)};'
        '"${a.discrimination.replaceAll('"', '""')}"',
      );
    }
    for (final e in report.exemptIncomes) {
      sb.writeln(
        'Rendimentos Isentos;${e.rfbCode};"${e.sourceName.replaceAll('"', '""')}";${e.cnpj};;'
        '${brl(e.totalCents, showSymbol: false)};"${e.categoryLabel.replaceAll('"', '""')}"',
      );
    }
    for (final e in report.exclusiveIncomes) {
      sb.writeln(
        'Tributacao Exclusiva;${e.rfbCode};"${e.sourceName.replaceAll('"', '""')}";${e.cnpj};;'
        '${brl(e.totalCents, showSymbol: false)};"IR Fonte: ${brl(e.taxWithheldCents)}"',
      );
    }
    for (final p in report.deductiblePayments) {
      sb.writeln(
        'Pagamentos Efetuados;${p.rfbCode};"${p.payee.replaceAll('"', '""')}";${p.cnpj};;'
        '${brl(p.totalCents, showSymbol: false)};"${p.categoryPath.replaceAll('"', '""')}"',
      );
    }
    for (final d in report.donations) {
      sb.writeln(
        'Doacoes Efetuadas;80;"${d.payee.replaceAll('"', '""')}";;;'
        '${brl(d.totalCents, showSymbol: false)};"${d.categoryPath.replaceAll('"', '""')}"',
      );
    }

    final csvBytes = Uint8List.fromList(utf8.encode(sb.toString()));
    if (kIsWeb) {
      triggerBrowserDownloadBytes(
        bytes: csvBytes,
        filename: 'espelho_irpf_${report.year}.csv',
        mimeType: 'text/csv;charset=utf-8',
      );
      return;
    }
    final savePath = await NativeFilePicker.saveFile(
      title: 'Exportar Espelho IRPF (CSV)',
      defaultName: 'espelho_irpf_${report.year}.csv',
      allowedExtensions: ['csv'],
    );
    if (savePath != null && savePath.isNotEmpty) {
      final f = File(savePath);
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(csvBytes, flush: true);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('✓ CSV exportado em:\n$savePath')),
        );
      }
    }
  }

  /// Gera Relatório Contábil Anual do Simples Nacional (PJ) em PDF A4.
  static Future<void> exportPjSimplesAnnualPdf(
    BuildContext context,
    MoneyStore store,
    int year,
  ) async {
    final doc = _SimpleA4PdfDocument(isLandscape: false);
    const marginLeft = 36.0;
    const contentWidth = 523.28;
    final profile = store.pjProfile;
    final summary = store.computePjYearSummary(year);
    final profitSummary = store.computePjProfitDistributionSummary(
      year,
      selectedMonthYM: '$year-12',
    );
    final company = (profile.companyName ?? 'Empresa (Simples Nacional)').trim();
    final cnpj = (profile.cnpj ?? '').trim();

    void drawHeader() {
      doc.fillRect(0, 0, doc.effectiveWidth, 60, r: 0.09, g: 0.14, b: 0.24);
      doc.drawText(
        'OpenMoney - Simples Nacional $year (DAS & Fator R)',
        marginLeft,
        24,
        fontSize: 13.5,
        bold: true,
        r: 1,
        g: 1,
        b: 1,
      );
      doc.drawText(
        '$company${cnpj.isNotEmpty ? " - CNPJ: $cnpj" : ""} | Gerado em ${fmtDate(todayISO())}',
        marginLeft,
        43,
        fontSize: 8.5,
        r: 0.85,
        g: 0.90,
        b: 0.98,
      );
    }

    drawHeader();

    double y = 76;
    doc.drawText(
      'Resumo Anual $year: Faturamento Bruto ${brl(summary.annualGrossRevenueCents)} | '
      'Folha/Pro-labore ${brl(summary.annualPayrollCents)} | '
      'DAS Total ${brl(summary.annualDasEffectiveCents)} | '
      'Lucros Distribuidos ${brl(profitSummary.yearTotalDistributedCents)}',
      marginLeft,
      y,
      fontSize: 8.5,
      bold: true,
      r: 0.15,
      g: 0.20,
      b: 0.28,
      maxChars: 105,
    );
    y += 22;

    doc.fillRect(marginLeft, y, contentWidth, 18, r: 0.92, g: 0.94, b: 0.97);
    doc.drawText('Comp.', marginLeft + 4, y + 12, fontSize: 7.5, bold: true);
    doc.drawText('Fat. Bruto', marginLeft + 62, y + 12, fontSize: 7.5, bold: true);
    doc.drawText('RBT12 (A)', marginLeft + 142, y + 12, fontSize: 7.5, bold: true);
    doc.drawText('FS12', marginLeft + 225, y + 12, fontSize: 7.5, bold: true);
    doc.drawText('Fator R', marginLeft + 300, y + 12, fontSize: 7.5, bold: true);
    doc.drawText('Valor DAS', marginLeft + 360, y + 12, fontSize: 7.5, bold: true);
    doc.drawText('Status', marginLeft + 445, y + 12, fontSize: 7.5, bold: true);
    y += 22;

    for (final m in summary.months) {
      if (y > doc.effectiveHeight - 40) {
        doc.newPage();
        drawHeader();
        y = 76;
      }
      doc.drawText(m.monthYM, marginLeft + 4, y + 10, fontSize: 7.5);
      doc.drawText(brl(m.totalMonthRevenueCents), marginLeft + 62, y + 10, fontSize: 7.5);
      doc.drawText(brl(m.effectiveRbt12Cents), marginLeft + 142, y + 10, fontSize: 7.5);
      doc.drawText(brl(m.fs12Cents), marginLeft + 225, y + 10, fontSize: 7.5);
      doc.drawText('${(m.fatorR * 100).toStringAsFixed(2)}%', marginLeft + 300, y + 10, fontSize: 7.5);
      doc.drawText(brl(m.effectiveDasCents), marginLeft + 360, y + 10, fontSize: 7.5, bold: m.effectiveDasCents > 0);
      doc.drawText(m.dasStatus.label, marginLeft + 445, y + 10, fontSize: 7.2);
      doc.drawLine(marginLeft, y + 14, marginLeft + contentWidth, y + 14,
          r: 0.90, g: 0.92, b: 0.95, lineWidth: 0.4);
      y += 16;
    }

    if (profitSummary.yearByPartnerCents.isNotEmpty) {
      y += 12;
      if (y + 34 > doc.effectiveHeight - 40) {
        doc.newPage();
        drawHeader();
        y = 76;
      }
      doc.fillRect(marginLeft, y, contentWidth, 18, r: 0.92, g: 0.94, b: 0.97);
      doc.drawText(
        'Distribuicao de Lucros por Socio (IRPF Cod. 09 — $year)',
        marginLeft + 4,
        y + 12,
        fontSize: 8.0,
        bold: true,
      );
      y += 22;
      for (final e in profitSummary.yearByPartnerCents.entries) {
        if (y > doc.effectiveHeight - 40) {
          doc.newPage();
          drawHeader();
          y = 76;
        }
        doc.drawText(e.key, marginLeft + 4, y + 10, fontSize: 8.0);
        doc.drawText(brl(e.value), marginLeft + 360, y + 10,
            fontSize: 8.0, bold: true);
        doc.drawLine(marginLeft, y + 14, marginLeft + contentWidth, y + 14,
            r: 0.90, g: 0.92, b: 0.95, lineWidth: 0.4);
        y += 16;
      }
    }

    final bytes = doc.buildBytes();
    await saveAndOpenPdfBytes(
      context,
      pdfBytes: bytes,
      defaultFileName: 'simples_nacional_$year.pdf',
    );
  }

  /// Gera o conteúdo CSV do demonstrativo anual do Simples Nacional (PJ).
  static String buildPjSimplesAnnualCsv(
    PjSimplesYearSummary summary, {
    PjProfitDistributionSummary? profitSummary,
  }) {
    final sb = StringBuffer('\uFEFF');
    sb.writeln(
        'Competencia;Faturamento_Bruto;RBT12_A;Folha_Mes;FS12;Fator_R_Pct;Qualifica_Anexo_III;Valor_DAS;Vencimento;Status;DAS_Pago;Lucros_Distribuidos');
    for (final m in summary.months) {
      final distCents = profitSummary?.monthlyDistributedCents[m.monthYM] ?? 0;
      sb.writeln(
        '${m.monthYM};'
        '${brl(m.totalMonthRevenueCents, showSymbol: false)};'
        '${brl(m.effectiveRbt12Cents, showSymbol: false)};'
        '${brl(m.currentMonthPayrollCents, showSymbol: false)};'
        '${brl(m.fs12Cents, showSymbol: false)};'
        '${(m.fatorR * 100).toStringAsFixed(2)};'
        '${m.qualifiesFatorR ? "Sim" : "Nao"};'
        '${brl(m.effectiveDasCents, showSymbol: false)};'
        '${m.dueDate};'
        '${m.dasStatus.label};'
        '${brl(m.dasRecord?.paidAmountCents ?? 0, showSymbol: false)};'
        '${brl(distCents, showSymbol: false)}',
      );
    }
    return sb.toString();
  }

  /// Exporta o demonstrativo anual do Simples Nacional (PJ) em CSV.
  static Future<void> exportPjSimplesAnnualCsv(
    BuildContext context,
    MoneyStore store,
    int year,
  ) async {
    final summary = store.computePjYearSummary(year);
    final profitSummary = store.computePjProfitDistributionSummary(
      year,
      selectedMonthYM: '$year-12',
    );
    final csvBytes = Uint8List.fromList(
      utf8.encode(
        buildPjSimplesAnnualCsv(summary, profitSummary: profitSummary),
      ),
    );
    if (kIsWeb) {
      triggerBrowserDownloadBytes(
        bytes: csvBytes,
        filename: 'simples_nacional_$year.csv',
        mimeType: 'text/csv;charset=utf-8',
      );
      return;
    }
    final savePath = await NativeFilePicker.saveFile(
      title: 'Exportar Simples Nacional (CSV)',
      defaultName: 'simples_nacional_$year.csv',
      allowedExtensions: ['csv'],
    );
    if (savePath != null && savePath.isNotEmpty) {
      final f = File(savePath);
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(csvBytes, flush: true);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('✓ CSV exportado em:\n$savePath')),
        );
      }
    }
  }
}
