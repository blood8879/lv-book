/// Cold-start app open ad, only over a short start splash (owner decision
/// 2026-12-08).
///
/// AdMob shows app open ads over a loading screen. On a cold start that may
/// show one, a splash covers the app for at most [kAppOpenSplashMax]; if the
/// ad is ready in that time it is shown over the splash, otherwise the app
/// opens without an ad. Once the splash is gone (the app is in use) and on
/// warm resumes there is never an app open ad. Launches that cannot show one
/// (Pro, onboarding, the first launches after install, cooldown, no unit, ads
/// SDK not initialized) get no splash either, so start-up is not slowed.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../analytics/analytics_service.dart';
import 'ad_manager.dart';
import 'ad_settings_repository.dart';
import 'app_open_ad_controller.dart';

/// The splash's maximum time; also the ad load timeout.
const Duration kAppOpenSplashMax = AppOpenAdPolicy.loadTimeout;

/// Upper bound for the pre-`runApp` decision (a few local DB reads). If it
/// takes longer the launch simply has no splash.
const Duration kAppOpenDecisionMax = Duration(milliseconds: 800);

class AppOpenStartup {
  /// Null when this launch shows no splash and no app open ad.
  final AppOpenAdController? _controller;

  /// Whether the splash currently covers the app. Starts true when
  /// [showsSplash]; set to false once the ad is closed or skipped.
  final ValueNotifier<bool> splashVisible;

  AppOpenStartup._(this._controller)
    : splashVisible = ValueNotifier(_controller != null);

  /// No splash, no app open ad (tests, other platforms, skipped launches).
  factory AppOpenStartup.none() => AppOpenStartup._(null);

  bool get showsSplash => _controller != null;

  static bool _decidedThisProcess = false;

  /// Decides, before `runApp`, whether this cold start shows the splash:
  /// counts the launch and applies [AppOpenAdPolicy] (logged as
  /// `app_open_ad_skipped` when an ad is not allowed). At most once per
  /// process; never throws and never requests an ad.
  static Future<AppOpenStartup> decide({
    required AnalyticsService analytics,
  }) async {
    if (_decidedThisProcess) return AppOpenStartup.none();
    _decidedThisProcess = true;
    // No ad request before the Mobile Ads SDK is initialized (this app has
    // no consent form; a future UMP flow would gate here too).
    if (!AdManager.supportsMobileAds || !AdManager.isInitialized) {
      return AppOpenStartup.none();
    }
    final unitId = AdManager.appOpenId;
    return decideWith(
      (canShowNow) => AppOpenAdController(
        policy: AppOpenAdPolicy(store: AppSettingsAppOpenAdStore()),
        loader: unitId == null ? null : GoogleAppOpenAdLoader(unitId),
        analytics: analytics,
        isPro: () => AdSettingsRepository().areAdsRemoved(),
        hasFieldBook: AppOpenAdController.anyFieldBook,
        canShowNow: canShowNow,
      ),
    );
  }

  /// [decide] with the controller built by [build] (tests); [build] gets
  /// the startup's [canShowNow].
  @visibleForTesting
  static Future<AppOpenStartup> decideWith(
    AppOpenAdController Function(bool Function() canShowNow) build,
  ) async {
    try {
      late final AppOpenStartup startup;
      final controller = build(() => startup.canShowNow());
      final skip = await controller.decide().timeout(kAppOpenDecisionMax);
      if (skip != null) return AppOpenStartup.none();
      return startup = AppOpenStartup._(controller);
    } catch (_) {
      return AppOpenStartup.none();
    }
  }

  /// The ad may still be shown: the splash covers the app and the app is
  /// in the foreground.
  bool canShowNow() {
    if (!splashVisible.value) return false;
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  bool _ran = false;

  /// Loads the ad (at most [kAppOpenSplashMax]) and shows it over the
  /// splash, then removes the splash. Returns whether an ad was shown.
  /// Runs once; never throws.
  Future<bool> run() async {
    final controller = _controller;
    if (controller == null || _ran) return false;
    _ran = true;
    try {
      return await controller.loadAndShow();
    } catch (_) {
      return false;
    } finally {
      splashVisible.value = false;
    }
  }
}
