import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/ads/ad_providers.dart';
import 'package:lv_book/features/ads/ad_settings_repository.dart';
import 'package:lv_book/features/ads/ads_gate.dart';
import 'package:lv_book/features/purchase/purchase_controller.dart';
import 'package:lv_book/features/purchase/purchase_providers.dart';
import 'package:lv_book/features/settings/settings_screen.dart';
import 'package:lv_book/l10n/l10n.dart';

import '../ads/fake_ad_consent.dart';

/// Settings offers Google's ad privacy options only where UMP requires it.
void main() {
  const tile = ValueKey('ad-privacy-options');

  Future<void> pumpSettings(
    WidgetTester tester,
    AdsGate gate, {
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adsRemovedProvider.overrideWith((ref) async => false),
          adsGateProvider.overrideWith((ref) => gate),
          purchaseControllerProvider.overrideWith(
            (ref) =>
                PurchaseController(adSettingsRepository: _MemoryAdSettings()),
          ),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('required (EEA/UK/CH): the entry opens the options form', (
    tester,
  ) async {
    final consent = FakeAdConsent(
      optionsRequired: true,
      allowedAfterOptions: false,
    );
    final gate = AdsGate(consent: consent, initializeSdk: () async {});
    await gate.start();
    await pumpSettings(tester, gate);

    await tester.scrollUntilVisible(find.byKey(tile), 200);
    expect(find.text('Ad privacy settings'), findsOneWidget);
    await tester.tap(find.byKey(tile));
    await tester.pumpAndSettle();

    expect(consent.calls, contains('options'));
    // The gate follows canRequestAds after the form (scripted false here).
    expect(gate.ready, isFalse);
  });

  testWidgets('not required: no entry', (tester) async {
    final gate = AdsGate(consent: FakeAdConsent(), initializeSdk: () async {});
    await gate.start();
    await pumpSettings(tester, gate);

    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.byKey(tile), findsNothing);
  });

  testWidgets('Korean and Spanish labels', (tester) async {
    final gate = AdsGate(
      consent: FakeAdConsent(optionsRequired: true),
      initializeSdk: () async {},
    );
    await gate.start();

    await pumpSettings(tester, gate, locale: const Locale('ko'));
    await tester.scrollUntilVisible(find.byKey(tile), 200);
    expect(find.text('광고 개인정보 설정'), findsOneWidget);

    await pumpSettings(tester, gate, locale: const Locale('es'));
    await tester.scrollUntilVisible(find.byKey(tile), 200);
    expect(find.text('Privacidad de los anuncios'), findsOneWidget);
  });
}

class _MemoryAdSettings extends AdSettingsRepository {
  @override
  Future<bool> areAdsRemoved() async => false;

  @override
  Future<void> setAdsRemoved(bool removed) async {}
}
