import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/database/database_helper.dart';

/// The last purchase flow started on this device (Buy tapped and the Play
/// sheet requested): which product, when, and at what store price. Lets a
/// purchase that completes while the app is closed still count as a sale
/// made here.
@immutable
class PurchaseStartRecord {
  final String productId;
  final DateTime startedAt;
  final double price;
  final String currency;

  const PurchaseStartRecord({
    required this.productId,
    required this.startedAt,
    required this.price,
    required this.currency,
  });

  Map<String, Object> toJson() => {
    'productId': productId,
    'startedAt': startedAt.toUtc().toIso8601String(),
    'price': price,
    'currency': currency,
  };

  static PurchaseStartRecord? fromJson(Object? json) {
    if (json is! Map) return null;
    final productId = json['productId'];
    final startedAt = DateTime.tryParse('${json['startedAt']}');
    final price = json['price'];
    final currency = json['currency'];
    if (productId is! String ||
        startedAt == null ||
        price is! num ||
        currency is! String) {
      return null;
    }
    return PurchaseStartRecord(
      productId: productId,
      startedAt: startedAt,
      price: price.toDouble(),
      currency: currency,
    );
  }
}

/// Order IDs whose Pro sale / restore has already been sent to analytics,
/// plus the [PurchaseStartRecord] of the last purchase started here.
///
/// Persisted so a purchase that was reported but not acknowledged (app
/// killed right after, acknowledge failed) is not reported again by the
/// owned-purchases sync on the next launch.
abstract class ReportedPurchasesStore {
  /// May throw; callers treat a failure as "nothing reported yet".
  Future<Set<String>> load();

  /// May throw; a failed write only weakens cross-launch de-duplication.
  Future<void> add(String orderId);

  /// May throw; callers treat a failure as "no purchase started here".
  Future<PurchaseStartRecord?> loadStart();

  /// May throw.
  Future<void> saveStart(PurchaseStartRecord record);

  /// May throw.
  Future<void> clearStart();
}

/// Process-local store (tests, platforms without the app database).
class MemoryReportedPurchasesStore implements ReportedPurchasesStore {
  final Set<String> ids;

  MemoryReportedPurchasesStore([Set<String>? ids]) : ids = ids ?? {};

  @override
  Future<Set<String>> load() async => {...ids};

  @override
  Future<void> add(String orderId) async => ids.add(orderId);

  PurchaseStartRecord? start;

  @override
  Future<PurchaseStartRecord?> loadStart() async => start;

  @override
  Future<void> saveStart(PurchaseStartRecord record) async => start = record;

  @override
  Future<void> clearStart() async => start = null;
}

/// Stores the IDs as a JSON list in `app_settings` (the table that also
/// holds the Pro flag). Keeps the most recent [maxEntries].
class DatabaseReportedPurchasesStore implements ReportedPurchasesStore {
  static const key = 'pro_reported_order_ids';
  static const startKey = 'pro_purchase_started';
  static const maxEntries = 50;

  final DatabaseHelper _dbHelper;

  DatabaseReportedPurchasesStore({DatabaseHelper? dbHelper})
    : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<Object?> _readJson(String settingKey) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [settingKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return jsonDecode(rows.first['value'] as String);
  }

  Future<void> _writeJson(String settingKey, Object value) async {
    final db = await _dbHelper.database;
    await db.insert('app_settings', {
      'key': settingKey,
      'value': jsonEncode(value),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<String>> _read() async {
    final decoded = await _readJson(key);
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
    await _writeJson(key, kept);
  }

  @override
  Future<PurchaseStartRecord?> loadStart() async =>
      PurchaseStartRecord.fromJson(await _readJson(startKey));

  @override
  Future<void> saveStart(PurchaseStartRecord record) =>
      _writeJson(startKey, record.toJson());

  @override
  Future<void> clearStart() async {
    final db = await _dbHelper.database;
    await db.delete('app_settings', where: 'key = ?', whereArgs: [startKey]);
  }
}
