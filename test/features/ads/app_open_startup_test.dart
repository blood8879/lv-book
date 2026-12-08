import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/app.dart';
import 'package:lv_book/features/ads/app_open_ad_controller.dart';
import 'package:lv_book/features/ads/app_open_startup.dart';
import 'package:lv_book/features/analytics/analytics_events.dart';

import '../analytics/fake_analytics_service.dart';

class _MemoryStore implements AppOpenAdStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// An ad that stays on screen until [close].
class _FakeAd implements AppOpenAdHandle {
  int shows = 0;
  bool disposed = false;
  Completer<void>? _open;

  @override
  Future<void> show() {
    shows++;
    return (_open = Completer<void>()).future;
  }

  void close() => _open?.complete();

  @override
  void dispose() => disposed = true;
}

class _FakeLoader implements AppOpenAdLoader {
  final Future<AppOpenAdHandle> Function() onLoad;
  int loads = 0;

  _FakeLoader(this.onLoad);

  @override
  Future<AppOpenAdHandle> load() {
    loads++;
    return onLoad();
  }
}

/// Splash + app open ad on a cold start (owner decision 2026-12-08): the
/// ad only over the splash, at most 2 s, never once the app is in use.
void main() {
  late _MemoryStore store;
  late FakeAnalyticsService analytics;
  var isPro = false;
  var hasFieldBook = true;

  setUp(() {
    store = _MemoryStore();
    analytics = FakeAnalyticsService();
    isPro = false;
    hasFieldBook = true;
    // Past the install grace (three earlier launches).
    store.values[AppOpenAdPolicy.launchCountKey] = '3';
  });

  Future<AppOpenStartup> decide(_FakeLoader? loader) =>
      AppOpenStartup.decideWith(
        (canShowNow) => AppOpenAdController(
          policy: AppOpenAdPolicy(store: store),
          loader: loader,
          analytics: analytics,
          isPro: () async => isPro,
          hasFieldBook: () async => hasFieldBook,
          canShowNow: canShowNow,
        ),
      );

  final splash = find.byKey(const ValueKey('app-open-splash'));

  Future<void> pumpApp(WidgetTester tester, AppOpenStartup startup) => tester
      .pumpWidget(ProviderScope(child: LvBookApp(appOpenStartup: startup)));

  group('decide (before runApp)', () {
    test('no splash for Pro, onboarding, install grace, no unit', () async {
      final loader = _FakeLoader(() async => _FakeAd());

      isPro = true;
      expect((await decide(loader)).showsSplash, isFalse);
      isPro = false;

      hasFieldBook = false;
      expect((await decide(loader)).showsSplash, isFalse);
      hasFieldBook = true;

      store.values[AppOpenAdPolicy.launchCountKey] = '0';
      expect((await decide(loader)).showsSplash, isFalse);
      store.values[AppOpenAdPolicy.launchCountKey] = '3';

      expect((await decide(null)).showsSplash, isFalse);
      // Deciding never requests an ad.
      expect(loader.loads, 0);
    });

    test('no splash during the 4 h cooldown', () async {
      await AppOpenAdPolicy(store: store).recordShown();
      expect(
        (await decide(_FakeLoader(() async => _FakeAd()))).showsSplash,
        isFalse,
      );
    });

    test('an allowed launch shows the splash, without loading yet', () async {
      final loader = _FakeLoader(() async => _FakeAd());
      final startup = await decide(loader);
      expect(startup.showsSplash, isTrue);
      expect(startup.splashVisible.value, isTrue);
      expect(loader.loads, 0);
    });

    test(
      'without an initialized ads SDK there is no splash and no request',
      () async {
        // The test process never initializes the Mobile Ads SDK.
        final startup = await AppOpenStartup.decide(analytics: analytics);
        expect(startup.showsSplash, isFalse);
        expect(analytics.events, isEmpty);
      },
    );
  });

  testWidgets('ad ready in time: shown over the splash, splash gone after it', (
    tester,
  ) async {
    final ad = _FakeAd();
    final startup = await decide(
      _FakeLoader(
        () => Future.delayed(const Duration(milliseconds: 500), () => ad),
      ),
    );
    await pumpApp(tester, startup);
    expect(splash, findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    expect(ad.shows, 1);
    expect(splash, findsOneWidget, reason: 'the ad sits over the splash');
    expect(analytics.named(AnalyticsEvents.appOpenAdShown), hasLength(1));

    ad.close();
    await tester.pump();
    await tester.pump();
    expect(splash, findsNothing);
    expect(ad.disposed, isTrue);
  });

  testWidgets('not ready within 2 s: the app opens without an ad', (
    tester,
  ) async {
    final ad = _FakeAd();
    final loader = _FakeLoader(
      () => Future.delayed(const Duration(seconds: 5), () => ad),
    );
    final startup = await decide(loader);
    await pumpApp(tester, startup);
    expect(splash, findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1900));
    expect(splash, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    expect(splash, findsNothing);

    // Arriving late it is dropped, never shown over the app in use.
    await tester.pump(const Duration(seconds: 4));
    expect(ad.shows, 0);
    expect(ad.disposed, isTrue);
    expect(analytics.named(AnalyticsEvents.appOpenAdSkipped).single.params, {
      AnalyticsParams.reason: AnalyticsValues.timeout,
    });
  });

  testWidgets('load failure: splash goes at once, no ad', (tester) async {
    final startup = await decide(
      _FakeLoader(() => Future.error(StateError('no fill'))),
    );
    await pumpApp(tester, startup);
    await tester.pump();
    await tester.pump();
    expect(splash, findsNothing);
    expect(analytics.named(AnalyticsEvents.appOpenAdSkipped).single.params, {
      AnalyticsParams.reason: AnalyticsValues.loadFailed,
    });
  });

  testWidgets('sent to the background while loading: no ad on return', (
    tester,
  ) async {
    final ad = _FakeAd();
    final startup = await decide(
      _FakeLoader(
        () => Future.delayed(const Duration(milliseconds: 800), () => ad),
      ),
    );
    await pumpApp(tester, startup);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 900));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(ad.shows, 0);
    expect(splash, findsNothing);
    expect(analytics.named(AnalyticsEvents.appOpenAdSkipped).single.params, {
      AnalyticsParams.reason: AnalyticsValues.busy,
    });
  });

  testWidgets('warm resume after start-up never shows an app open ad', (
    tester,
  ) async {
    final loader = _FakeLoader(() async => throw StateError('no fill'));
    final startup = await decide(loader);
    await pumpApp(tester, startup);
    await tester.pump();
    await tester.pump();
    expect(splash, findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 3));

    expect(loader.loads, 1, reason: 'only the cold start loaded');
    expect(splash, findsNothing);
    expect(await startup.run(), isFalse, reason: 'runs once');
    expect(loader.loads, 1);
  });

  testWidgets('a launch without an allowed ad has no splash at all', (
    tester,
  ) async {
    isPro = true;
    final loader = _FakeLoader(() async => _FakeAd());
    await pumpApp(tester, await decide(loader));
    expect(splash, findsNothing);
    await tester.pump(const Duration(seconds: 3));
    expect(loader.loads, 0);
  });

  group('show watchdog (Google ad handle)', () {
    testWidgets('an ad that never appears gives up after the show timeout', (
      tester,
    ) async {
      Object? error;
      unawaited(
        waitForAdClosed(
          shown: Completer<void>().future,
          closed: Completer<void>().future,
        ).catchError((Object e) => error = e),
      );
      await tester.pump(const Duration(milliseconds: 2900));
      expect(error, isNull);
      await tester.pump(const Duration(milliseconds: 200));
      expect(error, isA<TimeoutException>());
    });

    testWidgets('an ad that appears in time waits until it is closed', (
      tester,
    ) async {
      final shown = Completer<void>();
      final closed = Completer<void>();
      var done = false;
      unawaited(
        waitForAdClosed(
          shown: shown.future,
          closed: closed.future,
        ).then((_) => done = true),
      );
      await tester.pump(const Duration(seconds: 1));
      shown.complete();
      await tester.pump(const Duration(seconds: 30));
      expect(done, isFalse, reason: 'the user is still watching');
      closed.complete();
      await tester.pump();
      expect(done, isTrue);
    });

    testWidgets('a failed show ends at once with its error', (tester) async {
      final closed = Completer<void>();
      Object? error;
      unawaited(
        waitForAdClosed(
          shown: Completer<void>().future,
          closed: closed.future,
        ).catchError((Object e) => error = e),
      );
      closed.completeError('show failed');
      await tester.pump();
      expect(error, 'show failed');
    });
  });

  testWidgets('a show that throws (watchdog) still removes the splash', (
    tester,
  ) async {
    final ad = _ThrowingAd();
    final startup = await decide(_FakeLoader(() async => ad));
    await pumpApp(tester, startup);
    await tester.pump();
    await tester.pump();
    expect(splash, findsNothing);
    expect(ad.disposed, isTrue);
  });
}

class _ThrowingAd implements AppOpenAdHandle {
  bool disposed = false;

  @override
  Future<void> show() => Future.error(TimeoutException('not shown'));

  @override
  void dispose() => disposed = true;
}
