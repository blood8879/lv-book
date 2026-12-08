import 'dart:async';

import 'package:lv_book/features/ads/ad_consent.dart';
import 'package:lv_book/features/ads/ads_gate.dart';

/// Scripted UMP: what [canRequestAds] answers before / after the update and
/// after the form, and a log of the calls in order.
class FakeAdConsent implements AdConsent {
  FakeAdConsent({
    this.allowedBeforeUpdate = false,
    this.updateSucceeds = true,
    this.allowedAfterUpdate = true,
    bool? allowedAfterForm,
    this.allowedAfterOptions,
    this.optionsRequired = false,
  }) : allowedAfterForm = allowedAfterForm ?? allowedAfterUpdate;

  /// UMP's stored result from an earlier session, read while the update is
  /// still running.
  bool allowedBeforeUpdate;
  bool updateSucceeds;

  /// Results of successive privacy options forms (then [allowedAfterOptions]).
  final optionsResults = <bool>[];
  bool? _optionsValue;
  bool allowedAfterUpdate;
  bool allowedAfterForm;
  bool? allowedAfterOptions;
  bool optionsRequired;

  /// What [analyticsConsent] answers after the update / form, and after the
  /// privacy options form.
  AnalyticsConsent analytics = AnalyticsConsent.allowed;
  AnalyticsConsent? analyticsAfterOptions;

  /// When set, the update waits for it (slow network).
  Completer<void>? updateGate;

  /// When set, the form stays open until it completes.
  Completer<void>? formGate;

  final calls = <String>[];
  var _stage = 0; // 0 before update, 1 after update, 2 after form, 3 options

  @override
  Future<bool> requestUpdate() async {
    calls.add('update');
    final gate = updateGate;
    if (gate != null) await gate.future;
    _stage = 1;
    return updateSucceeds;
  }

  @override
  Future<void> showFormIfRequired() async {
    calls.add('form');
    final gate = formGate;
    if (gate != null) await gate.future;
    _stage = 2;
  }

  @override
  Future<bool> canRequestAds() async {
    calls.add('canRequestAds');
    return switch (_stage) {
      0 => allowedBeforeUpdate,
      1 => allowedAfterUpdate,
      2 => allowedAfterForm,
      _ => _optionsValue ?? allowedAfterOptions ?? allowedAfterForm,
    };
  }

  @override
  Future<bool> privacyOptionsRequired() async => optionsRequired;

  @override
  Future<AnalyticsConsent> analyticsConsent() async {
    calls.add('analyticsConsent');
    if (_stage == 3 && analyticsAfterOptions != null) {
      return analyticsAfterOptions!;
    }
    return analytics;
  }

  @override
  Future<void> showPrivacyOptions() async {
    calls.add('options');
    _stage = 3;
    _optionsValue = optionsResults.isEmpty ? null : optionsResults.removeAt(0);
  }
}

/// A gate whose consent allowed ads and whose SDK "initialized".
Future<AdsGate> readyAdsGate() async {
  final gate = AdsGate(consent: FakeAdConsent(), initializeSdk: () async {});
  await gate.start();
  return gate;
}
