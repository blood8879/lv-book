import 'dart:async';

import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/database/database_helper.dart';
import '../analytics/analytics_events.dart';
import '../analytics/analytics_service.dart';

/// Why the app open ad is not shown on this launch.
enum AppOpenSkipReason {
  /// Pro (ads removed): never request an ad. Not logged.
  pro,

  /// No unit for this build (release without a live unit) or the platform
  /// has no ads. Not logged.
  noUnit,

  /// Fewer than [AppOpenAdPolicy.minPriorLaunches] earlier launches.
  newUser,

  /// No field book yet: the user is still onboarding / creating the first
  /// field book.
  onboarding,

  /// Less than [AppOpenAdPolicy.cooldown] since the last app open ad.
  cooldown,

  /// The ad did not load within [AppOpenAdPolicy.loadTimeout].
  timeout,

  /// The ad failed to load or to show.
  loadFailed,

  /// The user already left the start screen or the app is not in the
  /// foreground when the ad is ready.
  busy,

  /// Ad consent (UMP) / the Mobile Ads SDK was not ready within the splash:
  /// no ad was requested.
  adsNotReady,
}

extension AppOpenSkipReasonAnalytics on AppOpenSkipReason {
  /// `app_open_ad_skipped.reason`, or null when the skip is not logged.
  String? get analyticsValue => switch (this) {
    AppOpenSkipReason.pro || AppOpenSkipReason.noUnit => null,
    AppOpenSkipReason.newUser => AnalyticsValues.newUser,
    AppOpenSkipReason.onboarding => AnalyticsValues.onboarding,
    AppOpenSkipReason.cooldown => AnalyticsValues.cooldown,
    AppOpenSkipReason.timeout => AnalyticsValues.timeout,
    AppOpenSkipReason.loadFailed => AnalyticsValues.loadFailed,
    AppOpenSkipReason.busy => AnalyticsValues.busy,
    AppOpenSkipReason.adsNotReady => AnalyticsValues.adsNotReady,
  };
}

/// Key/value persistence for [AppOpenAdPolicy] (`app_settings` in the app,
/// a map in tests).
abstract class AppOpenAdStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

/// Conservative app open ad rules (pure; unit-tested with a fake clock):
///
/// - cold start only, over the short start splash ([AppOpenStartup]): never
///   on a warm resume (share sheet, purchase dialog, file picker) and never
///   while the app is in use;
/// - never for Pro, never without a unit for this build;
/// - only after [minPriorLaunches] earlier launches and when at least one
///   field book exists (never over onboarding / first field book creation);
/// - at most one per [cooldown];
/// - the ad must load within [loadTimeout] (the splash's maximum) or the
///   launch goes on without an ad.
class AppOpenAdPolicy {
  static const launchCountKey = 'app_launch_count';
  static const lastShownAtKey = 'app_open_ad_last_shown_at';

  static const minPriorLaunches = 3;
  static const cooldown = Duration(hours: 4);
  static const loadTimeout = Duration(seconds: 2);

  final AppOpenAdStore store;
  final DateTime Function() clock;

  AppOpenAdPolicy({required this.store, DateTime Function()? clock})
    : clock = clock ?? DateTime.now;

  /// Counts this launch and returns how many launches came before it.
  /// Call exactly once per cold start (Pro launches count too).
  Future<int> recordLaunch() async {
    final prior = await _readInt(launchCountKey);
    await store.write(launchCountKey, '${prior + 1}');
    return prior;
  }

  /// Null when an ad may be requested for this launch, otherwise why not.
  Future<AppOpenSkipReason?> evaluate({
    required int priorLaunches,
    required bool isPro,
    required bool hasUnit,
    required bool hasFieldBook,
  }) async {
    if (isPro) return AppOpenSkipReason.pro;
    if (!hasUnit) return AppOpenSkipReason.noUnit;
    if (priorLaunches < minPriorLaunches) return AppOpenSkipReason.newUser;
    if (!hasFieldBook) return AppOpenSkipReason.onboarding;
    final lastShown = DateTime.tryParse(await store.read(lastShownAtKey) ?? '');
    if (lastShown != null && clock().difference(lastShown) < cooldown) {
      return AppOpenSkipReason.cooldown;
    }
    return null;
  }

