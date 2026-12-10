import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/ads/ad_consent.dart';
import 'package:lv_book/features/ads/ads_gate.dart';
import 'package:lv_book/features/analytics/analytics_consent_link.dart';

import '../ads/fake_ad_consent.dart';
import 'fake_analytics_service.dart';

/// main.dart links the ads gate's analytics decision to the analytics
/// service (cross-check S2): only decided answers, only changes.
void main() {
  AdsGate gate(FakeAdConsent c) =>
      AdsGate(consent: c, initializeSdk: () async {});

  test('nothing passed before the gate decided, then the answer', () async {
    final analytics = FakeAnalyticsService();
    final c = FakeAdConsent(allowedBeforeUpdate: true);
    final g = gate(c);
    linkAnalyticsToAdsGate(g, analytics);
    expect(analytics.consentAllowed, isEmpty);

    await g.start();
    // The early "ads ready" notification did not pass a premature false.
    expect(analytics.consentAllowed, [true]);
  });

  test('EEA without analytics consent: false', () async {
    final analytics = FakeAnalyticsService();
    final g = gate(FakeAdConsent()..analytics = AnalyticsConsent.denied);
    linkAnalyticsToAdsGate(g, analytics);
    await g.start();
    expect(analytics.consentAllowed, [false]);
  });

  test('privacy options changes are passed on, repeats are not', () async {
    final analytics = FakeAnalyticsService();
    final c = FakeAdConsent(optionsRequired: true)
      ..analyticsAfterOptions = AnalyticsConsent.denied;
    final g = gate(c);
    linkAnalyticsToAdsGate(g, analytics);
    await g.start();
    await g.showPrivacyOptions();
    await g.showPrivacyOptions();
    c.analyticsAfterOptions = AnalyticsConsent.allowed;
    await g.showPrivacyOptions();
    expect(analytics.consentAllowed, [true, false, true]);
  });

  test('linking after the decision passes it at once; unlink stops', () async {
    final analytics = FakeAnalyticsService();
    final c = FakeAdConsent(optionsRequired: true)
      ..analyticsAfterOptions = AnalyticsConsent.denied;
    final g = gate(c);
    await g.start();
    final unlink = linkAnalyticsToAdsGate(g, analytics);
    expect(analytics.consentAllowed, [true]);
    unlink();
    await g.showPrivacyOptions();
    expect(analytics.consentAllowed, [true]);
  });

  test('main links the gate to analytics (main itself cannot run here)', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('linkAnalyticsToAdsGate(adsGate, analytics);'));
  });
}
