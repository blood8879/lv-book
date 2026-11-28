import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/ads/ad_manager.dart';
import 'package:lv_book/features/ads/rewarded_unlock.dart';
import 'package:lv_book/features/analytics/analytics_events.dart';

import '../analytics/fake_analytics_service.dart';

class FakeAd implements RewardedAdHandle {
  /// How many times the SDK reports the reward (0 = closed early).
  final int rewards;
  final bool failToShow;
  int shows = 0;
  bool disposed = false;

  FakeAd({this.rewards = 1, this.failToShow = false});

  @override
  Future<void> show({required void Function() onEarned}) async {
    shows++;
    if (failToShow) throw StateError('cannot show');
    for (var i = 0; i < rewards; i++) {
      onEarned();
    }
  }

  @override
  void dispose() => disposed = true;
}

class FakeLoader implements RewardedAdLoader {
  final Future<RewardedAdHandle> Function() onLoad;
  int loads = 0;

  FakeLoader(this.onLoad);

  @override
  Future<RewardedAdHandle> load() {
    loads++;
    return onLoad();
  }
}

void main() {
  late FakeAnalyticsService analytics;

  setUp(() => analytics = FakeAnalyticsService());

  RewardedUnlockFlow flow(RewardedAdLoader loader) => RewardedUnlockFlow(
    loader: loader,
    analytics: analytics,
    feature: AnalyticsValues.profilePdf,
  );

  List<String> names() => [for (final e in analytics.events) e.name];

  group('RewardedUnlockFlow', () {
    test('earned once even when the SDK reports the reward twice', () async {
      final ad = FakeAd(rewards: 2);
      final failure = await flow(FakeLoader(() async => ad)).run();
      expect(failure, isNull);
      expect(ad.shows, 1);
      expect(ad.disposed, isTrue);
      expect(names(), [
        AnalyticsEvents.rewardedAdShown,
        AnalyticsEvents.rewardedAdEarned,
      ]);
      expect(
        analytics.events.every(
          (e) =>
              e.params[AnalyticsParams.feature] == AnalyticsValues.profilePdf,
        ),
        isTrue,
      );
    });

    test('closing the ad early earns nothing', () async {
      final ad = FakeAd(rewards: 0);
      final failure = await flow(FakeLoader(() async => ad)).run();
      expect(failure, RewardedFailure.notEarned);
      expect(ad.disposed, isTrue);
      final failed = analytics.named(AnalyticsEvents.rewardedAdFailed).single;
      expect(failed.params[AnalyticsParams.reason], AnalyticsValues.notEarned);
    });

    test('load errors and show errors are reported', () async {
      expect(
        await flow(FakeLoader(() async => throw StateError('no fill'))).run(),
        RewardedFailure.loadFailed,
      );
      final ad = FakeAd(failToShow: true);
      expect(
        await flow(FakeLoader(() async => ad)).run(),
        RewardedFailure.showFailed,
      );
      expect(ad.disposed, isTrue);
      expect(
        analytics
            .named(AnalyticsEvents.rewardedAdFailed)
            .map((e) => e.params[AnalyticsParams.reason]),
        [AnalyticsValues.loadFailed, AnalyticsValues.showFailed],
      );
      expect(analytics.named(AnalyticsEvents.rewardedAdEarned), isEmpty);
    });

    test(
      'a slow load times out and the late ad is disposed, never shown',
      () async {
        expect(
          RewardedUnlockFlow.defaultLoadTimeout,
          const Duration(seconds: 10),
        );
        final completer = Completer<RewardedAdHandle>();
        final ad = FakeAd();
        final failure = await RewardedUnlockFlow(
          loader: FakeLoader(() => completer.future),
          analytics: analytics,
          feature: AnalyticsValues.profilePdf,
          loadTimeout: const Duration(milliseconds: 20),
        ).run();
        expect(failure, RewardedFailure.timeout);

        completer.complete(ad);
        await Future<void>.delayed(Duration.zero);
        expect(ad.shows, 0);
        expect(ad.disposed, isTrue);
        expect(
          analytics
              .named(AnalyticsEvents.rewardedAdFailed)
              .single
              .params[AnalyticsParams.reason],
          AnalyticsValues.timeout,
        );
      },
    );
  });

  group('OneTimeUnlock', () {
    test('a grant is spent exactly once and never stacks', () {
      final unlock = OneTimeUnlock();
      expect(unlock.consume(), isFalse);
      unlock
        ..grant()
        ..grant();
      expect(unlock.isAvailable, isTrue);
      expect(unlock.consume(), isTrue);
      expect(unlock.consume(), isFalse);
      expect(unlock.isAvailable, isFalse);
    });
  });

  group('unit ids', () {
    String? resolve({
      required bool isDebug,
      bool isIOS = false,
      String live = '',
    }) => AdManager.resolveOptionalUnitId(
      isIOS: isIOS,
      isDebug: isDebug,
      androidLiveId: live,
      iosLiveId: '',
      androidTestId: 'ca-app-pub-3940256099942544/5224354917',
      iosTestId: 'ca-app-pub-3940256099942544/1712485313',
    );

    test('debug always uses Google test units, even with a live id', () {
      expect(
        resolve(isDebug: true, live: 'ca-app-pub-7612314432840835/1'),
        'ca-app-pub-3940256099942544/5224354917',
      );
      expect(
        resolve(isDebug: true, isIOS: true),
        'ca-app-pub-3940256099942544/1712485313',
      );
    });

    test('release without a live unit hides the format', () {
      expect(resolve(isDebug: false), isNull);
      expect(resolve(isDebug: false, isIOS: true), isNull);
      expect(
        resolve(isDebug: false, live: 'ca-app-pub-7612314432840835/1'),
        'ca-app-pub-7612314432840835/1',
      );
    });

    test('debug test run gets test units for rewarded and app open', () {
      // flutter test runs in debug mode.
      expect(AdManager.rewardedId, startsWith('ca-app-pub-3940256099942544/'));
      expect(AdManager.appOpenId, startsWith('ca-app-pub-3940256099942544/'));
    });
  });
}
