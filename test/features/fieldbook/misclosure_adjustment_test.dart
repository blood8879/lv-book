import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/core/utils/calculation.dart';
import 'package:lv_book/features/fieldbook/domain/fieldbook.dart';
import 'package:lv_book/features/fieldbook/domain/measurement.dart';
import 'package:lv_book/features/fieldbook/domain/misclosure.dart';
import 'package:lv_book/features/fieldbook/domain/misclosure_adjustment.dart';
import 'package:lv_book/features/fieldbook/domain/reduction.dart';
import 'package:lv_book/features/project/data/sample_project_service.dart';

/// Reduced rows (IH/GH from the app's own [LevelRun]) of
/// (station, bs, fs) observations.
List<Measurement> reduce(
  double start,
  List<(String, double?, double?)> observations,
) {
  final results = LevelRun.compute(start, [
    for (final (_, bs, fs) in observations) LevelRunInput(bs: bs, fs: fs),
  ]);
  return [
    for (var i = 0; i < observations.length; i++)
      Measurement(
        fieldBookId: 1,
        orderIndex: i,
        stationName: observations[i].$1,
        type: results[i].isTP ? MeasurementType.tp : MeasurementType.normal,
        bs: observations[i].$2,
        fs: observations[i].$3,
        ih: results[i].ih,
        gh: results[i].gh,
      ),
  ];
}

