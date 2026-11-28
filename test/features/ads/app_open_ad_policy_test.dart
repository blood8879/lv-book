import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/ads/app_open_ad_controller.dart';
import 'package:lv_book/features/analytics/analytics_events.dart';

import '../analytics/fake_analytics_service.dart';

class MemoryStore implements AppOpenAdStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class FakeAppOpenAd implements AppOpenAdHandle {
  int shows = 0;
  bool disposed = false;

  @override
  Future<void> show() async => shows++;

  @override
  void dispose() => disposed = true;
}

class FakeAppOpenLoader implements AppOpenAdLoader {
  final Future<AppOpenAdHandle> Function() onLoad;
  int loads = 0;

  FakeAppOpenLoader(this.onLoad);

  @override
  Future<AppOpenAdHandle> load() {
    loads++;
    return onLoad();
  }
}

void main() {
  late MemoryStore store;
  late DateTime now;
  late AppOpenAdPolicy policy;

  setUp(() {
    store = MemoryStore();
    now = DateTime(2026, 11, 29, 9);
    policy = AppOpenAdPolicy(store: store, clock: () => now);
  });

  group('AppOpenAdPolicy', () {
    Future<AppOpenSkipReason?> evaluate({
      int prior = 5,
      bool isPro = false,
      bool hasUnit = true,
      bool hasFieldBook = true,
    }) => policy.evaluate(
      priorLaunches: prior,
      isPro: isPro,
      hasUnit: hasUnit,
      hasFieldBook: hasFieldBook,
    );

    test('launch counter returns the launches before this one', () async {
      expect(await policy.recordLaunch(), 0);
      expect(await policy.recordLaunch(), 1);
      expect(await policy.recordLaunch(), 2);
      expect(store.values[AppOpenAdPolicy.launchCountKey], '3');
    });

    test('needs three earlier launches', () async {
      expect(await evaluate(prior: 0), AppOpenSkipReason.newUser);
      expect(await evaluate(prior: 2), AppOpenSkipReason.newUser);
      expect(await evaluate(prior: 3), isNull);
    });

    test('Pro and missing units never request an ad', () async {
      expect(await evaluate(isPro: true), AppOpenSkipReason.pro);
      expect(await evaluate(hasUnit: false), AppOpenSkipReason.noUnit);
      // Pro wins over everything else.
      expect(
        await evaluate(isPro: true, prior: 0, hasUnit: false),
        AppOpenSkipReason.pro,
      );
    });

    test('never during onboarding (no field book yet)', () async {
      expect(await evaluate(hasFieldBook: false), AppOpenSkipReason.onboarding);
    });

    test('four hour cooldown after an ad', () async {
      await policy.recordShown();
      now = now.add(const Duration(hours: 3, minutes: 59));
      expect(await evaluate(), AppOpenSkipReason.cooldown);
      now = now.add(const Duration(minutes: 1));
      expect(await evaluate(), isNull);
    });
  });

  group('AppOpenAdController', () {
    late FakeAnalyticsService analytics;
    var canShow = true;
    var isPro = false;
    var hasFieldBook = true;

    setUp(() {
      analytics = FakeAnalyticsService();
      canShow = true;
      isPro = false;
      hasFieldBook = true;
      // Three earlier launches already happened.
      store.values[AppOpenAdPolicy.launchCountKey] = '3';
    });

    AppOpenAdController controller(AppOpenAdLoader? loader) =>
        AppOpenAdController(
          policy: policy,
          loader: loader,
          analytics: analytics,
          isPro: () async => isPro,
          hasFieldBook: () async => hasFieldBook,
          canShowNow: () => canShow,
        );

    String? skipReason() =>
        analytics
                .named(AnalyticsEvents.appOpenAdSkipped)
                .singleOrNull
                ?.params[AnalyticsParams.reason]
            as String?;

    test('shows a loaded ad and starts the cooldown', () async {
      final ad = FakeAppOpenAd();
      expect(await controller(FakeAppOpenLoader(() async => ad)).run(), isTrue);
      expect(ad.shows, 1);
      expect(ad.disposed, isTrue);
      expect(analytics.named(AnalyticsEvents.appOpenAdShown), hasLength(1));
      expect(store.values[AppOpenAdPolicy.lastShownAtKey], isNotNull);
      expect(store.values[AppOpenAdPolicy.launchCountKey], '4');

      // The next cold start within four hours is skipped without loading.
      final loader = FakeAppOpenLoader(() async => FakeAppOpenAd());
      expect(await controller(loader).run(), isFalse);
      expect(loader.loads, 0);
      expect(skipReason(), AnalyticsValues.cooldown);
    });

    test('Pro users never load an ad and nothing is logged', () async {
      isPro = true;
      final loader = FakeAppOpenLoader(() async => FakeAppOpenAd());
      expect(await controller(loader).run(), isFalse);
      expect(loader.loads, 0);
      expect(analytics.events, isEmpty);
      // The launch still counts.
      expect(store.values[AppOpenAdPolicy.launchCountKey], '4');
    });

    test('no unit (release without a live id) is a silent no-op', () async {
      expect(await controller(null).run(), isFalse);
      expect(analytics.events, isEmpty);
    });

    test('new users and onboarding are skipped', () async {
      store.values[AppOpenAdPolicy.launchCountKey] = '1';
      final loader = FakeAppOpenLoader(() async => FakeAppOpenAd());
      expect(await controller(loader).run(), isFalse);
      expect(skipReason(), AnalyticsValues.newUser);

      analytics.events.clear();
      store.values[AppOpenAdPolicy.launchCountKey] = '10';
      hasFieldBook = false;
      expect(await controller(loader).run(), isFalse);
      expect(skipReason(), AnalyticsValues.onboarding);
      expect(loader.loads, 0);
    });

    test(
      'an ad slower than the load timeout is dropped, never shown late',
      () async {
        expect(AppOpenAdPolicy.loadTimeout, const Duration(seconds: 3));
        final completer = Completer<AppOpenAdHandle>();
        final shown = await AppOpenAdController(
          policy: policy,
          loader: FakeAppOpenLoader(() => completer.future),
          analytics: analytics,
          isPro: () async => false,
          hasFieldBook: () async => true,
          canShowNow: () => true,
          loadTimeout: const Duration(milliseconds: 20),
        ).run();
        expect(shown, isFalse);
        expect(skipReason(), AnalyticsValues.timeout);

        final late = FakeAppOpenAd();
        completer.complete(late);
        await Future<void>.delayed(Duration.zero);
        expect(late.shows, 0);
        expect(late.disposed, isTrue);
        expect(store.values[AppOpenAdPolicy.lastShownAtKey], isNull);
      },
    );

    test('not shown once the user left the start screen', () async {
      canShow = false;
      final ad = FakeAppOpenAd();
      expect(
        await controller(FakeAppOpenLoader(() async => ad)).run(),
        isFalse,
      );
      expect(ad.shows, 0);
      expect(ad.disposed, isTrue);
      expect(skipReason(), AnalyticsValues.busy);
    });

    test('load failure is skipped', () async {
      expect(
        await controller(
          FakeAppOpenLoader(() async => throw StateError('no fill')),
        ).run(),
        isFalse,
      );
      expect(skipReason(), AnalyticsValues.loadFailed);
    });

    test('Pro restored while loading discards the ad silently', () async {
      final ad = FakeAppOpenAd();
      final loader = FakeAppOpenLoader(() async {
        isPro = true;
        return ad;
      });
      expect(await controller(loader).run(), isFalse);
      expect(ad.shows, 0);
      expect(ad.disposed, isTrue);
      expect(analytics.events, isEmpty);
    });
  });

  test('cold start entry runs at most once per process', () async {
    // Exercised through the static guard: a second call returns at once
    // without touching storage or ads (resume never re-enters it).
    final analytics = FakeAnalyticsService();
    AppOpenAdController.debugMarkColdStartRan();
    await AppOpenAdController.runOnColdStart(
      analytics: analytics,
      navigatorKey: GlobalKey<NavigatorState>(),
    );
    expect(analytics.events, isEmpty);
  });
}
