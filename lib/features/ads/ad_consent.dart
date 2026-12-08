import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Whether Google Analytics may collect, as far as UMP consent goes
/// (owner decision 2026-12-08: EEA / UK / CH usage statistics only with
/// consent). The app's own "Share usage statistics" switch applies on top.
enum AnalyticsConsent {
  /// Outside the regulated regions, or analytics consent given in the form.
  allowed,

  /// Regulated region without analytics consent (no choice yet, refused or
  /// withdrawn).
  denied,

  /// UMP could not tell (e.g. offline first launch): treated as denied.
  unknown,
}

/// UMP consent status, without the SDK type (pure decisions, tests).
enum UmpStatus { notRequired, obtained, required, unknown }

/// Analytics consent from what UMP stored after the form:
/// - not required (outside EEA / UK / CH): allowed;
/// - required (no choice yet): denied; unknown: unknown;
/// - obtained: the analytics_storage digit of `UMP_consentModeValues`
///   (4 digits: ad_storage, ad_user_data, ad_personalization,
///   analytics_storage; 1 granted, 2 denied); when it is missing or not
///   1/2, IAB TCF Purpose 1 (store/access information on a device) from
///   `IABTCF_PurposeConsents` (analytics keeps an app-instance ID on the
///   device). Same rules as hushly's ConsentModeSignals.
AnalyticsConsent decideAnalyticsConsent({
  required UmpStatus status,
  String? purposeConsents,
  String? consentModeValues,
}) {
  switch (status) {
    case UmpStatus.notRequired:
      return AnalyticsConsent.allowed;
    case UmpStatus.required:
      return AnalyticsConsent.denied;
    case UmpStatus.unknown:
      return AnalyticsConsent.unknown;
    case UmpStatus.obtained:
      final mode = consentModeValues;
      if (mode != null && mode.length == 4) {
        if (mode[3] == '1') return AnalyticsConsent.allowed;
        if (mode[3] == '2') return AnalyticsConsent.denied;
      }
      final purposes = purposeConsents ?? '';
      return purposes.startsWith('1')
          ? AnalyticsConsent.allowed
          : AnalyticsConsent.denied;
  }
}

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

  /// Whether analytics may collect (see [decideAnalyticsConsent]). Read
  /// after the update / form / privacy options.
  Future<AnalyticsConsent> analyticsConsent();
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

  /// UMP's stored TCF / consent mode values (MainActivity reads the app's
  /// default SharedPreferences, where UMP writes them).
  static const _store = MethodChannel('com.lvbook.lv_book/consent_store');

  @override
  Future<AnalyticsConsent> analyticsConsent() async {
    try {
      final status = switch (await _info.getConsentStatus()) {
        ConsentStatus.notRequired => UmpStatus.notRequired,
        ConsentStatus.obtained => UmpStatus.obtained,
        ConsentStatus.required => UmpStatus.required,
        ConsentStatus.unknown => UmpStatus.unknown,
      };
      Map<String, Object?> stored = const {};
      if (status == UmpStatus.obtained) {
        stored =
            await _store.invokeMapMethod<String, Object?>('read') ?? const {};
      }
      return decideAnalyticsConsent(
        status: status,
        purposeConsents: stored['purposeConsents'] as String?,
        consentModeValues: stored['consentModeValues'] as String?,
      );
    } catch (error) {
      _log('analytics consent unavailable: $error');
      return AnalyticsConsent.unknown;
    }
  }

  void _log(String message) {
    if (kDebugMode) debugPrint('[lv_book/consent] $message');
  }
}
