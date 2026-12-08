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
