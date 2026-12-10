import 'dart:math' as math;

import '../fieldbook/domain/design_level.dart';
import '../fieldbook/domain/fieldbook.dart';
import '../fieldbook/domain/measurement.dart';
import '../fieldbook/domain/misclosure.dart';
import '../fieldbook/domain/misclosure_adjustment.dart';

/// Korean station convention: one "No." is 20 (m) apart.
const double koreanStationInterval = 20;

final _noStation = RegExp(
  r'^no\.?\s*(\d+)(?:\s*\+\s*(\d+(?:\.\d+)?))?$',
  caseSensitive: false,
);
final _plusStation = RegExp(
  r'^(?:sta\.?\s*)?(\d+)\s*\+\s*(\d+)(\.\d+)?$',
  caseSensitive: false,
);
final _auxiliaryName = RegExp(
  r'^\s*(?:t\.?\s*b\.?\s*m|b\.?\s*m|t\.?\s*p)(?![a-z])',
  caseSensitive: false,
);

/// Chainage (horizontal distance along the line, in the book's unit) read
/// from a station name, or null when the name carries none.
///
/// - `No.3` = 3 × 20 = 60, `No.3+10` = 70, `No 0+5.5` = 5.5 (Korean "No."
///   stations, 20 m apart; the plus offset must stay below 20).
/// - `1+005.5` = 1005.5 (km + m, three digits after the plus) and `10+50`
///   = 1050 (100-unit stations, two digits after the plus, as with feet),
///   optionally prefixed with `STA`.
///
/// Plain numbers ("1", "2") are point ids, not chainages, and return null.
double? parseChainage(String stationName) {
  final name = stationName.trim();
  final no = _noStation.firstMatch(name);
  if (no != null) {
    final offset = double.parse(no.group(2) ?? '0');
    if (offset >= koreanStationInterval) return null;
    return int.parse(no.group(1)!) * koreanStationInterval + offset;
  }
  final plus = _plusStation.firstMatch(name);
  if (plus != null) {
    final digits = plus.group(2)!;
    final station = switch (digits.length) {
      3 => 1000,
      2 => 100,
      _ => null,
    };
    if (station == null) return null;
    return int.parse(plus.group(1)!) * station +
        double.parse('$digits${plus.group(3) ?? ''}');
  }
  return null;
}

/// How stations are spaced along the X axis.
enum ProfileSpacing {
  /// Real chainage parsed from every plotted station name.
  chainage,

  /// One step per station (names carry no usable chainage); not to scale.
  equal,
}

/// One plotted station.
class ProfilePoint {
  /// Index of the row in the field book's measurements.
  final int rowIndex;
  final String station;

  /// Position on the X axis: chainage, or the point's index when equally
  /// spaced.
  final double x;

  /// Chainage when [ProfileSpacing.chainage], else null.
  final double? chainage;

  /// Ground level (RL / GH).
  final double rl;

  /// Design level when the profile shows design levels.
  final double? design;

  /// Adjusted RL when the profile shows the distributed misclosure.
  final double? adjustedRl;

  const ProfilePoint({
    required this.rowIndex,
    required this.station,
    required this.x,
    required this.chainage,
    required this.rl,
    this.design,
    this.adjustedRl,
  });

  /// Cut (+) / fill (−) = RL − design.
  double? get cutFill => cutFillOf(rl: rl, design: design);
}

/// Everything a longitudinal profile needs, independent of the PDF.
class ProfileData {
  final List<ProfilePoint> points;
  final ProfileSpacing spacing;

  /// Rows with an RL left out in chainage mode because they are BM / TP
  /// points without a chainage.
  final int omittedCount;

  /// Design levels are plotted (book shows them and some row has one).
  final bool showDesign;

  /// Adjusted RL is plotted (book distributes its misclosure and the
  /// closure allows it).
  final MisclosureAdjustment? adjustment;

  const ProfileData({
    required this.points,
    required this.spacing,
    this.omittedCount = 0,
    this.showDesign = false,
    this.adjustment,
  });

  bool get showAdjusted => adjustment != null;

  /// A profile needs at least two stations.
  bool get canPlot => points.length >= 2;

  /// Lowest and highest plotted level (RL, design, adjusted RL).
  (double, double) get levelRange {
    var low = double.infinity;
    var high = double.negativeInfinity;
    for (final p in points) {
      for (final v in [p.rl, p.design, p.adjustedRl]) {
        if (v == null) continue;
        low = math.min(low, v);
        high = math.max(high, v);
      }
    }
    return (low, high);
  }
}

/// Whether a row without a chainage is a benchmark / turning point that is
/// not on the profile line (TP rows, or names like BM-1, TBM2, T.P.3).
bool _isAuxiliary(Measurement m) =>
    m.type == MeasurementType.tp ||
    m.manualTp ||
    _auxiliaryName.hasMatch(m.stationName);

