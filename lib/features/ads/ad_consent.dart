import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Ad consent through Google's User Messaging Platform (UMP), a Google
/// certified CMP. Required for ads to users in the EEA, the UK and
/// Switzerland; elsewhere UMP reports that no consent is needed and
/// [canRequestAds] is true right after the update.
///
/// The consent message itself is set up in the AdMob console (Privacy &
/// messaging); without a published GDPR message no form is shown.
///
/// The app keeps no consent state of its own: every answer comes from the
/// UMP SDK, which stores the user's choice itself.
abstract interface class AdConsent {
  /// Refreshes the consent information (every launch: region and policy can
  /// change). True when the update succeeded.
  Future<bool> requestUpdate();

  /// Shows the consent form when UMP says it is required (first launch in a
  /// regulated region, or a new consent request). Completes when the form
  /// is closed or was not needed.
  Future<void> showFormIfRequired();

  /// Whether ads may be requested now, as UMP decides.
  Future<bool> canRequestAds();

  /// Whether Settings must offer the privacy options entry (policy: users
  /// in regulated regions must be able to change their choice).
  Future<bool> privacyOptionsRequired();

  /// Shows the privacy options form; completes when it is closed.
  Future<void> showPrivacyOptions();
}

/// [AdConsent] on the UMP SDK bundled with `google_mobile_ads`.
class UmpAdConsent implements AdConsent {
  /// Debug builds only: pretend the device is in the EEA so the form shows
  /// (`--dart-define=LVBOOK_CONSENT_DEBUG_EEA=true`), optionally for the
  /// hashed device id UMP logs (`--dart-define=LVBOOK_CONSENT_TEST_DEVICE=`).
  static const _debugEea = bool.fromEnvironment('LVBOOK_CONSENT_DEBUG_EEA');
  static const _testDevice = String.fromEnvironment(
    'LVBOOK_CONSENT_TEST_DEVICE',
  );

  ConsentInformation get _info => ConsentInformation.instance;

  ConsentRequestParameters _params() {
    if (!kDebugMode || !_debugEea) return ConsentRequestParameters();
    return ConsentRequestParameters(
      consentDebugSettings: ConsentDebugSettings(
        debugGeography: DebugGeography.debugGeographyEea,
        testIdentifiers: _testDevice.isEmpty ? null : [_testDevice],
      ),
    );
  }

  @override
  Future<bool> requestUpdate() {
    final done = Completer<bool>();
    _info.requestConsentInfoUpdate(_params(), () => done.complete(true), (
      error,
    ) {
      _log('consent info update failed: ${error.errorCode} ${error.message}');
      done.complete(false);
    });
    return done.future;
  }

  @override
  Future<void> showFormIfRequired() {
    final done = Completer<void>();
    ConsentForm.loadAndShowConsentFormIfRequired((error) {
      if (error != null) {
        _log('consent form: ${error.errorCode} ${error.message}');
      }
      done.complete();
    });
    return done.future;
  }

  @override
  Future<bool> canRequestAds() => _info.canRequestAds();

  @override
  Future<bool> privacyOptionsRequired() async =>
      await _info.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  Future<void> showPrivacyOptions() {
    final done = Completer<void>();
    ConsentForm.showPrivacyOptionsForm((error) {
      if (error != null) {
        _log('privacy options: ${error.errorCode} ${error.message}');
      }
      done.complete();
    });
    return done.future;
  }

  void _log(String message) {
    if (kDebugMode) debugPrint('[lv_book/consent] $message');
  }
}
