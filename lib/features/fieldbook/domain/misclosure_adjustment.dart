import 'fieldbook.dart';
import 'measurement.dart';
import 'misclosure.dart';

/// Distribution of the misclosure (폐합오차 배분) over the instrument setups.
///
/// Rows carry no sight distances, so the misclosure is distributed with
/// equal weight per setup (the standard method when distances are not
/// recorded). With E = Final RL − closing RL (observed − known, the sign of
/// [LevelClosureCheck.misclosure]) and n instrument setups (rows with a BS,
/// [LevelClosureCheck.countSetups]):
///
/// - setup k (1..n) starts at the k-th row with a BS;
/// - every station observed from setup k — the FS that closes it (turning
///   point or end point) and any intermediate sight taken from it, which
///   share its HI — gets the cumulative correction −E·k/n;
/// - the start BM (and anything before the first setup) gets 0, the closing
///   point (setup n) gets exactly −E, so its adjusted RL is the known RL.
///
/// Adjusted RL = RL + correction. Values are kept as doubles; presentation
/// rounds the cumulative values ([displayCorrections]), never the
/// per-setup step, so rounding cannot drift and the last displayed
/// correction is −E at the printed precision. Unit-agnostic like the RLs (m
/// or ft).
class MisclosureAdjustment {
  /// E = Final RL − closing RL, in the reading unit (m or ft).
  final double misclosure;

  /// n: instrument setups the misclosure is distributed over.
  final int setups;

  /// Per measurement (same order and length as the input): correction to
  /// the RL; null for rows without an RL.
  final List<double?> corrections;

  /// Per measurement: RL + correction; null for rows without an RL.
  final List<double?> adjustedRls;

  const MisclosureAdjustment._({
    required this.misclosure,
    required this.setups,
    required this.corrections,
    required this.adjustedRls,
  });

  /// Distributes [misclosure] (E, observed − known) over the setups of
  /// [measurements] (reduced rows; empty rows are ignored). Null when the
  /// run has no setup or its last RL is not observed from the last setup
  /// (a trailing BS without an FS), i.e. nothing consistent to distribute.
  static MisclosureAdjustment? compute(
    List<Measurement> measurements, {
    required double misclosure,
  }) {
    final n = LevelClosureCheck.countSetups(measurements);
    if (n == 0) return null;

    // Setup each RL is observed from: 0 before / on the first BS, then the
    // setup in effect when the row's FS is read (a turning point's FS still
    // belongs to the previous setup; its BS starts the next one).
    final setupOf = <int?>[];
    var k = 0;
    for (final m in measurements) {
      setupOf.add(m.gh == null ? null : k);
      if (m.bs != null) k++;
    }
    final closing = setupOf.lastIndexWhere((setup) => setup != null);
    if (closing < 0 || setupOf[closing] != n) return null;

    final corrections = [
      for (final setup in setupOf)
        setup == null
            ? null
            : correctionAt(setup, setups: n, misclosure: misclosure),
    ];
    return MisclosureAdjustment._(
      misclosure: misclosure,
      setups: n,
      corrections: corrections,
      adjustedRls: [
        for (var i = 0; i < measurements.length; i++)
          corrections[i] == null ? null : measurements[i].gh! + corrections[i]!,
      ],
    );
  }

  /// Cumulative correction after [setup] of [setups]: −E·k/n, exactly −E
  /// for the last setup and 0 (never −0) for the start.
  static double correctionAt(
    int setup, {
    required int setups,
    required double misclosure,
  }) {
    final value = setup == setups ? -misclosure : -misclosure * setup / setups;
    return value == 0 ? 0 : value;
  }

  /// Whether a [closure] may be distributed: a closing RL is known, the
  /// arithmetic (and rise/fall) check balances and the misclosure is within
  /// the tolerance. Anything else stays "check required" and is never
  /// adjusted.
  static bool canDistribute(LevelClosureCheck closure) =>
      closure.hasClosing &&
      closure.withinTolerance == true &&
      closure.isSuitable;

