import 'package:csv/csv.dart';
import 'package:excel_community/excel_community.dart' as xl;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/export/csv_exporter.dart';
import 'package:lv_book/features/export/pdf_template.dart';
import 'package:lv_book/features/export/xlsx_exporter.dart';
import 'package:lv_book/features/fieldbook/domain/fieldbook.dart';
import 'package:lv_book/features/fieldbook/domain/misclosure.dart';
import 'package:lv_book/features/fieldbook/domain/misclosure_adjustment.dart';
import 'package:lv_book/features/fieldbook/domain/reduction.dart';
import 'package:lv_book/features/import/csv_importer.dart';
import 'package:lv_book/features/import/xlsx_importer.dart';
import 'package:lv_book/features/pro/pro_pdf_settings.dart';
import 'package:lv_book/features/project/data/sample_project_service.dart';
import 'package:lv_book/l10n/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final en = l10nFor(const Locale('en'));
  final ko = l10nKo;
  final es = l10nFor(const Locale('es'));

  // Sample loop on 100.000: final RL 100.001, E = +1 mm over 3 setups
  // (within the default 1 mm tolerance).
  final measurements = SampleProjectService.buildMeasurements(
    fieldBookId: 1,
    l10n: en,
  );

  FieldBook book({bool distribute = true}) => FieldBook(
    id: 1,
    projectId: 1,
    title: 'Loop',
    date: DateTime(2026, 11, 27),
    startElevation: 100,
    closingMode: ClosingReferenceMode.loop,
    distributeMisclosure: distribute,
  );

  String csv(
    FieldBook fieldBook,
    AppLocalizations l10n, {
    MisclosureTolerance tolerance = MisclosureTolerance.defaults,
  }) => CsvExporter.generateFieldBookCsv(
    fieldBook: fieldBook,
    measurements: measurements,
    bmName: 'BM-1',
    startElevation: 100,
    tolerance: tolerance,
    proSettings: const ProPdfSettings(includeCheckJudgement: true),
    l10n: l10n,
  );

  List<List<dynamic>> rowsOf(String text) => const CsvToListConverter(
    shouldParseNumbers: false,
    eol: '\n',
  ).convert(text.replaceAll('\r\n', '\n'));

  group('CSV', () {
    test('off (and on but not distributable) prints exactly as before', () {
      for (final l10n in [en, ko, es]) {
        final off = csv(book(distribute: false), l10n);
        expect(off, isNot(contains(l10n.exportColumnCorrection)));
        expect(off, isNot(contains(l10n.exportCheckAdjustment)));
        // Outside a 0.5 mm tolerance: never adjusted, same file as off.
        const strict = MisclosureTolerance.fixed(0.5);
        expect(
          csv(book(), l10n, tolerance: strict),
          csv(book(distribute: false), l10n, tolerance: strict),
        );
        // No closing reference: nothing to distribute.
        final open = book().copyWith(closingMode: ClosingReferenceMode.none);
        expect(
          csv(open, l10n),
          csv(open.copyWith(distributeMisclosure: false), l10n),
        );
      }
    });

    test('on: Correction / Adjusted RL appended with real numbers', () {
      final rows = rowsOf(csv(book(), en));
      final headerIndex = rows.indexWhere((r) => r.first == 'No.');
      expect(rows[headerIndex], [
        'No.',
        'Station',
        'BS',
        'IS',
        'FS',
        'HI',
        'RL',
        'Remarks',
        'Correction',
        'Adjusted RL',
      ]);
      final table = [
        for (final row in rows.skip(headerIndex + 1).take(6))
          [row[6], row[8], row[9]],
      ];
      expect(table, [
        ['100.000', '0.000', '100.000'],
        ['100.552', '0.000', '100.552'],
        ['100.224', '-0.001', '100.223'],
        ['100.059', '-0.001', '100.058'],
        ['100.147', '-0.001', '100.146'],
        ['100.001', '-0.001', '100.000'],
      ]);
      expect(rows.where((r) => r.first == 'Misclosure distribution').single, [
        'Misclosure distribution',
        'Misclosure +1 mm distributed equally over 3 setups',
      ]);
    });

    test('Korean and Spanish labels', () {
      final korean = csv(book(), ko);
      expect(korean, contains('보정량,조정표고'));
      expect(korean, contains('폐합오차 배분,폐합오차 +1 mm를 설치 횟수(3회)에 비례 배분'));
      final spanish = csv(book(), es);
      expect(spanish, contains('Corrección,Cota compensada'));
      expect(
        spanish,
        contains(
          'Error de cierre +1 mm repartido por igual entre 3 estaciones',
        ),
      );
    });

    test('feet: the note is in ft', () {
      final feet = const MisclosureTolerance(
        unit: LengthUnit.feet,
      ).withEntry(MisclosureToleranceMode.fixed, 0.01);
      expect(
        csv(book(), en, tolerance: feet),
        contains('Misclosure +0.001 ft distributed equally over 3 setups'),
      );
    });

    test('import ignores the derived columns (every language)', () {
      for (final l10n in [en, ko, es]) {
        CsvImportResult parse(String text) => CsvImporter.parse(
          text,
          projectId: 2,
          fallbackDate: DateTime(2000),
          l10n: l10n,
        );
        final withColumns = parse(CsvExporter.withBom(csv(book(), l10n)));
        final without = parse(
          CsvExporter.withBom(csv(book(distribute: false), l10n)),
        );
        expect(withColumns.errors, isEmpty);
        expect(withColumns.measurements, hasLength(6));
        for (var i = 0; i < 6; i++) {
          final a = withColumns.measurements[i];
          final b = without.measurements[i];
          expect(
            [a.stationName, a.bs, a.fs, a.ih, a.gh, a.type],
            [b.stationName, b.bs, b.fs, b.ih, b.gh, b.type],
          );
          expect(a.designLevel, isNull);
        }
        // The setting itself is not inferred from the derived columns.
        expect(withColumns.fieldBook!.distributeMisclosure, isFalse);
        expect(
          withColumns.fieldBook!.closingMode,
          without.fieldBook!.closingMode,
        );
      }
    });
  });

  group('PDF', () {
    test('table: Correction / Adjusted RL right after RL', () {
      final closure = LevelClosureCheck.compute(
        measurements,
        startElevation: 100,
        closingElevation: 100,
      );
      final adjustment = fieldBookAdjustment(book(), measurements, closure);
      final (headers, rows) = PdfExporter.tableForTest(
        measurements,
        ReductionMethod.heightOfInstrument,
        en,
        adjustment: adjustment,
      );
      expect(headers, [
        'No.',
        'Station',
        'BS',
        'IS',
        'FS',
        'HI',
        'RL',
        'Correction',
        'Adjusted RL',
        'Remarks',
      ]);
      expect(
        [for (final row in rows) row[7]],
        ['0.000', '0.000', '−0.001', '−0.001', '−0.001', '−0.001'],
      );
      expect(rows.last[8], '100.000');

      // Without an adjustment: the original columns.
      final (plain, _) = PdfExporter.tableForTest(
        measurements,
        ReductionMethod.heightOfInstrument,
        en,
      );
      expect(plain, isNot(contains('Correction')));

      // Rise and fall and design levels keep their places.
      final (riseFall, _) = PdfExporter.tableForTest(
        measurements,
        ReductionMethod.riseAndFall,
        ko,
        design: true,
        adjustment: adjustment,
      );
      expect(riseFall, [
        ko.exportColumnNo,
        ko.exportColumnStation,
        ko.exportColumnBs,
        ko.exportColumnFs,
        ko.exportColumnRise,
        ko.exportColumnFall,
        ko.exportColumnRl,
        '보정량',
        '조정표고',
        ko.exportColumnDesign,
        ko.exportColumnCutFill,
        ko.exportColumnTarget,
        ko.exportColumnRemarks,
      ]);
    });

    test('generates with the adjustment on and off', () async {
      for (final distribute in [true, false]) {
        final bytes = await PdfExporter.generateFieldBookPdf(
          fieldBook: book(distribute: distribute),
          measurements: measurements,
          bmName: 'BM-1',
          startElevation: 100,
          l10n: ko,
        );
        expect(bytes, isNotEmpty);
      }
    });
  });

  group('XLSX', () {
    xl.Sheet decode(FieldBook fieldBook, AppLocalizations l10n) {
      final bytes = XlsxExporter.generateFieldBookXlsx(
        fieldBook: fieldBook,
        measurements: measurements,
        bmName: 'BM-1',
        startElevation: 100,
        l10n: l10n,
      );
      return xl.Excel.decodeBytes(bytes).tables[XlsxExporter.sheetNameFor(
        l10n,
      )]!;
    }

    Object? valueOf(xl.Data? cell) => switch (cell?.value) {
      null => null,
      xl.TextCellValue(:final value) => value.toString(),
      xl.IntCellValue(:final value) => value,
      xl.DoubleCellValue(:final value) => value,
      final other => other,
    };

    test('on: numeric Correction / Adjusted RL next to RL and the note', () {
      final sheet = decode(book(), en);
      final headerIndex = sheet.rows.indexWhere(
        (row) => row.isNotEmpty && valueOf(row.first) == 'No.',
      );
      final header = [
        for (final cell in sheet.rows[headerIndex]) valueOf(cell),
      ].whereType<String>().toList();
      expect(header.sublist(6, 9), ['RL', 'Correction', 'Adjusted RL']);
      final table = [
        for (final row in sheet.rows.skip(headerIndex + 1).take(6))
          [valueOf(row[7]), valueOf(row[8])],
      ];
      expect(table, [
        [0.0, 100.0],
        [0.0, 100.552],
        [-0.001, 100.223],
        [-0.001, 100.058],
        [-0.001, 100.146],
        [-0.001, 100.0],
      ]);
      final correctionCell = sheet.rows[headerIndex + 3][7]!;
      expect(correctionCell.value, isA<xl.DoubleCellValue>());
      expect(
        correctionCell.cellStyle?.numberFormat.formatCode,
        '+0.000;-0.000;0.000',
      );
      final note = sheet.rows.firstWhere(
        (row) =>
            row.isNotEmpty && valueOf(row.first) == 'Misclosure distribution',
      );
      expect(
        valueOf(note[1]),
        'Misclosure +1 mm distributed equally over 3 setups',
      );
    });

    test('off: no extra columns; import ignores them when present', () {
      final off = decode(book(distribute: false), en);
      expect(
        off.rows.expand((row) => row).map(valueOf),
        isNot(contains('Correction')),
      );

      for (final l10n in [en, ko]) {
        CsvImportResult parse(FieldBook fieldBook) => XlsxImporter.parse(
          XlsxExporter.generateFieldBookXlsx(
            fieldBook: fieldBook,
            measurements: measurements,
            bmName: 'BM-1',
            startElevation: 100,
            l10n: l10n,
          ),
          projectId: 2,
          fallbackDate: DateTime(2000),
          l10n: l10n,
        );
        final on = parse(book());
        final plain = parse(book(distribute: false));
        expect(on.errors, isEmpty);
        expect(
          [for (final m in on.measurements) (m.bs, m.fs, m.gh)],
          [for (final m in plain.measurements) (m.bs, m.fs, m.gh)],
        );
      }
    });
  });
}
