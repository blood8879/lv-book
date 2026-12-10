import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/analytics/analytics_collection.dart';

/// Collection only with UMP consent and the switch; the order avoids the
/// FA reset + cookieless first_open of a granted -> denied consent change
/// (quiet-noti QA B1): consent is only ever granted, collection is turned
/// off instead of denying.
void main() {
  late _Sink sink;
  late AnalyticsCollectionApplier applier;

  setUp(() {
    sink = _Sink();
    applier = AnalyticsCollectionApplier(sink, forceDisabled: false);
  });

  test('startup hold turns collection off once', () async {
    await applier.holdUntilDecided();
    await applier.holdUntilDecided();
    expect(sink.calls, ['collection:false']);
  });

  test('switch on but UMP not decided: nothing turned on', () async {
    await applier.holdUntilDecided();
    await applier.setUserEnabled(true);
    expect(sink.calls, ['collection:false']);
    expect(applier.collecting, isFalse);
  });

  test(
    'allowed: analytics_storage granted first, then collection on',
    () async {
      await applier.holdUntilDecided();
      await applier.setUserEnabled(true);
      await applier.setConsentAllowed(true);
      expect(sink.calls, ['collection:false', 'grant', 'collection:true']);
    },
  );

  test('UMP decision before the switch is read: on once both allow', () async {
    await applier.setConsentAllowed(true);
    expect(sink.calls, isNot(contains('collection:true')));
    await applier.setUserEnabled(true);
    expect(sink.calls, containsAllInOrder(['grant', 'collection:true']));
  });

  test('consent withdrawn: collection off only (never consent denied), '
      'given again: on without a second grant', () async {
    await applier.setUserEnabled(true);
    await applier.setConsentAllowed(true);
    sink.calls.clear();

    await applier.setConsentAllowed(false);
    expect(sink.calls, ['collection:false']);

    await applier.setConsentAllowed(true);
    expect(sink.calls, ['collection:false', 'collection:true']);
    expect(sink.grants, 1);
  });

  test('switch off: collection off only', () async {
    await applier.setUserEnabled(true);
    await applier.setConsentAllowed(true);
    sink.calls.clear();
    await applier.setUserEnabled(false);
    expect(sink.calls, ['collection:false']);
  });

  test('EEA without consent: never granted, never on', () async {
    await applier.holdUntilDecided();
    await applier.setUserEnabled(true);
    await applier.setConsentAllowed(false);
    expect(sink.grants, 0);
    expect(sink.calls, isNot(contains('collection:true')));
  });

  test('debug builds: never granted, never on', () async {
    final debug = AnalyticsCollectionApplier(sink, forceDisabled: true);
    await debug.setUserEnabled(true);
    await debug.setConsentAllowed(true);
    expect(sink.grants, 0);
    expect(sink.calls, isNot(contains('collection:true')));
  });

  test('rapid changes with a slow SDK: applied one at a time, the latest '
      'decision wins (allowed then withdrawn grants nothing)', () async {
    sink.delay = const Duration(milliseconds: 5);
    final a = applier.setUserEnabled(true);
    final b = applier.setConsentAllowed(true);
    final c = applier.setConsentAllowed(false);
    await Future.wait([a, b, c]);
    expect(sink.grants, 0);
    expect(sink.calls, isNot(contains('collection:true')));
    expect(applier.collecting, isFalse);

    final d = applier.setConsentAllowed(true);
    final e = applier.setUserEnabled(true);
    await Future.wait([d, e]);
    expect(sink.calls, containsAllInOrder(['grant', 'collection:true']));
    expect(sink.grants, 1);
  });

  group('calls before the decision (cross-check B1)', () {
    Future<void> event(String name) =>
        applier.dispatch(() async => sink.calls.add('event:$name'));

    test(
      'kept, then sent in order right after consent + collection on',
      () async {
        await applier.holdUntilDecided();
        await event('app_open_ad_skipped');
        await event('is_pro');
        await event('screen_view');
        await applier.setUserEnabled(true);
        expect(sink.calls, ['collection:false']);
        expect(applier.pendingCount, 3);

        await applier.setConsentAllowed(true);
        expect(sink.calls, [
          'collection:false',
          'grant',
          'collection:true',
          'event:app_open_ad_skipped',
          'event:is_pro',
          'event:screen_view',
        ]);
        expect(applier.pendingCount, 0);

        await event('later');
        expect(sink.calls.last, 'event:later');
      },
    );

    test('dropped when the decision is off (EEA without consent)', () async {
      await applier.holdUntilDecided();
      await event('a');
      await applier.setUserEnabled(true);
      await applier.setConsentAllowed(false);
      await event('b');
      expect(sink.calls.where((c) => c.startsWith('event:')), isEmpty);
      expect(applier.pendingCount, 0);
    });

    test('switch off decides "off" even before UMP answers', () async {
      await event('a');
      await applier.setUserEnabled(false);
      expect(applier.pendingCount, 0);
      await applier.setConsentAllowed(true);
      expect(sink.calls.where((c) => c.startsWith('event:')), isEmpty);
    });

    test('at most maxPending kept (the earliest)', () async {
      for (var i = 0; i < AnalyticsCollectionApplier.maxPending + 20; i++) {
        await event('e$i');
      }
      expect(applier.pendingCount, AnalyticsCollectionApplier.maxPending);
      await applier.setUserEnabled(true);
      await applier.setConsentAllowed(true);
      final sent = sink.calls.where((c) => c.startsWith('event:')).toList();
      expect(sent.length, AnalyticsCollectionApplier.maxPending);
      expect(sent.first, 'event:e0');
    });

    test('never decided (offline first launch): kept, never sent', () async {
      await applier.holdUntilDecided();
      await applier.setUserEnabled(true);
      await event('a');
      expect(applier.pendingCount, 1);
      expect(sink.calls.where((c) => c.startsWith('event:')), isEmpty);
    });

    test('debug builds: dropped', () async {
      final debug = AnalyticsCollectionApplier(sink, forceDisabled: true);
      await debug.dispatch(() async => sink.calls.add('event:x'));
      expect(debug.pendingCount, 0);
      expect(sink.calls, isEmpty);
    });
  });

  group('holdCollectionAtStart (cross-check S3)', () {
    bool hold({String? gdpr, String? purposes, String? mode}) =>
        holdCollectionAtStart(
          gdprApplies: gdpr,
          purposeConsents: purposes,
          consentModeValues: mode,
        );

    test('nothing stored (first install / update from 2.6.1): hold', () {
      expect(hold(), isTrue);
      expect(hold(gdpr: ''), isTrue);
    });

    test('GDPR does not apply: keep Firebase state', () {
      expect(hold(gdpr: '0'), isFalse);
    });

    test('GDPR: hold unless analytics consent', () {
      expect(hold(gdpr: '1', mode: '2221'), isFalse);
      expect(hold(gdpr: '1', mode: '1112', purposes: '1111'), isTrue);
      expect(hold(gdpr: '1', purposes: '1011'), isFalse);
      expect(hold(gdpr: '1', mode: '3333', purposes: '0111'), isTrue);
      expect(hold(gdpr: '1'), isTrue);
    });
  });

  group('user properties and failures while undecided (cross-check N1/N3)', () {
    Future<void> event(String name) =>
        applier.dispatch(() async => sink.calls.add('event:$name'));
    Future<void> property(String name, String value) =>
        applier.dispatchUserProperty(
          name,
          () async => sink.calls.add('prop:$name=$value'),
        );

    test(
      'past the cap the last property value is kept and sent first',
      () async {
        for (var i = 0; i < AnalyticsCollectionApplier.maxPending + 5; i++) {
          await event('e$i');
        }
        await property('is_pro', 'false');
        await property('is_pro', 'true');
        expect(applier.droppedCount, 5);

        await applier.setUserEnabled(true);
        await applier.setConsentAllowed(true);
        final sent = sink.calls
            .where((c) => !c.startsWith('collection') && c != 'grant')
            .toList();
        expect(sent.first, 'prop:is_pro=true');
        expect(sent.where((c) => c.startsWith('prop:')), ['prop:is_pro=true']);
      },
    );

    test('decision off drops kept properties too', () async {
      await property('is_pro', 'true');
      await applier.setUserEnabled(true);
      await applier.setConsentAllowed(false);
      await applier.setConsentAllowed(true);
      expect(sink.calls.where((c) => c.startsWith('prop:')), isEmpty);
    });

    test('a kept call that throws does not stop the rest', () async {
      await event('a');
      await applier.dispatch(() async => throw StateError('send failed'));
      await event('b');
      await applier.setUserEnabled(true);
      await applier.setConsentAllowed(true);
      expect(sink.calls.where((c) => c.startsWith('event:')), [
        'event:a',
        'event:b',
      ]);
    });

    test('after the decision properties go out at once', () async {
      await applier.setUserEnabled(true);
      await applier.setConsentAllowed(true);
      await property('is_pro', 'true');
      expect(sink.calls.last, 'prop:is_pro=true');
    });
  });
}

class _Sink implements AnalyticsCollectionSink {
  final calls = <String>[];
  int grants = 0;
  Duration delay = Duration.zero;

  @override
  Future<void> grantAnalyticsStorage() async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    grants++;
    calls.add('grant');
  }

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    calls.add('collection:$enabled');
  }
}
