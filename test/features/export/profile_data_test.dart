import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/export/profile_data.dart';
import 'package:lv_book/features/export/profile_pdf.dart';
import 'package:lv_book/features/fieldbook/domain/fieldbook.dart';
import 'package:lv_book/features/fieldbook/domain/measurement.dart';
import 'package:lv_book/features/fieldbook/domain/misclosure.dart';
import 'package:lv_book/features/fieldbook/domain/misclosure_adjustment.dart';
import 'package:lv_book/features/project/data/sample_project_service.dart';
import 'package:lv_book/l10n/l10n.dart';

Measurement row(
  int i,
  String name, {
  double? gh,
  double? design,
  MeasurementType type = MeasurementType.normal,
  bool manualTp = false,
}) => Measurement(
  fieldBookId: 1,
  orderIndex: i,
  stationName: name,
  gh: gh,
  designLevel: design,
  type: type,
  manualTp: manualTp,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final en = l10nFor(const Locale('en'));
  final ko = l10nKo;
  final es = l10nFor(const Locale('es'));

  group('parseChainage', () {
    test('Korean No. stations are 20 apart, with plus offsets', () {
      expect(parseChainage('No.0'), 0);
      expect(parseChainage('No.3'), 60);
      expect(parseChainage('NO.3'), 60);
      expect(parseChainage('no 3'), 60);
      expect(parseChainage(' No.3+10 '), 70);
      expect(parseChainage('No.3 + 12.5'), 72.5);
      expect(parseChainage('No.12'), 240);
    });

    test('km+m and 100-unit stations', () {
      expect(parseChainage('0+020'), 20);
      expect(parseChainage('1+005.5'), 1005.5);
      expect(parseChainage('STA 2+150'), 2150);
      expect(parseChainage('Sta.0+000'), 0);
      expect(parseChainage('10+50'), 1050);
      expect(parseChainage('0+25.4'), 25.4);
    });

    test('anything else carries no chainage', () {
      for (final name in [
        '',
        'BM-1',
        'TP-1',
        '1',
        '20',
        'A',
        'No.',
        'No.3+25', // offset beyond the next No. station
        '1+5', // ambiguous width after the plus
        '1+0005',
        '측점1',
        'No.3A',
      ]) {
        expect(parseChainage(name), isNull, reason: name);
      }
    });
  });

  group('buildProfileData', () {
    test('rows without an RL are skipped', () {
      final data = buildProfileData([
        row(0, 'A', gh: 10),
        row(1, 'B'),
        row(2, 'C', gh: 11),
      ]);
      expect(data.points.map((p) => p.station), ['A', 'C']);
      expect(data.points.map((p) => p.rowIndex), [0, 2]);
      expect(data.canPlot, isTrue);
    });

    test('names without chainage are equally spaced', () {
      final data = buildProfileData([
        row(0, 'P1', gh: 10),
        row(1, 'P2', gh: 10.5),
        row(2, 'P3', gh: 9.8),
      ]);
      expect(data.spacing, ProfileSpacing.equal);
      expect(data.points.map((p) => p.x), [0, 1, 2]);
      expect(data.points.every((p) => p.chainage == null), isTrue);
      expect(data.omittedCount, 0);
    });

    test('chainage spacing leaves BM / TP points out', () {
      final data = buildProfileData([
        row(0, 'BM-1', gh: 100),
        row(1, 'No.0', gh: 99.5),
        row(2, 'TP-1', gh: 98, type: MeasurementType.tp),
        row(3, 'No.1', gh: 99.1),
        row(4, 'No.1+10', gh: 98.7),
        row(5, 'T.P.2', gh: 97.5),
        row(6, 'No.3', gh: 98.2),
        row(7, 'BM-1 (closing)', gh: 100.001),
      ]);
      expect(data.spacing, ProfileSpacing.chainage);
      expect(data.points.map((p) => p.station), [
        'No.0',
        'No.1',
        'No.1+10',
        'No.3',
      ]);
      expect(data.points.map((p) => p.x), [0, 20, 30, 60]);
      expect(data.omittedCount, 4);
    });

    test('a station used as a turning point stays when it has a chainage', () {
      final data = buildProfileData([
        row(0, 'No.0', gh: 10),
        row(1, 'No.1', gh: 10.2, type: MeasurementType.tp),
        row(2, 'No.2', gh: 10.4),
      ]);
      expect(data.spacing, ProfileSpacing.chainage);
      expect(data.points, hasLength(3));
    });

    test('one unparsable on-line station falls back to equal spacing', () {
      final data = buildProfileData([
        row(0, 'BM-1', gh: 100),
        row(1, 'No.0', gh: 99.5),
        row(2, 'Culvert', gh: 99.0),
        row(3, 'No.2', gh: 99.1),
      ]);
      expect(data.spacing, ProfileSpacing.equal);
      // Equal spacing plots every row with an RL, BM included.
      expect(data.points.map((p) => p.station), [
        'BM-1',
        'No.0',
        'Culvert',
        'No.2',
      ]);
      expect(data.omittedCount, 0);
    });

    test('decreasing chainage falls back to equal spacing', () {
      final data = buildProfileData([
        row(0, 'No.2', gh: 10),
        row(1, 'No.1', gh: 10.2),
        row(2, 'No.0', gh: 10.4),
      ]);
      expect(data.spacing, ProfileSpacing.equal);
    });

    test('a single chainage station is not enough for chainage spacing', () {
      final data = buildProfileData([
        row(0, 'BM-1', gh: 100),
        row(1, 'No.1', gh: 99),
        row(2, 'TP-1', gh: 98, manualTp: true),
      ]);
      expect(data.spacing, ProfileSpacing.equal);
      expect(data.points, hasLength(3));
    });

    test('design levels only when included', () {
      final rows = [
        row(0, 'No.0', gh: 10, design: 10.1),
        row(1, 'No.1', gh: 10.2),
        row(2, 'No.2', gh: 10.4, design: 10.3),
      ];
      final without = buildProfileData(rows);
      expect(without.showDesign, isFalse);
      expect(without.points.every((p) => p.design == null), isTrue);

      final withDesign = buildProfileData(rows, includeDesign: true);
      expect(withDesign.showDesign, isTrue);
      expect(withDesign.points.map((p) => p.design), [10.1, null, 10.3]);
      expect(withDesign.points.first.cutFill, closeTo(-0.1, 1e-9));
      expect(withDesign.levelRange.$1, 10);
      expect(withDesign.levelRange.$2, 10.4);
    });

    test('profileDataForFieldBook plots adjusted RL when distributed', () {
      final measurements = SampleProjectService.buildMeasurements(
        fieldBookId: 1,
        l10n: en,
      );
      FieldBook book({required bool distribute, bool design = false}) =>
          FieldBook(
            id: 1,
            projectId: 1,
            title: 'Loop',
            date: DateTime(2026, 11, 27),
            startElevation: 100,
            closingMode: ClosingReferenceMode.loop,
            distributeMisclosure: distribute,
            showDesignLevel: design,
          );

      final plain = profileDataForFieldBook(
        book(distribute: false),
        measurements,
        startElevation: 100,
      );
      expect(plain.showAdjusted, isFalse);
      expect(plain.points.every((p) => p.adjustedRl == null), isTrue);

      final adjusted = profileDataForFieldBook(
        book(distribute: true),
        measurements,
        startElevation: 100,
      );
      expect(adjusted.showAdjusted, isTrue);
      final expected = MisclosureAdjustment.compute(
        measurements,
        misclosure: adjusted.adjustment!.misclosure,
      )!;
      for (final p in adjusted.points) {
        expect(p.adjustedRl, expected.adjustedRls[p.rowIndex]);
      }
      // Only No.1 / No.2 carry a chainage (the rest are BM / TP): two
      // stations are too few for real chainage, so every RL is plotted at
      // equal spacing.
      expect(adjusted.spacing, ProfileSpacing.equal);
      expect(adjusted.points.length, 6);
      expect(adjusted.omittedCount, 0);

      // Out of tolerance: never adjusted, even with the switch on.
      final strict = profileDataForFieldBook(
        book(distribute: true),
        measurements,
        startElevation: 100,
        tolerance: const MisclosureTolerance(fixedMm: 0.1),
      );
      expect(strict.showAdjusted, isFalse);

      // Design levels follow the book's design column switch.
      final designed = [
        for (final m in measurements) m.copyWith(designLevel: 99.5),
      ];
      expect(
        profileDataForFieldBook(
          book(distribute: false),
          designed,
          startElevation: 100,
        ).showDesign,
        isFalse,
      );
      expect(
        profileDataForFieldBook(
          book(distribute: false, design: true),
          designed,
          startElevation: 100,
        ).showDesign,
        isTrue,
      );
    });
  });

  group('paging and scales', () {
    test('pages share their boundary point', () {
      expect(profilePages(0), isEmpty);
      expect(profilePages(2), [(0, 1)]);
      expect(profilePages(25), [(0, 24)]);
      expect(profilePages(26), [(0, 24), (24, 25)]);
      expect(profilePages(60), [(0, 24), (24, 48), (48, 59)]);
      expect(profilePages(5, perPage: 3), [(0, 2), (2, 4)]);
    });

    test('nice axis covers the data with round steps', () {
      final axis = niceAxis(98.234, 100.512);
      expect(axis.min, lessThanOrEqualTo(98.234));
      expect(axis.max, greaterThanOrEqualTo(100.512));
      expect([0.1, 0.2, 0.25, 0.5, 1.0], contains(axis.step));
      final flat = niceAxis(10, 10);
      expect(flat.max - flat.min, greaterThan(0));
    });

    test('vertical exaggeration and formatting', () {
      // 600 pt for 200 m across, 200 pt for 2 m up: 100 pt/m vs 3 pt/m.
      final ve = verticalExaggeration(
        plotWidth: 600,
        plotHeight: 200,
        horizontalSpan: 200,
        verticalSpan: 2,
      );
      expect(ve, closeTo(33.33, 0.01));
      expect(formatExaggeration(ve), '×33');
      expect(formatExaggeration(2.54), '×2.5');
      expect(formatExaggeration(1), '×1');
      expect(formatChainage(60), '60');
      expect(formatChainage(1005.5), '1005.5');
      expect(formatChainage(0), '0');
    });
  });

  group('profile PDF', () {
    bool isPdf(List<int> bytes) =>
        bytes.length > 1000 && ascii.decode(bytes.sublist(0, 5)) == '%PDF-';

    // 40 No. stations with TPs in between, design levels: several pages.
    final long = <Measurement>[
      row(0, 'BM-1', gh: 100),
      for (var k = 0; k <= 40; k++) ...[
        row(
          k * 2 + 1,
          k.isEven ? 'No.${k ~/ 2}' : 'No.${k ~/ 2}+10',
          gh: 99 + (k % 7) * 0.31 - k * 0.02,
          design: 99.4 - k * 0.015,
        ),
        if (k % 5 == 4)
          row(k * 2 + 2, 'TP-${k ~/ 5}', gh: 98.2, type: MeasurementType.tp),
      ],
    ];
    final longBook = FieldBook(
      id: 1,
      projectId: 1,
      title: 'Road A',
      date: DateTime(2026, 11, 29),
      startElevation: 100,
      showDesignLevel: true,
    );

    test('long run with design levels renders in every language', () async {
      for (final l10n in [en, ko, es]) {
        final bytes = await ProfilePdfExporter.generate(
          fieldBook: longBook,
          measurements: long,
          bmName: 'BM-1',
          startElevation: 100,
          projectName: 'Demo',
          l10n: l10n,
        );
        expect(isPdf(bytes), isTrue);
        // Optional visual check: PROFILE_PDF_OUT=/some/dir flutter test ...
        final out = Platform.environment['PROFILE_PDF_OUT'];
        if (out != null) {
          File('$out/profile_${l10n.localeName}.pdf').writeAsBytesSync(bytes);
        }
      }
    });

    test('sample loop with adjustment renders', () async {
      final measurements = SampleProjectService.buildMeasurements(
        fieldBookId: 1,
        l10n: en,
      );
      final bytes = await ProfilePdfExporter.generate(
        fieldBook: FieldBook(
          id: 1,
          projectId: 1,
          title: 'Loop',
          date: DateTime(2026, 11, 27),
          startElevation: 100,
          closingMode: ClosingReferenceMode.loop,
          distributeMisclosure: true,
        ),
        measurements: measurements,
        bmName: 'BM-1',
        startElevation: 100,
        l10n: en,
      );
      expect(isPdf(bytes), isTrue);
      final out = Platform.environment['PROFILE_PDF_OUT'];
      if (out != null) {
        File('$out/profile_sample.pdf').writeAsBytesSync(bytes);
      }
    });

    test('fewer than two stations is refused', () {
      expect(
        ProfilePdfExporter.generate(
          fieldBook: longBook,
          measurements: [row(0, 'BM', gh: 100), row(1, 'A')],
          bmName: 'BM',
          startElevation: 100,
          l10n: en,
        ),
        throwsStateError,
      );
    });

    test('table rows and footnotes', () {
      final data = buildProfileData(long, includeDesign: true);
      final rows = ProfilePdfExporter.tableRowsForTest(
        data.points.take(3).toList(),
        data: data,
        l10n: en,
      );
      expect(rows.map((r) => r.first), [
        'Station',
        en.exportProfileChainage,
        en.exportColumnRl,
        en.exportColumnDesign,
        en.exportColumnCutFill,
      ]);
      expect(rows[0].skip(1), ['No.0', 'No.0+10', 'No.1']);
      expect(rows[1].skip(1), ['0', '10', '20']);

      final notes = ProfilePdfExporter.footnotesForTest(
        data,
        l10n: en,
        exaggeration: 12.4,
      );
      expect(notes, [
        en.exportProfileSpacingChainage,
        en.exportProfileExaggeration('×12'),
        en.exportProfileOmitted(data.omittedCount),
      ]);

      final equal = buildProfileData([
        row(0, 'P1', gh: 1),
        row(1, 'P2', gh: 2),
      ]);
      expect(ProfilePdfExporter.footnotesForTest(equal, l10n: ko), [
        ko.exportProfileSpacingEqual,
        ko.exportProfileExaggerationNotApplicable,
      ]);
    });
  });
}
