import '../../l10n/l10n.dart';
import '../fieldbook/domain/design_level.dart';
import '../fieldbook/domain/fieldbook.dart';
import '../fieldbook/domain/measurement.dart';
import '../fieldbook/domain/misclosure.dart';
import '../fieldbook/domain/misclosure_adjustment.dart';
import '../fieldbook/domain/reduction.dart';

/// Export-document labels for domain enums, in the export (app) language.
String exportReviewStatusLabel(
  AppLocalizations l10n,
  FieldBookReviewStatus status,
) => switch (status) {
  FieldBookReviewStatus.draft => l10n.exportReviewStatusDraft,
  FieldBookReviewStatus.reviewed => l10n.exportReviewStatusReviewed,
  FieldBookReviewStatus.needsCheck => l10n.exportReviewStatusNeedsCheck,
};

/// 'Height of instrument' / 'Rise and fall' (기고식 / 승강식).
String exportReductionMethodLabel(
  AppLocalizations l10n,
  ReductionMethod method,
) => switch (method) {
  ReductionMethod.heightOfInstrument => l10n.exportReductionHi,
  ReductionMethod.riseAndFall => l10n.exportReductionRiseFall,
};

/// Columns of the measurement table.
enum ExportColumn {
  no,
  station,
  bs,
  intermediate,
  fs,
  hi,
  rise,
  fall,
  rl,
  remarks,

  /// Design level (계획고); only for books that show design levels.
  design,

  /// Cut (+) / fill (−) = RL − design level.
  cutFill,

  /// Stakeout target staff reading = setup HI − design level
  /// ([stakeoutTargetsOf]).
  target,

  /// Distributed misclosure correction ([MisclosureAdjustment]); only for
  /// books distributing their misclosure. Derived: never read on import.
  correction,

  /// RL + correction.
  adjustedRl,
}

/// English and Spanish exports use the standard level book layout
/// BS | IS | FS (VAt | VI | VAd) for both methods; Korean exports keep their
/// original layout (intermediate sights stay in the FS column) so existing
/// users see no change.
bool exportUsesIntermediateColumn(AppLocalizations l10n) =>
    !l10n.localeName.startsWith('ko');

/// No. / Station / BS / [IS] / FS / HI or Rise, Fall / RL / Remarks.
/// With [design] (see `exportsDesignColumns`), Design / Cut-Fill / Target follow
/// Remarks at the end (CSV, so older importers' column positions never
/// shift) or, with [designBeforeRemarks], sit next to RL (PDF). With
/// [adjusted] (see `fieldBookAdjustment`), Correction / Adjusted RL go
/// right after RL in the PDF layout and last of all in the CSV layout.
List<ExportColumn> exportTableColumns({
  ReductionMethod method = ReductionMethod.heightOfInstrument,
  bool intermediateSights = false,
  bool design = false,
  bool designBeforeRemarks = false,
  bool adjusted = false,
}) => [
  ExportColumn.no,
  ExportColumn.station,
  ExportColumn.bs,
  if (intermediateSights) ExportColumn.intermediate,
  ExportColumn.fs,
  if (method == ReductionMethod.riseAndFall) ...[
    ExportColumn.rise,
    ExportColumn.fall,
  ] else
    ExportColumn.hi,
  ExportColumn.rl,
  if (adjusted && designBeforeRemarks) ...[
    ExportColumn.correction,
    ExportColumn.adjustedRl,
  ],
  if (design && designBeforeRemarks) ...[
    ExportColumn.design,
    ExportColumn.cutFill,
    ExportColumn.target,
  ],
  ExportColumn.remarks,
  if (design && !designBeforeRemarks) ...[
    ExportColumn.design,
    ExportColumn.cutFill,
    ExportColumn.target,
  ],
  if (adjusted && !designBeforeRemarks) ...[
    ExportColumn.correction,
    ExportColumn.adjustedRl,
  ],
];

String exportColumnHeader(AppLocalizations l10n, ExportColumn column) =>
    switch (column) {
      ExportColumn.no => l10n.exportColumnNo,
      ExportColumn.station => l10n.exportColumnStation,
      ExportColumn.bs => l10n.exportColumnBs,
      ExportColumn.intermediate => l10n.exportColumnIs,
      ExportColumn.fs => l10n.exportColumnFs,
      ExportColumn.hi => l10n.exportColumnHi,
      ExportColumn.rise => l10n.exportColumnRise,
      ExportColumn.fall => l10n.exportColumnFall,
      ExportColumn.rl => l10n.exportColumnRl,
      ExportColumn.remarks => l10n.exportColumnRemarks,
      ExportColumn.design => l10n.exportColumnDesign,
      ExportColumn.cutFill => l10n.exportColumnCutFill,
      ExportColumn.target => l10n.exportColumnTarget,
      ExportColumn.correction => l10n.exportColumnCorrection,
      ExportColumn.adjustedRl => l10n.exportColumnAdjustedRl,
    };

