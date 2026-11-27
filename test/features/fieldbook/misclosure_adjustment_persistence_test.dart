import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/core/constants/app_constants.dart';
import 'package:lv_book/core/database/database_helper.dart';
import 'package:lv_book/features/backup/project_backup_service.dart';
import 'package:lv_book/features/fieldbook/data/fieldbook_repository.dart';
import 'package:lv_book/features/fieldbook/domain/fieldbook.dart';
import 'package:lv_book/features/fieldbook/domain/fieldbook_templates.dart';
import 'package:lv_book/features/fieldbook/domain/measurement.dart';
import 'package:lv_book/features/fieldbook/domain/misclosure.dart';
import 'package:lv_book/features/project/domain/project.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final helper = DatabaseHelper.instance;
  late Database db;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: helper.openDatabaseOptions(),
    );
    helper.setDatabaseForTesting(db);
  });

  tearDown(() async {
    helper.setDatabaseForTesting(null);
    await db.close();
  });

  Future<int> insertProject(Database database) => database.insert('projects', {
    'name': 'P',
    'created_at': '2026-01-01T00:00:00.000',
    'updated_at': '2026-01-01T00:00:00.000',
  });

  test('model: default off, map round trip, old maps parse as off', () {
    final book = FieldBook(projectId: 1, title: 'A', date: DateTime(2026));
    expect(book.distributeMisclosure, isFalse);
    expect(book.toMap()['distribute_misclosure'], 0);
    final on = book.copyWith(distributeMisclosure: true);
    expect(on.toMap()['distribute_misclosure'], 1);
    expect(FieldBook.fromMap(on.toMap()).distributeMisclosure, isTrue);
    expect(on.copyWith(title: 'B').distributeMisclosure, isTrue);
    final legacy = book.toMap()..remove('distribute_misclosure');
    expect(FieldBook.fromMap(legacy).distributeMisclosure, isFalse);
  });

  test('a duplicated book keeps the setting', () {
    final source = FieldBook(
      id: 1,
      projectId: 1,
      title: 'A',
      date: DateTime(2026),
      distributeMisclosure: true,
    );
    final copy = FieldBookTemplates.duplicateStructure(
      source: source,
      measurements: const [],
      newDate: DateTime(2026, 2),
    );
    expect(copy.fieldBook.distributeMisclosure, isTrue);
  });

  test('v13 → v14 adds distribute_misclosure (off), keeps data', () async {
    expect(AppConstants.dbVersion, 14);
    final dir = await Directory.systemTemp.createTemp('lvbook_v13');
    final path = '${dir.path}/v13.db';
    try {
      // Current schema minus the v14 column = the v13 schema.
      var legacy = await databaseFactoryFfi.openDatabase(
        path,
        options: helper.openDatabaseOptions(),
      );
      await legacy.execute(
        'ALTER TABLE field_books DROP COLUMN distribute_misclosure',
      );
      final projectId = await insertProject(legacy);
      final bookId = await legacy.insert('field_books', {
        'project_id': projectId,
        'title': 'Old book',
        'date': '2026-01-01T00:00:00.000',
        'start_elevation': 100.0,
        'closing_mode': 'loop',
        'show_design_level': 1,
        'route_length': 2.4,
        'created_at': '2026-01-01T00:00:00.000',
      });
      await legacy.execute('PRAGMA user_version = 13');
      await legacy.close();

      legacy = await databaseFactoryFfi.openDatabase(
        path,
        options: helper.openDatabaseOptions(),
      );
      helper.setDatabaseForTesting(legacy);
      expect(await legacy.getVersion(), 14);
      final columns = await legacy.rawQuery('PRAGMA table_info(field_books)');
      final column = columns.singleWhere(
        (c) => c['name'] == 'distribute_misclosure',
      );
      expect(column['notnull'], 1);
      expect(column['dflt_value'], '0');

      final repo = FieldBookRepository();
      final old = (await repo.getById(bookId))!;
      expect(old.title, 'Old book');
      expect(old.closingMode, ClosingReferenceMode.loop);
      expect(old.showDesignLevel, isTrue);
      expect(old.routeLength, 2.4);
      expect(old.distributeMisclosure, isFalse);

      await repo.updateDistributeMisclosure(
        old.copyWith(distributeMisclosure: true, title: 'not saved'),
      );
      final updated = (await repo.getById(bookId))!;
      expect(updated.distributeMisclosure, isTrue);
      expect(updated.title, 'Old book'); // only the flag is written
      await legacy.close();

      // Reopening an already upgraded file is a no-op (idempotent).
      legacy = await databaseFactoryFfi.openDatabase(
        path,
        options: helper.openDatabaseOptions(),
      );
      expect(await legacy.getVersion(), 14);
      await legacy.close();
    } finally {
      helper.setDatabaseForTesting(db);
      await dir.delete(recursive: true);
    }
  });

  test('fresh database: insert and read back', () async {
    final projectId = await insertProject(db);
    final repo = FieldBookRepository();
    final id = await repo.create(
      FieldBook(
        projectId: projectId,
        title: 'New',
        date: DateTime(2026, 11, 27),
        distributeMisclosure: true,
      ),
    );
    expect((await repo.getById(id))!.distributeMisclosure, isTrue);
  });

  test('backup round trip; old backups without it restore off', () async {
    final data = ProjectBackupData(
      project: Project(id: 1, name: 'Backup'),
      benchmarks: const [],
      fieldBooks: [
        FieldBook(
          id: 1,
          projectId: 1,
          title: 'Adjusted',
          date: DateTime(2026, 11, 27),
          closingMode: ClosingReferenceMode.loop,
          distributeMisclosure: true,
        ),
      ],
      measurements: [
        Measurement(fieldBookId: 1, orderIndex: 0, stationName: 'A', bs: 1),
      ],
    );
    Future<FieldBook> restore(String source) async {
      final result = await ProjectBackupService().restoreAsNewProject(source);
      return (await FieldBookRepository().getByProjectId(
        result.projectId,
      )).single;
    }

    final source = ProjectBackupService.encode(data);
    final json = jsonDecode(source) as Map<String, dynamic>;
    expect(
      ((json['field_books'] as List).single as Map)['distribute_misclosure'],
      1,
    );
    expect((await restore(source)).distributeMisclosure, isTrue);

    ((json['field_books'] as List).single as Map).remove(
      'distribute_misclosure',
    );
    expect((await restore(jsonEncode(json))).distributeMisclosure, isFalse);
  });
}
