import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/analytics/analytics_events.dart';
import 'package:lv_book/features/analytics/analytics_providers.dart';
import 'package:lv_book/features/export/profile_pro_gate_sheet.dart';
import 'package:lv_book/l10n/l10n.dart';

import '../analytics/fake_analytics_service.dart';

void main() {
  final en = l10nFor(const Locale('en'));

  Future<List<ProfileGateChoice?>> pumpSheet(
    WidgetTester tester, {
    required bool offerAd,
    required FakeAnalyticsService analytics,
  }) async {
    final results = <ProfileGateChoice?>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [analyticsServiceProvider.overrideWithValue(analytics)],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => results.add(
                  await showModalBottomSheet<ProfileGateChoice>(
                    context: context,
                    builder: (_) => ProfileProGateSheet(offerAd: offerAd),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return results;
  }

  testWidgets('free user with a rewarded unit sees Pro and the ad option', (
    tester,
  ) async {
    final analytics = FakeAnalyticsService();
    final results = await pumpSheet(
      tester,
      offerAd: true,
      analytics: analytics,
    );

    expect(find.text(en.exportProfileProTitle), findsOneWidget);
    expect(find.text(en.exportProfileGetPro), findsOneWidget);
    expect(find.text(en.exportProfileWatchAd), findsOneWidget);
    final offer = analytics.named(AnalyticsEvents.rewardedAdOffer).single;
    expect(offer.params, {AnalyticsParams.feature: AnalyticsValues.profilePdf});

    // Nothing is shown or loaded until the user explicitly chooses.
    expect(analytics.named(AnalyticsEvents.rewardedAdShown), isEmpty);
    await tester.tap(find.byKey(const ValueKey('profile-gate-ad')));
    await tester.pumpAndSettle();
    expect(results, [ProfileGateChoice.ad]);
  });

  testWidgets('without a rewarded unit only Pro is offered', (tester) async {
    final analytics = FakeAnalyticsService();
    final results = await pumpSheet(
      tester,
      offerAd: false,
      analytics: analytics,
    );

    expect(find.text(en.exportProfileProBodyNoAd), findsOneWidget);
    expect(find.text(en.exportProfileWatchAd), findsNothing);
    expect(analytics.events, isEmpty);

    await tester.tap(find.byKey(const ValueKey('profile-gate-pro')));
    await tester.pumpAndSettle();
    expect(results, [ProfileGateChoice.pro]);
  });
}
