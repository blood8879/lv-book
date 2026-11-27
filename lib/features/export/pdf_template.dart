import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../l10n/l10n.dart';
import '../fieldbook/domain/design_level.dart';
import '../fieldbook/domain/fieldbook.dart';
import '../fieldbook/domain/measurement.dart';
import '../fieldbook/domain/misclosure.dart';
import '../fieldbook/domain/misclosure_adjustment.dart';
import '../fieldbook/domain/reduction.dart';
import '../pro/pro_pdf_settings.dart';
import 'export_judgement.dart';
import 'export_labels.dart';
import 'package:intl/intl.dart';

class PdfExporter {
  static Future<Uint8List> generateFieldBookPdf({
    required FieldBook fieldBook,
    required List<Measurement> measurements,
    required String bmName,
    required double startElevation,
    String? closingBmName,
    MisclosureTolerance tolerance = MisclosureTolerance.defaults,
    ProPdfSettings? proSettings,
    required AppLocalizations l10n,
  }) async {
    final ttf = await loadDocumentFont();
    final closingElevation = fieldBook.closingElevationFor(startElevation);
    final closure = LevelClosureCheck.compute(
      measurements,
      startElevation: startElevation,
      closingElevation: closingElevation,
      tolerance: tolerance,
      method: fieldBook.reductionMethod,
      routeLength: fieldBook.routeLength,
    );
    final unit = tolerance.unit;
    final adjustment = fieldBookAdjustment(fieldBook, measurements, closure);

    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        header: (context) => _buildHeader(
          fieldBook,
          bmName,
          startElevation,
          closingLabelsForTest(
            fieldBook,
            startElevation: startElevation,
            bmName: bmName,
            closingBmName: closingBmName,
            l10n: l10n,
            unit: unit,
          ),
          ttf,
          proSettings,
          l10n,
          unit,
        ),
        footer: (context) => _buildFooter(context, ttf, proSettings),
        build: (context) => [
          if (proSettings?.watermarkText.trim().isNotEmpty == true)
            pw.Center(
              child: pw.Text(
                proSettings!.watermarkText.trim(),
                style: pw.TextStyle(
                  font: ttf,
                  fontSize: 28,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey400,
                ),
              ),
            ),
          pw.SizedBox(height: 12),
          _buildTable(
            measurements,
            fieldBook.reductionMethod,
            ttf,
            l10n,
            design: exportsDesignColumns(fieldBook, measurements),
            adjustment: adjustment,
          ),
          pw.SizedBox(height: 16),
          _buildSummary(
            closure,
            ttf,
            proSettings,
            l10n,
            adjustmentNote: adjustment == null
                ? null
                : exportAdjustmentNote(l10n, adjustment, unit),
          ),
          if (proSettings?.includeSignatureLines == true) ...[
            pw.SizedBox(height: 20),
            buildSignatureLines(ttf, proSettings, l10n),
          ],
        ],
      ),
    );

    return pdf.save();
  }

  /// NotoSansKR (covers Latin and Korean); shared by every app PDF.
  static Future<pw.Font> loadDocumentFont() async {
    try {
      final bytes = await rootBundle.load(
        'assets/fonts/NotoSansKR-Regular.ttf',
      );
      return pw.Font.ttf(bytes);
    } catch (_) {
      return PdfGoogleFonts.notoSansKRRegular();
    }
  }

  static pw.Widget _buildHeader(
    FieldBook fieldBook,
    String bmName,
    double startElevation,
    List<String> closingLabels,
    pw.Font ttf,
    ProPdfSettings? proSettings,
    AppLocalizations l10n,
    LengthUnit unit,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (proSettings?.hasBranding == true) ...[
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                proSettings!.companyName.trim().isEmpty
                    ? l10n.exportCompanyNotSet
                    : proSettings.companyName.trim(),
                style: pw.TextStyle(
                  font: ttf,
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (proSettings.authorName.trim().isNotEmpty)
                pw.Text(
                  l10n.exportLabelValue(
                    l10n.exportFieldAuthor,
                    proSettings.authorName.trim(),
                  ),
                  style: pw.TextStyle(font: ttf, fontSize: 10),
                ),
            ],
          ),
          pw.SizedBox(height: 8),
        ],
        pw.Center(
          child: pw.Text(
            proSettings == null
                ? l10n.exportDocTitle
                : l10n.exportDocTitleWithTemplate(
                    proSettings.documentTemplate.label(l10n),
                  ),
            style: pw.TextStyle(
              font: ttf,
              fontSize: 21,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: -0.3,
            ),
          ),
        ),
        pw.SizedBox(height: 14),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              l10n.exportLabelValue(l10n.exportFieldTitle, fieldBook.title),
              style: pw.TextStyle(font: ttf, fontSize: 12),
            ),
            pw.Text(
              l10n.exportLabelValue(
                l10n.exportFieldDate,
                DateFormat('yyyy-MM-dd').format(fieldBook.date),
              ),
              style: pw.TextStyle(font: ttf, fontSize: 12),
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              l10n.exportLabelValue(l10n.exportFieldStartBm, bmName),
              style: pw.TextStyle(font: ttf, fontSize: 12),
            ),
            pw.Text(
              l10n.exportLabelValue(
                l10n.exportFieldBmElevation,
                exportLength(startElevation, unit),
              ),
              style: pw.TextStyle(font: ttf, fontSize: 12),
            ),
          ],
        ),
        if (closingLabels.isNotEmpty) ...[
          pw.SizedBox(height: 4),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              for (final label in closingLabels)
                pw.Text(label, style: pw.TextStyle(font: ttf, fontSize: 12)),
            ],
          ),
        ],
        ..._metadataRows(fieldBook, ttf, l10n, unit),
        if (fieldBook.memo != null && fieldBook.memo!.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: pw.Text(
              l10n.exportLabelValue(l10n.exportFieldMemo, fieldBook.memo!),
              style: pw.TextStyle(font: ttf, fontSize: 10),
            ),
          ),
        pw.SizedBox(height: 6),
        pw.Divider(thickness: 0.7, color: PdfColors.grey500),
      ],
    );
  }

  static List<pw.Widget> _metadataRows(
    FieldBook fieldBook,
    pw.Font ttf,
    AppLocalizations l10n,
    LengthUnit unit,
  ) {
    final items = metadataLabelsForTest(fieldBook, l10n: l10n, unit: unit);
    if (items.isEmpty) return const [];
    return [
      pw.SizedBox(height: 4),
      pw.Wrap(
        spacing: 10,
        runSpacing: 2,
        children: [
          for (final item in items)
            pw.Text(item, style: pw.TextStyle(font: ttf, fontSize: 10)),
        ],
      ),
    ];
  }

  /// Header items for the closing reference ('Closing BM: BM-1 (loop)',
  /// 'Closing RL: 100.000 m'); empty when none is set.
  static List<String> closingLabelsForTest(
    FieldBook fieldBook, {
    required double startElevation,
    required String bmName,
    String? closingBmName,
    required AppLocalizations l10n,
    LengthUnit unit = LengthUnit.metres,
  }) {
    final closingElevation = fieldBook.closingElevationFor(startElevation);
    if (closingElevation == null) return const [];
    final name = switch (fieldBook.closingMode) {
      ClosingReferenceMode.loop => l10n.exportClosingLoopName(bmName),
      ClosingReferenceMode.benchmark => closingBmName ?? 'BM',
      _ => null,
    };
    return [
      if (name != null) l10n.exportLabelValue(l10n.exportFieldClosingBm, name),
      l10n.exportLabelValue(
        l10n.exportFieldClosingRl,
        exportLength(closingElevation, unit),
      ),
    ];
  }

  /// Header items. The reduction method and the unit are printed when they
  /// differ from the defaults (HI, metres), so default books print as before;
  /// metres are already visible on the BM/closing RL ('100.000 m').
  static List<String> metadataLabelsForTest(
    FieldBook fieldBook, {
    required AppLocalizations l10n,
    LengthUnit unit = LengthUnit.metres,
  }) {
    String item(String label, String value) =>
        l10n.exportLabelValue(label, value);
    return [
      if (fieldBook.surveyor?.trim().isNotEmpty == true)
        item(l10n.exportFieldSurveyor, fieldBook.surveyor!.trim()),
      if (fieldBook.checker?.trim().isNotEmpty == true)
        item(l10n.exportFieldChecker, fieldBook.checker!.trim()),
      if (fieldBook.instrument?.trim().isNotEmpty == true)
        item(l10n.exportFieldInstrument, fieldBook.instrument!.trim()),
      if (fieldBook.weather?.trim().isNotEmpty == true)
        item(l10n.exportFieldWeather, fieldBook.weather!.trim()),
      if (fieldBook.workSection?.trim().isNotEmpty == true)
        item(l10n.exportFieldSection, fieldBook.workSection!.trim()),
      if (fieldBook.jobNumber?.trim().isNotEmpty == true)
        item(l10n.exportFieldJobNumber, fieldBook.jobNumber!.trim()),
      if (fieldBook.reductionMethod != ReductionMethod.heightOfInstrument)
        item(
          l10n.exportFieldReductionMethod,
          exportReductionMethodLabel(l10n, fieldBook.reductionMethod),
        ),
      if (unit != LengthUnit.metres) item(l10n.exportFieldUnit, unit.symbol),
      if (fieldBook.routeLength != null)
        item(
          l10n.exportFieldRouteLength,
          '${fieldBook.routeLength!.toStringAsFixed(2)} ${unit.routeSymbol}',
        ),
      item(
        l10n.exportFieldReviewStatus,
        exportReviewStatusLabel(l10n, fieldBook.reviewStatus),
      ),
      if (fieldBook.reviewedAt != null)
        item(
          l10n.exportFieldReviewDate,
          DateFormat('yyyy-MM-dd').format(fieldBook.reviewedAt!),
        ),
      if (fieldBook.reviewMemo?.trim().isNotEmpty == true)
        item(l10n.exportFieldReviewMemo, fieldBook.reviewMemo!.trim()),
    ];
  }

  /// Measurement table headers and cells; also used by tests. With
  /// [design], Design / Cut-Fill sit between RL and Remarks and cut/fill is
  /// lettered ('C 0.125' / 'F 0.040'). With [adjustment], Correction
  /// ('−0.002') / Adjusted RL follow RL.
  static (List<String>, List<List<String>>) tableForTest(
    List<Measurement> measurements,
    ReductionMethod method,
    AppLocalizations l10n, {
    bool design = false,
    MisclosureAdjustment? adjustment,
  }) {
    final columns = exportTableColumns(
      method: method,
      intermediateSights: exportUsesIntermediateColumn(l10n),
      design: design,
      designBeforeRemarks: true,
      adjusted: adjustment != null,
    );
    return (
      [for (final c in columns) exportColumnHeader(l10n, c)],
      exportTableRows(
        measurements,
        columns: columns,
        adjustment: adjustment,
        empty: '-',
        cutFillText: (value) => formatCutFill(
          value,
          cutLetter: l10n.exportCutLetter,
          fillLetter: l10n.exportFillLetter,
        ),
        correctionText: formatCorrection,
      ),
    );
  }

  static pw.Widget _buildTable(
    List<Measurement> measurements,
    ReductionMethod method,
    pw.Font ttf,
    AppLocalizations l10n, {
    bool design = false,
    MisclosureAdjustment? adjustment,
  }) {
    final (headers, data) = tableForTest(
      measurements,
      method,
      l10n,
      design: design,
      adjustment: adjustment,
    );
    final style = pw.TextStyle(font: ttf, fontSize: 10);
    final headerStyle = pw.TextStyle(
      font: ttf,
      fontSize: 10,
      fontWeight: pw.FontWeight.bold,
    );

    return pw.TableHelper.fromTextArray(
      headerStyle: headerStyle,
      cellStyle: style,
      headerAlignment: pw.Alignment.center,
      cellAlignment: pw.Alignment.center,
      cellHeight: 22,
      headerPadding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      cellPadding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      border: pw.TableBorder.all(color: PdfColors.grey500, width: 0.7),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      headers: headers,
      data: data,
    );
  }

  /// Check box items as (label, value) pairs; also used by tests.
  /// Row 1/2: arithmetic check (ΣBS − ΣFS = Final RL − Start RL).
  /// Rise and fall only: ΣRise / ΣFall / ΣRise − ΣFall.
  /// Last row: closing RL, misclosure and allowed value, or "not available".
  static List<List<(String, String)>> checkRowsForTest(
    LevelClosureCheck closure, {
    required AppLocalizations l10n,
  }) {
    final sums = closure.sums;
    final misclosure = closure.misclosure;
    return [
      [
        (l10n.exportCheckSumBs, sums.sumBs.toStringAsFixed(3)),
        (l10n.exportCheckSumFs, sums.sumFs.toStringAsFixed(3)),
        (l10n.exportCheckDifference, sums.difference.toStringAsFixed(3)),
      ],
      [
        (l10n.exportCheckStartRl, sums.firstGh.toStringAsFixed(3)),
        (l10n.exportCheckFinalRl, sums.lastGh.toStringAsFixed(3)),
        (
          l10n.exportCheckRlDifference,
          (sums.lastGh - sums.firstGh).toStringAsFixed(3),
        ),
      ],
      if (closure.method == ReductionMethod.riseAndFall)
        [
          (
            l10n.exportCheckSumRise,
            closure.riseFall.sumRise.toStringAsFixed(3),
          ),
          (
            l10n.exportCheckSumFall,
            closure.riseFall.sumFall.toStringAsFixed(3),
          ),
          (
            l10n.exportCheckRiseFallDifference,
            closure.riseFall.difference.toStringAsFixed(3),
          ),
        ],
      if (misclosure == null)
        [(l10n.exportCheckMisclosure, l10n.exportCheckMisclosureUnavailable)]
      else
        [
          (
            l10n.exportFieldClosingRl,
            closure.closingElevation!.toStringAsFixed(3),
          ),
          (l10n.exportCheckMisclosure, formatMisclosure(misclosure)),
          (
            l10n.exportCheckAllowed,
            closure.allowed == null
                ? l10n.exportCheckAllowedUnavailable
                : formatAllowedMisclosure(closure.allowed!),
          ),
        ],
      // K·√L / c·√n with its numbers ('±10 mm·√2.40 km = ±15.5 mm').
      if (misclosure != null && closure.allowedFormula != null)
        [(l10n.exportCheckToleranceRule, closure.allowedFormula!)],
    ];
  }

  /// [adjustmentNote]: the distribution note of a book distributing its
  /// misclosure ([exportAdjustmentNote]), printed under the check rows.
  static pw.Widget _buildSummary(
    LevelClosureCheck closure,
    pw.Font ttf,
    ProPdfSettings? proSettings,
    AppLocalizations l10n, {
    String? adjustmentNote,
  }) {
    final isOk = closure.isSuitable;
    final rows = checkRowsForTest(closure, l10n: l10n);
    final style = pw.TextStyle(font: ttf, fontSize: 10);
    pw.TextStyle judged(bool ok) => style.copyWith(
      fontWeight: pw.FontWeight.bold,
      color: ok ? PdfColors.green : PdfColors.red,
    );

    final riseFallRow = closure.method == ReductionMethod.riseAndFall ? 2 : -1;
    final closingRow = rows.indexWhere(
      (row) => row.any((item) => item.$1 == l10n.exportCheckMisclosure),
    );
    pw.Widget item(int row, int column) {
      final (label, value) = rows[row][column];
      // Judged values: Final − Start (arithmetic check), ΣRise − ΣFall and
      // the misclosure.
      final textStyle = switch ((row, column)) {
        (1, 2) => judged(closure.arithmeticOk),
        (_, 2) when row == riseFallRow => judged(closure.riseFallOk),
        (_, 1) when row == closingRow && closure.hasClosing => judged(
          closure.withinTolerance ?? false,
        ),
        _ => style,
      };
      return pw.Text(l10n.exportCheckValue(label, value), style: textStyle);
    }

    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        border: pw.Border.all(color: PdfColors.grey500, width: 0.7),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            closure.hasClosing
                ? l10n.exportCheckTitleWithClosure
                : l10n.exportCheckTitle,
            style: pw.TextStyle(
              font: ttf,
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          for (var r = 0; r < rows.length; r++) ...[
            pw.SizedBox(height: r == 0 ? 6 : 4),
            pw.Row(
              mainAxisAlignment: rows[r].length == 1
                  ? pw.MainAxisAlignment.start
                  : pw.MainAxisAlignment.spaceBetween,
              children: [
                for (var c = 0; c < rows[r].length; c++)
                  rows[r].length == 1
                      ? pw.Text(
                          l10n.exportCheckValue(rows[r][c].$1, rows[r][c].$2),
                          style: style.copyWith(color: PdfColors.grey700),
                        )
                      : item(r, c),
              ],
            ),
          ],
          if (adjustmentNote != null) ...[
            pw.SizedBox(height: 4),
            pw.Text(
              l10n.exportLabelValue(l10n.exportCheckAdjustment, adjustmentNote),
              style: style.copyWith(fontWeight: pw.FontWeight.bold),
            ),
          ],
          if (proSettings?.includeCheckJudgement == true) ...[
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              decoration: pw.BoxDecoration(
                color: isOk ? PdfColors.green50 : PdfColors.red50,
                border: pw.Border.all(
                  color: isOk ? PdfColors.green : PdfColors.red,
                  width: 0.8,
                ),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Text(
                l10n.exportLabelValue(
                  l10n.exportCheckResult,
                  ExportJudgement.labelForClosure(closure, l10n: l10n),
                ),
                style: pw.TextStyle(
                  font: ttf,
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: isOk ? PdfColors.green800 : PdfColors.red800,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Prepared / Checked / Approved boxes; the registered signature image
  /// (if any) goes into "Prepared".
  static pw.Widget buildSignatureLines(
    pw.Font ttf,
    ProPdfSettings? proSettings,
    AppLocalizations l10n,
  ) {
    pw.MemoryImage? signatureImage;
    final signature = proSettings?.signaturePng.trim() ?? '';
    if (signature.isNotEmpty) {
      try {
        signatureImage = pw.MemoryImage(base64Decode(signature));
      } catch (_) {
        signatureImage = null;
      }
    }

    pw.Widget cell(String title, {pw.MemoryImage? image}) {
      return pw.Expanded(
        child: pw.Container(
          height: 72,
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey500, width: 0.7),
          ),
          child: pw.Column(
            children: [
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(vertical: 5),
                decoration: const pw.BoxDecoration(
                  color: PdfColors.grey200,
                  border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.grey500, width: 0.7),
                  ),
                ),
                child: pw.Center(
                  child: pw.Text(
                    title,
                    style: pw.TextStyle(
                      font: ttf,
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ),
              pw.Expanded(
                child: image == null
                    ? pw.SizedBox()
                    : pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Image(image, fit: pw.BoxFit.contain),
                      ),
              ),
            ],
          ),
        ),
      );
    }

    return pw.Row(
      children: [
        cell(l10n.exportSignaturePrepared, image: signatureImage),
        pw.SizedBox(width: 8),
        cell(l10n.exportSignatureChecked),
        pw.SizedBox(width: 8),
        cell(l10n.exportSignatureApproved),
      ],
    );
  }

  static pw.Widget _buildFooter(
    pw.Context context,
    pw.Font ttf,
    ProPdfSettings? proSettings,
  ) {
    final footerNote = proSettings?.footerNote.trim() ?? '';
    return pw.Container(
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            footerNote,
            style: pw.TextStyle(font: ttf, fontSize: 9, color: PdfColors.grey),
          ),
          pw.Text(
            '${context.pageNumber} / ${context.pagesCount}',
            style: pw.TextStyle(font: ttf, fontSize: 10, color: PdfColors.grey),
          ),
        ],
      ),
    );
  }
}
