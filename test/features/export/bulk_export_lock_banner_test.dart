import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/ads/ad_providers.dart';
import 'package:lv_book/features/analytics/analytics_providers.dart';
import 'package:lv_book/features/export/bulk_export_screen.dart';
import 'package:lv_book/features/fieldbook/domain/fieldbook.dart';
import 'package:lv_book/l10n/l10n.dart';

import '../analytics/fake_analytics_service.dart';

/// On a 360×800 phone with 1.5x / 2x text the bulk export screen scrolls
/// instead of overflowing, and the lock banner's "Get Pro" button (on its
/// own line) fits the width in every locale.
void main() {
  const getPro = ValueKey('bulk-export-get-pro');
  const labels = {'ko': 'Pro로 잠금 해제', 'en': 'Get Pro', 'es': 'Obtener Pro'};

  for (final scale in [1.5, 2.0]) {
    for (final entry in labels.entries) {
      testWidgets('lock banner fits 360 dp at ${scale}x text (${entry.key})', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 800);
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
                  for (var i = 1; i <= 5; i++)
                    FieldBook(
                      id: i,
                      projectId: 1,
                      title: 'Book $i',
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

        // Format, options and every book are reachable by scrolling.
        await tester.drag(
          find.byKey(const ValueKey('bulk-export-scroll')),
          const Offset(0, -5000),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Book 5'), findsOneWidget);
      });
    }
  }

  testWidgets('Pro users: the screen scrolls at 2x text on 360x800', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsServiceProvider.overrideWithValue(FakeAnalyticsService()),
          adsRemovedProvider.overrideWith((ref) async => true),
        ],
        child: MaterialApp(
          locale: const Locale('es'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: BulkExportScreen(
            projectId: 1,
            fieldBooks: [
              for (var i = 1; i <= 5; i++)
                FieldBook(
                  id: i,
                  projectId: 1,
                  title: 'Book $i',
                  date: DateTime(2026),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(getPro), findsNothing);

    await tester.drag(
      find.byKey(const ValueKey('bulk-export-scroll')),
      const Offset(0, -5000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Book 5'), findsOneWidget);
  });
}
