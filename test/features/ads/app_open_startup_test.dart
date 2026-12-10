import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/app.dart';
import 'package:lv_book/features/ads/ads_gate.dart';
import 'package:lv_book/features/ads/app_open_ad_controller.dart';
import 'package:lv_book/features/ads/app_open_startup.dart';
import 'package:lv_book/features/analytics/analytics_events.dart';

import '../analytics/fake_analytics_service.dart';
import 'fake_ad_consent.dart';

class _MemoryStore implements AppOpenAdStore {
  final values = <String, String>{};

  /// Called on every write (to see what had happened by then).
  void Function(String key)? onWrite;

  /// Slow cooldown writes (a slow device's sqflite write).
  Duration lastShownWriteDelay = Duration.zero;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    onWrite?.call(key);
    if (key == AppOpenAdPolicy.lastShownAtKey &&
        lastShownWriteDelay > Duration.zero) {
      await Future<void>.delayed(lastShownWriteDelay);
    }
    values[key] = value;
  }
}

/// An ad that stays on screen until [close]. With [appears] false it never
/// reports being on screen (SDK without the shown callback) and, like the
/// Google handle's watchdog, gives up after the given show timeout. With
/// [appearAfter] it appears late.
class _FakeAd implements AppOpenAdHandle {
  int shows = 0;
  bool disposed = false;
  bool appears = true;
  Duration? appearAfter;
  Completer<void>? _open;

  /// The show timeout the controller passed.
  Duration? lastShowTimeout;

  /// App lifecycle when show() was called (must be resumed).
  AppLifecycleState? stateAtShow;