void main() {
  const fiveMm = MisclosureTolerance.fixed(5);
  final feet = const MisclosureTolerance(
    unit: LengthUnit.feet,
  ).withEntry(MisclosureToleranceMode.fixed, 0.02);

  LevelClosureCheck check(
    List<Measurement> rows, {
    required double start,
    required double? closing,
    MisclosureTolerance tolerance = fiveMm,
    ReductionMethod method = ReductionMethod.heightOfInstrument,
  }) => LevelClosureCheck.compute(
    rows,
    startElevation: start,
    closingElevation: closing,
    tolerance: tolerance,
    method: method,
  );

  // Loop on BM1 100.000 (metres), 3 setups, one intermediate sight:
  //   BM1  BS 1.500                RL 100.000   setup 1 starts
  //   A    IS 1.200                RL 100.300   from setup 1
  //   TP1  FS 0.800  BS 1.300      RL 100.700   closes 1, starts 2
  //   TP2  FS 1.600  BS 1.100      RL 100.400   closes 2, starts 3
  //   BM1  FS 1.496                RL 100.004   closes 3
  // E = 100.004 − 100.000 = +0.004, n = 3, correction −E·k/n:
  //   BM1 0 | A, TP1 −0.001333 | TP2 −0.002667 | BM1 −0.004
  final loop = reduce(100, [
    ('BM1', 1.5, null),
    ('A', null, 1.2),
    ('TP1', 1.3, 0.8),
    ('TP2', 1.1, 1.6),
    ('BM1', null, 1.496),
  ]);

  group('compute (hand-computed)', () {
    for (final method in ReductionMethod.values) {
      test('HI and rise & fall: loop with an intermediate sight '
          '(${method.name})', () {
        final closure = check(loop, start: 100, closing: 100, method: method);
        expect(closure.misclosure, closeTo(0.004, 1e-9));
        expect(closure.setups, 3);
        expect(MisclosureAdjustment.canDistribute(closure), isTrue);

        final adjustment = MisclosureAdjustment.fromClosure(closure, loop)!;
        expect(adjustment.setups, 3);
        expect(adjustment.misclosure, closure.misclosure);
        const third = 0.004 / 3;
        final expected = [0.0, -third, -third, -2 * third, -0.004];
        for (var i = 0; i < loop.length; i++) {
          expect(adjustment.corrections[i], closeTo(expected[i], 1e-12));
        }
        // Sign: observed too high (E > 0) → every correction ≤ 0.
        expect(adjustment.corrections.every((c) => c! <= 0), isTrue);
        // Start BM exactly 0, closing point exactly −E.
        expect(adjustment.corrections.first, 0);
        expect(adjustment.corrections.last, -closure.misclosure!);
        expect(adjustment.adjustedRls.last, closeTo(100, 1e-12));

        expect(adjustment.displayCorrections(), [
          0,
          -0.001,
          -0.001,
          -0.003,
          -0.004,
        ]);
        expect(adjustment.displayAdjustedRls(), [
          100.0,
          100.299,
          100.699,
          100.397,
          100.0,
        ]);
      });
    }

    test('BM to BM in feet, E < 0, intermediate sight on the last setup', () {
      //   BM-A  BS 4.000               RL 500.000   setup 1
      //   TP1   FS 2.000  BS 5.000     RL 502.000   closes 1, starts 2
      //   P     IS 3.500               RL 503.500   from setup 2
      //   BM-B  FS 4.010               RL 502.990   closes 2
      // Known BM-B 503.000 → E = −0.010 ft, n = 2: TP1 +0.005, P and
      // BM-B +0.010.
      final rows = reduce(500, [
        ('BM-A', 4.0, null),
        ('TP1', 5.0, 2.0),
        ('P', null, 3.5),
        ('BM-B', null, 4.01),
      ]);
      final closure = check(rows, start: 500, closing: 503, tolerance: feet);
      expect(closure.misclosure, closeTo(-0.010, 1e-9));
      final adjustment = MisclosureAdjustment.fromClosure(closure, rows)!;
      expect(adjustment.setups, 2);
      expect(adjustment.corrections[0], 0);
      expect(adjustment.corrections[1], closeTo(0.005, 1e-12));
      expect(adjustment.corrections[2], closeTo(0.010, 1e-12));
      expect(adjustment.corrections[3], -closure.misclosure!);
      expect(adjustment.corrections.every((c) => c! >= 0), isTrue);
      expect(adjustment.displayAdjustedRls(), [500.0, 502.005, 503.51, 503.0]);
      expect(
        formatAdjustmentMisclosure(adjustment.misclosure, LengthUnit.feet),
        '-0.010 ft',
      );
    });

    test('E = 0: every correction is 0 (never −0), RLs unchanged', () {
      final rows = reduce(100, [
        ('BM1', 1.5, null),
        ('TP1', 1.2, 1.0),
        ('BM2', null, 1.7),
      ]);
      final closure = check(rows, start: 100, closing: rows.last.gh);
      final adjustment = MisclosureAdjustment.fromClosure(closure, rows)!;
      for (final value in adjustment.corrections) {
        expect(value, 0);
        expect(value!.isNegative, isFalse);
      }
      expect(adjustment.adjustedRls, [for (final m in rows) m.gh]);
      expect(formatCorrection(adjustment.corrections.last!), '0.000');
      expect(
        formatAdjustmentMisclosure(adjustment.misclosure, LengthUnit.metres),
        '0 mm',
      );
    });

    test('rounding never drifts: E = +4 mm over 6 setups ends at −0.004', () {
      // Per setup −0.000667 would round to −0.001 six times (−0.006);
      // rounding the cumulative value ends exactly at −E.
      final rows = reduce(100, [
        ('BM1', 1.0, null),
        for (var i = 1; i <= 5; i++) ('TP$i', 1.0, 1.0),
        ('BM1', null, 0.996),
      ]);
      final closure = check(rows, start: 100, closing: 100);
      expect(closure.setups, 6);
      final adjustment = MisclosureAdjustment.fromClosure(closure, rows)!;
      expect(adjustment.displayCorrections(), [
        0,
        -0.001,
        -0.001,
        -0.002,
        -0.003,
        -0.003,
        -0.004,
      ]);
      expect(adjustment.corrections.last, -closure.misclosure!);
      expect(adjustment.displayAdjustedRls().last, 100.0);
      expect(
        formatAdjustmentMisclosure(adjustment.misclosure, LengthUnit.metres),
        '+4 mm',
      );
    });

    test('correctionAt: −E·k/n, exactly −E on the last setup', () {
      expect(
        MisclosureAdjustment.correctionAt(0, setups: 7, misclosure: 0.1),
        0,
      );
      expect(
        MisclosureAdjustment.correctionAt(7, setups: 7, misclosure: 0.1),
        -0.1,
      );
      expect(
        MisclosureAdjustment.correctionAt(3, setups: 7, misclosure: 0.007),
        closeTo(-0.003, 1e-15),
      );
    });

    test('rows without an RL get no correction; empty rows are ignored', () {
      final rows = [
        ...loop.take(2),
        Measurement(fieldBookId: 1, orderIndex: 9, stationName: 'note'),
        ...loop.skip(2),
      ];
      final adjustment = MisclosureAdjustment.compute(rows, misclosure: 0.004)!;
      expect(adjustment.setups, 3);
      expect(adjustment.corrections[2], isNull);
      expect(adjustment.adjustedRls[2], isNull);
      expect(adjustment.corrections.last, -0.004);
    });

    test('sample loop: +1 mm over 3 setups', () {
      final rows = SampleProjectService.buildMeasurements(fieldBookId: 1);
      final closure = check(
        rows,
        start: 100,
        closing: 100,
        tolerance: MisclosureTolerance.defaults,
      );
      final adjustment = MisclosureAdjustment.fromClosure(closure, rows)!;
      expect(adjustment.setups, 3);
      expect(adjustment.displayCorrections(), [
        0,
        0, // −0.000333 rounds to 0.000, never −0.000
        -0.001,
        -0.001,
        -0.001,
        -0.001,
      ]);
      expect(adjustment.displayAdjustedRls(), [
        100.0,
        100.552,
        100.223,
        100.058,
        100.146,
        100.0,
      ]);
    });
  });

  group('when it is not distributed', () {
    test('no closing reference', () {
      final closure = check(loop, start: 100, closing: null);
      expect(MisclosureAdjustment.canDistribute(closure), isFalse);
      expect(MisclosureAdjustment.fromClosure(closure, loop), isNull);
    });

    test('outside the tolerance (check required)', () {
      final closure = check(
        loop,
        start: 100,
        closing: 100,
        tolerance: const MisclosureTolerance.fixed(3),
      );
      expect(closure.withinTolerance, isFalse);
      expect(MisclosureAdjustment.fromClosure(closure, loop), isNull);
    });

    test('arithmetic check fails (hand-edited RL)', () {
      final edited = [...loop]..[2] = loop[2].copyWith(gh: 100.9);
      final rows = [...edited]..[4] = edited[4].copyWith(gh: 100.2);
      final closure = check(rows, start: 100, closing: 100.2);
      expect(closure.arithmeticOk, isFalse);
      expect(MisclosureAdjustment.fromClosure(closure, rows), isNull);
    });

    test('K·√L without a route length (tolerance unavailable)', () {
      final closure = check(
        loop,
        start: 100,
        closing: 100,
        tolerance: const MisclosureTolerance.sqrtDistance(10),
      );
      expect(closure.toleranceUnavailable, isTrue);
      expect(MisclosureAdjustment.fromClosure(closure, loop), isNull);
    });

    test('no setup, or a trailing BS without its foresight', () {
      expect(
        MisclosureAdjustment.compute([
          Measurement(fieldBookId: 1, orderIndex: 0, stationName: 'A', gh: 1),
        ], misclosure: 0.001),
        isNull,
      );
      final dangling = [
        ...loop,
        Measurement(fieldBookId: 1, orderIndex: 5, stationName: 'X', bs: 1.0),
      ];
      expect(MisclosureAdjustment.compute(dangling, misclosure: 0.004), isNull);
    });

    test('the book setting is off (default for every existing book)', () {
      final closure = check(loop, start: 100, closing: 100);
      final book = FieldBook(
        projectId: 1,
        title: 'Loop',
        date: DateTime(2026, 11, 27),
        closingMode: ClosingReferenceMode.loop,
      );
      expect(book.distributeMisclosure, isFalse);
      expect(fieldBookAdjustment(book, loop, closure), isNull);
      expect(
        fieldBookAdjustment(
          book.copyWith(distributeMisclosure: true),
          loop,
          closure,
        ),
        isNotNull,
      );
      expect(
        exportsAdjustment(
          book.copyWith(distributeMisclosure: true),
          loop,
          startElevation: 100,
          tolerance: fiveMm,
        ),
        isTrue,
      );
      expect(
        exportsAdjustment(book, loop, startElevation: 100, tolerance: fiveMm),
        isFalse,
      );
    });
  });

  test('formatting', () {
    expect(formatCorrection(-0.0013), '−0.001');
    expect(formatCorrection(0.005), '+0.005');
    expect(formatCorrection(-0.0004), '0.000');
    expect(formatCorrectionSigned(-0.0027), '-0.003');
    expect(formatCorrectionSigned(-0.0004), '0.000');
    expect(formatCorrectionSigned(0.002), '0.002');
    expect(formatAdjustmentMisclosure(-0.0015, LengthUnit.metres), '-1.5 mm');
    expect(formatAdjustmentMisclosure(0.013, LengthUnit.feet), '+0.013 ft');
  });
}
