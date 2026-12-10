import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the native half of the EEA usage-statistics rule (it cannot run in
/// Dart tests): the app's Application turns Analytics collection off at
/// process start, and only collection (never consent denied, quiet-noti QA
/// B1).
void main() {
  test('manifest uses LvBookApplication', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, contains('android:name=".LvBookApplication"'));
  });

  test('LvBookApplication turns collection off and never denies consent', () {
    final source = File(
      'android/app/src/main/kotlin/com/lvbook/lv_book/LvBookApplication.kt',
    ).readAsStringSync();
    expect(source, contains('setAnalyticsCollectionEnabled(false)'));
    expect(source, isNot(contains('setConsent')));
    // Conditional, same inputs as Dart's holdCollectionAtStart.
    expect(source, contains('if (holdCollectionAtStart())'));
    for (final key in [
      'IABTCF_gdprApplies',
      'UMP_consentModeValues',
      'IABTCF_PurposeConsents',
    ]) {
      expect(source, contains(key));
    }
  });
}
