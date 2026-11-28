import 'dart:async';

import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../analytics/analytics_events.dart';
import '../analytics/analytics_service.dart';

/// A loaded rewarded ad, abstracted so the unlock flow can be unit-tested.
abstract class RewardedAdHandle {
  /// Shows the ad. [onEarned] is called when the user earns the reward; the
  /// future completes once the ad is closed, and throws when it could not be
  /// shown.
  Future<void> show({required void Function() onEarned});

  void dispose();
}

/// Loads one rewarded ad; the future throws when no ad could be loaded.
abstract class RewardedAdLoader {
  Future<RewardedAdHandle> load();
}

/// Why a rewarded attempt did not unlock anything.
enum RewardedFailure {
  /// Load reported an error (no fill, network, ...).
  loadFailed,

  /// The ad did not load within [RewardedUnlockFlow.loadTimeout].
  timeout,

  /// The ad loaded but could not be shown.
  showFailed,

  /// The ad was closed before the reward was earned.
  notEarned,
}

extension RewardedFailureAnalytics on RewardedFailure {
  String get analyticsValue => switch (this) {
    RewardedFailure.loadFailed => AnalyticsValues.loadFailed,
    RewardedFailure.timeout => AnalyticsValues.timeout,
    RewardedFailure.showFailed => AnalyticsValues.showFailed,
    RewardedFailure.notEarned => AnalyticsValues.notEarned,
  };
}

/// One explicit "watch an ad to export once" attempt.
///
/// Load (bounded by [loadTimeout]) → show → the result is `earned` only
/// when the ad reported the reward, at most once per run however often the
/// SDK calls back. Never throws. Logs `rewarded_ad_shown` /
/// `rewarded_ad_earned` / `rewarded_ad_failed` with [feature].
class RewardedUnlockFlow {
  static const defaultLoadTimeout = Duration(seconds: 10);

  final RewardedAdLoader loader;
  final AnalyticsService analytics;

  /// An `AnalyticsValues.feature*` value.
  final String feature;
  final Duration loadTimeout;

  RewardedUnlockFlow({
    required this.loader,
    required this.analytics,
    required this.feature,
    this.loadTimeout = defaultLoadTimeout,
  });

  /// Loads the ad. Kept separate from [show] so the UI can drop its
  /// loading spinner before the full-screen ad appears.
  Future<({RewardedAdHandle? ad, RewardedFailure? failure})> load() async {
    final pending = loader.load();
    try {
      final ad = await pending.timeout(loadTimeout);
      return (ad: ad, failure: null);
    } on TimeoutException {
      // A late ad must never pop up on its own: dispose it when it arrives.
      unawaited(pending.then((ad) => ad.dispose(), onError: (_) {}));
      _logFailed(RewardedFailure.timeout);
      return (ad: null, failure: RewardedFailure.timeout);
    } catch (_) {
      _logFailed(RewardedFailure.loadFailed);
      return (ad: null, failure: RewardedFailure.loadFailed);
    }
  }

  /// Shows a loaded [ad]; null on success (reward earned), otherwise why not.
  Future<RewardedFailure?> show(RewardedAdHandle ad) async {
    var earned = false;
    try {
      _log(AnalyticsEvents.rewardedAdShown);
      await ad.show(
        onEarned: () {
          if (earned) return;
          earned = true;
          _log(AnalyticsEvents.rewardedAdEarned);
        },
      );
    } catch (_) {
      if (!earned) {
        _logFailed(RewardedFailure.showFailed);
        return RewardedFailure.showFailed;
      }
    } finally {
      ad.dispose();
    }
    if (earned) return null;
    _logFailed(RewardedFailure.notEarned);
    return RewardedFailure.notEarned;
  }

  /// [load] then [show]; null when the reward was earned.
  Future<RewardedFailure?> run() async {
    final loaded = await load();
    final ad = loaded.ad;
    if (ad == null) return loaded.failure;
    return show(ad);
  }

  void _log(String event, [Map<String, Object?> extra = const {}]) {
    try {
      analytics.logEvent(event, {AnalyticsParams.feature: feature, ...extra});
    } catch (_) {
      // Analytics must never break the unlock.
    }
  }

  void _logFailed(RewardedFailure failure) => _log(
    AnalyticsEvents.rewardedAdFailed,
    {AnalyticsParams.reason: failure.analyticsValue},
  );
}

/// Exactly-one-use credit granted by an earned reward.
///
/// [grant] sets the credit (it never stacks), [consume] spends it once.
class OneTimeUnlock {
  bool _available = false;

  bool get isAvailable => _available;

  void grant() => _available = true;

  /// True (and the credit is gone) when a credit was available.
  bool consume() {
    if (!_available) return false;
    _available = false;
    return true;
  }
}

/// Google Mobile Ads implementation of [RewardedAdLoader].
class GoogleRewardedAdLoader implements RewardedAdLoader {
  final String adUnitId;

  GoogleRewardedAdLoader(this.adUnitId);

  @override
  Future<RewardedAdHandle> load() {
    final completer = Completer<RewardedAdHandle>();
    RewardedAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => completer.complete(_GoogleRewardedAdHandle(ad)),
        onAdFailedToLoad: (error) => completer.completeError(error.message),
      ),
    );
    return completer.future;
  }
}

class _GoogleRewardedAdHandle implements RewardedAdHandle {
  final RewardedAd _ad;
  bool _disposed = false;

  _GoogleRewardedAdHandle(this._ad);

  @override
  Future<void> show({required void Function() onEarned}) {
    final closed = Completer<void>();
    _ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (_) {
        if (!closed.isCompleted) closed.complete();
      },
      onAdFailedToShowFullScreenContent: (_, error) {
        if (!closed.isCompleted) closed.completeError(error.message);
      },
    );
    _ad.show(onUserEarnedReward: (_, _) => onEarned());
    return closed.future;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ad.dispose();
  }
}
