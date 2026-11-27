import 'dart:io';

import 'package:archive/archive.dart';
import 'package:excel_community/excel_community.dart' as xl;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/ads/ad_settings_repository.dart';
import 'package:lv_book/features/benchmark/data/benchmark_repository.dart';
import 'package:lv_book/features/benchmark/domain/benchmark.dart';
import 'package:lv_book/features/export/bulk_export_service.dart';
import 'package:lv_book/features/fieldbook/data/measurement_repository.dart';
import 'package:lv_book/features/fieldbook/domain/fieldbook.dart';
import 'package:lv_book/features/fieldbook/domain/measurement.dart';
import 'package:lv_book/features/fieldbook/domain/misclosure.dart';
import 'package:lv_book/features/pro/pro_settings_repository.dart';
import 'package:share_plus/share_plus.dart';
import 'package:lv_book/l10n/l10n.dart';

void main() {
  test(
    'shareFieldBooks package keeps fieldbook and summary filename collisions',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lvbook_bulk_export_',
      );
      final sharedFiles = <XFile>[];
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final service = BulkExportService(
        adSettingsRepository: _ProAdSettingsRepository(),
        proSettingsRepository: ProSettingsRepository(
          store: MemoryProSettingsStore(),
        ),
        measurementRepository: _MemoryMeasurementRepository({
          1: [
            Measurement(
              fieldBookId: 1,
              orderIndex: 0,
              stationName: 'BM.1',
              bs: 1,
              gh: 100,
            ),
            Measurement(
              fieldBookId: 1,
              orderIndex: 1,
              stationName: 'END',
              fs: 1,
              gh: 100,
            ),
          ],
        }),
        benchMarkRepository: _MemoryBenchMarkRepository(),
        temporaryDirectoryProvider: () async => tempDir,
        shareFiles: (files) async => sharedFiles.addAll(files),
      );

      final count = await service.shareFieldBooks(
        projectName: '현장',
        fieldBooks: [
          FieldBook(
            id: 1,
            projectId: 1,
            title: '현장_요약',
            date: DateTime(2026, 6, 8),
            startElevation: 100,
          ),
        ],
        format: BulkExportFormat.csv,
        includeSummary: true,
        includeManifest: true,
        l10n: l10nKo,
      );

      expect(count, 1);
      expect(sharedFiles, hasLength(1));

      final zipBytes = await File(sharedFiles.single.path).readAsBytes();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final names = archive.files.map((file) => file.name).toSet();

      expect(
        names,
        containsAll(['현장_요약.csv', '현장_요약-2.csv', '현장_manifest.txt']),
      );
      expect(
        archive.files.where((file) => file.name.endsWith('.csv')),
        hasLength(2),
      );
    },
  );

  test('shareFieldBooks writes one decodable .xlsx per level book', () async {
    final tempDir = await Directory.systemTemp.createTemp('lvbook_bulk_xlsx_');
    final sharedFiles = <XFile>[];
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });
    final service = BulkExportService(
      adSettingsRepository: _ProAdSettingsRepository(),
      proSettingsRepository: ProSettingsRepository(
        store: MemoryProSettingsStore(),
      ),
      measurementRepository: _MemoryMeasurementRepository({
        for (final id in [1, 2])
          id: [
            Measurement(
              fieldBookId: id,
              orderIndex: 0,
              stationName: 'BM.1',
              bs: 1,
              gh: 100,
            ),
            Measurement(
              fieldBookId: id,
              orderIndex: 1,
              stationName: 'END',
              fs: 1.25,
              gh: 99.75,
            ),
          ],
      }),
      benchMarkRepository: _MemoryBenchMarkRepository(),
      temporaryDirectoryProvider: () async => tempDir,
      shareFiles: (files) async => sharedFiles.addAll(files),
    );

    final count = await service.shareFieldBooks(
      projectName: 'Site',
      fieldBooks: [
        for (final id in [1, 2])
          FieldBook(
            id: id,
            projectId: 1,
            title: 'Book $id',
            date: DateTime(2026, 10, 16),
            startElevation: 100,
          ),
      ],
      format: BulkExportFormat.xlsx,
      l10n: l10nFor(const Locale('en')),
    );

    expect(count, 2);
    expect(sharedFiles.map((f) => f.name), ['Book 1.xlsx', 'Book 2.xlsx']);
    final excel = xl.Excel.decodeBytes(
      await File(sharedFiles.first.path).readAsBytes(),
    );
    final rows = excel.tables['Level book']!.rows;
    expect(
      rows.any(
        (row) =>
            row.length > 6 &&
            row[1]?.value.toString() == 'END' &&
            row[6]?.value is xl.DoubleCellValue,
      ),
      isTrue,
    );
  });

  test(
    'lastExportAdjusted: any exported book distributed its misclosure',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('lvbook_bulk_adj_');
      addTearDown(() => tempDir.delete(recursive: true));
      final service = BulkExportService(
        adSettingsRepository: _ProAdSettingsRepository(),
        proSettingsRepository: ProSettingsRepository(
          store: MemoryProSettingsStore(),
        ),
        measurementRepository: _MemoryMeasurementRepository({
          1: [
            Measurement(
              fieldBookId: 1,
              orderIndex: 0,
              stationName: 'BM.1',
              bs: 1,
              gh: 100,
            ),
            Measurement(
              fieldBookId: 1,
              orderIndex: 1,
              stationName: 'END',
              fs: 1,
              gh: 100,
            ),
          ],
        }),
        benchMarkRepository: _MemoryBenchMarkRepository(),
        temporaryDirectoryProvider: () async => tempDir,
        shareFiles: (files) async {},
      );
      Future<bool> adjusted(FieldBook fieldBook) async {
        await service.shareFieldBooks(
          fieldBooks: [fieldBook],
          format: BulkExportFormat.csv,
          l10n: l10nKo,
        );
        return service.lastExportAdjusted;
      }

      final book = FieldBook(
        id: 1,
        projectId: 1,
        title: 'Loop',
        date: DateTime(2026, 11, 27),
        startElevation: 100,
        closingMode: ClosingReferenceMode.loop,
      );
      expect(await adjusted(book), isFalse);
      expect(await adjusted(book.copyWith(distributeMisclosure: true)), isTrue);
      expect(
        await adjusted(
          book.copyWith(
            distributeMisclosure: true,
            closingMode: ClosingReferenceMode.none,
          ),
        ),
        isFalse,
      );
    },
  );
}

class _ProAdSettingsRepository extends AdSettingsRepository {
  @override
  Future<bool> areAdsRemoved() async => true;
}

class _MemoryMeasurementRepository extends MeasurementRepository {
  final Map<int, List<Measurement>> _measurementsByFieldBookId;

  _MemoryMeasurementRepository(this._measurementsByFieldBookId);

  @override
  Future<List<Measurement>> getByFieldBookId(int fieldBookId) async {
    return _measurementsByFieldBookId[fieldBookId] ?? const [];
  }
}

class _MemoryBenchMarkRepository extends BenchMarkRepository {
  @override
  Future<BenchMark?> getById(int id) async => null;
}
