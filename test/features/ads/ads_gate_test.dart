import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/ads/ad_providers.dart';
import 'package:lv_book/features/ads/ads_gate.dart';
import 'package:lv_book/shared/widgets/banner_ad_widget.dart';
import 'package:lv_book/shared/widgets/native_ad_card.dart';

import 'fake_ad_consent.dart';

/// UMP consent gates every ad request: the Mobile Ads SDK is initialized
/// and ads are requested only after UMP allows it (owner decision
/// 2026-12-08).
void main() {
  late List<String> calls;
  var initFails = false;

  setUp(() {
    initFails = false;
  });

  AdsGate gate(FakeAdConsent c) {
    calls = c.calls;
    return AdsGate(
      consent: c,
      initializeSdk: () async {
        calls.add('init');
        if (initFails) throw StateError('init failed');
      },
    );
  }

  group('Google order', () {
    test('consent already allows ads after the update: initialize at once, '
        'before the form', () async {
      final g = gate(FakeAdConsent());
      await g.start();

      expect(calls.take(3), ['update', 'canRequestAds', 'init']);
      expect(calls, containsAllInOrder(['init', 'form']));
      expect(calls.where((c) => c == 'init'), hasLength(1));
      expect(g.ready, isTrue);
    });

    test('consent given in the form: initialize only after it', () async {
      final g = gate(
        FakeAdConsent(allowedAfterUpdate: false, allowedAfterForm: true),
      );
      await g.start();

      expect(calls, [
        'update',
        'canRequestAds',
        'form',
        'canRequestAds',
        'init',
        'analyticsConsent',
      ]);
      expect(g.ready, isTrue);
    });

    test('no choice yet (UMP REQUIRED: canRequestAds false): never '
        'initialized, never ready', () async {
      final g = gate(FakeAdConsent(allowedAfterUpdate: false));
      await g.start();

      expect(calls, isNot(contains('init')));
      expect(g.ready, isFalse);
    });

    test('"Do not consent" in the form: UMP status OBTAINED, canRequestAds '
        'true, so ads are still requested (Google serves non-personalised / '
        'limited ads from the TCF string)', () async {
      // Scripted like UMP: before the form no choice (false), after the
      // refusal OBTAINED (true).
      final g = gate(
        FakeAdConsent(allowedAfterUpdate: false, allowedAfterForm: true),
      );
      await g.start();
      expect(g.ready, isTrue);
      expect(calls, contains('init'));
    });

    test(
      'refusing in the privacy options keeps ads on (still OBTAINED)',
      () async {
        final g = gate(
          FakeAdConsent(optionsRequired: true, allowedAfterOptions: true),
        );
        await g.start();
        await g.showPrivacyOptions();
        expect(g.ready, isTrue);
      },
    );

    test(
      'nothing before the update completes (no app consent cache)',
      () async {
        final c = FakeAdConsent()..updateGate = Completer<void>();
        final g = gate(c);
        final started = g.start();
        await Future<void>.delayed(Duration.zero);

        // UMP's stored state is read right after the call (Google's
        // order); with nothing stored it is false: nothing initialized.
        expect(calls, ['update', 'canRequestAds']);
        expect(g.ready, isFalse);
        c.updateGate!.complete();
        await started;
        expect(g.ready, isTrue);
      },
    );

    test('Buy-time form left open: no init until it closes when consent is '
        'needed', () async {
      final c = FakeAdConsent(allowedAfterUpdate: false, allowedAfterForm: true)
        ..formGate = Completer<void>();
      final g = gate(c);
      final started = g.start();
      await Future<void>.delayed(Duration.zero);
      expect(calls, isNot(contains('init')));
      expect(g.ready, isFalse);
      c.formGate!.complete();
      await started;
      expect(g.ready, isTrue);
    });

    test('failed update, no earlier consent: no form, no init', () async {
      final g = gate(
        FakeAdConsent(updateSucceeds: false, allowedAfterUpdate: false),
      );
      await g.start();

      expect(calls, isNot(contains('form')));
      expect(calls, isNot(contains('init')));
      expect(g.ready, isFalse);
    });

    test('failed update with consent stored by UMP from an earlier launch: '
        'UMP decides (allowed)', () async {
      final g = gate(FakeAdConsent(updateSucceeds: false));
      await g.start();

      expect(calls, isNot(contains('form')));
      expect(calls, contains('init'));
      expect(g.ready, isTrue);
    });

    test('SDK init failure: not ready', () async {
      initFails = true;
      final g = gate(FakeAdConsent());
      await g.start();
      expect(g.ready, isFalse);
    });

    test('start runs the flow once', () async {
      final g = gate(FakeAdConsent());
      await Future.wait([g.start(), g.start()]);
      await g.start();
      expect(calls.where((c) => c == 'update'), hasLength(1));
    });

    test('disabled gate (no ads on this platform): never ready', () async {
      final g = AdsGate.disabled();
      await g.start();
      expect(g.ready, isFalse);
      expect(g.privacyOptionsRequired, isFalse);
    });
  });

  group('Google official order (cross-check S1)', () {
    test('consent from an earlier session: initialize right after the '
        'update call, before it completes', () async {
      final c = FakeAdConsent(allowedBeforeUpdate: true)
        ..updateGate = Completer<void>();
      final g = gate(c);
      final started = g.start();
      await Future<void>.delayed(Duration.zero);

      expect(calls, ['update', 'canRequestAds', 'init']);
      expect(g.ready, isTrue, reason: 'ads start in parallel with the update');
      c.updateGate!.complete();
      await started;
      expect(calls.where((c) => c == 'init'), hasLength(1));
      expect(g.ready, isTrue);
    });

    test('update result no longer allows ads: requests stop', () async {
      final c = FakeAdConsent(
        allowedBeforeUpdate: true,
        allowedAfterUpdate: false,
        allowedAfterForm: false,
      )..updateGate = Completer<void>();
      final g = gate(c);
      final started = g.start();
      await Future<void>.delayed(Duration.zero);
      expect(g.ready, isTrue);

      c.updateGate!.complete();
      await started;
      expect(g.ready, isFalse);
    });

    test(
      'first launch (nothing stored): nothing until the update and form',
      () async {
        final c = FakeAdConsent(
          allowedAfterUpdate: false,
          allowedAfterForm: true,
        )..updateGate = Completer<void>();
        final g = gate(c);
        final started = g.start();
        await Future<void>.delayed(Duration.zero);
        expect(calls, ['update', 'canRequestAds']);
        expect(g.ready, isFalse);

        c.updateGate!.complete();
        await started;
        expect(calls, containsAllInOrder(['form', 'init']));
        expect(g.ready, isTrue);
      },
    );
  });

  group('the SDK is initialized once (cross-check S2)', () {
    test('earlier-session consent + allowed after the update', () async {
      final g = gate(FakeAdConsent(allowedBeforeUpdate: true));
      await g.start();
      expect(calls.where((c) => c == 'init'), hasLength(1));
    });

    test('allowed -> not allowed -> allowed again (privacy options)', () async {
      final c = FakeAdConsent(optionsRequired: true)
        ..optionsResults.addAll([false, true]);
      final g = gate(c);
      await g.start();
      expect(g.ready, isTrue);

      await g.showPrivacyOptions();
      expect(g.ready, isFalse);
      await g.showPrivacyOptions();
      expect(g.ready, isTrue);
      expect(calls.where((c) => c == 'init'), hasLength(1));
    });
  });

  group('privacy options', () {
    test('required only when UMP says so', () async {
      final shown = gate(FakeAdConsent(optionsRequired: true));
      await shown.start();
      expect(shown.privacyOptionsRequired, isTrue);

      final hidden = gate(FakeAdConsent());
      await hidden.start();
      expect(hidden.privacyOptionsRequired, isFalse);
    });

    test('UMP no longer allowing requests after the options form stops new '
        'requests', () async {
      final g = gate(
        FakeAdConsent(optionsRequired: true, allowedAfterOptions: false),
      );
      await g.start();
      expect(g.ready, isTrue);

      await g.showPrivacyOptions();
      expect(calls, contains('options'));
      expect(g.ready, isFalse);
    });

    test('giving consent later initializes and allows ads', () async {
      final g = gate(
        FakeAdConsent(
          allowedAfterUpdate: false,
          optionsRequired: true,
          allowedAfterOptions: true,
        ),
      );
      await g.start();
      expect(g.ready, isFalse);

      await g.showPrivacyOptions();
      expect(calls.where((c) => c == 'init'), hasLength(1));
      expect(g.ready, isTrue);
    });
  });

  group('waitUntilReady', () {
    test('false after the timeout when consent never comes', () async {
      final g = gate(FakeAdConsent(allowedAfterUpdate: false));
      unawaited(g.start());
      expect(await g.waitUntilReady(const Duration(milliseconds: 30)), isFalse);
    });

    test('true as soon as the gate opens', () async {
      final c = FakeAdConsent()..updateGate = Completer<void>();
      final g = gate(c);
      unawaited(g.start());
      final waiting = g.waitUntilReady(const Duration(seconds: 5));
      c.updateGate!.complete();
      expect(await waiting, isTrue);
    });
  });

  group('every ad format follows the gate', () {
    const adsChannel = 'plugins.flutter.io/google_mobile_ads';
    late int pluginCalls;
    late List<String> methods;

    // Method name of an encoded MethodCall (a short string comes first).
    String methodOf(ByteData? message) {
      if (message == null || message.lengthInBytes < 2) return '?';
      final bytes = message.buffer.asUint8List(message.offsetInBytes);
      if (bytes[0] != 7 || bytes[1] >= 254) return '?';
      return String.fromCharCodes(bytes.sublist(2, 2 + bytes[1]));
    }

    setUp(() {
      pluginCalls = 0;
      methods = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(adsChannel, (message) async {
            pluginCalls++;
            methods.add(methodOf(message));
            // StandardMethodCodec success envelope with a null result.
            return ByteData.sublistView(Uint8List.fromList([0, 0]));
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(adsChannel, null);
    });

    Widget ads(AdsGate g) => ProviderScope(
      overrides: [
        adsRemovedProvider.overrideWith((ref) async => false),
        adsGateProvider.overrideWith((ref) => g),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: Column(children: [NativeAdCard()]),
          bottomNavigationBar: BottomBannerAd(adUnitId: 'test-unit'),
        ),
      ),
    );

    testWidgets('not ready: banner and native send nothing to the SDK', (
      tester,
    ) async {
      final g = gate(FakeAdConsent(allowedAfterUpdate: false));
      await g.start();
      await tester.pumpWidget(ads(g));
      await tester.pump();
      expect(pluginCalls, 0);
    });

    testWidgets('ready: the same widgets request ads', (tester) async {
      final g = gate(FakeAdConsent());
      await g.start();
      await tester.pumpWidget(ads(g));
      await tester.pump();
      expect(pluginCalls, greaterThan(0));
    });

    testWidgets('canRequestAds turning false: the slots stop requesting', (
      tester,
    ) async {
      final g = gate(
        FakeAdConsent(optionsRequired: true, allowedAfterOptions: false),
      );
      await g.start();
      await tester.pumpWidget(ads(g));
      await tester.pump();
      expect(methods, contains('loadNativeAd'));

      await g.showPrivacyOptions();
      methods.clear();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(g.ready, isFalse);
      expect(methods.where((m) => m.startsWith('load')), isEmpty);
    });

    testWidgets('canRequestAds turning false: loaded ads are disposed', (
      tester,
    ) async {
      final g = gate(
        FakeAdConsent(optionsRequired: true, allowedAfterOptions: false),
      );
      await g.start();
      await tester.pumpWidget(ads(g));
      await tester.pump();
      expect(methods, contains('loadNativeAd'));
      methods.clear();

      await g.showPrivacyOptions();
      await tester.pump();
      await tester.pump();

      expect(methods, contains('disposeAd'));
    });

    test('rewarded loader only once ads are ready', () async {
      final notReady = gate(FakeAdConsent(allowedAfterUpdate: false));
      await notReady.start();
      final c1 = ProviderContainer(
        overrides: [adsGateProvider.overrideWith((ref) => notReady)],
      );
      expect(c1.read(rewardedAdLoaderProvider), isNull);
      c1.dispose();

      final ready = gate(FakeAdConsent());
      await ready.start();
      final c2 = ProviderContainer(
        overrides: [adsGateProvider.overrideWith((ref) => ready)],
      );
      expect(c2.read(rewardedAdLoaderProvider), isNotNull);
      c2.dispose();
    });
  });
}