  /// The adjustment of a checked run; null when [canDistribute] is false.
  static MisclosureAdjustment? fromClosure(
    LevelClosureCheck closure,
    List<Measurement> measurements,
  ) {
    if (!canDistribute(closure)) return null;
    return compute(measurements, misclosure: closure.misclosure!);
  }

  /// [corrections] rounded to [decimals] (the RL precision). Each value is
  /// the rounded cumulative correction, so the last one is −E rounded once.
  List<double?> displayCorrections({int decimals = 3}) => [
    for (final value in corrections)
      value == null ? null : roundTo(value, decimals),
  ];

  /// [adjustedRls] rounded to [decimals].
  List<double?> displayAdjustedRls({int decimals = 3}) => [
    for (final value in adjustedRls)
      value == null ? null : roundTo(value, decimals),
  ];

  /// Rounds to [decimals] like `toStringAsFixed`; never returns −0.
  static double roundTo(double value, int decimals) {
    final rounded = double.parse(value.toStringAsFixed(decimals));
    return rounded == 0 ? 0 : rounded;
  }
}

/// The adjustment a book shows and exports: only when the book distributes
/// its misclosure ([FieldBook.distributeMisclosure]) and the closure allows
/// it ([MisclosureAdjustment.canDistribute]); otherwise null and the book
/// looks exactly as without the feature.
MisclosureAdjustment? fieldBookAdjustment(
  FieldBook fieldBook,
  List<Measurement> measurements,
  LevelClosureCheck closure,
) => fieldBook.distributeMisclosure
    ? MisclosureAdjustment.fromClosure(closure, measurements)
    : null;

/// Whether the exports of [fieldBook] print Correction / Adjusted RL
/// ([fieldBookAdjustment] with the closure every exporter computes).
bool exportsAdjustment(
  FieldBook fieldBook,
  List<Measurement> measurements, {
  required double startElevation,
  required MisclosureTolerance tolerance,
}) {
  if (!fieldBook.distributeMisclosure) return false;
  final closure = LevelClosureCheck.compute(
    measurements,
    startElevation: startElevation,
    closingElevation: fieldBook.closingElevationFor(startElevation),
    tolerance: tolerance,
    method: fieldBook.reductionMethod,
    routeLength: fieldBook.routeLength,
  );
  return fieldBookAdjustment(fieldBook, measurements, closure) != null;
}

/// Signed correction text for the editor and PDF: '+0.002', '−0.002'
/// (U+2212, like [formatRiseFall]), '0.000'.
String formatCorrection(double value) {
  final fixed = value.abs().toStringAsFixed(3);
  if (double.parse(fixed) == 0) return 0.toStringAsFixed(3);
  return value > 0 ? '+$fixed' : '−$fixed';
}

/// Machine-readable correction for CSV: '0.002' / '-0.002', '0.000' (never
/// '-0.000').
String formatCorrectionSigned(double value) {
  final fixed = value.toStringAsFixed(3);
  return double.parse(fixed) == 0 ? 0.toStringAsFixed(3) : fixed;
}

/// The distributed misclosure in the tolerance unit: '+4 mm', '-1.5 mm'
/// (metres, 0.1 mm) or '+0.013 ft' (feet). ASCII sign like
/// [formatMisclosure]; symbols only, so the same in every language.
String formatAdjustmentMisclosure(double misclosure, LengthUnit unit) {
  final metres = unit == LengthUnit.metres;
  final value = metres ? misclosure * 1000 : misclosure;
  var text = value.abs().toStringAsFixed(metres ? 1 : 3);
  if (metres) text = text.replaceFirst(RegExp(r'\.0$'), '');
  final sign = double.parse(text) == 0 ? '' : (value > 0 ? '+' : '-');
  return '$sign$text ${unit.toleranceSymbol}';
}
