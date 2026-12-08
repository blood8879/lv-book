import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/ads/ad_consent.dart';
import 'package:lv_book/features/ads/ads_gate.dart';

import 'fake_ad_consent.dart';

/// Usage statistics in EEA / UK / CH only with analytics consent (owner
/// decision 2026-12-08); elsewhere allowed.
void main() {
  group('decideAnalyticsConsent', () {
    AnalyticsConsent decide(
      UmpStatus status, {
      String? purposes,
      String? mode,
    }) => decideAnalyticsConsent(
      status: status,
      purposeConsents: purposes,
      consentModeValues: mode,
    );

    test('outside the regulated regions: allowed', () {
      expect(decide(UmpStatus.notRequired), AnalyticsConsent.allowed);
    });

    test('no choice yet: denied; UMP unknown: unknown', () {
      expect(decide(UmpStatus.required), AnalyticsConsent.denied);
      expect(decide(UmpStatus.unknown), AnalyticsConsent.unknown);
    });

    test('obtained: the analytics_storage digit of UMP consent mode wins', () {
      expect(
        decide(UmpStatus.obtained, mode: '2221', purposes: '0000000000'),
        AnalyticsConsent.allowed,
      );
      expect(
        decide(UmpStatus.obtained, mode: '1112', purposes: '1111111111'),
        AnalyticsConsent.denied,
      );
    });

    test('obtained without a usable mode digit: TCF Purpose 1', () {
      expect(
        decide(UmpStatus.obtained, purposes: '1011111111'),
        AnalyticsConsent.allowed,
      );
      expect(
        decide(UmpStatus.obtained, mode: '3333', purposes: '0111111111'),
        AnalyticsConsent.denied,
      );
      expect(decide(UmpStatus.obtained), AnalyticsConsent.denied);
    });
  });

  group('AdsGate.analyticsAllowed', () {
    AdsGate gate(FakeAdConsent c) =>
        AdsGate(consent: c, initializeSdk: () async {});

    test('false until the consent flow decided', () async {
      final g = gate(FakeAdConsent());
      expect(g.analyticsAllowed, isFalse);
      await g.start();
      expect(g.analyticsAllowed, isTrue);
    });

    test(
      'EEA refusal: ads may continue (OBTAINED) but statistics stay off',
      () async {
        final g = gate(FakeAdConsent()..analytics = AnalyticsConsent.denied);
        await g.start();
        expect(g.ready, isTrue);
        expect(g.analyticsAllowed, isFalse);
      },
    );

    test('UMP cannot tell: statistics off', () async {
      final g = gate(FakeAdConsent()..analytics = AnalyticsConsent.unknown);
      await g.start();
      expect(g.analyticsAllowed, isFalse);
    });

    test('privacy options: withdrawing / giving analytics consent', () async {
      final c = FakeAdConsent(optionsRequired: true)
        ..analyticsAfterOptions = AnalyticsConsent.denied;
      final g = gate(c);
      await g.start();
      expect(g.analyticsAllowed, isTrue);
      await g.showPrivacyOptions();
      expect(g.analyticsAllowed, isFalse);

      c.analyticsAfterOptions = AnalyticsConsent.allowed;
      await g.showPrivacyOptions();
      expect(g.analyticsAllowed, isTrue);
    });

    test('platform without ads: never allowed', () async {
      final g = AdsGate.disabled();
      await g.start();
      expect(g.analyticsAllowed, isFalse);
    });
  });
}
