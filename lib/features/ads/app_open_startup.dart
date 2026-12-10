/// Cold-start app open ad, only over a short start splash (owner decision
/// 2026-12-08).
///
/// AdMob shows app open ads over a loading screen. On a cold start that may
/// show one, a splash covers the app for at most [kAppOpenSplashMax]; if the
/// ad is ready in that time it is shown over the splash, otherwise the app
/// opens without an ad. Once the splash is gone (the app is in use) and on
/// warm resumes there is never an app open ad. Launches that cannot show one
/// (Pro, onboarding, the first launches after install, cooldown, no unit)
/// get no splash either, so start-up is not slowed. Nothing is requested
/// before [AdsGate] is ready (UMP consent allows ads and the Mobile Ads SDK
/// is initialized); if it is not ready within the splash, no ad.
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';

import '../analytics/analytics_service.dart';
import 'ad_manager.dart';
import 'ad_settings_repository.dart';
import 'ads_gate.dart';
import 'app_open_ad_controller.dart';

/// The splash's maximum time; also the ad load timeout.
const Duration kAppOpenSplashMax = AppOpenAdPolicy.loadTimeout;

/// Upper bound for everything before the ad is on screen (load, Pro check,
/// show until `onAdShowedFullScreenContent`): past it the splash goes and
/// the ad, if it still arrives, is not shown over the app.
const Duration kAppOpenPreShowMax = Duration(milliseconds: 2500);

/// Upper bound for the pre-`runApp` decision (a few local DB reads). If it
/// takes longer the launch simply has no splash.
const Duration kAppOpenDecisionMax = Duration(milliseconds: 800);

class AppOpenStartup {
  /// Null when this launch shows no splash and no app open ad.
  final AppOpenAdController? _controller;

  /// Ad requests wait for it ([AdsGate.ready]).
  final AdsGate _adsGate;

  /// Whether the splash currently covers the app. Starts true when
  /// [showsSplash]; set to false once the ad is closed or skipped.
  final ValueNotifier<bool> splashVisible;

  AppOpenStartup._(this._controller, this._adsGate)
    : splashVisible = ValueNotifier(_controller != null);

  /// No splash, no app open ad (tests, other platforms, skipped launches).
  factory AppOpenStartup.none() => AppOpenStartup._(null, AdsGate.disabled());

  bool get showsSplash => _controller != null;

  static bool _decidedThisProcess = false;

  /// Decides, before `runApp`, whether this cold start shows the splash:
  /// counts the launch and applies [AppOpenAdPolicy] (logged as
  /// `app_open_ad_skipped` when an ad is not allowed). At most once per
  /// process; never throws and never requests an ad.
  static Future<AppOpenStartup> decide({
    required AnalyticsService analytics,
    required AdsGate adsGate,
  }) async {
    if (_decidedThisProcess) return AppOpenStartup.none();
    _decidedThisProcess = true;
    if (!AdManager.supportsMobileAds) return AppOpenStartup.none();
    final unitId = AdManager.appOpenId;
    return decideWith(
      adsGate: adsGate,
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
    AppOpenAdController Function(bool Function() canShowNow) build, {
    required AdsGate adsGate,
  }) async {
    // Only local policy state is read here: the ad itself is requested in
    // [run], and only once [adsGate] is ready (consent + SDK).
    try {
      late final AppOpenStartup startup;
      final controller = build(() => startup.canShowNow());
      final skip = await controller.decide().timeout(kAppOpenDecisionMax);
      if (skip != null) return AppOpenStartup.none();
      return startup = AppOpenStartup._(controller, adsGate);
    } catch (_) {
      return AppOpenStartup.none();
    }
  }

  /// The ad may still be shown: the splash covers the app and the app is
  /// in the foreground.
  bool canShowNow() {
    if (!splashVisible.value) return false;
    // Ads may have stopped meanwhile (UMP no longer allows them after the
    // consent update): a late ad is then dropped, never shown.
    if (!_adsGate.ready) return false;
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  bool _ran = false;
  bool _adOnScreen = false;
  bool _showCalled = false;
  Stopwatch? _clock;
  Timer? _preShowDeadline;
  AppLifecycleListener? _resumeListener;

  /// Waits for [AdsGate.ready], loads the ad and shows it over the splash
  /// (all within [kAppOpenSplashMax]), then removes the splash. Returns
  /// whether an ad was shown. Runs once; never throws.
  ///
  /// The splash never outlives the ad: it goes when the ad was not shown
  /// within [kAppOpenPreShowMax], when the ad closes, and when the app comes
  /// back to the foreground after the ad was on screen (in case the SDK never
  /// reports the dismissal). Once show() was called the deadline no longer
  /// removes the splash (the ad would then appear over the app); instead
  /// show() may only wait for the ad to appear until the deadline (at most
  /// [appOpenShowTimeout]), then it is given up and the splash goes.
  Future<bool> run() async {
    final controller = _controller;
    if (controller == null || _ran) return false;
    _ran = true;
    // package:clock: real time in the app, fake time in widget tests.
    _clock = clock.stopwatch()..start();
    _preShowDeadline = Timer(kAppOpenPreShowMax, () {
      if (!_adOnScreen && !_showCalled) _hideSplash();
    });
    try {
      // No request before ad consent (UMP) allows ads and the SDK is ready.
      if (!await _adsGate.waitUntilReady(kAppOpenSplashMax)) {
        return controller.skip(AppOpenSkipReason.adsNotReady);
      }
      final left = kAppOpenSplashMax - (_clock?.elapsed ?? Duration.zero);
      if (left <= Duration.zero) {
        return controller.skip(AppOpenSkipReason.timeout);
      }
      if (!canShowNow()) return controller.skip(AppOpenSkipReason.busy);
      return await controller.loadAndShow(
        timeout: left,
        onShown: _onAdShown,
        showTimeout: _showTimeoutNow,
      );
    } catch (_) {
      return false;
    } finally {
      _hideSplash();
    }
  }

  /// Called right before show(): from now on the deadline leaves the
  /// splash alone, and the ad may take only the time left until it.
  Duration _showTimeoutNow() {
    _showCalled = true;
    final left = kAppOpenPreShowMax - (_clock?.elapsed ?? Duration.zero);
    if (left <= Duration.zero) return const Duration(milliseconds: 1);
    return left < appOpenShowTimeout ? left : appOpenShowTimeout;
  }

  void _onAdShown() {
    // A callback after the show was given up (splash already gone) changes
    // nothing here.
    if (!splashVisible.value) return;
    _adOnScreen = true;
    _preShowDeadline?.cancel();
    // The ad is a separate activity; when it is gone the app resumes.
    _resumeListener ??= AppLifecycleListener(onResume: _hideSplash);
  }

  void _hideSplash() {
    _preShowDeadline?.cancel();
    _resumeListener?.dispose();
    _resumeListener = null;
    splashVisible.value = false;
  }
}