  @override
  Future<void> show({void Function()? onShown, Duration? showTimeout}) {
    shows++;
    lastShowTimeout = showTimeout;
    stateAtShow = WidgetsBinding.instance.lifecycleState;
    final open = _open = Completer<void>();
    final shown = Completer<void>();
    final late = appearAfter;
    if (appears && late == null) {
      shown.complete();
      onShown?.call();
    } else if (appears) {
      Timer(late!, () {
        if (shown.isCompleted || open.isCompleted || disposed) return;
        shown.complete();
        onShown?.call();
      });
    }
    return waitForAdClosed(
      shown: shown.future,
      closed: open.future,
      showTimeout: showTimeout ?? appOpenShowTimeout,
    );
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

  Future<AppOpenStartup> decide(
    _FakeLoader? loader, {
    bool sdkReady = true,
    Future<bool> Function()? proCheck,
    AdsGate? adsGate,
  }) async => AppOpenStartup.decideWith(
    (canShowNow) => AppOpenAdController(
      policy: AppOpenAdPolicy(store: store),
      loader: loader,
      analytics: analytics,
      isPro: proCheck ?? () async => isPro,
      hasFieldBook: () async => hasFieldBook,
      canShowNow: canShowNow,
    ),
    adsGate: adsGate ?? (sdkReady ? await readyAdsGate() : AdsGate.disabled()),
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
      await tester.pump(const Duration(milliseconds: 900));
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
      await tester.pump(const Duration(milliseconds: 500));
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

  group('ad consent (AdsGate)', () {
    testWidgets('consent / SDK never ready: no request, splash gone at 2 s', (
      tester,
    ) async {
      final loader = _FakeLoader(() async => _FakeAd());
      final startup = await decide(loader, sdkReady: false);
      expect(startup.showsSplash, isTrue, reason: 'policy allows an ad');
      await pumpApp(tester, startup);
      await tester.pump(const Duration(milliseconds: 1900));
      expect(splash, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      expect(splash, findsNothing);
      expect(loader.loads, 0);
      expect(analytics.named(AnalyticsEvents.appOpenAdSkipped).single.params, {
        AnalyticsParams.reason: AnalyticsValues.adsNotReady,
      });
    });

    testWidgets('consent arriving within the splash: the ad loads after it', (
      tester,
    ) async {
      final consent = FakeAdConsent()..updateGate = Completer<void>();
      final gate = AdsGate(consent: consent, initializeSdk: () async {});
      final ad = _FakeAd();
      final loader = _FakeLoader(() async => ad);
      final startup = await decide(loader, adsGate: gate);
      await pumpApp(tester, startup);
      unawaited(gate.start());
      await tester.pump(const Duration(milliseconds: 500));
      expect(loader.loads, 0, reason: 'no request before consent');

      consent.updateGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(loader.loads, 1);
      expect(ad.shows, 1);
      ad.close();
      await tester.pump();
      expect(splash, findsNothing);
    });

    testWidgets('UMP not allowing requests (no choice yet): no request', (
      tester,
    ) async {
      final gate = AdsGate(
        consent: FakeAdConsent(allowedAfterUpdate: false),
        initializeSdk: () async {},
      );
      final loader = _FakeLoader(() async => _FakeAd());
      final startup = await decide(loader, adsGate: gate);
      await pumpApp(tester, startup);
      unawaited(gate.start());
      await tester.pump(const Duration(seconds: 3));
      expect(loader.loads, 0);
      expect(splash, findsNothing);
    });
  });

  group('cross-check S5 (ads stop while the ad loads)', () {
    testWidgets('allowed from the stored state, then not allowed after the '
        'update: the late ad is dropped, never shown', (tester) async {
      final consent = FakeAdConsent(
        allowedBeforeUpdate: true,
        allowedAfterUpdate: false,
        allowedAfterForm: false,
      )..updateGate = Completer<void>();
      final gate = AdsGate(consent: consent, initializeSdk: () async {});
      unawaited(gate.start());
      await tester.pump();
      expect(gate.ready, isTrue);

      final ad = _FakeAd();
      final startup = await decide(
        _FakeLoader(
          () => Future.delayed(const Duration(milliseconds: 500), () => ad),
        ),
        adsGate: gate,
      );
      await pumpApp(tester, startup);
      await tester.pump(const Duration(milliseconds: 200));
      consent.updateGate!.complete();
      await tester.pump();
      expect(gate.ready, isFalse);

      await tester.pump(const Duration(milliseconds: 400));
      expect(ad.shows, 0);
      expect(ad.disposed, isTrue);
      expect(splash, findsNothing);
    });
  });

  group('cross-check S4 (show called near the deadline)', () {
    testWidgets('after show() the deadline does not remove the splash; the '
        'ad may only take the time left until it', (tester) async {
      final ad = _FakeAd()..appears = false;
      final startup = await decide(
        _FakeLoader(
          () => Future.delayed(const Duration(milliseconds: 1900), () => ad),
        ),
      );
      await pumpApp(tester, startup);
      await tester.pump(const Duration(milliseconds: 1950));
      expect(ad.shows, 1);
      // 2.5 s deadline - 1.9 s already used.
      expect(ad.lastShowTimeout, const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 500)); // 2.45 s
      expect(splash, findsOneWidget, reason: 'show pending: splash stays');
      await tester.pump(const Duration(milliseconds: 100)); // 2.55 s
      expect(splash, findsNothing, reason: 'show given up at the deadline');
      expect(ad.disposed, isTrue);
    });

    testWidgets('an ad that would appear after the deadline is given up '
        'first (never over the app)', (tester) async {
      final ad = _FakeAd()..appearAfter = const Duration(milliseconds: 700);
      final startup = await decide(
        _FakeLoader(
          () => Future.delayed(const Duration(milliseconds: 1900), () => ad),
        ),
      );
      await pumpApp(tester, startup);
      await tester.pump(const Duration(milliseconds: 2550));
      expect(splash, findsNothing);
      await tester.pump(const Duration(milliseconds: 200)); // 2.75 s
      // Given up (and disposed) at the deadline, before it could appear;
      // a late callback no longer touches the splash.
      expect(ad.disposed, isTrue);
      expect(startup.splashVisible.value, isFalse);
    });

    testWidgets('plenty of time left: the watchdog is the usual 1 s', (
      tester,
    ) async {
      final ad = _FakeAd();
      final startup = await decide(_FakeLoader(() async => ad));
      await pumpApp(tester, startup);
      await tester.pump();
      await tester.pump();
      expect(ad.lastShowTimeout, appOpenShowTimeout);
      ad.close();
      await tester.pump();
    });
  });

  group('cross-check S1/S2', () {
    testWidgets('S1: leaving during the Pro check never calls show', (
      tester,
    ) async {
      final ad = _FakeAd();
      final startup = await decide(
        _FakeLoader(() async => ad),
        proCheck: _afterDecide(
          () => Future.delayed(const Duration(milliseconds: 50), () => false),
        ),
      );
      await pumpApp(tester, startup);
      await tester.pump(const Duration(milliseconds: 10));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(milliseconds: 100));

      expect(ad.shows, 0);
      expect(ad.disposed, isTrue);
      expect(analytics.named(AnalyticsEvents.appOpenAdShown), isEmpty);
      expect(analytics.named(AnalyticsEvents.appOpenAdSkipped).single.params, {
        AnalyticsParams.reason: AnalyticsValues.busy,
      });
      expect(store.values[AppOpenAdPolicy.lastShownAtKey], isNull);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    testWidgets('S1: a slow cooldown write cannot let show run in the '
        'background', (tester) async {
      final ad = _FakeAd();
      store.lastShownWriteDelay = const Duration(milliseconds: 50);
      final startup = await decide(_FakeLoader(() async => ad));
      await pumpApp(tester, startup);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 10));
      // Home pressed while the cooldown is being written.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(milliseconds: 100));

      // Never shown from the background (null: lifecycle not reported yet,
      // treated as foreground at start-up).
      expect(ad.shows, 1);
      expect(ad.stateAtShow, anyOf(isNull, AppLifecycleState.resumed));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      ad.close();
      await tester.pump();
    });

    testWidgets('S1: the cooldown write comes after show()', (tester) async {
      final ad = _FakeAd();
      int? showsAtWrite;
      store.onWrite = (key) {
        if (key == AppOpenAdPolicy.lastShownAtKey) showsAtWrite ??= ad.shows;
      };
      final startup = await decide(_FakeLoader(() async => ad));
      await pumpApp(tester, startup);
      await tester.pump();
      await tester.pump();

      expect(ad.shows, 1);
      expect(showsAtWrite, 1);
      ad.close();
      await tester.pump();
    });

    testWidgets('S2: a Pro check that never ends: splash gone at 2.5 s, no '
        'ad', (tester) async {
      final ad = _FakeAd();
      final startup = await decide(
        _FakeLoader(() async => ad),
        proCheck: _afterDecide(() => Completer<bool>().future),
      );
      await pumpApp(tester, startup);
      await tester.pump(const Duration(milliseconds: 2400));
      expect(splash, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      expect(splash, findsNothing);
      expect(ad.shows, 0);
    });

    testWidgets('S2: show without the shown callback: splash gone at 2.5 s', (
      tester,
    ) async {
      final ad = _FakeAd()..appears = false;
      final startup = await decide(
        _FakeLoader(
          () => Future.delayed(const Duration(milliseconds: 1900), () => ad),
        ),
      );
      await pumpApp(tester, startup);
      await tester.pump(const Duration(milliseconds: 2000));
      expect(ad.shows, 1);
      expect(splash, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      expect(splash, findsNothing);
    });

    testWidgets('S2: ad shown but no dismiss: splash gone when the app '
        'resumes', (tester) async {
      final ad = _FakeAd();
      final startup = await decide(_FakeLoader(() async => ad));
      await pumpApp(tester, startup);
      await tester.pump();
      expect(ad.shows, 1);
      // The ad activity covers the app...
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(const Duration(seconds: 10));
      expect(splash, findsOneWidget, reason: 'under the ad, past 2.5 s');
      // ...and is gone (no dismiss callback ever arrives).
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(splash, findsNothing);
    });
  });
}

/// The Pro check before runApp ([AppOpenAdController.decide]) answers at
/// once (not Pro); later checks (just before show) use [later].
Future<bool> Function() _afterDecide(Future<bool> Function() later) {
  var calls = 0;
  return () => calls++ == 0 ? Future.value(false) : later();
}

class _ThrowingAd implements AppOpenAdHandle {
  bool disposed = false;

  @override
  Future<void> show({void Function()? onShown, Duration? showTimeout}) =>
      Future.error(TimeoutException('not shown'));

  @override
  void dispose() => disposed = true;
}
