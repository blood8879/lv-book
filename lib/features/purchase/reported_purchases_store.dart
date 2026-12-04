import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../core/database/database_helper.dart';

/// Order IDs whose Pro sale / restore has already been sent to analytics.
///
/// Persisted so a purchase that was reported but not acknowledged (app
/// killed right after, acknowledge failed) is not reported again by the
/// owned-purchases sync on the next launch.
abstract class ReportedPurchasesStore {
  /// May throw; callers treat a failure as "nothing reported yet".
  Future<Set<String>> load();

  /// May throw; a failed write only weakens cross-launch de-duplication.
  Future<void> add(String orderId);
}

/// Process-local store (tests, platforms without the app database).
class MemoryReportedPurchasesStore implements ReportedPurchasesStore {
  final Set<String> ids;

  MemoryReportedPurchasesStore([Set<String>? ids]) : ids = ids ?? {};

  @override
  Future<Set<String>> load() async => {...ids};

  @override
  Future<void> add(String orderId) async => ids.add(orderId);
}

/// Stores the IDs as a JSON list in `app_settings` (the table that also
/// holds the Pro flag). Keeps the most recent [maxEntries].
class DatabaseReportedPurchasesStore implements ReportedPurchasesStore {
  static const key = 'pro_reported_order_ids';
  static const maxEntries = 50;

  final DatabaseHelper _dbHelper;

  DatabaseReportedPurchasesStore({DatabaseHelper? dbHelper})
    : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<String>> _read() async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return [];
    final decoded = jsonDecode(rows.first['value'] as String);
    return decoded is List ? decoded.whereType<String>().toList() : [];
  }

  @override
  Future<Set<String>> load() async => (await _read()).toSet();

  @override
  Future<void> add(String orderId) async {
    final ids = await _read();
    if (ids.contains(orderId)) return;
    ids.add(orderId);
    final kept = ids.length > maxEntries
        ? ids.sublist(ids.length - maxEntries)
        : ids;
    final db = await _dbHelper.database;
    await db.insert('app_settings', {
      'key': key,
      'value': jsonEncode(kept),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
