import 'package:flutter/foundation.dart';

/// App-facing analytics API (see `analytics_events.dart` for the catalogue).
///
/// Every method is fire-and-forget and never throws: analytics must not be
/// able to break or slow down a UI flow. Production uses
/// `FirebaseAnalyticsService` on Android; tests and other platforms get
/// [NoopAnalyticsService].
abstract class AnalyticsService {
  /// Logs [name] with [params]. Values must be bool, num or one of the fixed
  /// strings in `AnalyticsValues`; anything else is dropped.
  void logEvent(String name, [Map<String, Object?> params = const {}]);

  /// Logs a `screen_view` for [screenName] (an `AnalyticsScreens` name).
  void logScreenView(String screenName);

  /// Turns collection on or off (the user's "Share usage statistics" switch).
  /// Debug builds stay off regardless. Collection also needs
  /// [setConsentAllowed].
  void setCollectionEnabled(bool enabled);

  /// UMP's analytics decision (owner decision 2026-12-08: EEA / UK / CH only
  /// with consent). Collection runs only when this and the switch allow it.
  void setConsentAllowed(bool allowed);

  /// Sets a user property such as `is_pro`; null clears it.
  void setUserProperty(String name, String? value);

  /// Logs the GA4 `purchase` ecommerce event for one in-app product.
  /// [currency] is the store's ISO 4217 code, [value] the store price,
  /// [itemId] the product ID and [transactionId] the store order ID (GA4
  /// de-duplicates on it). Invalid input is dropped (see
  /// [isValidPurchaseEvent]).
  void logPurchase({
    required String currency,
    required double value,
    required String itemId,
    String? transactionId,
  });
}

/// Whether a `purchase` event carries only store data: a 3-letter currency
/// code, a finite non-negative value and a product ID made of lowercase
/// letters, digits, `_` or `.`.
bool isValidPurchaseEvent({
  required String currency,
  required double value,
  required String itemId,
}) =>
    RegExp(r'^[A-Z]{3}$').hasMatch(currency) &&
    value.isFinite &&
    value >= 0 &&
    RegExp(r'^[a-z0-9_.]{1,100}$').hasMatch(itemId);

/// Analytics is wired up on Android only (there is no iOS Firebase config).
bool get isAnalyticsSupportedPlatform =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Does nothing. Default for tests, iOS and builds without Firebase config.
class NoopAnalyticsService implements AnalyticsService {
  const NoopAnalyticsService();

  @override
  void logEvent(String name, [Map<String, Object?> params = const {}]) {}

  @override
  void logScreenView(String screenName) {}

  @override
  void setCollectionEnabled(bool enabled) {}

  @override
  void setConsentAllowed(bool allowed) {}

  @override
  void setUserProperty(String name, String? value) {}

  @override
  void logPurchase({
    required String currency,
    required double value,
    required String itemId,
    String? transactionId,
  }) {}
}
