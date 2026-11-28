import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';

/// One-off first-use hints, stored in `app_settings` so each is shown at
/// most once per install (never repeated, no tutorial).
class OnboardingHintRepository {
  /// Editor hint "continue to the closing BM, then Export".
  static const editorNextStepKey = 'onboarding_editor_next_step_seen';

  final DatabaseHelper _dbHelper;

  OnboardingHintRepository({DatabaseHelper? dbHelper})
    : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<bool> isSeen(String key) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isNotEmpty && rows.first['value'] == 'true';
  }

  Future<void> markSeen(String key) async {
    final db = await _dbHelper.database;
    await db.insert('app_settings', {
      'key': key,
      'value': 'true',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

final onboardingHintRepositoryProvider = Provider<OnboardingHintRepository>(
  (ref) => OnboardingHintRepository(),
);

/// Whether the editor next-step hint may still be shown. Any storage error
/// counts as "already seen": a hint is never worth an error or a repeat.
final editorNextStepHintPendingProvider = FutureProvider<bool>((ref) async {
  try {
    return !await ref
        .read(onboardingHintRepositoryProvider)
        .isSeen(OnboardingHintRepository.editorNextStepKey);
  } catch (_) {
    return false;
  }
});
