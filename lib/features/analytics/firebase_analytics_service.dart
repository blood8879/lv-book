import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'analytics_collection.dart';
import 'analytics_events.dart';
import 'analytics_service.dart';
import 'analytics_settings_repository.dart';

/// [AnalyticsService] backed by Google Analytics for Firebase.
///
/// Calls are chained onto [_ready] (Firebase init + applying the user's
/// collection preference), so startup never waits for Firebase and nothing is
/// sent before the preference is applied. If init failed (no
/// `google-services.json`, Play services missing, ...) [_ready] yields null
/// and every call is dropped.
class FirebaseAnalyticsService implements AnalyticsService {
  final Future<FirebaseAnalytics?> _ready;

  /// Keeps collection off whatever the user chose (debug builds).
  final bool forceDisabled;

  /// Collection on / off from the switch and UMP (see
  /// analytics_collection.dart for the order).
  late final AnalyticsCollectionApplier _collection =
      AnalyticsCollectionApplier(
        _FirebaseCollectionSink(_ready),
        forceDisabled: forceDisabled,
      );

  FirebaseAnalyticsService(this._ready, {this.forceDisabled = kDebugMode});

  /// Startup: collection off until the switch and UMP decided.
  Future<void> holdUntilDecided() => _collection.holdUntilDecided();

  /// Runs [action] once Firebase is up and collection is decided on (kept
  /// until then, dropped if the decision is off; see
  /// [AnalyticsCollectionApplier.dispatch]).
  void _run(Future<void> Function(FirebaseAnalytics analytics) action) {
    _guard(
      _collection.dispatch(() async {
        final analytics = await _ready;
        if (analytics != null) await action(analytics);
      }),
    );
  }

  @override
  void logEvent(String name, [Map<String, Object?> params = const {}]) {
    if (!isValidAnalyticsName(name)) return;
    final parameters = _toFirebaseParams(sanitizeAnalyticsParams(params));
    _run(
      (analytics) => analytics.logEvent(
        name: name,
        parameters: parameters.isEmpty ? null : parameters,
      ),
    );
  }

  @override
  void logScreenView(String screenName) {
    if (!AnalyticsScreens.all.contains(screenName)) return;
    _run(
      (analytics) => analytics.logScreenView(
        screenName: screenName,
        screenClass: screenName,
      ),
    );
  }

  @override
  void setCollectionEnabled(bool enabled) =>
      _guard(_collection.setUserEnabled(enabled));

  @override
  void setConsentAllowed(bool allowed) =>
      _guard(_collection.setConsentAllowed(allowed));

  void _guard(Future<void> call) {
    unawaited(
      call.catchError((Object error) {
        debugPrint('Analytics collection change failed: $error');
      }),
    );
  }

  @override
  void setUserProperty(String name, String? value) {
    if (value != null && !AnalyticsValues.all.contains(value)) return;
    _guard(
      _collection.dispatchUserProperty(name, () async {
        final analytics = await _ready;
        await analytics?.setUserProperty(name: name, value: value);
      }),
    );
  }

  @override
  void logPurchase({
    required String currency,
    required double value,
    required String itemId,
    String? transactionId,
  }) {
    if (!isValidPurchaseEvent(
      currency: currency,
      value: value,
      itemId: itemId,
    )) {
      return;
    }
    _run(
      (analytics) => analytics.logPurchase(
        currency: currency,
        value: value,
        transactionId: transactionId,
        items: [AnalyticsEventItem(itemId: itemId, price: value, quantity: 1)],
      ),
    );
  }

  /// Firebase accepts only String / num values; booleans become "true" /
  /// "false" so they read naturally in GA reports.
  static Map<String, Object> _toFirebaseParams(Map<String, Object> params) => {
    for (final entry in params.entries)
      entry.key: switch (entry.value) {
        final bool value => value.toString(),
        final value => value,
      },
  };
}

/// Creates the app's [AnalyticsService] at startup.
/// [AnalyticsCollectionSink] on Firebase (calls wait for init; dropped if
/// init failed).
class _FirebaseCollectionSink implements AnalyticsCollectionSink {
  final Future<FirebaseAnalytics?> _ready;

  _FirebaseCollectionSink(this._ready);

  @override
  Future<void> grantAnalyticsStorage() async {
    final analytics = await _ready;
    // Only analytics_storage; the ad signals keep their manifest defaults
    // (denied).
    await analytics?.setConsent(analyticsStorageConsentGranted: true);
  }

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    final analytics = await _ready;
    await analytics?.setAnalyticsCollectionEnabled(enabled);
  }
}

abstract final class AnalyticsBootstrap {
  /// Returns immediately. On Android, Firebase is initialized in the
  /// background; collection is held off, then follows the stored "Share
  /// usage statistics" preference together with UMP's analytics decision
  /// ([AnalyticsService.setConsentAllowed], from main). Debug builds: always
  /// off. Any failure leaves analytics off; it never throws.
  static AnalyticsService start({AnalyticsSettingsRepository? settings}) {
    if (!isAnalyticsSupportedPlatform) return const NoopAnalyticsService();
    final service = FirebaseAnalyticsService(_initialize());
    unawaited(
      _applyPreference(
        service,
        settings ?? AnalyticsSettingsRepository(),
        shouldHold: _holdFromStoredConsent,
      ),
    );
    return service;
  }

  /// UMP's stored values from the last session (MainActivity channel).
  static const _consentStore = MethodChannel(
    'com.lvbook.lv_book/consent_store',
  );

  static Future<bool> _holdFromStoredConsent() async {
    try {
      final stored =
          await _consentStore.invokeMapMethod<String, Object?>('read') ??
          const {};
      return holdCollectionAtStart(
        gdprApplies: stored['gdprApplies'] as String?,
        purposeConsents: stored['purposeConsents'] as String?,
        consentModeValues: stored['consentModeValues'] as String?,
      );
    } catch (_) {
      return true; // Cannot tell: hold (the safe side).
    }
  }

  static Future<FirebaseAnalytics?> _initialize() async {
    try {
      await Firebase.initializeApp().timeout(const Duration(seconds: 10));
      return FirebaseAnalytics.instance;
    } catch (error) {
      debugPrint('Analytics disabled: $error');
      return null;
    }
  }

  static Future<void> _applyPreference(
    FirebaseAnalyticsService service,
    AnalyticsSettingsRepository settings, {
    required Future<bool> Function() shouldHold,
  }) async {
    try {
      // Off until UMP decided when the stored consent requires it (first
      // install / update from 2.6.1, or GDPR without analytics consent;
      // holdCollectionAtStart). Otherwise Firebase keeps its persisted
      // state so its automatic session events are not lost.
      if (await shouldHold()) await service.holdUntilDecided();
      // A failed read leaves the switch undecided: collection stays off.
      final enabled = await settings.readUsageStatsEnabled();
      if (enabled != null) service.setCollectionEnabled(enabled);
    } catch (error) {
      debugPrint('Analytics preference not applied: $error');
    }
  }
}
