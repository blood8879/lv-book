import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/ads/ad_providers.dart';
import 'package:lv_book/features/analytics/analytics_providers.dart';
import 'package:lv_book/features/export/bulk_export_screen.dart';
import 'package:lv_book/features/fieldbook/domain/fieldbook.dart';
import 'package:lv_book/l10n/l10n.dart';

import '../analytics/fake_analytics_service.dart';

/// The lock banner's "Get Pro" button sits on its own line, so a 360 dp
/// phone with 1.5x (and 2x) text fits it without overflow in every locale.
void main() {
  const getPro = ValueKey('bulk-export-get-pro');
  const labels = {'ko': 'Pro로 잠금 해제', 'en': 'Get Pro', 'es': 'Obtener Pro'};

  for (final scale in [1.5, 2.0]) {
    for (final entry in labels.entries) {
      testWidgets('lock banner fits 360 dp at ${scale}x text (${entry.key})', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        // 360 dp wide. Tall so that only the banner is measured: below it
        // the (non-scrolling) format/options area of this screen already
        // runs out of height at large text in the test font, with or without
        // the banner (Pro users included).
        tester.view.physicalSize = const Size(360, 4000);
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              analyticsServiceProvider.overrideWithValue(
                FakeAnalyticsService(),
              ),
              adsRemovedProvider.overrideWith((ref) async => false),
            ],
            child: MaterialApp(
              locale: Locale(entry.key),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: BulkExportScreen(
                projectId: 1,
                fieldBooks: [
                  FieldBook(
                    id: 1,
                    projectId: 1,
                    title: 'A',
                    date: DateTime(2026),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // A RenderFlex overflow would be reported here.
        expect(tester.takeException(), isNull);
        expect(find.text(entry.value), findsOneWidget);
        final button = tester.getRect(find.byKey(getPro));
        expect(button.left, greaterThanOrEqualTo(0));
        expect(button.right, lessThanOrEqualTo(360));
        expect(
          tester.widget<FilledButton>(find.byKey(getPro)).onPressed,
          isNotNull,
        );
      });
    }
  }
}
