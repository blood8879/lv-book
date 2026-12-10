import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/l10n.dart';
import '../fieldbook/domain/design_level.dart';
import '../fieldbook/domain/fieldbook.dart';
import '../fieldbook/domain/measurement.dart';
import '../fieldbook/domain/misclosure.dart';
import '../pro/pro_pdf_settings.dart';
import 'export_labels.dart';
import 'pdf_template.dart';
import 'profile_data.dart';

/// Longitudinal profile (종단면도) PDF: ground level along the stations on
/// A4 landscape, with design levels and adjusted RLs when the book exports
/// them, a data table under the graph and long runs split over pages.
class ProfilePdfExporter {
  static const pointsPerPage = 25;

  static const _ground = PdfColors.blue800;
  static const _design = PdfColors.orange700;
  static const _adjusted = PdfColors.green700;

  // Chart geometry (points). The plot sits inside the chart box.
  static const _chartHeight = 330.0;
  static const _axisWidth = 46.0;
  static const _rightPad = 12.0;
  static const _topPad = 44.0; // room for the vertical RL labels
  static const _labelBand = 54.0; // station labels under the X axis

  static Future<Uint8List> generate({
    required FieldBook fieldBook,
    required List<Measurement> measurements,
    required String bmName,
    required double startElevation,
    String? closingBmName,
    String projectName = '',
    MisclosureTolerance tolerance = MisclosureTolerance.defaults,
    ProPdfSettings? proSettings,
    required AppLocalizations l10n,
  }) async {
    final data = profileDataForFieldBook(
      fieldBook,
      measurements,
      startElevation: startElevation,
      tolerance: tolerance,
    );
    if (!data.canPlot) {
      throw StateError('profile needs at least two stations with an RL');
    }
    final font = await PdfExporter.loadDocumentFont();
    final unit = tolerance.unit;
    final pages = profilePages(data.points.length, perPage: pointsPerPage);

    const format = PdfPageFormat(
      29.7 * PdfPageFormat.cm,
      21.0 * PdfPageFormat.cm,
      marginAll: 24,
    );
    final chartWidth = format.availableWidth;
    final plotWidth = chartWidth - _axisWidth - _rightPad;
    final plotHeight = _chartHeight - _topPad - _labelBand;

    final (low, high) = data.levelRange;
    final axis = niceAxis(low, high);

    // Every page uses the same scales, so the drawing reads continuously.
    final maxSpan = data.spacing == ProfileSpacing.chainage
        ? pages
              .map((p) => data.points[p.$2].x - data.points[p.$1].x)
              .reduce(math.max)
        : (pages.map((p) => p.$2 - p.$1).reduce(math.max)).toDouble();
    final exaggeration = data.spacing == ProfileSpacing.chainage
        ? verticalExaggeration(
            plotWidth: plotWidth,
            plotHeight: plotHeight,
            horizontalSpan: maxSpan,
            verticalSpan: axis.max - axis.min,
          )
        : null;

    final closingLabels = PdfExporter.closingLabelsForTest(
      fieldBook,
      startElevation: startElevation,
      bmName: bmName,
      closingBmName: closingBmName,
      l10n: l10n,
      unit: unit,
    );
    final notes = footnotesForTest(
      data,
      l10n: l10n,
      unit: unit,
      exaggeration: exaggeration,
    );

    final doc = pw.Document(title: l10n.exportProfileDocTitle);
    for (var n = 0; n < pages.length; n++) {
      final (start, end) = pages[n];
      final slice = data.points.sublist(start, end + 1);
      doc.addPage(
        pw.Page(
          pageFormat: format,
          build: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _header(
                fieldBook: fieldBook,
                projectName: projectName,
                bmName: bmName,
                startElevation: startElevation,
                closingLabels: closingLabels,
                unit: unit,
                font: font,
                l10n: l10n,
                proSettings: proSettings,
              ),
              pw.SizedBox(height: 6),
              _legend(data, font, l10n),
              pw.SizedBox(height: 2),
              _chart(
                slice,
                data: data,
                axis: axis,
                width: chartWidth,
                plotWidth: plotWidth,
                plotHeight: plotHeight,
                xStart: slice.first.x,
                xSpan: maxSpan,
                font: font,
              ),
              pw.SizedBox(height: 6),
              _table(slice, data: data, font: font, l10n: l10n),
              pw.Spacer(),
              for (final note in notes)
                pw.Text(
                  note,
                  style: pw.TextStyle(
                    font: font,
                    fontSize: 7.5,
                    color: PdfColors.grey800,
                  ),
                ),
              pw.SizedBox(height: 4),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    proSettings?.footerNote.trim() ?? '',
                    style: pw.TextStyle(
                      font: font,
                      fontSize: 8,
                      color: PdfColors.grey,
                    ),
                  ),
                  pw.Text(
                    '${n + 1} / ${pages.length}',
                    style: pw.TextStyle(
                      font: font,
                      fontSize: 9,
                      color: PdfColors.grey,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return doc.save();
  }

  /// Footnotes under the table: horizontal spacing, vertical exaggeration,
  /// omitted BM/TP points and the misclosure distribution.
  static List<String> footnotesForTest(
    ProfileData data, {
    required AppLocalizations l10n,
    LengthUnit unit = LengthUnit.metres,
    double? exaggeration,
  }) => [
    data.spacing == ProfileSpacing.chainage
        ? l10n.exportProfileSpacingChainage
        : l10n.exportProfileSpacingEqual,
    exaggeration == null
        ? l10n.exportProfileExaggerationNotApplicable
        : l10n.exportProfileExaggeration(formatExaggeration(exaggeration)),
    if (data.omittedCount > 0) l10n.exportProfileOmitted(data.omittedCount),
    if (data.adjustment != null)
      l10n.exportLabelValue(
        l10n.exportCheckAdjustment,
        exportAdjustmentNote(l10n, data.adjustment!, unit),
      ),
  ];

  /// Data table rows (label, then one cell per point); also used by tests.
  static List<List<String>> tableRowsForTest(
    List<ProfilePoint> points, {
    required ProfileData data,
    required AppLocalizations l10n,
  }) {
    String level(double? v) => v == null ? '-' : v.toStringAsFixed(3);
    return [
      [
        exportColumnHeader(l10n, ExportColumn.station),
        for (final p in points) _shortName(p.station),
      ],
      if (data.spacing == ProfileSpacing.chainage)
        [
          l10n.exportProfileChainage,
          for (final p in points) formatChainage(p.chainage!),
        ],
      [
        exportColumnHeader(l10n, ExportColumn.rl),
        for (final p in points) level(p.rl),
      ],
      if (data.showDesign) ...[
        [
          exportColumnHeader(l10n, ExportColumn.design),
          for (final p in points) level(p.design),
        ],
        [
          exportColumnHeader(l10n, ExportColumn.cutFill),
          for (final p in points)
            p.cutFill == null
                ? '-'
                : formatCutFill(
                    p.cutFill!,
                    cutLetter: l10n.exportCutLetter,
                    fillLetter: l10n.exportFillLetter,
                  ),
        ],
      ],
      if (data.showAdjusted)
        [
          exportColumnHeader(l10n, ExportColumn.adjustedRl),
          for (final p in points) level(p.adjustedRl),
        ],
    ];
  }

  static String _shortName(String name) {
    final trimmed = name.trim();
    return trimmed.length <= 12 ? trimmed : '${trimmed.substring(0, 11)}…';
  }

  static pw.Widget _header({
    required FieldBook fieldBook,
    required String projectName,
    required String bmName,
    required double startElevation,
    required List<String> closingLabels,
    required LengthUnit unit,
    required pw.Font font,
    required AppLocalizations l10n,
    ProPdfSettings? proSettings,
  }) {
    final style = pw.TextStyle(font: font, fontSize: 9);
    final items = [
      l10n.exportLabelValue(l10n.exportFieldTitle, fieldBook.title),
      if (projectName.trim().isNotEmpty)
        l10n.exportLabelValue(l10n.exportFieldProject, projectName.trim()),
      l10n.exportLabelValue(
        l10n.exportFieldDate,
        DateFormat('yyyy-MM-dd').format(fieldBook.date),
      ),
      l10n.exportLabelValue(
        l10n.exportFieldStartBm,
        '$bmName (${exportLength(startElevation, unit)})',
      ),
      ...closingLabels,
      l10n.exportLabelValue(l10n.exportFieldUnit, unit.symbol),
    ];
    final company = proSettings?.hasBranding == true
        ? proSettings!.companyName.trim()
        : '';
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              l10n.exportProfileDocTitle,
              style: pw.TextStyle(
                font: font,
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            if (company.isNotEmpty)
              pw.Text(
                company,
                style: style.copyWith(fontWeight: pw.FontWeight.bold),
              ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Wrap(
          spacing: 14,
          runSpacing: 2,
          children: [for (final item in items) pw.Text(item, style: style)],
        ),
        pw.SizedBox(height: 4),
        pw.Divider(thickness: 0.6, color: PdfColors.grey500, height: 1),
      ],
    );
  }

  static pw.Widget _legend(
    ProfileData data,
    pw.Font font,
    AppLocalizations l10n,
  ) {
    pw.Widget entry(String label, PdfColor color, {bool dashed = false}) =>
        pw.Row(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.CustomPaint(
              size: const PdfPoint(18, 6),
              painter: (canvas, size) {
                canvas
                  ..setStrokeColor(color)
                  ..setLineWidth(1.4);
                if (dashed) canvas.setLineDashPattern([3, 2]);
                canvas
                  ..moveTo(0, size.y / 2)
                  ..lineTo(size.x, size.y / 2)
                  ..strokePath();
                if (dashed) canvas.setLineDashPattern();
              },
            ),
            pw.SizedBox(width: 4),
            pw.Text(label, style: pw.TextStyle(font: font, fontSize: 8)),
            pw.SizedBox(width: 14),
          ],
        );
    return pw.Row(
      children: [
        entry(exportColumnHeader(l10n, ExportColumn.rl), _ground),
        if (data.showDesign)
          entry(
            exportColumnHeader(l10n, ExportColumn.design),
            _design,
            dashed: true,
          ),
        if (data.showAdjusted)
          entry(exportColumnHeader(l10n, ExportColumn.adjustedRl), _adjusted),
      ],
    );
  }

  static pw.Widget _chart(
    List<ProfilePoint> points, {
    required ProfileData data,
    required ({double min, double max, double step}) axis,
    required double width,
    required double plotWidth,
    required double plotHeight,
    required double xStart,
    required double xSpan,
    required pw.Font font,
  }) {
    // Plot coordinates measured from the chart's top-left corner.
    double px(ProfilePoint p) =>
        _axisWidth + (p.x - xStart) / xSpan * plotWidth;
    double py(double level) =>
        _topPad + (axis.max - level) / (axis.max - axis.min) * plotHeight;

    final ticks = <double>[
      for (var v = axis.min; v <= axis.max + axis.step / 1000; v += axis.step)
        v,
    ];
    final tickDecimals = axis.step >= 1
        ? 0
        : axis.step >= 0.1
        ? (axis.step * 10 % 1 == 0 ? 1 : 2)
        : 3;

    final labelStyle = pw.TextStyle(font: font, fontSize: 6.5);
    const rotate = math.pi / 2;

    return pw.SizedBox(
      width: width,
      height: _chartHeight,
      child: pw.Stack(
        children: [
          pw.Positioned.fill(
            child: pw.CustomPaint(
              size: PdfPoint(width, _chartHeight),
              painter: (canvas, size) {
                // The canvas is y-up from the bottom-left corner.
                double cy(double top) => size.y - top;

                // Grid and frame.
                canvas
                  ..setStrokeColor(PdfColors.grey300)
                  ..setLineWidth(0.4);
                for (final v in ticks) {
                  canvas
                    ..moveTo(_axisWidth, cy(py(v)))
                    ..lineTo(_axisWidth + plotWidth, cy(py(v)));
                }
                for (final p in points) {
                  canvas
                    ..moveTo(px(p), cy(_topPad))
                    ..lineTo(px(p), cy(_topPad + plotHeight));
                }
                canvas.strokePath();
                canvas
                  ..setStrokeColor(PdfColors.grey700)
                  ..setLineWidth(0.7)
                  ..drawRect(
                    _axisWidth,
                    cy(_topPad + plotHeight),
                    plotWidth,
                    plotHeight,
                  )
                  ..strokePath();

                void line(
                  List<(double, double)> pts,
                  PdfColor color, {
                  bool dashed = false,
                  double width = 1.4,
                }) {
                  if (pts.length < 2) return;
                  canvas
                    ..setStrokeColor(color)
                    ..setLineWidth(width)
                    ..setLineJoin(PdfLineJoin.round);
                  if (dashed) canvas.setLineDashPattern([4, 2.5]);
                  canvas.moveTo(pts.first.$1, cy(pts.first.$2));
                  for (final pt in pts.skip(1)) {
                    canvas.lineTo(pt.$1, cy(pt.$2));
                  }
                  canvas.strokePath();
                  if (dashed) canvas.setLineDashPattern();
                }

                if (data.showDesign) {
                  line(
                    [
                      for (final p in points)
                        if (p.design != null) (px(p), py(p.design!)),
                    ],
                    _design,
                    dashed: true,
                  );
                }
                if (data.showAdjusted) {
                  line(
                    [
                      for (final p in points)
                        if (p.adjustedRl != null) (px(p), py(p.adjustedRl!)),
                    ],
                    _adjusted,
                    width: 1,
                  );
                }
                line([for (final p in points) (px(p), py(p.rl))], _ground);
                canvas.setFillColor(_ground);
                for (final p in points) {
                  canvas
                    ..drawEllipse(px(p), cy(py(p.rl)), 1.8, 1.8)
                    ..fillPath();
                }
              },
            ),
          ),
          // Y axis values.
          for (final v in ticks)
            pw.Positioned(
              left: 0,
              top: py(v) - 4,
              child: pw.SizedBox(
                width: _axisWidth - 4,
                child: pw.Text(
                  v.toStringAsFixed(tickDecimals),
                  textAlign: pw.TextAlign.right,
                  style: labelStyle,
                ),
              ),
            ),
          // RL values at the points (vertical, reading upwards).
          for (final p in points)
            pw.Positioned(
              left: px(p) - 5,
              top: py(p.rl) - 3 - 36,
              child: pw.SizedBox(
                width: 10,
                height: 36,
                child: pw.Align(
                  alignment: pw.Alignment.bottomCenter,
                  child: pw.Transform.rotateBox(
                    angle: rotate,
                    unconstrained: true,
                    child: pw.Text(
                      p.rl.toStringAsFixed(3),
                      style: labelStyle.copyWith(color: _ground),
                    ),
                  ),
                ),
              ),
            ),
          // Station names under the X axis (vertical, ending at the axis).
          for (final p in points)
            pw.Positioned(
              left: px(p) - 5,
              top: _topPad + plotHeight + 3,
              child: pw.SizedBox(
                width: 10,
                height: _labelBand - 4,
                child: pw.Align(
                  alignment: pw.Alignment.topCenter,
                  child: pw.Transform.rotateBox(
                    angle: rotate,
                    unconstrained: true,
                    child: pw.Text(_shortName(p.station), style: labelStyle),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static pw.Widget _table(
    List<ProfilePoint> points, {
    required ProfileData data,
    required pw.Font font,
    required AppLocalizations l10n,
  }) {
    final rows = tableRowsForTest(points, data: data, l10n: l10n);
    final style = pw.TextStyle(font: font, fontSize: 5.8);
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey500, width: 0.4),
      columnWidths: {0: const pw.FixedColumnWidth(72)},
      defaultColumnWidth: const pw.FlexColumnWidth(),
      children: [
        for (final row in rows)
          pw.TableRow(
            children: [
              for (var c = 0; c < row.length; c++)
                pw.Container(
                  color: c == 0 ? PdfColors.grey200 : null,
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 1.5,
                    vertical: 2,
                  ),
                  alignment: c == 0
                      ? pw.Alignment.centerLeft
                      : pw.Alignment.center,
                  child: pw.Text(
                    row[c],
                    maxLines: 1,
                    style: c == 0
                        ? style.copyWith(fontWeight: pw.FontWeight.bold)
                        : style,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