/// Builds the profile of [measurements] (rows without an RL are skipped).
///
/// Chainage spacing is used when at least two rows parse as chainages
/// ([parseChainage]), every other row with an RL is a BM / TP point (those
/// are then left out and counted in [ProfileData.omittedCount]) and the
/// chainages never decrease. Otherwise every row with an RL is plotted with
/// equal spacing.
///
/// [includeDesign] plots design levels; [adjustment] (see
/// `fieldBookAdjustment`) plots adjusted RLs.
ProfileData buildProfileData(
  List<Measurement> measurements, {
  bool includeDesign = false,
  MisclosureAdjustment? adjustment,
}) {
  final rows = [
    for (var i = 0; i < measurements.length; i++)
      if (measurements[i].gh != null) i,
  ];
  final chainages = {
    for (final i in rows) i: parseChainage(measurements[i].stationName),
  };
  final onLine = [
    for (final i in rows)
      if (chainages[i] != null || !_isAuxiliary(measurements[i])) i,
  ];
  // Real chainage needs at least 3 stations on the line; with only two (e.g.
  // a short loop between BMs) a 2-point line says less than plotting every
  // RL at equal spacing.
  var useChainage =
      onLine.length >= 3 && onLine.every((i) => chainages[i] != null);
  if (useChainage) {
    for (var k = 1; k < onLine.length; k++) {
      if (chainages[onLine[k]]! < chainages[onLine[k - 1]]!) {
        useChainage = false;
        break;
      }
    }
    if (chainages[onLine.last]! <= chainages[onLine.first]!) {
      useChainage = false;
    }
  }

  final plotted = useChainage ? onLine : rows;
  ProfilePoint point(int k, int i) {
    final m = measurements[i];
    return ProfilePoint(
      rowIndex: i,
      station: m.stationName,
      x: useChainage ? chainages[i]! : k.toDouble(),
      chainage: useChainage ? chainages[i] : null,
      rl: m.gh!,
      design: includeDesign ? m.designLevel : null,
      adjustedRl: adjustment?.adjustedRls[i],
    );
  }

  final points = [
    for (var k = 0; k < plotted.length; k++) point(k, plotted[k]),
  ];
  return ProfileData(
    points: points,
    spacing: useChainage ? ProfileSpacing.chainage : ProfileSpacing.equal,
    omittedCount: useChainage ? rows.length - onLine.length : 0,
    showDesign: includeDesign && points.any((p) => p.design != null),
    adjustment: adjustment,
  );
}

/// [buildProfileData] with the book's own settings: design levels when the
/// exports print them ([exportsDesignColumns]) and adjusted RLs when the
/// exports print them ([fieldBookAdjustment]).
ProfileData profileDataForFieldBook(
  FieldBook fieldBook,
  List<Measurement> measurements, {
  required double startElevation,
  MisclosureTolerance tolerance = MisclosureTolerance.defaults,
}) {
  final closure = LevelClosureCheck.compute(
    measurements,
    startElevation: startElevation,
    closingElevation: fieldBook.closingElevationFor(startElevation),
    tolerance: tolerance,
    method: fieldBook.reductionMethod,
    routeLength: fieldBook.routeLength,
  );
  return buildProfileData(
    measurements,
    includeDesign: exportsDesignColumns(fieldBook, measurements),
    adjustment: fieldBookAdjustment(fieldBook, measurements, closure),
  );
}

/// Splits [count] points into pages of at most [perPage] points. Each page
/// after the first repeats the previous page's last point so the line
/// continues; every page has at least two points. Returns (start, end)
/// index pairs, end inclusive.
List<(int, int)> profilePages(int count, {int perPage = 25}) {
  assert(perPage >= 2);
  if (count < 2) return count == 1 ? const [(0, 0)] : const [];
  final pages = <(int, int)>[];
  var start = 0;
  while (start < count - 1) {
    final end = math.min(start + perPage - 1, count - 1);
    pages.add((start, end));
    start = end;
  }
  return pages;
}

/// Axis bounds rounded outward to a "nice" step (1, 2, 2.5 or 5 × 10ⁿ)
/// giving about [targetTicks] intervals. A flat range is widened so the
/// line never sits on the border.
({double min, double max, double step}) niceAxis(
  double low,
  double high, {
  int targetTicks = 6,
  double minSpan = 0.1,
}) {
  var span = high - low;
  if (span < minSpan) {
    final mid = (high + low) / 2;
    low = mid - minSpan / 2;
    high = mid + minSpan / 2;
    span = minSpan;
  }
  // Breathing room above and below the data.
  low -= span * 0.08;
  high += span * 0.08;
  final raw = (high - low) / targetTicks;
  final magnitude = math.pow(10, (math.log(raw) / math.ln10).floor());
  final step = [
    1,
    2,
    2.5,
    5,
    10,
  ].map((f) => f * magnitude).firstWhere((s) => s >= raw);
  final min = (low / step).floor() * step;
  final max = (high / step).ceil() * step;
  return (min: min.toDouble(), max: max.toDouble(), step: step.toDouble());
}

/// Vertical exaggeration of a plot: vertical scale ÷ horizontal scale, with
/// [plotWidth] / [plotHeight] in points showing [horizontalSpan] /
/// [verticalSpan] in the same length unit.
double verticalExaggeration({
  required double plotWidth,
  required double plotHeight,
  required double horizontalSpan,
  required double verticalSpan,
}) => (plotHeight / verticalSpan) / (plotWidth / horizontalSpan);

/// '×12', '×2.5', '×0.8': one decimal below 10, whole numbers above.
String formatExaggeration(double ratio) {
  if (ratio >= 10) return '×${ratio.round()}';
  final text = ratio.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  return '×$text';
}

/// Chainage as a plain distance: '60', '1005.5', '12.25' (at most two
/// decimals, no trailing zeros). Plain numbers read the same for "No."
/// stations, km+m and 100-unit stations.
String formatChainage(double chainage) {
  final text = chainage.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}