/// Measurement table headers (defaults: No. / Station / BS / FS / HI / RL /
/// Remarks).
List<String> exportTableHeaders(
  AppLocalizations l10n, {
  ReductionMethod method = ReductionMethod.heightOfInstrument,
  bool intermediateSights = false,
}) => [
  for (final column in exportTableColumns(
    method: method,
    intermediateSights: intermediateSights,
  ))
    exportColumnHeader(l10n, column),
];

/// Typed measurement table cells for [columns] (shared by every export):
/// No. is an [int], Station / Remarks are [String]s and every other column
/// is a [double] or null when the row has no value. With an IS column,
/// intermediate sights ([intermediateSightFlags]) move from FS to IS. Rise
/// and fall are unsigned in their own column (0 counts as a rise); cut/fill
/// is signed (cut +, fill −); the target reading is HI in effect − design.
/// Correction / Adjusted RL come from [adjustment] (same rows), rounded to
/// the printed 3 decimals so a spreadsheet holds the numbers it shows.
List<List<Object?>> exportTableValues(
  List<Measurement> measurements, {
  required List<ExportColumn> columns,
  MisclosureAdjustment? adjustment,
}) {
  final riseFall = riseFallOf(measurements);
  final intermediate = columns.contains(ExportColumn.intermediate)
      ? intermediateSightFlags(measurements)
      : List.filled(measurements.length, false);
  final targets = columns.contains(ExportColumn.target)
      ? stakeoutTargetsOf(measurements)
      : List<double?>.filled(measurements.length, null);
  final none = List<double?>.filled(measurements.length, null);
  final corrections = adjustment?.displayCorrections() ?? none;
  final adjustedRls = adjustment?.displayAdjustedRls() ?? none;
  return [
    for (var i = 0; i < measurements.length; i++)
      [
        for (final column in columns)
          switch (column) {
            ExportColumn.no => i + 1,
            ExportColumn.station => measurements[i].stationName,
            ExportColumn.bs => measurements[i].bs,
            ExportColumn.intermediate =>
              intermediate[i] ? measurements[i].fs : null,
            ExportColumn.fs => intermediate[i] ? null : measurements[i].fs,
            ExportColumn.hi => measurements[i].ih,
            ExportColumn.rise =>
              riseFall[i] != null && riseFall[i]! >= 0 ? riseFall[i] : null,
            ExportColumn.fall =>
              riseFall[i] != null && riseFall[i]! < 0 ? -riseFall[i]! : null,
            ExportColumn.rl => measurements[i].gh,
            ExportColumn.remarks =>
              measurements[i].type == MeasurementType.tp ? 'TP' : '',
            ExportColumn.design => measurements[i].designLevel,
            ExportColumn.cutFill => measurementCutFill(measurements[i]),
            ExportColumn.target => targets[i],
            ExportColumn.correction => corrections[i],
            ExportColumn.adjustedRl => adjustedRls[i],
          },
      ],
  ];
}

/// Measurement table cells for [columns] as text ([exportTableValues]);
/// [empty] fills a missing value ('-' in PDF, '' in CSV). Readings/RLs keep
/// 3 decimals. Cut/fill is signed ('0.125' / '-0.040',
/// [formatCutFillSigned]) unless [cutFillText] formats it (PDF: 'C 0.125' /
/// 'F 0.040'). The correction is signed the same way ('-0.002',
/// [formatCorrectionSigned]) unless [correctionText] formats it (PDF:
/// '−0.002' / '+0.002').
List<List<String>> exportTableRows(
  List<Measurement> measurements, {
  required List<ExportColumn> columns,
  MisclosureAdjustment? adjustment,
  String empty = '',
  String Function(double cutFill) cutFillText = formatCutFillSigned,
  String Function(double correction) correctionText = formatCorrectionSigned,
}) => [
  for (final row in exportTableValues(
    measurements,
    columns: columns,
    adjustment: adjustment,
  ))
    [
      for (var c = 0; c < columns.length; c++)
        switch (row[c]) {
          null => empty,
          final int number => '$number',
          final double value when columns[c] == ExportColumn.cutFill =>
            cutFillText(value),
          final double value when columns[c] == ExportColumn.correction =>
            correctionText(value),
          final double value => value.toStringAsFixed(3),
          final value => '$value',
        },
    ],
];

/// '100.000 m' / '100.000 ft'.
String exportLength(double value, LengthUnit unit) =>
    '${value.toStringAsFixed(3)} ${unit.symbol}';

/// 'Misclosure +4 mm distributed equally over 6 setups' (the note under the
/// table of a book distributing its misclosure).
String exportAdjustmentNote(
  AppLocalizations l10n,
  MisclosureAdjustment adjustment,
  LengthUnit unit,
) => l10n.exportAdjustmentNote(
  formatAdjustmentMisclosure(adjustment.misclosure, unit),
  adjustment.setups,
);