  /// Starts the [cooldown].
  Future<void> recordShown() =>
      store.write(lastShownAtKey, clock().toIso8601String());

  Future<int> _readInt(String key) async =>
      int.tryParse(await store.read(key) ?? '') ?? 0;
}

/// A loaded app open ad (abstracted for tests).
abstract class AppOpenAdHandle {
  /// Shows the ad; completes when it is closed, throws if it can't show.
  /// [onShown] runs when the ad is actually on screen; if that does not
  /// happen within [showTimeout] the show is given up (throws).
  Future<void> show({void Function()? onShown, Duration? showTimeout});
  void dispose();
}

abstract class AppOpenAdLoader {
  /// Throws when no ad could be loaded.
  Future<AppOpenAdHandle> load();
}

/// The cold-start app open ad: [decide] (before `runApp`, counts the launch
/// and applies [AppOpenAdPolicy]) and [loadAndShow] (over the splash).
///
/// Never throws. The ad is shown only if it is ready within
/// [AppOpenAdPolicy.loadTimeout] while [canShowNow] (the splash still covers
/// the screen and the app is in the foreground).
class AppOpenAdController {
  final AppOpenAdPolicy policy;
  final AppOpenAdLoader? loader;
  final AnalyticsService analytics;
  final Future<bool> Function() isPro;
  final Future<bool> Function() hasFieldBook;

  /// Whether showing now is still appropriate (splash up, foreground).
  final bool Function() canShowNow;

  /// [AppOpenAdPolicy.loadTimeout]; shorter in tests.
  final Duration loadTimeout;

  AppOpenAdController({
    required this.policy,
    required this.loader,
    required this.analytics,
    required this.isPro,
    required this.hasFieldBook,
    required this.canShowNow,
    this.loadTimeout = AppOpenAdPolicy.loadTimeout,
  });

  /// One cold start: [decide], then [loadAndShow]. Returns whether an ad
  /// was shown.
  Future<bool> run() async {
    if (await decide() != null) return false;
    return loadAndShow();
  }

  /// Counts this launch and applies [AppOpenAdPolicy]: null when an ad may
  /// be requested (the splash goes up), otherwise why not (logged). Call
  /// once per cold start. Never requests an ad.
  Future<AppOpenSkipReason?> decide() async {
    try {
      final prior = await policy.recordLaunch();
      final skip = await policy.evaluate(
        priorLaunches: prior,
        isPro: await isPro(),
        hasUnit: loader != null,
        hasFieldBook: await hasFieldBook(),
      );
      if (skip != null) _skipped(skip);
      return skip;
    } catch (_) {
      return AppOpenSkipReason.loadFailed;
    }
  }

  /// Loads the ad (at most [timeout], default [loadTimeout]) and shows it
  /// if [canShowNow]. Completes when the ad is closed (or skipped). Only
  /// after [decide] returned null and once ads may be requested.
  ///
  /// [showTimeout] is asked right before show() (the time the ad may take to
  /// appear); null uses [appOpenShowTimeout].
  Future<bool> loadAndShow({
    Duration? timeout,
    void Function()? onShown,
    Duration Function()? showTimeout,
  }) async {
    final loader = this.loader;
    if (loader == null) return false;
    try {
      final pending = loader.load();
      final AppOpenAdHandle ad;
      try {
        ad = await pending.timeout(timeout ?? loadTimeout);
      } on TimeoutException {
        // Never show late over content: drop the ad whenever it arrives.
        unawaited(pending.then((ad) => ad.dispose(), onError: (_) {}));
        return _skipped(AppOpenSkipReason.timeout);
      } catch (_) {
        return _skipped(AppOpenSkipReason.loadFailed);
      }

      // Pro may have been restored meanwhile; the user may have moved on.
      if (await isPro()) {
        ad.dispose();
        return _skipped(AppOpenSkipReason.pro);
      }
      // Checked right before show, after the last await (the isPro read):
      // nothing awaits between this check and show() (the cooldown write
      // comes after it).
      if (!canShowNow()) {
        ad.dispose();
        return _skipped(AppOpenSkipReason.busy);
      }
      final closed = ad.show(
        onShown: onShown,
        showTimeout: showTimeout?.call(),
      );
      _log(AnalyticsEvents.appOpenAdShown);
      // The cooldown starts once show() was called (not awaited before it).
      unawaited(policy.recordShown().catchError((Object _) {}));
      try {
        await closed;
      } catch (_) {
        // Already counted as shown for the cooldown; nothing else to do.
      } finally {
        ad.dispose();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Logs that this launch's ad was skipped for [reason] (the caller did not
  /// load it). Returns false.
  bool skip(AppOpenSkipReason reason) => _skipped(reason);

  bool _skipped(AppOpenSkipReason reason) {
    final value = reason.analyticsValue;
    if (value != null) {
      _log(AnalyticsEvents.appOpenAdSkipped, {AnalyticsParams.reason: value});
    }
    return false;
  }

  void _log(String event, [Map<String, Object?> params = const {}]) {
    try {
      analytics.logEvent(event, params);
    } catch (_) {}
  }

  /// Whether at least one field book exists (onboarding is done).
  static Future<bool> anyFieldBook() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery('SELECT 1 FROM field_books LIMIT 1');
    return rows.isNotEmpty;
  }
}

/// [AppOpenAdStore] on the shared `app_settings` table.
class AppSettingsAppOpenAdStore implements AppOpenAdStore {
  @override
  Future<String?> read(String key) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  @override
  Future<void> write(String key, String value) async {
    final db = await DatabaseHelper.instance.database;
    await db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

/// Google Mobile Ads implementation of [AppOpenAdLoader].
class GoogleAppOpenAdLoader implements AppOpenAdLoader {
  final String adUnitId;

  GoogleAppOpenAdLoader(this.adUnitId);

  @override
  Future<AppOpenAdHandle> load() {
    final completer = Completer<AppOpenAdHandle>();
    AppOpenAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) => completer.complete(_GoogleAppOpenAdHandle(ad)),
        onAdFailedToLoad: (error) => completer.completeError(error.message),
      ),
    );
    return completer.future;
  }
}

/// How long a shown ad may take to actually appear
/// (`onAdShowedFullScreenContent`) before the start-up gives up on it, so
/// the splash never stays up waiting for an ad that will not come.
const Duration appOpenShowTimeout = Duration(seconds: 1);

/// Completes when the ad is closed. Throws [TimeoutException] when it did
/// not appear within [showTimeout] (or the error of a failed show).
Future<void> waitForAdClosed({
  required Future<void> shown,
  required Future<void> closed,
  Duration showTimeout = appOpenShowTimeout,
}) async {
  // A failed show completes both with an error; read [closed] so its error
  // is never unhandled when [shown] wins.
  unawaited(closed.catchError((_) {}));
  await Future.any([shown, closed]).timeout(showTimeout);
  await closed;
}

class _GoogleAppOpenAdHandle implements AppOpenAdHandle {
  final AppOpenAd _ad;
  bool _disposed = false;

  _GoogleAppOpenAdHandle(this._ad);

  @override
  Future<void> show({void Function()? onShown, Duration? showTimeout}) {
    final shown = Completer<void>();
    final closed = Completer<void>();
    _ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        if (!shown.isCompleted) {
          shown.complete();
          onShown?.call();
        }
      },
      onAdDismissedFullScreenContent: (_) {
        if (!closed.isCompleted) closed.complete();
      },
      onAdFailedToShowFullScreenContent: (_, error) {
        if (!closed.isCompleted) closed.completeError(error.message);
      },
    );
    _ad.show();
    return waitForAdClosed(
      shown: shown.future,
      closed: closed.future,
      showTimeout: showTimeout ?? appOpenShowTimeout,
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ad.dispose();
  }
}
